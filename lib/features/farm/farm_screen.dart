import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../domain/penguin_matrix.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/farming_service.dart';
import '../../services/plan_cost_service.dart';
import '../../ui/nexus_ui.dart' show NexusMessageType, showNexusMessage;
import '../../ui/redesign/rd_widgets.dart';
import '../plan/plan_shortage.dart';
import '../shared/app_prefs.dart';
import '../shared/region_snapshot_providers.dart';
import '../stages/stages_screen.dart';
import 'farm_events_view.dart';
import 'farm_export_sheet.dart';
import 'farm_filter_panel.dart';
import 'farm_help.dart';
import 'farm_material_card.dart';
import 'farm_providers.dart';
import 'farm_sources_sheet.dart';
import 'farm_widgets.dart';

/// The two ways into the farming page.
enum FarmView { materials, events }

/// The farming helper: one card per material operators are raised with,
/// each with the stages that drop it now, ranked by what Penguin Statistics
/// measured, or with what stands in for stages (a supply stage, a recipe,
/// the game's obtain text).
///
/// [itemId] (the `?item=` of `farmItemPath`) opens the page on one
/// material, which may be any item of the region; a chip leads back to the
/// whole list. [view] (`?view=`) opens it on the events instead: what the
/// stages of running and coming events drop.
class FarmScreen extends ConsumerStatefulWidget {
  const FarmScreen({
    this.itemId,
    this.view = FarmView.materials,
    super.key,
  });

  static const routeName = 'farm';

  final String? itemId;
  final FarmView view;

  @override
  ConsumerState<FarmScreen> createState() => _FarmScreenState();
}

class _FarmScreenState extends ConsumerState<FarmScreen> {
  final _searchController = TextEditingController();

  /// The one material shown; null lists all.
  String? _focusItemId;
  late FarmView _view = widget.view;

  /// Cards opened by hand.
  final _expanded = <String>{};
  bool _refreshing = false;

