import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../events/events_format.dart';
import '../events/events_providers.dart';
import '../events/events_tool.dart';
import '../tools/tool_registry.dart';
import 'stage_format.dart';
import 'stage_providers.dart';

/// Every stage of the selected region, by category and zone (the zones of an
/// event together): a zone list beside the stage tiles on wider windows, a
/// zone picker above a stage list on phones. A search shows matches from
/// every zone, whatever their variant.
class StagesScreen extends ConsumerStatefulWidget {
  const StagesScreen({super.key});

  static const routeName = 'stages';

  /// The detail route of [stageId] (Challenge Mode ids carry a `#`).
  static String detailPath(String stageId) =>
      '/stages/${Uri.encodeComponent(stageId)}';

  @override
  ConsumerState<StagesScreen> createState() => _StagesScreenState();
}

class _StagesScreenState extends ConsumerState<StagesScreen> {
  final _searchController = TextEditingController();

  List<StageSummary> _stages = const [];
  bool _isLoading = true;
  String _errorMessage = '';
  int _loadToken = 0;

  StageCategory _category = StageCategory.main;

  /// The first zone of the group picked in each category: the groups change
  /// when the events arrive, their zones do not.
  final _zoneByCategory = <StageCategory, String>{};
  StageDifficulty _difficulty = StageDifficulty.normal;
  String _search = '';

  /// What [_index] made of [_stages], and the names it used.
  StageZoneNames? _names;
  List<StageZone> _zones = const [];
  StageSearch? _searchIndex;

