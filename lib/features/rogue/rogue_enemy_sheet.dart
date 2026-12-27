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
import '../shared/number_format.dart';
import '../shared/region_async.dart';
import '../tools/tool_registry.dart';
import 'rogue_enemies.dart';
import 'rogue_enemies_tab.dart';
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
    final stats = enemy.stats;
    final appearances = rogueAppearancesOf(enemy, filter);
    final numbers =
        rogueTableNumbersOf(appearances, emergency: filter.emergency);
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
                    if (entry == null)
                      Text(
                        enemy.enemyId,
                        style: RdText.mono(fontSize: 12, color: RdColors.text3),
                      ),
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
          if (stats == null || numbers == RogueTableNumbers.none)
            Text(
              i18n.t(
                stats == null ? 'rogue.enemy.variant' : 'rogue.enemy.adjusted',
              ),
              style: RdText.small.copyWith(height: 1.5),
            )
          else ...[
            Text(i18n.t('rogue.enemy.base'), style: RdText.small),
            const SizedBox(height: 6),
            _Stats(
              stats: stats,
              growth: growth,
              floor: filter.floor,
              i18n: i18n,
            ),
            if (numbers == RogueTableNumbers.some) ...[
              const SizedBox(height: 6),
              RogueNoteLine(
                icon: Icons.info_outline,
                text: i18n.t('rogue.enemy.someAdjustedNote'),
              ),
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
          for (final appearance in appearances)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _OperationRow(
                key: ValueKey('rogue-enemy-op-${appearance.operation.id}'),
                guide: guide,
                enemy: enemy,
                appearance: appearance,
                filter: filter,
                growth: growth,
                i18n: i18n,
                onOpen: (stageId) => open(rogueOperationPath(topicId, stageId)),
              ),
            ),
        ],
      ),
    );
  }
}

/// HP, ATK, DEF and RES with the estimate of the first two.
class _Stats extends StatelessWidget {
  const _Stats({
    required this.stats,
    required this.growth,
    required this.floor,
    required this.i18n,
  });

  final EnemyStats stats;
  final RogueGrowth? growth;
  final int floor;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final growth = this.growth;
    final estimated =
        growth != null && !RogueEstimate.factorOf(1, floor).isUnchanged;
    return RdInset(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (label, value, percent) in [
            ('stages.col.hp', stats.maxHp, growth?.hpPercent),
            ('stages.col.atk', stats.atk, growth?.atkPercent),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: _line(
                i18n.t(label),
                rogueStatText(value, percent, floor),
              ),
            ),
          _line(i18n.t('stages.col.def'), formatWholeNumber(stats.def)),
          const SizedBox(height: 4),
          _line(
            i18n.t('stages.col.res'),
            formatStageWhole(stats.magicResistance),
          ),
          if (estimated) ...[
            const SizedBox(height: 8),
            Wrap(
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
            ),
          ],
        ],
      ),
    );
  }

  static Widget _line(String label, String value) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 84, child: Text(label, style: RdText.small)),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: RdColors.text,
              ),
            ),
          ),
        ],
      );
}

class _OperationRow extends ConsumerStatefulWidget {
  const _OperationRow({
    required this.guide,
    required this.enemy,
    required this.appearance,
    required this.filter,
    required this.growth,
    required this.i18n,
    required this.onOpen,
    super.key,
  });

  final RogueGuide guide;
  final RogueEnemy enemy;
  final RogueEnemyAppearance appearance;
  final RogueEnemyFilter filter;
  final RogueGrowth? growth;
  final NexusI18n i18n;

  /// With the stage to open.
  final ValueChanged<String> onOpen;

  @override
  ConsumerState<_OperationRow> createState() => _OperationRowState();
}

class _OperationRowState extends ConsumerState<_OperationRow> {
  var _open = false;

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
                      operation.name,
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
    // The floor the operation is on is the floor its numbers are for.
    final own = operation.floor;
    final floor =
        own != null && rogueFloorLabel(i18n, own) != null ? own : null;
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
                  stats: found.stats,
                  growth: widget.growth,
                  floor: floor ?? widget.filter.floor,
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
