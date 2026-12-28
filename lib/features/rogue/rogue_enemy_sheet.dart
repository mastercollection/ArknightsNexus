import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/errors/app_failure.dart';
import '../../data_sources/region_code.dart';
import '../../domain/level_ref.dart';
import '../../domain/packs/rogue_guide.dart';
import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/rogue_scaling.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../enemies/enemies_tool.dart';
import '../enemies/enemy_detail_screen.dart';
import '../enemies/enemy_format.dart';
import '../enemies/enemy_widgets.dart';
import '../shared/region_async.dart';
import '../tools/tool_registry.dart';
import 'rogue_enemies.dart';
import 'rogue_enemies_tab.dart';
import 'rogue_numbers.dart';
import 'rogue_operations_tab.dart';
import 'rogue_tool.dart';
import 'rogue_widgets.dart';

/// Opens [enemy] with the operations the tab's filter asks for.
Future<void> showRogueEnemySheet(
  BuildContext context, {
  required String topicId,
  required RogueGuide guide,
  required RogueEnemy enemy,
}) async {
  final target = await showRdSheet<String>(
    context: context,
    builder: (_) => _EnemySheet(topicId: topicId, guide: guide, enemy: enemy),
  );
  if (target != null && context.mounted) {
    await context.push(target);
  }
}

/// A level file with the rules of one difficulty, by region, level id and
/// difficulty. Read only once an operation's numbers are asked for.
final _levelProvider = FutureProvider.autoDispose
    .family<StageDetail, (RegionCode, LevelRef)>((ref, key) {
  final (region, level) = key;
  ref.watch(dataRevisionProvider);
  return ref.watch(stageServiceProvider).levelDetail(region, level);
});

class _EnemySheet extends ConsumerWidget {
  const _EnemySheet({
    required this.topicId,
    required this.guide,
    required this.enemy,
  });