  /// After the device slept, the timer that renews the page's data at the
  /// next game day is late: the return to the foreground checks the clock.
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => refreshFarmDataIfStale(ref),
    );
    _focusItemId = _clean(widget.itemId);
    // The search outlives the page in the filter state.
    _searchController.text = ref.read(farmFiltersProvider).query;
  }

  @override
  void didUpdateWidget(FarmScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.itemId != widget.itemId) {
      _focusItemId = _clean(widget.itemId);
    }
    if (oldWidget.view != widget.view) {
      _view = widget.view;
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _searchController.dispose();
    super.dispose();
  }

  String? _clean(String? itemId) {
    final trimmed = itemId?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }

  void _setQuery(String query) {
    final notifier = ref.read(farmFiltersProvider.notifier);
    notifier.state = notifier.state.copyWith(query: query);
  }

  void _openStage(String stageId) {
    context.push(StagesScreen.detailPath(stageId));
  }

  void _openSources(String itemId) {
    showFarmSourcesSheet(
      context,
      itemId: itemId,
      need: ref
          .read(planShortageProvider(PlanShortageMode.planned))
          .valueOrNull
          ?.entries[itemId]
          ?.need
          .ceil(),
    );
  }

  void _openFilters(NexusI18n i18n) {
    showRdFilterSheet(
      context,
      title: i18n.t('kit.filter.title'),
      builder: (context) => const FarmFilterPanel(),
    );
  }

  void _resetFilters() {
    _searchController.clear();
    final notifier = ref.read(farmFiltersProvider.notifier);
    notifier.state = FarmFilters(sort: notifier.state.sort);
  }

  /// Downloads what the view shows again, whatever the age of the copies.
  Future<void> _refresh(NexusI18n i18n) async {
    if (_refreshing) {
      return;
    }
    setState(() => _refreshing = true);
    final service = ref.read(farmingServiceProvider);
    final server = ref.read(penguinServerProvider);
    final events = _view == FarmView.events;
    final logger = ref.read(appLoggerProvider);
    final errors = <String>[];

    // One download that fails does not hide what the other brought.
    Future<void> download(
      PenguinServer server, {
      required VoidCallback onDone,
      bool closedZones = false,
    }) async {
      try {
        await service.matrix(server, refresh: true, closedZones: closedZones);
        if (mounted) {
          onDone();
        }
      } catch (error, stackTrace) {
        logger.warning(
          'farm: ${server.value} matrix not refreshed',
          error,
          stackTrace,
        );
        final text = failureText(i18n, error);
        errors.add(events ? '${server.value}: $text' : text);
      }
    }

    await Future.wait([
      download(server, onDone: () => ref.invalidate(farmDataOfProvider)),
      if (events)
        download(
          PenguinServer.cn,
          closedZones: true,
          onDone: () => ref.invalidate(farmAheadMatrixProvider),
        ),
    ]);
    if (!mounted) {
      return;
    }
    setState(() => _refreshing = false);
    showNexusMessage(
      context,
      errors.isEmpty
          ? i18n.t('farm.refresh.done')
          : i18n.t(
              'farm.refresh.failed',
              {'error': errors.toSet().join(' · ')},
            ),
      type: errors.isEmpty ? NexusMessageType.success : NexusMessageType.error,
    );
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final layout = context.rdLayout;
    final compact = layout == RdLayout.compact;
    final events = _view == FarmView.events;
    final sideFilters = layout == RdLayout.expanded && !events;
    final filters = ref.watch(farmFiltersProvider);
    final includeUnreleased = ref.watch(includeUnreleasedProvider);
    final shortage =
        ref.watch(planShortageProvider(PlanShortageMode.planned)).valueOrNull;
    final data = ref.watch(farmDataProvider);
    final loaded = data.valueOrNull;
    final materials = [
      if (loaded != null)
        for (final material in loaded.table.materials)
          if ((includeUnreleased || material.item.unreleasedSource == null) &&
              filters.matches(material, shortage: shortage))
            material,
    ];

    final Widget body;
    if (events) {
      body = FarmEventsView(
        shortage: shortage,
        onOpenStage: _openStage,
        onOpenSources: _openSources,
        onResetFilters: _resetFilters,
      );
    } else if (data.isLoading && loaded == null) {
      body = Align(
        alignment: Alignment.topCenter,
        child: RdToolLoading(i18n: i18n, label: i18n.t('farm.loading')),
      );
    } else if (data.hasError && loaded == null) {
      body = Align(
        alignment: Alignment.topCenter,
        child: ToolFailureView(
          i18n: i18n,
          error: data.error!,
          onRetry: () => ref.invalidate(regionSnapshotOfProvider),
        ),
      );
    } else if (loaded == null) {
      body = Align(
        alignment: Alignment.topCenter,
        child: RdStatePanel(
          kind: RdStateKind.empty,
          title: i18n.t('farm.noData.title'),
          message: i18n.t('farm.noData.body'),
          action: RdButton(
            label: i18n.t('kit.retry'),
            variant: RdButtonVariant.tonal,
            onPressed: () => ref.invalidate(regionSnapshotOfProvider),
          ),
        ),
      );
    } else {
      final list = _MaterialList(
        i18n: i18n,
        data: loaded,
        filters: filters,
        focusItemId: _focusItemId,
        expanded: _expanded,
        materials: materials,
        shortage: shortage,
        owned: ref.watch(farmOwnedCountsProvider).valueOrNull ?? const {},
        onToggle: (itemId) => setState(() {
          if (!_expanded.remove(itemId)) {
            _expanded.add(itemId);
          }
        }),
        onClearFocus: () => setState(() => _focusItemId = null),
        onOpenStage: _openStage,
        onOpenSources: _openSources,
        onRetryMatrix: () => ref.invalidate(farmDataOfProvider),
        onResetFilters: _resetFilters,
      );
      body = sideFilters
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: RdFilterPanel.sideWidth,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: RdCard.tile(
                      child: const FarmFilterPanel(dense: true),
                    ),
                  ),
                ),
                const SizedBox(width: 18),
                Expanded(child: list),
              ],
            )
          : list;
    }

    return RdToolPage(
      title: i18n.t('farm.tool.title'),
      subtitle: i18n.t('farm.tool.summary'),
      backTooltip: i18n.t('kit.back'),
      scrollable: false,
      actions: [
        // Of the filtered table only: the events and one material's page
        // have no picture.
        if (!events && _focusItemId == null)
          RdIconButton(
            key: const Key('farm-export'),
            icon: Icons.image_outlined,
            tooltip: i18n.t('farm.export.open'),
            filled: !compact,
            onPressed: loaded?.table.matrix == null || materials.isEmpty
                ? null
                : () => showFarmExportSheet(
                      context,
                      table: loaded!.table,
                      materials: materials,
                      filters: filters,
                      shortage: shortage,
                    ),
          ),
        RdIconButton(
          key: const Key('farm-refresh'),
          icon: Icons.refresh,
          tooltip: i18n.t('farm.refresh'),
          filled: !compact,
          // Also while another server's matrix loads under the old list.
          spinning: _refreshing || (data.isLoading && loaded != null),
          onPressed:
              loaded == null || _refreshing ? null : () => _refresh(i18n),
        ),
        RdIconButton(
          key: const Key('farm-help'),
          icon: Icons.help_outline,
          tooltip: i18n.t('farm.help.title'),
          filled: !compact,
          onPressed: () => showFarmHelp(context, i18n),
        ),
      ],
      headerBottom: _HeaderControls(
        compact: compact,
        view: RdSegmented<FarmView>(
          segments: [
            for (final view in FarmView.values)
              RdSegment(
                view,
                i18n.t('farm.view.${view.name}'),
                key: ValueKey('farm-view-${view.name}'),
              ),
          ],
          selected: _view,
          semanticLabel: i18n.t('farm.view.label'),
          onChanged: (view) => setState(() => _view = view),
        ),
        search: [
          Expanded(
            child: RdSearchField(
              controller: _searchController,
              hintText: i18n.t(events ? 'farm.events.search' : 'farm.search'),
              height: compact ? 44 : 40,
              onChanged: _setQuery,
              onCleared: () => _setQuery(''),
            ),
          ),
          if (!sideFilters && !events) ...[
            const SizedBox(width: 8),
            RdIconButton(
              key: const Key('farm-filters'),
              icon: Icons.tune,
              tooltip: filters.activeCount == 0
                  ? i18n.t('kit.filter.title')
                  : '${i18n.t('kit.filter.title')} · ${i18n.t(
                      'kit.filter.active',
                      {'count': filters.activeCount},
                    )}',
              size: compact ? 44 : 40,
              active: filters.activeCount > 0,
              onPressed: () => _openFilters(i18n),
            ),
          ],
        ],
      ),
      child: body,
    );
  }
}

