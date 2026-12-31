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
import '../operators/operators_common.dart';
import '../shared/preview_content.dart';
import '../tools/tool_registry.dart';
import 'stage_ahead.dart';
import 'stage_category_chips.dart';
import 'stage_format.dart';
import 'stage_providers.dart';

/// Every stage of the selected region, by category and zone (the zones of an
/// event together): a zone list beside the stage tiles on wider windows, a
/// zone picker above a stage list on phones. A search shows matches from
/// every zone, whatever their variant.
///
/// The stages of the regions ahead are a group of their own at the end of the
/// categories and of a search, while the user includes unreleased content.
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

  /// Whether the stages to come were picked instead of a category, and which
  /// group of them ([StageGroup.key]).
  bool _coming = false;
  String? _comingKey;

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
        _errorMessage = failureText(ref.read(i18nProvider), error);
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

  StageGroup? _groupOf(List<StageGroup> groups, {required bool coming}) {
    if (coming) {
      return groups.where((group) => group.key == _comingKey).firstOrNull ??
          groups.firstOrNull;
    }
    final id = _zoneByCategory[_category];
    return id == null
        ? groups.firstOrNull
        : groups.where((group) => group.holds(id)).firstOrNull ??
            groups.firstOrNull;
  }

  void _selectGroup(StageGroup group) {
    setState(() {
      if (group.ahead == null) {
        _zoneByCategory[_category] = group.zones.first.zoneId;
      } else {
        _comingKey = group.key;
      }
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
    final aheadState = ref.watch(stagesAheadProvider);
    final ahead = aheadState.valueOrNull;
    final aheadFailed = ahead == null && aheadState.hasError;
    final hasComing = aheadFailed || ahead != null && !ahead.isEmpty;
    // The region or the preference may have changed since it was picked.
    final coming = _coming && hasComing;
    final groups = coming
        ? ahead?.groups ?? const <StageGroup>[]
        : stageGroups(_zones, _category);
    final group = _groupOf(groups, coming: coming);
    // Shown where the names are missed: the main story has its own.
    final namesFailed = names.events == null &&
        ref.watch(eventsDataProvider).hasError &&
        (coming ||
            const {
              StageCategory.event,
              StageCategory.annihilation,
              StageCategory.security,
            }.contains(_category));
    final notice = namesFailed
        ? _NamesNotice(
            i18n: i18n,
            onRetry: () => ref.invalidate(eventsDataOfProvider),
          )
        : null;
    final eventId = group?.event?.id ?? group?.ahead?.event?.id;
    final onEvent = eventId != null &&
            ref.watch(nexusToolsProvider).any(
                  (tool) => tool.id == eventsTool.id && tool.available,
                )
        ? () => unawaited(context.push(eventPath(eventId)))
        : null;
    final search = RdSearchField(
      controller: _searchController,
      hintText: i18n.t('stages.search'),
      height: compact ? 44 : 40,
      onChanged: (value) => setState(() => _search = value),
      onCleared: () => setState(() => _search = ''),
    );
    final categories = StageCategoryChips(
      i18n: i18n,
      categories: [
        for (final category in StageCategory.values)
          if (category != StageCategory.other ||
              _zones.any((zone) => zone.category == category))
            category,
      ],
      selected: coming ? null : _category,
      onSelect: (category) => setState(() {
        _category = category;
        _coming = false;
        _difficulty = StageDifficulty.normal;
      }),
      onComing: hasComing
          ? () => setState(() {
                _coming = true;
                _difficulty = StageDifficulty.normal;
              })
          : null,
    );
    final comingFailure = coming && aheadFailed
        ? ListView(
            padding: EdgeInsets.all(compact ? 16 : 24),
            children: [
              RdStatePanel(
                kind: RdStateKind.error,
                layout: RdStateLayout.left,
                title: i18n.t('stages.ahead.failed'),
                message: failureText(i18n, aheadState.error!),
                action: RdButton(
                  label: i18n.t('kit.retry'),
                  variant: RdButtonVariant.tonal,
                  onPressed: () => ref.invalidate(previewShardOfProvider),
                ),
              ),
            ],
          )
        : null;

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
            action: RdButton(
              label: i18n.t('kit.retry'),
              variant: RdButtonVariant.tonal,
              onPressed: () => unawaited(_load()),
            ),
          ),
        ],
      );
    } else if (_search.trim().isNotEmpty) {
      body = _SearchResults(
        i18n: i18n,
        stages: [
          ...(_searchIndex ??= StageSearch(_stages, names)).find(_search),
          ...?ahead?.find(_search),
        ],
        ahead: ahead,
        names: names,
        compact: compact,
        onOpen: _open,
      );
    } else if (compact) {
      body = comingFailure ??
          _CompactGroupBody(
            i18n: i18n,
            groups: groups,
            group: group,
            names: names,
            difficulty: _difficulty,
            notice: notice,
            onGroup: _selectGroup,
            onEvent: onEvent,
            onDifficulty: (difficulty) =>
                setState(() => _difficulty = difficulty),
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
            child: comingFailure ??
                _GroupStages(
                  i18n: i18n,
                  group: group,
                  names: names,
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
                key: ValueKey(
                  groups.firstOrNull?.ahead == null
                      ? groups.firstOrNull?.zones.first.category
                      : 'coming',
                ),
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
    final ahead = group.ahead;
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
                  if (ahead != null) ...[
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _EstimateText(i18n: i18n, ahead: ahead),
                        UnreleasedBadge(
                          label: unreleasedLabel(i18n, ahead.source),
                          small: true,
                        ),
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

/// When stages may come, in the colour every estimate has.
class _EstimateText extends StatelessWidget {
  const _EstimateText({required this.i18n, required this.ahead});

  final NexusI18n i18n;
  final StageAhead ahead;

  @override
  Widget build(BuildContext context) {
    return Text(
      aheadEstimate(i18n, ahead),
      style: ahead.estimatedStartTime == null
          ? RdText.small
          : RdText.small.copyWith(color: RdColors.estimate),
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

/// What is under the name of a group: its number of operations, for an event
/// when it was held, whether it stays and the way to its page, and for one
/// to come when that may be and where it is from.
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
    final ahead = group.ahead;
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
        if (ahead != null) ...[
          _EstimateText(i18n: i18n, ahead: ahead),
          UnreleasedBadge(label: unreleasedLabel(i18n, ahead.source)),
        ],
        if (onEvent != null)
          Semantics(
            button: true,
            label: i18n.t('stages.event.open', {'name': group.name}),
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

/// What to know of stages the region does not have yet; null for its own.
Widget? _aheadNotice(NexusI18n i18n, StageGroup group) {
  final ahead = group.ahead;
  return ahead == null
      ? null
      : RdNotice(
          text: i18n.t(
            // What has no estimate shows no date that the text could mean.
            ahead.estimatedStartTime == null
                ? 'stages.ahead.noteUndated'
                : 'stages.ahead.note',
            {'source': ahead.source.toUpperCase()},
          ),
        );
}

/// [onOpen] for a [stage] that has a page; a story stage of a region ahead
/// has none, as there is no map to show on it.
ValueChanged<StageSummary>? _openOf(
  StageSummary stage,
  StageAhead? ahead,
  ValueChanged<StageSummary> onOpen,
) =>
    ahead != null && stage.levelId == null ? null : onOpen;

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
    required this.names,
    required this.difficulty,
    required this.onDifficulty,
    required this.onEvent,
    required this.onOpen,
  });

  final NexusI18n i18n;
  final StageGroup? group;
  final StageZoneNames names;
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
    final aheadNotice = _aheadNotice(i18n, group);
    return ListView(
      key: ValueKey(group.key),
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
        if (aheadNotice != null) ...[
          const SizedBox(height: 16),
          aheadNotice,
        ],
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
                _StageTile(
                  i18n: i18n,
                  stage: stage,
                  names: names,
                  onOpen: _openOf(stage, group.ahead, onOpen),
                ),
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
    required this.names,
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
  final StageZoneNames names;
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
        if (group.ahead case final ahead?) aheadEstimate(i18n, ahead),
      ].join(' · ');

  @override
  Widget build(BuildContext context) {
    final group = this.group;
    if (group == null) {
      return Center(child: Text(i18n.t('stages.empty'), style: RdText.muted));
    }
    final aheadNotice = _aheadNotice(i18n, group);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        if (notice != null) notice!,
        RdSelect<String>(
          label: i18n.t('stages.zones'),
          value: group.key,
          height: 48,
          fontSize: 14,
          options: [
            for (final option in groups)
              RdSelectOption(
                option.key,
                _optionLabel(option),
                shortLabel: option.name,
              ),
          ],
          onChanged: (key) =>
              onGroup(groups.firstWhere((option) => option.key == key)),
        ),
        const SizedBox(height: 10),
        _GroupFacts(
          i18n: i18n,
          group: group,
          difficulty: difficulty,
          onEvent: onEvent,
        ),
        if (aheadNotice != null) ...[
          const SizedBox(height: 10),
          aheadNotice,
        ],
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
            _StageRow(
              i18n: i18n,
              stage: stage,
              names: names,
              onOpen: _openOf(stage, group.ahead, onOpen),
            ),
        ],
      ],
    );
  }
}

class _SearchResults extends StatelessWidget {
  const _SearchResults({
    required this.i18n,
    required this.stages,
    required this.ahead,
    required this.names,
    required this.compact,
    required this.onOpen,
  });

  final NexusI18n i18n;
  final List<StageSummary> stages;

  /// Knows which of [stages] the region does not have yet.
  final StagesAhead? ahead;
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
        if (ahead?.of(stage.stageId) case final ahead?) {
          return _StageRow(
            i18n: i18n,
            stage: stage,
            names: names,
            ahead: ahead,
            zone: aheadLabel(stage, names, ahead.event),
            onOpen: _openOf(stage, ahead, onOpen),
          );
        }
        return _StageRow(
          i18n: i18n,
          stage: stage,
          names: names,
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

List<Widget> _stageChips(
  NexusI18n i18n,
  StageSummary stage,
  StageZoneNames names,
) {
  return [
    if (stage.levelId == null)
      RdPill(label: i18n.t('stages.story'), textColor: RdColors.muted)
    else if (names.costOf(stage) case final cost?)
      RdPill(label: i18n.t('stages.ap', {'ap': cost})),
    if (stage.bossMark)
      RdPill(
        label: i18n.t('stages.boss'),
        color: RdColors.dangerFill,
        textColor: RdColors.dangerText,
      ),
  ];
}

/// What a screen reader says of the entry of [stage]; one that opens nothing
/// says that it is a story.
String _stageLabel(
  NexusI18n i18n,
  StageSummary stage, {
  required bool opens,
}) =>
    opens
        ? i18n.t(
            'stages.openStage',
            {'code': stage.code, 'name': stage.name},
          )
        : '${stage.code} ${stage.name} · ${i18n.t('stages.story')}';

class _StageTile extends StatelessWidget {
  const _StageTile({
    required this.i18n,
    required this.stage,
    required this.names,
    required this.onOpen,
  });

  final NexusI18n i18n;
  final StageSummary stage;
  final StageZoneNames names;

  /// Null for a stage without a page.
  final ValueChanged<StageSummary>? onOpen;

  @override
  Widget build(BuildContext context) {
    final chips = _stageChips(i18n, stage, names);
    final onOpen = this.onOpen;
    return Semantics(
      container: true,
      button: onOpen != null,
      label: _stageLabel(i18n, stage, opens: onOpen != null),
      excludeSemantics: true,
      child: Material(
        color: RdColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RdRadii.tile),
          side: const BorderSide(color: RdColors.hairline),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(RdRadii.tile),
          onTap: onOpen == null ? null : () => onOpen(stage),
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
                        // Large already; a long one fills the card at twice
                        // the size.
                        textScaler: MediaQuery.textScalerOf(context)
                            .clamp(maxScaleFactor: 1.4),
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
    required this.names,
    required this.onOpen,
    this.zone,
    this.ahead,
  });

  final NexusI18n i18n;
  final StageSummary stage;
  final StageZoneNames names;

  /// The zone's name, for a list of stages from several zones; such a list
  /// also says which variant the stage is.
  final String? zone;

  /// Set in a list that mixes them with the region's own: the stage is not
  /// there yet.
  final StageAhead? ahead;

  /// Null for a stage without a page.
  final ValueChanged<StageSummary>? onOpen;

  @override
  Widget build(BuildContext context) {
    final zone = this.zone;
    final difficulty = StageDifficulty.of(stage);
    final variant = zone == null ||
            difficulty == null ||
            difficulty == StageDifficulty.normal
        ? null
        : i18n.t(difficulty.labelKey);
    final onOpen = this.onOpen;
    final ahead = this.ahead;
    return Semantics(
      container: true,
      button: onOpen != null,
      label: [
        _stageLabel(i18n, stage, opens: onOpen != null),
        if (variant != null) variant,
        if (ahead != null) ...[
          unreleasedLabel(i18n, ahead.source),
          aheadEstimate(i18n, ahead),
        ],
      ].join(' · '),
      excludeSemantics: true,
      child: InkWell(
        onTap: onOpen == null ? null : () => onOpen(stage),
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
                    // Not behind the zone, where a phone would cut off
                    // that the month is an estimate.
                    if (ahead != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            UnreleasedBadge(
                              label: unreleasedLabel(i18n, ahead.source),
                              small: true,
                            ),
                            _EstimateText(i18n: i18n, ahead: ahead),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ..._stageChips(i18n, stage, names)
                  .expand((chip) => [chip, const SizedBox(width: 6)]),
            ],
          ),
        ),
      ),
    );
  }
}