  @override
  void initState() {
    super.initState();
    ref.listenManual(regionProvider, (_, __) => unawaited(_load()));
    ref.listenManual(dataRevisionProvider, (_, __) => unawaited(_load()));
    unawaited(_load());
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final token = ++_loadToken;
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });
    try {
      final stages = await ref
          .read(stageServiceProvider)
          .listStages(ref.read(regionProvider));
      if (!mounted || token != _loadToken) {
        return;
      }
      setState(() {
        _stages = stages;
        _names = null;
      });
    } catch (error, stackTrace) {
      ref
          .read(appLoggerProvider)
          .warning('stage list load failed', error, stackTrace);
      if (!mounted || token != _loadToken) {
        return;
      }
      setState(() {
        _stages = const [];
        _names = null;
        _errorMessage = '$error';
      });
    } finally {
      if (mounted && token == _loadToken) {
        setState(() => _isLoading = false);
      }
    }
  }

  /// Groups the stages again when they or the [names] changed.
  void _index(StageZoneNames names) {
    if (identical(names, _names)) {
      return;
    }
    _names = names;
    _zones = stageZones(_stages, names);
    _searchIndex = null;
  }

  StageGroup? _groupOf(List<StageGroup> groups) {
    final id = _zoneByCategory[_category];
    return id == null
        ? groups.firstOrNull
        : groups.where((group) => group.holds(id)).firstOrNull ??
            groups.firstOrNull;
  }

  void _selectGroup(StageGroup group) {
    setState(() {
      _zoneByCategory[_category] = group.zones.first.zoneId;
      if (!group.difficulties.contains(_difficulty)) {
        _difficulty = StageDifficulty.normal;
      }
    });
  }

  void _open(StageSummary stage) {
    context.push(StagesScreen.detailPath(stage.stageId));
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final compact = context.rdLayout == RdLayout.compact;
    final names = ref.watch(stageZoneNamesProvider);
    _index(names);
    final groups = stageGroups(_zones, _category);
    final group = _groupOf(groups);
    // Shown where the names are missed: the main story has its own.
    final namesFailed = names.events == null &&
        ref.watch(eventsDataProvider).hasError &&
        const {
          StageCategory.event,
          StageCategory.annihilation,
          StageCategory.security,
        }.contains(_category);
    final notice = namesFailed
        ? _NamesNotice(
            i18n: i18n,
            onRetry: () => ref.invalidate(eventsDataProvider),
          )
        : null;
    final event = group?.event;
    final onEvent = event != null &&
            ref.watch(nexusToolsProvider).any(
                  (tool) => tool.id == eventsTool.id && tool.available,
                )
        ? () => unawaited(context.push(eventPath(event.id)))
        : null;
    final search = RdSearchField(
      controller: _searchController,
      hintText: i18n.t('stages.search'),
      height: compact ? 44 : 40,
      onChanged: (value) => setState(() => _search = value),
      onCleared: () => setState(() => _search = ''),
    );
    final categories = _Categories(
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

    final Widget body;
    if (_isLoading && _stages.isEmpty) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_errorMessage.isNotEmpty) {
      body = ListView(
        padding: const EdgeInsets.all(24),
        children: [
          RdStatePanel(
            kind: RdStateKind.error,
            layout: RdStateLayout.left,
            title: i18n.t('stages.loadFailed'),
            message: _errorMessage,
          ),
        ],
      );
    } else if (_search.trim().isNotEmpty) {
      body = _SearchResults(
        i18n: i18n,
        stages: (_searchIndex ??= StageSearch(_stages, names)).find(_search),
        names: names,
        compact: compact,
        onOpen: _open,
      );
    } else if (compact) {
      body = _CompactGroupBody(
        i18n: i18n,
        groups: groups,
        group: group,
        difficulty: _difficulty,
        notice: notice,
        onGroup: _selectGroup,
        onEvent: onEvent,
        onDifficulty: (difficulty) => setState(() => _difficulty = difficulty),
        onOpen: _open,
      );
    } else {
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 260,
            child: _GroupSidebar(
              i18n: i18n,
              categories: categories,
              groups: groups,
              selected: group,
              notice: notice,
              onSelect: _selectGroup,
            ),
          ),
          Expanded(
            child: _GroupStages(
              i18n: i18n,
              group: group,
              difficulty: _difficulty,
              onEvent: onEvent,
              onDifficulty: (difficulty) =>
                  setState(() => _difficulty = difficulty),
              onOpen: _open,
            ),
          ),
        ],
      );
    }

    return Material(
      color: RdColors.bg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(
            title: i18n.t('stages.title'),
            count: _stages.isEmpty
                ? null
                : i18n.t('stages.count', {'count': _stages.length}),
            search: search,
            // A search looks at every category.
            categories: compact && _search.trim().isEmpty ? categories : null,
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.count,
    required this.search,
    required this.categories,
  });

  final String title;
  final String? count;
  final Widget search;

  /// Shown under the search on phones; wider layouts put it in the sidebar.
  final Widget? categories;

  @override
  Widget build(BuildContext context) {
    final compact = context.rdLayout == RdLayout.compact;
    final titleRow = Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: compact ? RdText.mobileTitle : RdText.pageTitle,
          ),
        ),
        if (count != null) ...[
          const SizedBox(width: 10),
          Text(count!, style: RdText.small),
        ],
      ],
    );
    return Container(
      padding: compact
          ? const EdgeInsets.fromLTRB(16, 12, 16, 12)
          : const EdgeInsets.fromLTRB(32, 18, 32, 18),
      decoration: const BoxDecoration(
        color: RdColors.surface1,
        border: Border(bottom: BorderSide(color: RdColors.hairline)),
      ),
      child: SafeArea(
        bottom: false,
        child: compact
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  titleRow,
                  const SizedBox(height: 10),
                  search,
                  if (categories != null) ...[
                    const SizedBox(height: 10),
                    categories!,
                  ],
                ],
              )
            : LayoutBuilder(
                builder: (context, constraints) => Row(
                  children: [
                    Expanded(child: titleRow),
                    SizedBox(
                      width: (constraints.maxWidth - 300).clamp(200.0, 360.0),
                      child: search,
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

/// The category chips: too many, and of too different lengths, for a
/// segmented switch.
class _Categories extends StatelessWidget {
  const _Categories({
    required this.i18n,
    required this.categories,
    required this.selected,
    required this.onSelect,
  });

  final NexusI18n i18n;
  final List<StageCategory> categories;
  final StageCategory selected;
  final ValueChanged<StageCategory> onSelect;

  @override
  Widget build(BuildContext context) {
    final compact = context.rdLayout == RdLayout.compact;
    return Semantics(
      container: true,
      label: i18n.t('stages.category'),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final category in categories)
            RdChip(
              label: i18n.t(category.labelKey),
              selected: category == selected,
              height: compact ? 38 : 32,
              onPressed: () => onSelect(category),
            ),
        ],
      ),
    );
  }
}

/// Says why zones are listed by their ids.
class _NamesNotice extends StatelessWidget {
  const _NamesNotice({required this.i18n, required this.onRetry});

  final NexusI18n i18n;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: RdInset(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(i18n.t('stages.zone.namesFailed'), style: RdText.small),
            const SizedBox(height: 8),
            RdButton(
              label: i18n.t('kit.retry'),
              height: 36,
              onPressed: onRetry,
            ),
          ],
        ),
      ),
    );
  }
}

