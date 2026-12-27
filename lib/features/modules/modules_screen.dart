import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../domain/packs/level_index.dart';
import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/module_mission_rules.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../events/events_providers.dart';
import '../shared/operator_search.dart';
import '../shared/preview_content.dart';
import '../shared/region_async.dart';
import '../shared/region_snapshot_providers.dart';
import '../stages/stage_providers.dart';
import '../stages/stages_screen.dart';
import 'module_operator_card.dart';
import 'module_stage_card.dart';
import 'modules_data.dart';
import 'modules_filter_panel.dart';
import 'modules_help.dart';
import 'modules_providers.dart';
import 'modules_tool.dart';

/// The module mission planner: per stage, the missions one can do there put
/// into runs; per operator, the modules behind missions.
///
/// [stageId] (the `?stage=` of `modulesStagePath`) and [operatorId]
/// (`?operator=`) open the page on one of them; a chip leads to the whole
/// list. Such a page has filters of its own, all off but [readyOnly].
class ModulesScreen extends ConsumerStatefulWidget {
  const ModulesScreen({
    this.stageId,
    this.operatorId,
    this.readyOnly = false,
    super.key,
  });

  static const routeName = 'modules';

  final String? stageId;
  final String? operatorId;

  /// With a link: only modules the imported account can unlock now.
  final bool readyOnly;

  @override
  ConsumerState<ModulesScreen> createState() => _ModulesScreenState();
}

/// The one stage or operator the page shows.
typedef _Focus = ({ModulesView view, String id});

class _ModulesScreenState extends ConsumerState<ModulesScreen> {
  final _searchController = TextEditingController();

  late ModulesPage _page;

  /// Null shows the list of the chosen view.
  _Focus? _focus;

  /// Stage cards opened by hand.
  final _expanded = <String>{};

  @override
  void initState() {
    super.initState();
    _openLink();
  }