/// The switch between the views and the search: next to each other, on a
/// phone the switch above.
class _HeaderControls extends StatelessWidget {
  const _HeaderControls({
    required this.compact,
    required this.view,
    required this.search,
  });

  final bool compact;
  final Widget view;
  final List<Widget> search;

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          view,
          const SizedBox(height: 8),
          Row(children: search),
        ],
      );
    }
    return Row(
      children: [
        SizedBox(width: 260, child: view),
        const SizedBox(width: 12),
        ...search,
      ],
    );
  }
}

/// The scrolling part: notices, the attribution and the cards in as many
/// columns as fit.
class _MaterialList extends StatelessWidget {
  const _MaterialList({
    required this.i18n,
    required this.data,
    required this.filters,
    required this.focusItemId,
    required this.expanded,
    required this.materials,
    required this.shortage,
    required this.owned,
    required this.onToggle,
    required this.onClearFocus,
    required this.onOpenStage,
    required this.onOpenSources,
    required this.onRetryMatrix,
    required this.onResetFilters,
  });

  /// Narrowest card that still fits a stage row with its numbers.
  static const _minCardWidth = 400.0;
  static const _gap = 12.0;

  final NexusI18n i18n;
  final FarmData data;
  final FarmFilters filters;
  final String? focusItemId;
  final Set<String> expanded;

  /// Those that pass [filters].
  final List<FarmMaterial> materials;
  final PlanShortage? shortage;
  final Map<String, int> owned;
  final ValueChanged<String> onToggle;
  final VoidCallback onClearFocus;
  final FarmStageOpener onOpenStage;
  final ValueChanged<String> onOpenSources;
  final VoidCallback onRetryMatrix;
  final VoidCallback onResetFilters;