/// When the event of [group] was first held, and whether it stays: several
/// events share a name, and only the date tells them apart.
String? _eventCaption(NexusI18n i18n, StageEvent? event) =>
    event == null ? null : formatEventMonth(i18n, event.startTime);

class _PermanentPill extends StatelessWidget {
  const _PermanentPill({required this.i18n, this.fontSize = 12});

  final NexusI18n i18n;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: i18n.t('stages.event.permanentNote'),
      child: RdPill(
        label: i18n.t('stages.event.permanent'),
        color: RdColors.successFill,
        textColor: RdColors.success,
        fontSize: fontSize,
      ),
    );
  }
}

class _GroupSidebar extends StatelessWidget {
  const _GroupSidebar({
    required this.i18n,
    required this.categories,
    required this.groups,
    required this.selected,
    required this.notice,
    required this.onSelect,
  });

  final NexusI18n i18n;
  final Widget categories;
  final List<StageGroup> groups;
  final StageGroup? selected;
  final Widget? notice;
  final ValueChanged<StageGroup> onSelect;

  @override
  Widget build(BuildContext context) {
    final notice = this.notice;
    return Container(
      decoration: const BoxDecoration(
        border: Border(right: BorderSide(color: RdColors.hairline)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
            child: categories,
          ),
          if (notice != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: notice,
            ),
          Expanded(
            child: Semantics(
              container: true,
              label: i18n.t('stages.zones'),
              child: ListView.builder(
                // Another category starts at its top.
                key: ValueKey(groups.firstOrNull?.zones.first.category),
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                itemCount: groups.length,
                itemBuilder: (context, index) => _entry(groups[index]),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _entry(StageGroup group) {
    final on = identical(group, selected);
    final event = group.event;
    final caption = _eventCaption(i18n, event);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Semantics(
        button: true,
        selected: on,
        child: Material(
          color: on ? RdColors.accentSoft : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(RdRadii.control),
            side: on
                ? const BorderSide(color: RdColors.accentLine)
                : BorderSide.none,
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(RdRadii.control),
            onTap: () => onSelect(group),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    group.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                      color: RdColors.text,
                    ),
                  ),
                  if (caption != null) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(child: Text(caption, style: RdText.small)),
                        if (event!.isPermanent)
                          _PermanentPill(i18n: i18n, fontSize: 11),
                      ],
                    ),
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

class _DifficultySwitch extends StatelessWidget {
  const _DifficultySwitch({
    required this.i18n,
    required this.group,
    required this.difficulty,
    required this.onChanged,
  });

  final NexusI18n i18n;
  final StageGroup group;
  final StageDifficulty difficulty;
  final ValueChanged<StageDifficulty> onChanged;

  @override
  Widget build(BuildContext context) {
    final available = group.difficulties;
    if (available.length < 2) {
      return const SizedBox.shrink();
    }
    final shown = [
      for (final option in StageDifficulty.values)
        if (available.contains(option)) option,
    ];
    return SizedBox(
      width: shown.length * 88,
      child: RdSegmented<StageDifficulty>(
        semanticLabel: i18n.t('stages.difficulty'),
        height: context.rdLayout == RdLayout.compact ? 40 : 36,
        segments: [
          for (final option in StageDifficulty.values)
            if (available.contains(option))
              RdSegment(option, i18n.t(option.labelKey)),
        ],
        selected: difficulty,
        onChanged: onChanged,
      ),
    );
  }
}

/// What is under the name of a group: its number of operations, and for an
/// event when it was held, whether it stays and the way to its page.
class _GroupFacts extends StatelessWidget {
  const _GroupFacts({
    required this.i18n,
    required this.group,
    required this.difficulty,
    required this.onEvent,
  });

  final NexusI18n i18n;
  final StageGroup group;
  final StageDifficulty difficulty;
  final VoidCallback? onEvent;

  @override
  Widget build(BuildContext context) {
    final event = group.event;
    final caption = _eventCaption(i18n, event);
    final onEvent = this.onEvent;
    return Wrap(
      spacing: 10,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          [
            i18n.t(
              'stages.zoneStages',
              {'count': group.countOf(difficulty)},
            ),
            if (caption != null) caption,
          ].join(' · '),
          style: RdText.muted,
        ),
        if (event != null && event.isPermanent) _PermanentPill(i18n: i18n),
        if (event != null && onEvent != null)
          Semantics(
            button: true,
            label: i18n.t('stages.event.open', {'name': event.name}),
            onTap: onEvent,
            excludeSemantics: true,
            child: RdChip(
              label: i18n.t('stages.event.info'),
              leading: Icon(
                eventsTool.icon,
                size: 16,
                color: RdColors.text2,
              ),
              height: 32,
              onPressed: onEvent,
            ),
          ),
      ],
    );
  }
}

/// The zones of [group] that have stages at [difficulty].
List<(StageZone, List<StageSummary>)> _zoneStages(
  StageGroup group,
  StageDifficulty difficulty,
) =>
    [
      for (final zone in group.zones)
        if (zone.stagesOf(difficulty) case final stages when stages.isNotEmpty)
          (zone, stages),
    ];

class _GroupStages extends StatelessWidget {
  const _GroupStages({
    required this.i18n,
    required this.group,
    required this.difficulty,
    required this.onDifficulty,
    required this.onEvent,
    required this.onOpen,
  });

  final NexusI18n i18n;
  final StageGroup? group;
  final StageDifficulty difficulty;
  final ValueChanged<StageDifficulty> onDifficulty;
  final VoidCallback? onEvent;
  final ValueChanged<StageSummary> onOpen;

  @override
  Widget build(BuildContext context) {
    final group = this.group;
    if (group == null) {
      return Center(child: Text(i18n.t('stages.empty'), style: RdText.muted));
    }
    return ListView(
      key: ValueKey(group.zones.first.zoneId),
      padding: const EdgeInsets.fromLTRB(32, 24, 32, 32),
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      group.name,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: RdColors.text,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  _GroupFacts(
                    i18n: i18n,
                    group: group,
                    difficulty: difficulty,
                    onEvent: onEvent,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            _DifficultySwitch(
              i18n: i18n,
              group: group,
              difficulty: difficulty,
              onChanged: onDifficulty,
            ),
          ],
        ),
        for (final (zone, stages) in _zoneStages(group, difficulty)) ...[
          const SizedBox(height: 20),
          if (group.zones.length > 1) ...[
            RdHeading(zone.name),
            const SizedBox(height: 10),
          ],
          RdAutoGrid(
            minTileWidth: 220,
            gap: 12,
            // A stage without a sanity cost has no row of chips.
            equalHeight: true,
            children: [
              for (final stage in stages)
                _StageTile(i18n: i18n, stage: stage, onOpen: onOpen),
            ],
          ),
        ],
      ],
    );
  }
}

class _CompactGroupBody extends StatelessWidget {
  const _CompactGroupBody({
    required this.i18n,
    required this.groups,
    required this.group,
    required this.difficulty,
    required this.notice,
    required this.onGroup,
    required this.onDifficulty,
    required this.onEvent,
    required this.onOpen,
  });

  final NexusI18n i18n;
  final List<StageGroup> groups;
  final StageGroup? group;
  final StageDifficulty difficulty;
  final Widget? notice;
  final ValueChanged<StageGroup> onGroup;
  final ValueChanged<StageDifficulty> onDifficulty;
  final VoidCallback? onEvent;
  final ValueChanged<StageSummary> onOpen;

  /// The menu has one line per group, so an event's month and mark go behind
  /// its name.
  String _optionLabel(StageGroup group) => [
        group.name,
        if (_eventCaption(i18n, group.event) case final caption?) caption,
        if (group.event?.isPermanent ?? false) i18n.t('stages.event.permanent'),
      ].join(' · ');

  @override
  Widget build(BuildContext context) {
    final group = this.group;
    if (group == null) {
      return Center(child: Text(i18n.t('stages.empty'), style: RdText.muted));
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        if (notice != null) notice!,
        RdSelect<String>(
          label: i18n.t('stages.zones'),
          value: group.zones.first.zoneId,
          height: 48,
          fontSize: 14,
          options: [
            for (final option in groups)
              RdSelectOption(
                option.zones.first.zoneId,
                _optionLabel(option),
                shortLabel: option.name,
              ),
          ],
          onChanged: (id) =>
              onGroup(groups.firstWhere((option) => option.holds(id))),
        ),
        const SizedBox(height: 10),
        _GroupFacts(
          i18n: i18n,
          group: group,
          difficulty: difficulty,
          onEvent: onEvent,
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: _DifficultySwitch(
            i18n: i18n,
            group: group,
            difficulty: difficulty,
            onChanged: onDifficulty,
          ),
        ),
        const SizedBox(height: 6),
        for (final (zone, stages) in _zoneStages(group, difficulty)) ...[
          if (group.zones.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 14, 4, 4),
              child: RdHeading(zone.name, fontSize: 14),
            ),
          for (final stage in stages)
            _StageRow(i18n: i18n, stage: stage, onOpen: onOpen),
        ],
      ],
    );
  }
}

