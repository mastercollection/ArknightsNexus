import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/level_index.dart';
import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../events/events_format.dart';
import '../stages/stage_category_chips.dart';
import '../stages/stage_format.dart';
import '../stages/stage_providers.dart';
import 'sim_controller.dart';
import 'sim_help.dart';
import 'sim_layouts_sheet.dart';
import 'sim_tool.dart';

/// First page of the simulator: the stage whose map to open. Story stages
/// without a battle are left out; a stage upstream has no map of is listed
/// but cannot be opened.
class SimPickerScreen extends ConsumerStatefulWidget {
  const SimPickerScreen({super.key});

  static const routeName = 'sim';

  @override
  ConsumerState<SimPickerScreen> createState() => _SimPickerScreenState();
}

class _SimPickerScreenState extends ConsumerState<SimPickerScreen> {
  final _searchController = TextEditingController();

  /// The most matches a search lists.
  static const _maxResults = 120;

  StageCategory _category = StageCategory.main;
  final _zoneByCategory = <StageCategory, String>{};
  StageDifficulty _difficulty = StageDifficulty.normal;
  String _search = '';

  List<StageSummary>? _source;
  StageZoneNames? _names;
  StageSearch? _searchIndex;
  List<StageSummary> _battles = const [];
  List<StageZone> _zones = const [];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _use(List<StageSummary> stages, StageZoneNames names) {
    if (identical(_source, stages) && identical(_names, names)) {
      return;
    }
    _source = stages;
    _names = names;
    _searchIndex = null;
    _battles = [
      for (final stage in stages)
        // The story environment plays the map of the normal stage: listed,
        // it would offer the same map twice.
        if (stage.levelId != null &&
            stage.diffGroup != 'EASY' &&
            StageDifficulty.of(stage) != null)
          stage,
    ];
    _zones = stageZones(_battles, names);
  }

  List<StageSummary> _results(StageZoneNames names) => [
        for (final stage
            in (_searchIndex ??= StageSearch(_battles, names)).find(_search))
          if (StageDifficulty.of(stage) == StageDifficulty.normal) stage,
      ].take(_maxResults).toList();

  void _open(StageSummary stage) => context.push(simPath(stage.stageId));

  /// When the event of [stage] was first held: several events share a name,
  /// and only the month tells them apart.
  String? _month(NexusI18n i18n, StageZoneNames names, StageSummary stage) =>
      switch (names.eventOf(stage)) {
        final event? => formatEventMonth(i18n, event.startTime),
        null => null,
      };

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final compact = context.rdLayout == RdLayout.compact;
    final stages = ref.watch(simStagesProvider);
    final index = ref.watch(simLevelIndexProvider).valueOrNull;
    final lastStageId =
        ref.watch(simControllerProvider.select((s) => s.lastStageId));

    final Widget body;
    if (stages.hasError && !stages.isLoading) {
      body = ListView(
        children: [
          RdStatePanel(
            kind: RdStateKind.error,
            layout: RdStateLayout.left,
            title: i18n.t('stages.loadFailed'),
            message: failureText(i18n, stages.error!),
            action: RdButton(
              label: i18n.t('stages.retry'),
              onPressed: () => ref.invalidate(simStagesOfProvider),
            ),
          ),
        ],
      );
    } else if (stages.valueOrNull case final list?) {
      final names = ref.watch(stageZoneNamesProvider);
      _use(list, names);
      final last = _battles.where((s) => s.stageId == lastStageId).firstOrNull;
      body = _list(
        i18n,
        names: names,
        compact: compact,
        index: index,
        last: last,
      );
    } else {
      body = RdToolLoading(i18n: i18n);
    }