  final String topicId;
  final RogueGuide guide;
  final RogueEnemy enemy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final filter = ref.watch(rogueEnemyFilterProvider(topicId));
    final growth = rogueGradedModeOf(guide)
        ?.grades
        .where((grade) => grade.grade == filter.grade)
        .firstOrNull
        ?.growth;
    final entry = enemy.entry;
    final linked = entry ?? enemy.variantOf;
    final hasEnemies = ref
        .watch(nexusToolsProvider)
        .any((tool) => tool.id == enemiesTool.id && tool.available);
    final emergency = filter.emergency;
    final appearances = rogueAppearancesOf(enemy, filter);
    final numbers = rogueNumbersOf(enemy, appearances, emergency: emergency);
    // Whether some of them are a level's and not the enemy table's.
    final hasLevelNumbers = [
      for (final appearance in appearances)
        ...appearance.spotsAt(emergency: emergency),
    ].any((spot) => spot.changesStats && rogueNumbersIn(enemy, spot) != null);
    final beforeRules = rogueBeforeRules(appearances, emergency: emergency);
    final sameName = rogueSameNameNumbers(guide.released());
    String nameOf(RogueOperation operation) => switch (sameName[operation.id]) {
          final number? => i18n.t(
              'rogue.enemy.sameName',
              {'name': operation.name, 'number': number},
            ),
          _ => operation.name,
        };
    void open(String location) => Navigator.of(context).pop(location);
    return RdSheetFrame(
      semanticLabel: enemy.name,
      closeLabel: i18n.t('kit.viewer.close'),
      header: Row(
        children: [
          EnemyPortrait(
            enemyId: linked?.enemyId ?? enemy.enemyId,
            size: 56,
            code: linked?.enemyIndex,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(enemy.name, style: RdText.mobileTitle),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (enemy.levelType case final type?)
                      RdPill(label: i18n.t('stages.levelType.$type')),
                    if (enemy.level > 0)
                      RdPill(label: enemyLevelLabel(i18n, enemy.level)),
                    if (enemy.isVariant) ...[
                      RdPill(label: rogueVariantLabel(i18n, enemy)),
                      Text(
                        enemy.enemyId,
                        style: RdText.mono(fontSize: 12, color: RdColors.text3),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (numbers == null)
            Text(
              i18n.t(
                enemy.stats == null
                    ? 'rogue.enemy.variant'
                    : 'rogue.enemy.adjusted',
              ),
              style: RdText.small.copyWith(height: 1.5),
            )
          else ...[
            if (enemy.isVariant) ...[
              Text(
                i18n.t('rogue.enemy.variantNote'),
                style: RdText.small.copyWith(height: 1.5),
              ),
              const SizedBox(height: 6),
            ],
            Text(
              i18n.t(
                !numbers.isSingle
                    ? 'rogue.enemy.rangeNumbers'
                    : hasLevelNumbers
                        ? 'rogue.enemy.levelNumbers'
                        : 'rogue.enemy.base',
              ),
              style: RdText.small,
            ),
            const SizedBox(height: 6),
            _Stats(
              numbers: numbers,
              growth: growth,
              floor: filter.floor,
              i18n: i18n,
              // The rules of the operations differ, so the one with the
              // lowest number here need not have it in the battle.
              nameOf: beforeRules ? null : nameOf,
            ),
            for (final note in [
              if (hasLevelNumbers || beforeRules) 'rogue.enemy.beforeRules',
              if (numbers.someUnknown)
                hasLevelNumbers
                    ? 'rogue.enemy.someUnknownNote'
                    : 'rogue.enemy.someAdjustedNote',
            ]) ...[
              const SizedBox(height: 6),
              RogueNoteLine(icon: Icons.info_outline, text: i18n.t(note)),
            ],
          ],
          if (hasEnemies && linked != null) ...[
            const SizedBox(height: 12),
            RogueLink(
              key: const ValueKey('rogue-enemy-page'),
              leading: const Icon(
                Icons.pest_control_outlined,
                size: 18,
                color: RdColors.text2,
              ),
              label: i18n.t('rogue.enemy.page'),
              note: entry == null ? linked.name : null,
              onTap: () => open(enemyPath(linked.enemyId)),
            ),
          ],
          const SizedBox(height: 18),
          RogueSectionHeader(
            title: filter.emergency
                ? rogueEmergencyLabel(i18n, guide)
                : i18n.t('rogue.tab.operations'),
            count: appearances.length,
            note: i18n.t('rogue.enemy.perOperation'),
          ),
          if (appearances.any(
            (appearance) => sameName.containsKey(appearance.operation.id),
          )) ...[
            RogueNoteLine(
              icon: Icons.info_outline,
              text: i18n.t('rogue.enemy.sameNameNote'),
            ),
            const SizedBox(height: 8),
          ],
          for (final appearance in appearances)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _OperationRow(
                key: ValueKey('rogue-enemy-op-${appearance.operation.id}'),
                guide: guide,
                enemy: enemy,
                appearance: appearance,
                name: nameOf(appearance.operation),
                filter: filter,
                growth: growth,
                // Where all are alike the sheet has said them once. Of an
                // operation whose rules change them the row says so.
                showNumbers: numbers != null &&
                    (!numbers.isSingle ||
                        numbers.someUnknown ||
                        !emergency &&
                            rogueBeforeRules([appearance], emergency: false)),
                i18n: i18n,
                onOpen: (stageId) => open(rogueOperationPath(topicId, stageId)),
              ),
            ),
        ],
      ),
    );
  }
}

/// The label, range and growth of each number, in the order shown.
List<(String, RogueStatRange, int?)> _rowsOf(
  RogueNumbersView numbers,
  RogueGrowth? growth,
) =>
    [
      ('stages.col.hp', numbers.hp, growth?.hpPercent),
      ('stages.col.atk', numbers.atk, growth?.atkPercent),
      ('stages.col.def', numbers.def, null),
      ('stages.col.res', numbers.res, null),
    ];

/// A resistance can have decimals in the tables; the others are whole.
String _valueText(
  String label,
  RogueStatRange range,
  int? percent,
  int floor,
) {
  if (label != 'stages.col.res') {
    return rogueRangeText(range, percent, floor);
  }
  final low = formatStageWhole(range.low.toDouble());
  return range.isSingle
      ? low
      : '$low–${formatStageWhole(range.high.toDouble())}';
}

/// Whether [growth] changes anything on the [floor]th floor.
bool _isEstimated(RogueGrowth? growth, int floor) =>
    growth != null && !RogueEstimate.factorOf(1, floor).isUnchanged;

/// `추정 3번째 구역`: beside numbers that are.
class _EstimateMark extends StatelessWidget {
  const _EstimateMark({required this.floor, required this.i18n});

  final int floor;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          RogueEstimatePill(i18n: i18n),
          Text(
            i18n.t('rogue.enemy.nthFloor', {'number': floor}),
            style: RdText.small,
          ),
        ],
      );
}

/// HP, ATK, DEF and RES with the estimate of the first two. Of a range it
/// says which operations have its ends.
class _Stats extends StatelessWidget {
  const _Stats({
    required this.numbers,
    required this.growth,
    required this.floor,
    required this.i18n,
    this.nameOf,
  });

  final RogueNumbersView numbers;
  final RogueGrowth? growth;
  final int floor;
  final NexusI18n i18n;