class _SearchResults extends StatelessWidget {
  const _SearchResults({
    required this.i18n,
    required this.stages,
    required this.names,
    required this.compact,
    required this.onOpen,
  });

  final NexusI18n i18n;
  final List<StageSummary> stages;
  final StageZoneNames names;
  final bool compact;
  final ValueChanged<StageSummary> onOpen;

  @override
  Widget build(BuildContext context) {
    if (stages.isEmpty) {
      return Center(child: Text(i18n.t('stages.empty'), style: RdText.muted));
    }
    return ListView.builder(
      padding: compact
          ? const EdgeInsets.fromLTRB(16, 8, 16, 24)
          : const EdgeInsets.fromLTRB(32, 16, 32, 32),
      itemCount: stages.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
            child: Text(
              i18n.t('stages.searchCount', {'count': stages.length}),
              style: RdText.small,
            ),
          );
        }
        final stage = stages[index - 1];
        return _StageRow(
          i18n: i18n,
          stage: stage,
          // Several events share a name and their stages a code: the month
          // tells them apart.
          zone: [
            names.labelOf(stage),
            if (_eventCaption(i18n, names.eventOf(stage)) case final caption?)
              caption,
          ].join(' · '),
          onOpen: onOpen,
        );
      },
    );
  }
}

List<Widget> _stageChips(NexusI18n i18n, StageSummary stage) {
  return [
    if (stage.levelId == null)
      RdPill(label: i18n.t('stages.story'), textColor: RdColors.muted)
    else if (stage.apCost > 0)
      RdPill(label: i18n.t('stages.ap', {'ap': stage.apCost})),
    if (stage.bossMark)
      RdPill(
        label: i18n.t('stages.boss'),
        color: RdColors.dangerFill,
        textColor: RdColors.dangerText,
      ),
  ];
}