  @override
  void didUpdateWidget(ModulesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stageId != widget.stageId ||
        oldWidget.operatorId != widget.operatorId ||
        oldWidget.readyOnly != widget.readyOnly) {
      _openLink();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openLink() {
    final focus = _linked();
    _focus = focus;
    _page = focus == null
        ? ModulesPage.session
        : ModulesPage.linked(
            ModulesFilters(view: focus.view, readyOnly: widget.readyOnly),
          );
    // The search of the session outlives the page.
    _searchController.text = ref.read(modulesFiltersProvider(_page)).query;
  }

  _Focus? _linked() {
    final stageId = widget.stageId?.trim() ?? '';
    if (stageId.isNotEmpty) {
      return (view: ModulesView.stage, id: stageId);
    }
    final operatorId = widget.operatorId?.trim() ?? '';
    return operatorId.isEmpty
        ? null
        : (view: ModulesView.operator, id: operatorId);
  }

  void _update(ModulesFilters Function(ModulesFilters filters) change) {
    final notifier = ref.read(modulesFiltersProvider(_page).notifier);
    notifier.state = change(notifier.state);
  }

  /// Leaves the one stage or operator for the list of [view].
  void _showList(ModulesView view) {
    setState(() => _focus = null);
    _update((filters) => filters.copyWith(view: view));
  }

  void _filtersChanged(ModulesFilters? before, ModulesFilters filters) {
    if (_searchController.text != filters.query) {
      _searchController.text = filters.query;
    }
    // A search or a filter asks for the list, not for a part of the one card.
    if (_focus != null &&
        (filters.query.isNotEmpty || filters.activeCount > 0)) {
      setState(() => _focus = null);
    }
  }

  void _resetFilters() => _update(
        (filters) => ModulesFilters(view: filters.view, readyOnly: false),
      );

  void _openStage(String stageId) =>
      context.push(StagesScreen.detailPath(stageId));

  void _openOperator(String operatorId) =>
      context.push('/operators/${Uri.encodeComponent(operatorId)}');

  void _openPlan(String operatorId) =>
      context.push('/plan/${Uri.encodeComponent(operatorId)}');

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final layout = context.rdLayout;
    final compact = layout == RdLayout.compact;
    final sideFilters = layout == RdLayout.expanded;
    final filters = ref.watch(modulesFiltersProvider(_page));
    ref.listen(modulesFiltersProvider(_page), _filtersChanged);
    final data = ref.watch(modulesDataProvider).orLoading;
    // The account decides what the list shows first: without waiting for it
    // the whole list would flash by.
    final accountLoading = ref.watch(
      accountProfileProvider.select((a) => a.isLoading && !a.hasValue),
    );
    final loaded = data.valueOrNull;

    final Widget body;
    if (data.hasError && loaded == null) {
      body = Align(
        alignment: Alignment.topCenter,
        child: ToolFailureView(
          i18n: i18n,
          error: data.error!,
          onRetry: () => ref.invalidate(regionSnapshotOfProvider),
        ),
      );
    } else if (accountLoading || (data.isLoading && loaded == null)) {
      body = Align(
        alignment: Alignment.topCenter,
        child: RdToolLoading(i18n: i18n, label: i18n.t('modules.loading')),
      );
    } else if (loaded == null) {
      body = Align(
        alignment: Alignment.topCenter,
        child: RdStatePanel(
          kind: RdStateKind.empty,
          title: i18n.t('modules.noData.title'),
          message: i18n.t('modules.noData.body'),
          action: RdButton(
            label: i18n.t('kit.retry'),
            variant: RdButtonVariant.tonal,
            onPressed: () => ref.invalidate(regionSnapshotOfProvider),
          ),
        ),
      );
    } else {
      final list = _list(i18n, loaded, filters);
      body = sideFilters
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: RdFilterPanel.sideWidth,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: RdCard.tile(child: ModulesFilterPanel(page: _page)),
                  ),
                ),
                const SizedBox(width: 18),
                Expanded(child: list),
              ],
            )
          : list;
    }

    final view = _focus?.view ?? filters.view;
    final views = RdSegmented<ModulesView>(
      height: compact ? 38 : 34,
      semanticLabel: i18n.t('modules.view.label'),
      selected: view,
      onChanged: _showList,
      segments: [
        for (final view in ModulesView.values)
          RdSegment(
            view,
            i18n.t('modules.view.${view.name}'),
            key: ValueKey('modules-view-${view.name}'),
          ),
      ],
    );
    final search = Row(
      children: [
        Expanded(
          child: RdSearchField(
            controller: _searchController,
            hintText: i18n.t('modules.search'),
            height: compact ? 44 : 40,
            onChanged: (query) =>
                _update((filters) => filters.copyWith(query: query)),
          ),
        ),
        if (!sideFilters) ...[
          const SizedBox(width: 8),
          RdIconButton(
            key: const Key('modules-filters'),
            icon: Icons.tune,
            tooltip: filters.activeCount == 0
                ? i18n.t('kit.filter.title')
                : '${i18n.t('kit.filter.title')} · ${i18n.t(
                    'kit.filter.active',
                    {'count': filters.activeCount},
                  )}',
            size: compact ? 44 : 40,
            active: filters.activeCount > 0,
            onPressed: () => showRdFilterSheet(
              context,
              title: i18n.t('kit.filter.title'),
              builder: (context) => ModulesFilterPanel(page: _page),
            ),
          ),
        ],
      ],
    );

    return RdToolPage(
      title: i18n.t('modules.tool.title'),
      subtitle: i18n.t('modules.tool.summary'),
      backTooltip: i18n.t('kit.back'),
      scrollable: false,
      actions: [
        RdIconButton(
          key: const Key('modules-help'),
          icon: Icons.help_outline,
          tooltip: i18n.t('modules.help.title'),
          filled: !compact,
          onPressed: () => showModulesHelp(context, i18n),
        ),
      ],
      headerBottom: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [views, search],
            )
          : Row(
              children: [
                SizedBox(width: 280, child: views),
                const SizedBox(width: 12),
                Expanded(child: search),
              ],
            ),
      child: body,
    );
  }

  Widget _list(NexusI18n i18n, ModulesData data, ModulesFilters filters) {
    final account = ref.watch(accountProfileProvider).valueOrNull;
    final focus = _focus;
    final view = focus?.view ?? filters.view;
    final needle = operatorSearchNeedle(filters.query);
    final readyOnly = filters.showsReadyOnly(account);
    final events = ref.watch(eventsDataProvider).valueOrNull;
    String? zoneTitle(StageSummary? stage) => stage == null
        ? null
        : stage.zoneName ?? events?.zoneTitle(stage.zoneId);

    // By the stage's code or name, or by its chapter's or event's.
    bool onNamedStage(ModuleStageMission mission) {
      final stage = data.stage(mission.mission.jumpStageId ?? '')?.stage;
      return stage != null &&
          moduleStageMatchesQuery(stage, needle, zoneTitle: zoneTitle(stage));
    }

    final List<Widget> cards;
    // Of what the region has; what it does not have yet is named apart.
    final String count;
    final int unreleased;
    String? unknown;
    if (view == ModulesView.stage) {
      final List<ModuleStagePlan> plans;
      if (focus != null) {
        final group = data.stage(focus.id);
        final plan = group?.plan(ref.watch(moduleFilterProvider(_page)));
        plans = [
          if (plan != null && !plan.isEmpty)
            plan
          // A link opens even a stage that has nothing but hidden operators.
          else if (group != null && !readyOnly)
            group.plan(),
        ];
        if (group == null) {
          unknown = i18n.t('modules.unknownStage', {'id': focus.id});
        }
      } else {
        plans = [
          for (final plan in ref.watch(moduleStagePlansProvider(_page)))
            if (_matches(plan, needle, zoneTitle(plan.stage))) plan,
        ];
      }
      final levels = ref.watch(moduleLevelsProvider).valueOrNull ?? const {};
      cards = [
        for (final plan in plans)
          _stageCard(
            i18n,
            data,
            plan,
            zoneTitle: zoneTitle(plan.stage),
            level: switch (plan.stage?.levelId) {
              null => null,
              final levelId => levels[levelIndexKey(levelId)],
            },
            focused: focus != null,
          ),
      ];
      unreleased = plans.fold(0, (sum, plan) => sum + plan.unreleased.length);
      count = i18n.t('modules.count.stages', {
        'stages': plans.where((plan) => plan.missionCount > 0).length,
        'missions': plans.fold<int>(0, (sum, plan) => sum + plan.missionCount),
      });
    } else {
      final List<ModuleOperatorGroup> groups;
      if (focus != null) {
        final group = data.operator(focus.id);
        groups = [if (group != null) group];
        if (group == null) {
          unknown = i18n.t('modules.unknownOperator');
        }
      } else {
        groups = [
          for (final group in ref.watch(moduleOperatorsProvider(_page)))
            if (needle.isEmpty ||
                group.modules.expand((entry) => entry.missions).any(
                      (mission) =>
                          moduleMatchesQuery(mission, needle) ||
                          onNamedStage(mission),
                    ))
              group,
        ];
      }
      cards = [
        for (final group in groups)
          ModuleOperatorCard(
            i18n: i18n,
            group: group,
            accessOf: (entry) => entry.accessIn(account),
            stageCodeOf: data.stageCode,
            onOpenOperator: _openOperator,
            onOpenStage: _openStage,
            // A page of its own, so back leads to this operator again.
            onShowRuns: (stageId) => context.push(
              modulesStagePath(
                stageId,
                readyOnly: focus == null && readyOnly,
              ),
            ),
            onOpenPlan: _openPlan,
          ),
      ];
      final released = [
        for (final group in groups)
          group.modules.where((entry) => entry.unreleasedSource == null).length,
      ];
      final modules = released.fold<int>(0, (sum, count) => sum + count);
      unreleased =
          groups.fold<int>(0, (sum, group) => sum + group.modules.length) -
              modules;
      count = i18n.t('modules.count.operators', {
        'operators': released.where((count) => count > 0).length,
        'modules': modules,
      });
    }

    final top = <Widget>[
      if (focus != null || account != null)
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (focus != null)
              RdChip(
                key: const Key('modules-clear-focus'),
                label: i18n.t('modules.focus.${focus.view.name}'),
                leading: const Icon(
                  Icons.arrow_back,
                  size: 14,
                  color: RdColors.text2,
                ),
                onPressed: () => _showList(focus.view),
              ),
            if (unknown != null) Text(unknown, style: RdText.secondary),
            // One operator is shown with all modules and their state.
            if (account != null &&
                unknown == null &&
                focus?.view != ModulesView.operator)
              RdChip(
                key: const Key('modules-ready-only'),
                label: i18n.t('modules.readyOnly'),
                selected: readyOnly,
                leading: Icon(
                  readyOnly ? Icons.check_box : Icons.check_box_outline_blank,
                  size: 16,
                  color: readyOnly ? RdColors.accentText : RdColors.text3,
                ),
                onPressed: () => _update(
                  (filters) => filters.copyWith(readyOnly: !readyOnly),
                ),
              ),
          ],
        ),
      if (unknown == null && (focus == null || view == ModulesView.stage))
        Text(
          [
            if (focus == null) count,
            if (focus == null && unreleased > 0)
              i18n.t('modules.stage.unreleased', {'count': unreleased}),
            if (view == ModulesView.stage) i18n.t('modules.note'),
          ].join(' · '),
          style: RdText.small,
        ),
      if (ref.watch(modulesAheadProvider) case AsyncValue(hasError: true))
        Row(
          key: const Key('modules-ahead-failed'),
          spacing: 8,
          children: [
            Expanded(
              child: RdNotice(
                tone: RdNoticeTone.warn,
                text: i18n.t('modules.aheadMissing'),
              ),
            ),
            RdButton(
              label: i18n.t('kit.retry'),
              variant: RdButtonVariant.tonal,
              onPressed: () => ref.invalidate(previewShardOfProvider),
            ),
          ],
        ),
      if (view == ModulesView.stage && unknown == null)
        if (ref.watch(moduleLevelsProvider).orLoading
            case AsyncError(:final error))
          _LevelsFailure(
            i18n: i18n,
            error: error,
            onRetry: () => ref.invalidate(moduleLevelsOfProvider),
          ),
      if (cards.isEmpty && unknown == null)
        RdStatePanel(
          kind: RdStateKind.empty,
          title: i18n.t('modules.empty.title'),
          message: i18n.t(
            readyOnly ? 'modules.empty.ready' : 'modules.empty.body',
          ),
          action: RdButton(
            label: i18n.t(
              readyOnly ? 'modules.empty.showAll' : 'kit.filter.reset',
            ),
            variant: RdButtonVariant.tonal,
            onPressed: _resetFilters,
          ),
        ),
    ];

    return _CardList(
      // Each list starts at its top.
      key: ValueKey('modules-list-${view.name}-${focus?.id ?? ''}'),
      top: top,
      cards: cards,
      maxColumns: view == ModulesView.stage || focus != null ? 1 : 3,
      maxCardWidth: focus?.view == ModulesView.operator ? 760 : null,
    );
  }

  bool _matches(ModuleStagePlan plan, String needle, String? zoneTitle) {
    if (needle.isEmpty) {
      return true;
    }
    final stage = plan.stage;
    if (stage != null &&
        moduleStageMatchesQuery(stage, needle, zoneTitle: zoneTitle)) {
      return true;
    }
    return [...plan.missions, ...plan.unreleased]
        .any((mission) => moduleMatchesQuery(mission, needle));
  }

  Widget _stageCard(
    NexusI18n i18n,
    ModulesData data,
    ModuleStagePlan plan, {
    required String? zoneTitle,
    required LevelIndexEntry? level,
    required bool focused,
  }) {
    final account = ref.watch(accountProfileProvider).valueOrNull;
    final stage = plan.stage;
    return ModuleStageCard(
      i18n: i18n,
      plan: plan,
      zoneTitle: zoneTitle,
      sanityCost: stage == null
          ? null
          : ref.watch(stageZoneNamesProvider).costOf(stage),
      level: level,
      enemyNames: data.enemyNames,
      accessOf: (mission) => moduleAccess(mission, account),
      expanded: _expanded.contains(plan.stageId),
      onToggle: focused
          ? null
          : () => setState(() {
                if (!_expanded.remove(plan.stageId)) {
                  _expanded.add(plan.stageId);
                }
              }),
      onOpenStage: _openStage,
      onOpenOperator: _openOperator,
    );
  }
}