    return RdToolPage(
      title: i18n.t('sim.tool.title'),
      subtitle: i18n.t('sim.pick.subtitle'),
      backTooltip: i18n.t('kit.back'),
      actions: [
        RdIconButton(
          key: const Key('sim-layouts'),
          icon: Icons.bookmarks_outlined,
          tooltip: i18n.t('sim.layouts'),
          onPressed: () => unawaited(openSimLayouts(context)),
        ),
        SimHelpButton(i18n: i18n),
      ],
      headerBottom: RdSearchField(
        controller: _searchController,
        hintText: i18n.t('stages.search'),
        height: compact ? 44 : 40,
        onChanged: (value) => setState(() => _search = value),
        onCleared: () => setState(() => _search = ''),
      ),
      scrollable: false,
      child: body,
    );
  }

  Widget _list(
    NexusI18n i18n, {
    required StageZoneNames names,
    required bool compact,
    required LevelIndex? index,
    required StageSummary? last,
  }) {
    final bottom = SizedBox(height: compact ? 24 : 48);
    if (_search.trim().isNotEmpty) {
      final results = _results(names);
      return results.isEmpty
          ? ListView(
              children: [
                RdStatePanel(
                  kind: RdStateKind.empty,
                  title: i18n.t('stages.empty'),
                ),
              ],
            )
          : ListView(
              children: [
                _tiles(i18n, results, index: index, zoneNames: names),
                bottom,
              ],
            );
    }

    final zones = [
      for (final zone in _zones)
        if (zone.category == _category) zone,
    ];
    final zone = zones
            .where((zone) => zone.zoneId == _zoneByCategory[_category])
            .firstOrNull ??
        zones.firstOrNull;
    final difficulties = zone?.difficulties ?? const <StageDifficulty>{};
    // A zone can have maps of the harder stages alone.
    final difficulty = difficulties.contains(_difficulty) || zone == null
        ? _difficulty
        : StageDifficulty.values.firstWhere(difficulties.contains);

    void selectZone(String zoneId) =>
        setState(() => _zoneByCategory[_category] = zoneId);

    final categories = StageCategoryChips(
      i18n: i18n,
      categories: [
        for (final category in StageCategory.values)
          if (category != StageCategory.other ||
              _zones.any((zone) => zone.category == category))
            category,
      ],
      selected: _category,
      onSelect: (category) => setState(() {
        _category = category;
        _difficulty = StageDifficulty.normal;
      }),
    );
    final difficultySwitch = difficulties.length < 2
        ? null
        : SizedBox(
            width: difficulties.length * 88,
            child: RdSegmented<StageDifficulty>(
              semanticLabel: i18n.t('stages.difficulty'),
              height: compact ? 40 : 36,
              segments: [
                for (final option in StageDifficulty.values)
                  if (difficulties.contains(option))
                    RdSegment(option, i18n.t(option.labelKey)),
              ],
              selected: difficulty,
              onChanged: (value) => setState(() => _difficulty = value),
            ),
          );
    final list = [
      if (zone == null)
        RdStatePanel(
          kind: RdStateKind.empty,
          title: i18n.t('stages.empty'),
        )
      else
        _tiles(i18n, zone.stagesOf(difficulty), index: index),
      bottom,
    ];
    final recent = last == null
        ? null
        : _RecentStage(i18n: i18n, stage: last, onOpen: () => _open(last));

    if (compact) {
      return ListView(
        children: [
          if (recent != null) ...[recent, const SizedBox(height: 14)],
          categories,
          if (zone != null) ...[
            const SizedBox(height: 10),
            RdSelect<String>(
              label: i18n.t('stages.zones'),
              value: zone.zoneId,
              height: 48,
              fontSize: 14,
              options: [
                for (final option in zones)
                  RdSelectOption(
                    option.zoneId,
                    [
                      names.labelOf(option.stages.first),
                      if (_month(i18n, names, option.stages.first)
                          case final month?)
                        month,
                    ].join(' · '),
                  ),
              ],
              onChanged: selectZone,
            ),
          ],
          if (difficultySwitch != null) ...[
            const SizedBox(height: 10),
            Align(alignment: Alignment.centerLeft, child: difficultySwitch),
          ],
          const SizedBox(height: 12),
          ...list,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 260,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              categories,
              const SizedBox(height: 10),
              Expanded(
                child: Semantics(
                  container: true,
                  label: i18n.t('stages.zones'),
                  child: ListView.builder(
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: zones.length,
                    itemBuilder: (context, i) => _ZoneRow(
                      name: names.labelOf(zones[i].stages.first),
                      month: _month(i18n, names, zones[i].stages.first),
                      selected: zones[i].zoneId == zone?.zoneId,
                      onTap: () => selectZone(zones[i].zoneId),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 24),
        Expanded(
          child: ListView(
            children: [
              if (recent != null) ...[recent, const SizedBox(height: 20)],
              if (zone != null) ...[
                Row(
                  children: [
                    Expanded(
                      child: RdHeading(
                        names.labelOf(zone.stages.first),
                        fontSize: 18,
                        description: _month(i18n, names, zone.stages.first),
                      ),
                    ),
                    if (difficultySwitch != null) difficultySwitch,
                  ],
                ),
                const SizedBox(height: 14),
              ],
              ...list,
            ],
          ),
        ),
      ],
    );
  }

  Widget _tiles(
    NexusI18n i18n,
    List<StageSummary> stages, {
    required LevelIndex? index,
    StageZoneNames? zoneNames,
  }) {
    return RdAutoGrid(
      minTileWidth: 260,
      gap: 8,
      children: [
        for (final stage in stages)
          _StageTile(
            key: ValueKey('sim-stage-${stage.stageId}'),
            i18n: i18n,
            stage: stage,
            zoneName: zoneNames == null
                ? null
                : [
                    zoneNames.labelOf(stage),
                    if (_month(i18n, zoneNames, stage) case final month?) month,
                  ].join(' · '),
            hasMap: index == null || index.level(stage.levelId!) != null,
            onOpen: () => _open(stage),
          ),
      ],
    );
  }
}

class _ZoneRow extends StatelessWidget {
  const _ZoneRow({
    required this.name,
    required this.month,
    required this.selected,
    required this.onTap,
  });

  final String name;

  /// Of an event only.
  final String? month;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(RdRadii.control),
      side: selected
          ? const BorderSide(color: RdColors.accentLine)
          : BorderSide.none,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? RdColors.accentSoft : Colors.transparent,
          shape: shape,
          child: InkWell(
            customBorder: shape,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: RdColors.text,
                    ),
                  ),
                  if (month case final month?) ...[
                    const SizedBox(height: 2),
                    Text(month, style: RdText.small),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The stage the simulator showed last.
class _RecentStage extends StatelessWidget {
  const _RecentStage({
    required this.i18n,
    required this.stage,
    required this.onOpen,
  });

  final NexusI18n i18n;
  final StageSummary stage;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(RdRadii.tile),
      side: const BorderSide(color: RdColors.accentLine),
    );
    return Material(
      key: const Key('sim-recent'),
      color: RdColors.accentSoft,
      shape: shape,
      child: InkWell(
        customBorder: shape,
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              const Icon(Icons.history, size: 20, color: RdColors.accentText),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(i18n.t('sim.recent'), style: RdText.small),
                    const SizedBox(height: 2),
                    Text(
                      '${stage.code}  ${stage.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: RdText.sectionTitle,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: RdColors.accentText),
            ],
          ),
        ),
      ),
    );
  }
}

class _StageTile extends StatelessWidget {
  const _StageTile({
    required this.i18n,
    required this.stage,
    required this.zoneName,
    required this.hasMap,
    required this.onOpen,
    super.key,
  });

  final NexusI18n i18n;
  final StageSummary stage;

  /// Shown where the stages of several zones are listed together.
  final String? zoneName;
  final bool hasMap;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(RdRadii.control),
      side: const BorderSide(color: RdColors.hairline),
    );
    final zoneName = this.zoneName;
    return Semantics(
      button: true,
      enabled: hasMap,
      child: Material(
        color: hasMap ? RdColors.card : Colors.transparent,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: hasMap ? onOpen : null,
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 52),
                  child: Text(
                    stage.code,
                    style: RdText.mono(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: hasMap ? RdColors.text : RdColors.muted,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        stage.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: hasMap ? RdText.body : RdText.muted,
                      ),
                      if (zoneName != null)
                        Text(
                          zoneName,
                          // The month at its end must not be cut off.
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: RdText.small,
                        ),
                    ],
                  ),
                ),
                if (!hasMap) ...[
                  const SizedBox(width: 8),
                  RdPill(
                    label: i18n.t('sim.noMap'),
                    textColor: RdColors.muted,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
