import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/packs/rogue_guide.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/rogue_scaling.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../enemies/enemy_detail_screen.dart';
import '../enemies/enemy_widgets.dart';
import '../shared/app_prefs.dart';
import '../shared/number_format.dart';
import '../shared/region_async.dart';
import '../shared/region_snapshot_providers.dart';
import 'rogue_enemies.dart';
import 'rogue_enemy_sheet.dart';
import 'rogue_numbers.dart';
import 'rogue_operations_tab.dart';
import 'rogue_providers.dart';
import 'rogue_widgets.dart';

/// The mode of [guide] with the grades that make enemies stronger.
RogueMode? rogueGradedModeOf(RogueGuide guide) =>
    guide.modes.where((mode) => mode.id == rogueGradedMode).firstOrNull;

/// The enemies of a theme with the operations they are in and an estimate of
/// their numbers for a grade and floor.
class RogueEnemiesTab extends ConsumerStatefulWidget {
  const RogueEnemiesTab({
    required this.topicId,
    required this.guide,
    this.linkedEnemyId,
    this.isLinkOpened = false,
    this.onLinkOpened,
    super.key,
  });

  final String topicId;
  final RogueGuide guide;

  /// The enemy of the address: opened once the enemies are there, whether or
  /// not the list shows it.
  final String? linkedEnemyId;

  /// Whether that has been done; the page remembers it, as this tab is built
  /// anew when another region's guide loads.
  final bool isLinkOpened;
  final VoidCallback? onLinkOpened;

  @override
  ConsumerState<RogueEnemiesTab> createState() => _RogueEnemiesTabState();
}

class _RogueEnemiesTabState extends ConsumerState<RogueEnemiesTab> {
  late final TextEditingController _search;

  /// The link this state has followed.
  String? _opened;

  AutoDisposeStateProvider<RogueEnemyFilter> get _provider =>
      rogueEnemyFilterProvider(widget.topicId);