  @override
  Widget build(BuildContext context) {
    final table = data.table;
    final matrix = table.matrix;
    final focusId = focusItemId;
    final focus = focusId == null ? null : table.material(focusId);

    final materials = focus != null ? [focus] : this.materials;

    final top = <Widget>[
      if (matrix == null)
        RdStatePanel(
          key: const Key('farm-matrix-error'),
          kind: RdStateKind.error,
          layout: RdStateLayout.left,
          title: i18n.t('farm.matrixError.title'),
          message: [
            if (data.matrixError case final error?) failureText(i18n, error),
            i18n.t('farm.matrixError.body'),
          ].join('\n'),
          action: RdButton(
            label: i18n.t('kit.retry'),
            variant: RdButtonVariant.tonal,
            onPressed: onRetryMatrix,
          ),
        ),
      if (focusId != null)
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (focus == null)
              Text(
                i18n.t('farm.unknownItem', {'id': focusId}),
                style: RdText.secondary,
              ),
            RdChip(
              key: const Key('farm-clear-focus'),
              label: i18n.t('farm.focus.clear'),
              leading: const Icon(
                Icons.arrow_back,
                size: 14,
                color: RdColors.text2,
              ),
              onPressed: onClearFocus,
            ),
          ],
        ),
      // The attribution stands above the cards: nobody scrolls past ninety
      // of them to read it.
      if (focusId == null || matrix != null)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (focusId == null)
              Text(
                [
                  i18n.t('farm.count', {'count': materials.length}),
                  if (matrix != null) i18n.t('farm.estimate'),
                ].join(' · '),
                style: RdText.small,
              )
            else
              Text(i18n.t('farm.estimate'), style: RdText.small),
            if (matrix != null) ...[
              const SizedBox(height: 2),
              FarmAttribution(i18n: i18n, matrix: matrix),
            ],
          ],
        ),
      if (focusId == null && farmNeededSwitchShown(shortage, filters))
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FarmNeededSwitch(i18n: i18n),
        ),
    ];

    final bottom = <Widget>[
      if (materials.isEmpty && focusId == null)
        RdStatePanel(
          kind: RdStateKind.empty,
          title: i18n.t('farm.empty.title'),
          message: i18n.t(
            filters.neededOnly ? 'farm.empty.needed' : 'farm.empty.body',
          ),
          action: RdButton(
            label: i18n.t('kit.filter.reset'),
            variant: RdButtonVariant.tonal,
            onPressed: onResetFilters,
          ),
        ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = focus != null
            ? 1
            : rdAutoColumns(
                constraints.maxWidth,
                _minCardWidth,
                gap: _gap,
                max: 3,
              );
        final rowCount = (materials.length / columns).ceil();
        return ListView.builder(
          key: const Key('farm-list'),
          padding: const EdgeInsets.only(bottom: 32),
          itemCount: top.length + rowCount + bottom.length,
          itemBuilder: (context, index) {
            if (index < top.length) {
              return Padding(
                padding: const EdgeInsets.only(bottom: _gap),
                child: top[index],
              );
            }
            final row = index - top.length;
            if (row >= rowCount) {
              return Padding(
                padding: const EdgeInsets.only(top: 6, bottom: _gap),
                child: bottom[row - rowCount],
              );
            }
            final start = row * columns;
            return Padding(
              padding: const EdgeInsets.only(bottom: _gap),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < columns; i++) ...[
                    if (i > 0) const SizedBox(width: _gap),
                    Expanded(
                      child: start + i < materials.length
                          ? _card(materials[start + i], focus != null)
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _card(FarmMaterial material, bool focused) {
    final itemId = material.item.itemId;
    return FarmMaterialCard(
      i18n: i18n,
      table: data.table,
      material: material,
      filters: filters,
      owned: owned[itemId] ?? 0,
      shortage: shortage,
      // The one material the page was opened on starts open.
      expanded: focused != expanded.contains(itemId),
      onToggle: () => onToggle(itemId),
      onOpenStage: onOpenStage,
      onOpenSources: () => onOpenSources(itemId),
      onOpenItem: onOpenSources,
    );
  }
}