  /// Names the operations at the ends of a range; null leaves them out.
  final String Function(RogueOperation operation)? nameOf;

  /// `감화 외 2개`.
  static String _names(
    NexusI18n i18n,
    List<RogueOperation> operations,
    String Function(RogueOperation operation) nameOf,
  ) {
    final name = nameOf(operations.first);
    return operations.length == 1
        ? name
        : i18n.t(
            'rogue.enemy.andMore',
            {'name': name, 'count': operations.length - 1},
          );
  }

  @override
  Widget build(BuildContext context) {
    final nameOf = this.nameOf;
    return RdInset(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, (label, range, percent))
              in _rowsOf(numbers, growth).indexed) ...[
            if (index > 0) const SizedBox(height: 4),
            _line(
              i18n.t(label),
              _valueText(label, range, percent, floor),
              note: nameOf == null || range.lowIn.isEmpty
                  ? null
                  : [
                      i18n.t(
                        'rogue.enemy.lowestIn',
                        {'operations': _names(i18n, range.lowIn, nameOf)},
                      ),
                      i18n.t(
                        'rogue.enemy.highestIn',
                        {'operations': _names(i18n, range.highIn, nameOf)},
                      ),
                    ].join('\n'),
            ),
          ],
          if (_isEstimated(growth, floor)) ...[
            const SizedBox(height: 8),
            _EstimateMark(floor: floor, i18n: i18n),
          ],
        ],
      ),
    );
  }

  static Widget _line(String label, String value, {String? note}) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 84, child: Text(label, style: RdText.small)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value, style: _valueStyle),
                if (note != null)
                  Text(note, style: RdText.small.copyWith(height: 1.45)),
              ],
            ),
          ),
        ],
      );

  static const _valueStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    color: RdColors.text,
  );
}

/// The numbers of one operation in its row, from the index: before the rules
/// of the level, which opening it applies.
class _RowNumbers extends StatelessWidget {
  const _RowNumbers({
    required this.numbers,
    required this.growth,
    required this.floor,
    required this.beforeRules,
    required this.i18n,
    super.key,
  });

  final RogueNumbersView numbers;
  final RogueGrowth? growth;
  final int floor;

  /// Whether to say so of the level's rules.
  final bool beforeRules;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final (label, range, percent) in _rowsOf(numbers, growth))
          Text.rich(
            TextSpan(
              text: '${i18n.t(label)} ',
              children: [
                TextSpan(
                  text: _valueText(label, range, percent, floor),
                  style: const TextStyle(
                    color: RdColors.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            style: RdText.small,
          ),
        if (_isEstimated(growth, floor))
          _EstimateMark(floor: floor, i18n: i18n),
        if (beforeRules)
          Text(
            i18n.t('rogue.enemy.beforeRulesMark'),
            style: RdText.small.copyWith(color: RdColors.warningText),
          ),
      ],
    );
  }
}

class _OperationRow extends ConsumerStatefulWidget {
  const _OperationRow({
    required this.guide,
    required this.enemy,
    required this.appearance,
    required this.name,
    required this.filter,
    required this.growth,
    required this.showNumbers,
    required this.i18n,
    required this.onOpen,
    super.key,
  });

  final RogueGuide guide;
  final RogueEnemy enemy;
  final RogueEnemyAppearance appearance;

  /// The operation's, told apart from others of the same name.
  final String name;
  final RogueEnemyFilter filter;
  final RogueGrowth? growth;

  /// Whether the row says the operation's numbers where they are known.
  final bool showNumbers;
  final NexusI18n i18n;

  /// With the stage to open.
  final ValueChanged<String> onOpen;

  @override
  ConsumerState<_OperationRow> createState() => _OperationRowState();
}

class _OperationRowState extends ConsumerState<_OperationRow> {
  var _open = false;