class _StageTile extends StatelessWidget {
  const _StageTile({
    required this.i18n,
    required this.stage,
    required this.onOpen,
  });

  final NexusI18n i18n;
  final StageSummary stage;
  final ValueChanged<StageSummary> onOpen;

  @override
  Widget build(BuildContext context) {
    final chips = _stageChips(i18n, stage);
    return Semantics(
      button: true,
      label: i18n.t('stages.openStage', {
        'code': stage.code,
        'name': stage.name,
      }),
      excludeSemantics: true,
      child: Material(
        color: RdColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RdRadii.tile),
          side: const BorderSide(color: RdColors.hairline),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(RdRadii.tile),
          onTap: () => onOpen(stage),
          child: Opacity(
            opacity: stage.levelId == null ? 0.72 : 1,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        stage.code,
                        style: RdText.mono(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          stage.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: RdText.body,
                        ),
                      ),
                    ],
                  ),
                  if (chips.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(spacing: 6, runSpacing: 6, children: chips),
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

class _StageRow extends StatelessWidget {
  const _StageRow({
    required this.i18n,
    required this.stage,
    required this.onOpen,
    this.zone,
  });

  final NexusI18n i18n;
  final StageSummary stage;

  /// The zone's name, for a list of stages from several zones; such a list
  /// also says which variant the stage is.
  final String? zone;
  final ValueChanged<StageSummary> onOpen;

  @override
  Widget build(BuildContext context) {
    final zone = this.zone;
    final difficulty = StageDifficulty.of(stage);
    final variant = zone == null ||
            difficulty == null ||
            difficulty == StageDifficulty.normal
        ? null
        : i18n.t(difficulty.labelKey);
    return Semantics(
      button: true,
      label: [
        i18n.t('stages.openStage', {'code': stage.code, 'name': stage.name}),
        if (variant != null) variant,
      ].join(' · '),
      excludeSemantics: true,
      child: InkWell(
        onTap: () => onOpen(stage),
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: RdColors.hairline)),
          ),
          child: Row(
            children: [
              // `AD-TR-1` is wider than the column the short codes line up
              // in.
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 68),
                child: Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Text(
                    stage.code,
                    style:
                        RdText.mono(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      stage.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        color: stage.levelId == null
                            ? RdColors.secondary
                            : RdColors.text,
                      ),
                    ),
                    if (zone != null)
                      Text.rich(
                        TextSpan(
                          children: [
                            if (variant != null)
                              TextSpan(
                                text: '$variant · ',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: RdColors.accentText,
                                ),
                              ),
                            TextSpan(text: zone),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: RdText.small,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ..._stageChips(i18n, stage)
                  .expand((chip) => [chip, const SizedBox(width: 6)]),
            ],
          ),
        ),
      ),
    );
  }
}