/// The runs stand without the spawn counts, so their failure is a note
/// above the list.
class _LevelsFailure extends StatelessWidget {
  const _LevelsFailure({
    required this.i18n,
    required this.error,
    required this.onRetry,
  });

  final NexusI18n i18n;
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        ToolFailureView(
          i18n: i18n,
          error: error,
          layout: RdStateLayout.left,
          onRetry: onRetry,
        ),
        Text(i18n.t('modules.levelsMissing'), style: RdText.small),
      ],
    );
  }
}

/// The scrolling part: [top], then the cards in as many columns as fit, up
/// to [maxColumns].
class _CardList extends StatelessWidget {
  const _CardList({
    required this.top,
    required this.cards,
    required this.maxColumns,
    this.maxCardWidth,
    super.key,
  });

  /// Narrowest card that still fits a mission's sentence beside a portrait.
  static const _minCardWidth = 420.0;
  static const _gap = 12.0;

  final List<Widget> top;
  final List<Widget> cards;

  /// One for the stages: a card that opens beside a closed one would leave
  /// a hole as tall as its runs.
  final int maxColumns;

  /// Keeps a card alone on the page from being wider than its text reads
  /// well.
  final double? maxCardWidth;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = rdAutoColumns(
          constraints.maxWidth,
          _minCardWidth,
          gap: _gap,
          max: maxColumns,
        );
        final rowCount = (cards.length / columns).ceil();
        return ListView.builder(
          key: const Key('modules-list'),
          padding: const EdgeInsets.only(bottom: 32),
          itemCount: top.length + rowCount,
          itemBuilder: (context, index) {
            if (index < top.length) {
              return Padding(
                padding: const EdgeInsets.only(bottom: _gap),
                child: top[index],
              );
            }
            if (maxCardWidth case final maxWidth?) {
              return Align(
                alignment: AlignmentDirectional.topStart,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: cards[index - top.length],
                ),
              );
            }
            final start = (index - top.length) * columns;
            return Padding(
              padding: const EdgeInsets.only(bottom: _gap),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < columns; i++) ...[
                    if (i > 0) const SizedBox(width: _gap),
                    Expanded(
                      child: start + i < cards.length
                          ? cards[start + i]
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
}