  /// The floor the operation is on is the floor its numbers are for.
  int get _floor {
    final own = widget.appearance.operation.floor;
    return own != null && rogueFloorLabel(widget.i18n, own) != null
        ? own
        : widget.filter.floor;
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final emergency = widget.filter.emergency;
    final operation = widget.appearance.operation;
    final spots = widget.appearance.spotsAt(emergency: emergency);
    final place = operation.floor == null
        ? switch (operation.group) {
            RogueOperationGroup.boss => i18n.t('rogue.op.group.boss'),
            RogueOperationGroup.encounter => i18n.t('rogue.op.group.encounter'),
            _ => i18n.t('rogue.op.group.other'),
          }
        : rogueFloorLabel(i18n, operation.floor) ??
            widget.guide.floors
                .where((floor) => floor.number == operation.floor)
                .firstOrNull
                ?.name ??
            '${operation.floor}';
    final spot = spots.first;
    final numbers = widget.showNumbers
        ? rogueNumbersOf(
            widget.enemy,
            [widget.appearance],
            emergency: emergency,
          )
        : null;
    return RdInset(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              RogueMapThumbnail(stageId: operation.layouts.first.id, width: 76),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.name,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: RdColors.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        place,
                        rogueEnemyCountText(i18n, spots, emergency: emergency),
                        if (spots.any((spot) => spot.changesStats))
                          i18n.t('rogue.enemy.changed')
                        else if (spots.any((spot) => spot.isChanged))
                          i18n.t('rogue.enemy.changedOther'),
                      ].join(' · '),
                      style: RdText.small,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (numbers != null && !numbers.someUnknown) ...[
            const SizedBox(height: 8),
            _RowNumbers(
              key: ValueKey('rogue-enemy-numbers-${operation.id}'),
              numbers: numbers,
              growth: widget.growth,
              floor: _floor,
              beforeRules:
                  rogueBeforeRules([widget.appearance], emergency: emergency),
              i18n: i18n,
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              RdButton(
                key: ValueKey('rogue-enemy-values-${operation.id}'),
                label: i18n.t(
                  _open ? 'rogue.enemy.hideValues' : 'rogue.enemy.values',
                ),
                icon: _open ? Icons.expand_less : Icons.expand_more,
                variant: RdButtonVariant.ghost,
                height: 40,
                onPressed: () => setState(() => _open = !_open),
              ),
              RdButton(
                key: ValueKey('rogue-enemy-open-${operation.id}'),
                label: i18n.t('rogue.enemy.openOperation'),
                icon: Icons.map_outlined,
                variant: RdButtonVariant.ghost,
                height: 40,
                onPressed: () => widget.onOpen(
                  emergency ? spot.layout.emergencyId! : spot.layout.id,
                ),
              ),
            ],
          ),
          if (_open) ...[
            const SizedBox(height: 8),
            _values(i18n, spot, emergency: emergency),
          ],
        ],
      ),
    );
  }

  Widget _values(
    NexusI18n i18n,
    RogueEnemySpot spot, {
    required bool emergency,
  }) {
    final operation = widget.appearance.operation;
    final provider = _levelProvider(
      (
        ref.watch(regionProvider),
        LevelRef(
          levelId: spot.layout.levelId,
          difficulty: emergency ? 'FOUR_STAR' : 'NORMAL',
        ),
      ),
    );
    return ref.watch(provider).orLoading.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(8),
            child: Center(
              child: SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),
          error: (error, _) => error is MissingLevelFailure
              ? Text(i18n.t('stages.noLevel'), style: RdText.small)
              : Row(
                  children: [
                    Expanded(
                      child: Text(
                        i18n.t('stages.levelFailed'),
                        style: RdText.small,
                      ),
                    ),
                    RdButton(
                      label: i18n.t('kit.retry'),
                      height: 40,
                      onPressed: () => ref.invalidate(provider),
                    ),
                  ],
                ),
          data: (detail) {
            final found = detail.enemies
                .where((enemy) => enemy.enemyId == widget.enemy.enemyId)
                .firstOrNull;
            if (found == null) {
              return Text(
                i18n.t('rogue.enemy.notInLevel'),
                style: RdText.small,
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (operation.layouts.length > 1) ...[
                  Text(
                    i18n.t('rogue.op.layout', {'number': spot.number}),
                    style: RdText.small,
                  ),
                  const SizedBox(height: 4),
                ],
                _Stats(
                  numbers: RogueNumbersView.single(
                    rogueNumbersOfStats(found.stats),
                  ),
                  growth: widget.growth,
                  floor: _floor,
                  i18n: i18n,
                ),
              ],
            );
          },
        );
  }
}

/// `3마리`, `3마리 이상`, `2–4마리`: the spawns over the level files of an
/// operation.
String rogueEnemyCountText(
  NexusI18n i18n,
  List<RogueEnemySpot> spots, {
  required bool emergency,
}) {
  final counts = [
    for (final spot in spots) spot.countAt(emergency: emergency),
  ]..sort();
  final more = spots.any((spot) => spot.mayHaveMore);
  if (counts.last == 0) {
    return i18n.t(more ? 'rogue.enemy.maybe' : 'rogue.enemy.named');
  }
  final count = counts.first == counts.last
      ? '${counts.first}'
      : '${counts.first}–${counts.last}';
  return i18n.t(
    more ? 'rogue.enemy.countOrMore' : 'rogue.enemy.count',
    {'count': count},
  );
}
