import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/app_failure.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/farming_service.dart';
import '../../ui/nexus_ui.dart' show NexusMessageType, showNexusMessage;
import '../../ui/redesign/rd_widgets.dart';
import '../shared/app_prefs.dart';
import '../shared/region_snapshot_providers.dart';
import '../stages/stages_screen.dart';
import 'farm_filter_panel.dart';
import 'farm_help.dart';
import 'farm_material_card.dart';
import 'farm_providers.dart';
import 'farm_sources_sheet.dart';
import 'farm_widgets.dart';

/// The farming helper: one card per material operators are raised with,
/// each with the stages that drop it now, ranked by what Penguin Statistics
/// measured, or with what stands in for stages (a supply stage, a recipe,
/// the game's obtain text).
///
/// [itemId] (the `?item=` of `farmItemPath`) opens the page on one
/// material, which may be any item of the region; a chip leads back to the
/// whole list.
class FarmScreen extends ConsumerStatefulWidget {
  const FarmScreen({this.itemId, super.key});

  static const routeName = 'farm';

  final String? itemId;

  @override
  ConsumerState<FarmScreen> createState() => _FarmScreenState();
}

class _FarmScreenState extends ConsumerState<FarmScreen> {
  final _searchController = TextEditingController();

  /// The one material shown; null lists all.
  String? _focusItemId;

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
    showFarmSourcesSheet(context, itemId: itemId);
  }

  void _openFilters(NexusI18n i18n) {
    showRdFilterSheet(
      context,
      title: i18n.t('kit.filter.title'),
      builder: (context) => const FarmFilterPanel(),
    );
  }

  /// Downloads the matrix again, whatever the age of the copy.
  Future<void> _refresh(NexusI18n i18n) async {
    if (_refreshing) {
      return;
    }
    setState(() => _refreshing = true);
    try {
      await ref
          .read(farmingServiceProvider)
          .matrix(ref.read(penguinServerProvider), refresh: true);
      if (mounted) {
        ref.invalidate(farmDataOfProvider);
        showNexusMessage(
          context,
          i18n.t('farm.refresh.done'),
          type: NexusMessageType.success,
        );
      }
    } catch (error) {
      if (mounted) {
        showNexusMessage(
          context,
          i18n.t('farm.refresh.failed', {'error': _errorText(error)}),
          type: NexusMessageType.error,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _refreshing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final layout = context.rdLayout;
    final compact = layout == RdLayout.compact;
    final sideFilters = layout == RdLayout.expanded;
    final filters = ref.watch(farmFiltersProvider);
    final data = ref.watch(farmDataProvider);
    final loaded = data.valueOrNull;

    final Widget body;
    if (data.isLoading && loaded == null) {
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
        includeUnreleased: ref.watch(includeUnreleasedProvider),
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
        onResetFilters: () {
          _searchController.clear();
          ref.read(farmFiltersProvider.notifier).state =
              FarmFilters(sort: filters.sort);
        },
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
      headerBottom: Row(
        children: [
          Expanded(
            child: RdSearchField(
              controller: _searchController,
              hintText: i18n.t('farm.search'),
              height: compact ? 44 : 40,
              onChanged: _setQuery,
              onCleared: () => _setQuery(''),
            ),
          ),
          if (!sideFilters) ...[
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

String _errorText(Object error) =>
    error is AppFailure ? error.message : error.toString();

/// The scrolling part: notices, the attribution and the cards in as many
/// columns as fit.
class _MaterialList extends StatelessWidget {
  const _MaterialList({
    required this.i18n,
    required this.data,
    required this.filters,
    required this.focusItemId,
    required this.expanded,
    required this.includeUnreleased,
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
  final bool includeUnreleased;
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

    final List<FarmMaterial> materials;
    if (focus != null) {
      materials = [focus];
    } else {
      materials = [
        for (final material in table.materials)
          if ((includeUnreleased || material.item.unreleasedSource == null) &&
              filters.matches(material))
            material,
      ];
    }

    final top = <Widget>[
      if (matrix == null)
        RdStatePanel(
          key: const Key('farm-matrix-error'),
          kind: RdStateKind.error,
          layout: RdStateLayout.left,
          title: i18n.t('farm.matrixError.title'),
          message: [
            if (data.matrixError case final error?) _errorText(error),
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
    ];

    final bottom = <Widget>[
      if (materials.isEmpty && focusId == null)
        RdStatePanel(
          kind: RdStateKind.empty,
          title: i18n.t('farm.empty.title'),
          message: i18n.t('farm.empty.body'),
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
      // The one material the page was opened on starts open.
      expanded: focused != expanded.contains(itemId),
      onToggle: () => onToggle(itemId),
      onOpenStage: onOpenStage,
      onOpenSources: () => onOpenSources(itemId),
      onOpenItem: onOpenSources,
    );
  }
}