  @override
  void initState() {
    super.initState();
    _search = TextEditingController(text: ref.read(_provider).query);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _openLinked(RogueEnemy? enemy) {
    if (enemy == null || enemy.enemyId == _opened || widget.isLinkOpened) {
      return;
    }
    // The page does not build this tab again for it.
    _opened = enemy.enemyId;
    widget.onLinkOpened?.call();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        showRogueEnemySheet(
          context,
          topicId: widget.topicId,
          guide: widget.guide,
          enemy: enemy,
        );
      }
    });
  }

  void _set(RogueEnemyFilter filter) =>
      ref.read(_provider.notifier).state = filter;

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    return ref.watch(rogueEnemiesProvider(widget.topicId)).orLoading.when(
          skipLoadingOnReload: true,
          loading: () => Align(
            alignment: Alignment.topCenter,
            child: RdToolLoading(i18n: i18n),
          ),
          error: (error, _) => Align(
            alignment: Alignment.topCenter,
            child: ToolFailureView(
              i18n: i18n,
              error: error,
              onRetry: () => ref
                ..invalidate(regionSnapshotOfProvider)
                ..invalidate(rogueGuideOfProvider)
                ..invalidate(rogueEnemiesOfProvider),
            ),
          ),
          data: (enemies) => _list(i18n, enemies),
        );
  }

  Widget _list(NexusI18n i18n, List<RogueEnemy> enemies) {
    final linkedId = widget.linkedEnemyId;
    final linked =
        enemies.where((enemy) => enemy.enemyId == linkedId).firstOrNull;
    _openLinked(linked);
    final filter = ref.watch(_provider);
    final guide = widget.guide;
    final shown = applyRogueEnemyFilter(enemies, filter);
    final typeCounts = <String, int>{};
    for (final (enemy, _) in applyRogueEnemyFilter(
      enemies,
      filter,
      anyType: true,
    )) {
      if (enemy.levelType case final type?) {
        typeCounts[type] = (typeCounts[type] ?? 0) + 1;
      }
    }
    final mode = rogueGradedModeOf(guide);
    final grade =
        mode?.grades.where((grade) => grade.grade == filter.grade).firstOrNull;
    final ahead = guide.operations
        .where((operation) => operation.unreleasedSource != null)
        .length;
    return CustomScrollView(
      key: const PageStorageKey('rogue-enemies'),
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (linkedId != null && linked == null) ...[
                RdNotice(
                  text: i18n.t('rogue.enemy.unknown'),
                  tone: RdNoticeTone.warn,
                ),
                const SizedBox(height: 12),
              ],
              if (mode != null)
                _RunCard(
                  mode: mode,
                  grade: grade,
                  filter: filter,
                  guide: guide,
                  i18n: i18n,
                  onChanged: _set,
                ),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: RdSearchField(
                    controller: _search,
                    hintText: i18n.t('rogue.enemy.search'),
                    onChanged: (query) => _set(filter.copyWith(query: query)),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              RdFacetChips<String>(
                compact: true,
                facet: RdFacet(
                  label: i18n.t('rogue.enemy.place'),
                  single: true,
                  selected: {if (filter.section case final id?) id},
                  onChanged: (picked) {
                    final section = picked.firstOrNull;
                    // Looking at the third floor means asking for its
                    // numbers.
                    final floor = section == null
                        ? null
                        : int.tryParse(section.replaceFirst('floor', ''));
                    _set(
                      filter.copyWith(
                        section: () => section,
                        floor: floor != null && floor <= rogueFloorsOfARun
                            ? floor
                            : null,
                      ),
                    );
                  },
                  options: [
                    // Only what the region has is in the index.
                    for (final section
                        in rogueOperationSections(guide.released(), i18n))
                      RdFacetOption(
                        value: section.id,
                        label: section.shortTitle,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              RdFacetChips<String>(
                compact: true,
                facet: RdFacet(
                  label: i18n.t('rogue.enemy.rank'),
                  single: true,
                  selected: {if (filter.levelType case final type?) type},
                  onChanged: (picked) => _set(
                    filter.copyWith(levelType: () => picked.firstOrNull),
                  ),
                  options: [
                    for (final type in const ['NORMAL', 'ELITE', 'BOSS'])
                      RdFacetOption(
                        value: type,
                        label: i18n.t('stages.levelType.$type'),
                        count: typeCounts[type] ?? 0,
                      ),
                  ],
                ),
              ),
              if (ahead > 0 && ref.watch(includeUnreleasedProvider)) ...[
                const SizedBox(height: 12),
                RdNotice(
                  text: i18n.t('rogue.enemy.aheadNote', {'count': ahead}),
                ),
              ],
              const SizedBox(height: 14),
              Text(
                i18n.t('enemies.countOf', {
                  'count': shown.length,
                  'total': enemies.length,
                }),
                style: RdText.small,
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
        if (shown.isEmpty)
          SliverToBoxAdapter(
            child: RdStatePanel(
              kind: RdStateKind.empty,
              title: i18n.t('rogue.empty'),
            ),
          )
        else
          SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 460,
              mainAxisExtent: _EnemyTile.heightOf(context),
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
            ),
            itemCount: shown.length,
            itemBuilder: (context, index) {
              final (enemy, appearances) = shown[index];
              return _EnemyTile(
                key: ValueKey('rogue-enemy-${enemy.key}'),
                enemy: enemy,
                operations: appearances.length,
                numbers: rogueNumbersOf(
                  enemy,
                  appearances,
                  emergency: filter.emergency,
                ),
                tableNumbers: rogueTableNumbersOf(
                  appearances,
                  emergency: filter.emergency,
                ),
                growth: grade?.growth,
                floor: filter.floor,
                i18n: i18n,
                onTap: () => showRogueEnemySheet(
                  context,
                  topicId: widget.topicId,
                  guide: guide,
                  enemy: enemy,
                ),
              );
            },
          ),
        SliverToBoxAdapter(child: SizedBox(height: rogueListEnd(context))),
      ],
    );
  }
}

/// The moment of the run: grade, floor and difficulty of the operations, the
/// game's own words about it, and what we make of them.
class _RunCard extends StatelessWidget {
  const _RunCard({
    required this.mode,
    required this.grade,
    required this.filter,
    required this.guide,
    required this.i18n,
    required this.onChanged,
  });

  final RogueMode mode;
  final RogueGrade? grade;
  final RogueEnemyFilter filter;
  final RogueGuide guide;
  final NexusI18n i18n;
  final ValueChanged<RogueEnemyFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final growth = grade?.growth;
    final hasGrowth = mode.grades.any((grade) => grade.growth != null);
    final compact = context.rdLayout == RdLayout.compact;
    Widget labelled(String label, Widget control) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: RdText.small),
            const SizedBox(height: 4),
            control,
          ],
        );
    final gradeSelect = labelled(
      mode.name,
      RdSelect<int>(
        key: const ValueKey('rogue-enemy-grade'),
        label: mode.name,
        height: 40,
        value: filter.grade,
        onChanged: (grade) => onChanged(filter.copyWith(grade: grade)),
        options: [
          for (final entry in mode.grades)
            RdSelectOption(
              entry.grade,
              i18n.t('rogue.enemy.grade', {'grade': entry.grade}) +
                  (entry.unreleasedSource == null
                      ? ''
                      : ' · ${entry.unreleasedSource!.toUpperCase()}'),
            ),
        ],
      ),
    );
    final floorSelect = labelled(
      i18n.t('rogue.enemy.floor'),
      RdSelect<int>(
        key: const ValueKey('rogue-enemy-floor'),
        label: i18n.t('rogue.enemy.floor'),
        height: 40,
        value: filter.floor,
        onChanged: (floor) => onChanged(filter.copyWith(floor: floor)),
        options: [
          for (var floor = rogueFirstFloor; floor <= rogueFloorsOfARun; floor++)
            RdSelectOption(
              floor,
              i18n.t('rogue.enemy.nthFloor', {'number': floor}),
            ),
        ],
      ),
    );
    final difficulty = labelled(
      i18n.t('rogue.tab.operations'),
      RdSegmented<bool>(
        semanticLabel: i18n.t('stages.difficulty'),
        segments: [
          RdSegment(
            false,
            i18n.t('rogue.op.normal'),
            key: const ValueKey('rogue-enemy-normal'),
          ),
          RdSegment(
            true,
            rogueEmergencyLabel(i18n, guide),
            key: const ValueKey('rogue-enemy-emergency'),
          ),
        ],
        selected: filter.emergency,
        onChanged: (value) => onChanged(filter.copyWith(emergency: value)),
      ),
    );
    return RdCard.tile(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (compact) ...[
            Row(
              children: [
                Expanded(child: gradeSelect),
                if (hasGrowth) ...[
                  const SizedBox(width: 10),
                  Expanded(child: floorSelect),
                ],
              ],
            ),
            const SizedBox(height: 10),
            difficulty,
          ] else
            Row(
              children: [
                SizedBox(width: 170, child: gradeSelect),
                const SizedBox(width: 12),
                if (hasGrowth) ...[
                  SizedBox(width: 170, child: floorSelect),
                  const SizedBox(width: 12),
                ],
                SizedBox(width: 300, child: difficulty),
              ],
            ),
          const SizedBox(height: 12),
          if (growth != null) ...[
            // The game's own line; the numbers are ATK, then HP.
            RogueText(
              grade!.summary.split('\n').first,
              style: const TextStyle(
                fontSize: 13,
                height: 1.5,
                color: RdColors.text,
              ),
            ),
            const SizedBox(height: 8),
            _Factors(growth: growth, floor: filter.floor, i18n: i18n),
            const SizedBox(height: 4),
          ] else
            Text(
              i18n.t(
                hasGrowth
                    ? 'rogue.enemy.noGrowthAtGrade'
                    : 'rogue.enemy.noGrowth',
              ),
              style: RdText.small.copyWith(height: 1.5),
            ),
          if (filter.emergency) ...[
            const SizedBox(height: 6),
            RogueNoteLine(
              icon: Icons.info_outline,
              text: i18n.t('rogue.enemy.emergencyNote'),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              RdButton(
                key: const ValueKey('rogue-enemy-rules'),
                label: i18n.t(
                  'rogue.enemy.rules',
                  {'grade': filter.grade},
                ),
                icon: Icons.gavel_outlined,
                variant: RdButtonVariant.ghost,
                height: 40,
                onPressed: () => showRdSheet<void>(
                  context: context,
                  builder: (_) => _RulesSheet(
                    mode: mode,
                    grade: filter.grade,
                    i18n: i18n,
                  ),
                ),
              ),
              RdButton(
                key: const ValueKey('rogue-enemy-help'),
                label: i18n.t('rogue.enemy.help'),
                icon: Icons.help_outline,
                variant: RdButtonVariant.ghost,
                height: 40,
                onPressed: () => showRdSheet<void>(
                  context: context,
                  builder: (_) => _HelpSheet(hasGrowth: hasGrowth, i18n: i18n),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// `추정: HP ×2.00–2.49 · 공격력 ×2.00–2.49`.
class _Factors extends StatelessWidget {
  const _Factors({
    required this.growth,
    required this.floor,
    required this.i18n,
  });

  final RogueGrowth growth;
  final int floor;
  final NexusI18n i18n;

  static String _range(RogueEstimate estimate) {
    final low = estimate.low.toStringAsFixed(2);
    final high = estimate.high.toStringAsFixed(2);
    return low == high ? '×$low' : '×$low–$high';
  }

  @override
  Widget build(BuildContext context) {
    final hp = RogueEstimate.factorOf(growth.hpPercent, floor);
    final atk = RogueEstimate.factorOf(growth.atkPercent, floor);
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        RogueEstimatePill(i18n: i18n),
        Text(
          i18n.t('rogue.enemy.nthFloor', {'number': floor}),
          style: RdText.small,
        ),
        Text('${i18n.t('stages.col.hp')} ${_range(hp)}', style: _value),
        Text('${i18n.t('stages.col.atk')} ${_range(atk)}', style: _value),
      ],
    );
  }

  static const _value = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    color: RdColors.text,
  );
}

class _EnemyTile extends StatelessWidget {
  const _EnemyTile({
    required this.enemy,
    required this.operations,
    required this.numbers,
    required this.tableNumbers,
    required this.growth,
    required this.floor,
    required this.i18n,
    required this.onTap,
    super.key,
  });

  final RogueEnemy enemy;
  final int operations;

  /// Over the operations; null where only the level files have them.
  final RogueNumbersView? numbers;

  /// For how many of them these are the enemy table's.
  final RogueTableNumbers tableNumbers;
  final RogueGrowth? growth;
  final int floor;
  final NexusI18n i18n;
  final VoidCallback onTap;

  static final _name = RogueCardText.title.copyWith(fontSize: 14);

  static double heightOf(BuildContext context) =>
      RogueTapCard.defaultPadding.vertical +
      rogueCardLines(context, _name) +
      2 +
      rogueCardLines(context, RogueCardText.body) +
      4 +
      2 * rogueCardLines(context, _stat);

  static final _stat = RogueCardText.body.copyWith(color: RdColors.text2);
  static final _adjusted =
      RogueCardText.body.copyWith(color: RdColors.warningText);

  /// Says beside the name that operations set numbers of their own; a copy
  /// only level files define has no others.
  String? get _mark => enemy.isVariant || numbers == null
      ? null
      : switch (tableNumbers) {
          RogueTableNumbers.all => null,
          RogueTableNumbers.some => 'rogue.enemy.someAdjusted',
          RogueTableNumbers.none => numbers!.someUnknown
              ? 'rogue.enemy.someAdjusted'
              : 'rogue.enemy.levelOwn',
        };

  /// A number that does not fit is made smaller: cut off, it would read as
  /// another one.
  static Widget _line(String text) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: RogueCardText(text, style: _stat),
      );

  @override
  Widget build(BuildContext context) {
    final numbers = this.numbers;
    final type = enemy.levelType;
    return RogueTapCard(
      onTap: onTap,
      child: Row(
        children: [
          EnemyPortrait(
            enemyId: enemy.entry?.enemyId ??
                enemy.variantOf?.enemyId ??
                enemy.enemyId,
            size: 56,
            code: (enemy.entry ?? enemy.variantOf)?.enemyIndex,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(child: RogueCardText(enemy.name, style: _name)),
                    if (enemy.isVariant) ...[
                      const SizedBox(width: 6),
                      RogueCardText(
                        rogueVariantLabel(i18n, enemy),
                        style: _stat,
                      ),
                    ],
                    if (_mark case final mark?) ...[
                      const SizedBox(width: 6),
                      RogueCardText(i18n.t(mark), style: _adjusted),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                RogueCardText(
                  [
                    if (type != null) i18n.t('stages.levelType.$type'),
                    if (enemy.level > 0) enemyLevelLabel(i18n, enemy.level),
                    i18n.t('rogue.enemy.operations', {'count': operations}),
                  ].join(' · '),
                  style: RogueCardText.body.copyWith(
                    color: type == 'BOSS'
                        ? RdColors.dangerText
                        : RdColors.accentText,
                  ),
                ),
                const SizedBox(height: 4),
                if (numbers == null)
                  RogueCardText(
                    i18n.t(
                      enemy.stats == null
                          ? 'rogue.enemy.variant'
                          : 'rogue.enemy.adjusted',
                    ),
                    style: _stat,
                    maxLines: 2,
                  )
                else ...[
                  _line(
                    '${i18n.t('stages.col.hp')} '
                    '${rogueRangeText(numbers.hp, growth?.hpPercent, floor)}',
                  ),
                  _line(
                    '${i18n.t('stages.col.atk')} '
                    '${rogueRangeText(numbers.atk, growth?.atkPercent, floor)}',
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// `변형`, or `변형 3` where the theme has several copies of one enemy.
String rogueVariantLabel(NexusI18n i18n, RogueEnemy enemy) =>
    switch (enemy.copyNumber) {
      final number? => i18n.t('rogue.enemy.variantNumber', {'number': number}),
      _ => i18n.t('rogue.enemy.variantMark'),
    };

/// `8,000 → 9,600–10,240`: a stat and its estimate; the stat alone where
/// nothing changes it.
String rogueStatText(num base, int? percent, int floor) =>
    rogueRangeText(RogueStatRange.single(base), percent, floor);

/// [rogueStatText] of a stat that differs between operations: from the low
/// estimate of the lowest to the high one of the highest.
String rogueRangeText(RogueStatRange range, int? percent, int floor) {
  String span(num low, num high) => low == high
      ? formatWholeNumber(low)
      : '${formatWholeNumber(low)}–${formatWholeNumber(high)}';
  final plain = span(range.low, range.high);
  if (percent == null || range.high == 0) {
    return plain;
  }
  final estimate = RogueEstimate.factorOf(percent, floor);
  if (estimate.isUnchanged) {
    return plain;
  }
  return '$plain → '
      '${span(estimate.of(range.low).$1, estimate.of(range.high).$2)}';
}

/// Marks numbers the game does not give.
class RogueEstimatePill extends StatelessWidget {
  const RogueEstimatePill({required this.i18n, super.key});

  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => RdPill(
        label: i18n.t('rogue.estimate'),
        color: RdColors.warningFill,
        textColor: RdColors.warningText,
        fontSize: 11,
      );
}

/// Every rule in effect at a grade, from the lowest on.
class _RulesSheet extends StatelessWidget {
  const _RulesSheet({
    required this.mode,
    required this.grade,
    required this.i18n,
  });

  final RogueMode mode;
  final int grade;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final summary = mode.grades
            .where((entry) => entry.grade == grade)
            .firstOrNull
            ?.summary ??
        '';
    return RdSheetFrame(
      title: i18n.t('rogue.enemy.rules', {'grade': grade}),
      closeLabel: i18n.t('kit.viewer.close'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            i18n.t('rogue.enemy.rulesNote'),
            style: RdText.small.copyWith(height: 1.5),
          ),
          if (summary.isNotEmpty) ...[
            const SizedBox(height: 10),
            RdInset(child: RogueText(summary)),
          ],
          const SizedBox(height: 12),
          for (final entry in rogueGradesUpTo(mode, grade).reversed)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 34,
                    child: Text(
                      '${entry.grade}',
                      style: RdText.mono(
                        color: RdColors.accentText,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        RogueText(entry.rule),
                        if (entry.unreleasedSource case final source?) ...[
                          const SizedBox(height: 4),
                          RogueUnreleasedBadge(source: source, i18n: i18n),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// How the estimate is made and what it leaves out.
class _HelpSheet extends StatelessWidget {
  const _HelpSheet({required this.hasGrowth, required this.i18n});

  final bool hasGrowth;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final topics = [
      if (hasGrowth) ...['growth', 'first'],
      'adjusted',
      'emergency',
      'counts',
      'missing',
    ];
    return RdSheetFrame(
      title: i18n.t('rogue.enemy.help'),
      closeLabel: i18n.t('kit.viewer.close'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final topic in topics) ...[
            Text(
              i18n.t('rogue.enemy.help.$topic.title'),
              style: RdText.sectionTitle,
            ),
            const SizedBox(height: 4),
            Text(
              i18n.t('rogue.enemy.help.$topic'),
              style: RdText.secondary.copyWith(height: 1.5),
            ),
            if (topic != topics.last) const SizedBox(height: 16),
          ],
        ],
      ),
    );
  }
}
