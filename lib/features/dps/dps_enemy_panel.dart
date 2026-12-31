import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/dps/dps_loadout.dart';
import '../../services/enemy_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../enemies/enemy_format.dart';
import '../enemies/enemy_providers.dart';
import '../enemies/enemy_widgets.dart';
import '../shared/number_format.dart';
import '../shared/region_async.dart';
import '../shared/region_snapshot_providers.dart';
import 'dps_controller.dart';

/// The enemy as the calculator takes it from [level] of an archive entry.
DpsEnemy dpsEnemyOf(EnemyEntry entry, int level, {required int count}) {
  final stats = entry.levels[level] ?? enemyBaseStats(entry);
  return DpsEnemy(
    defense: stats.def.clamp(0, DpsEnemy.maxDefense),
    resistance: stats.magicResistance.round().clamp(0, DpsEnemy.maxResistance),
    hp: stats.maxHp.clamp(1, DpsEnemy.maxHp),
    count: count,
    enemyId: entry.enemyId,
    enemyLevel: level,
  );
}

/// DEF, RES, HP and number of the enemies, set by hand or taken from an
/// enemy of the archive.
class DpsEnemyPanel extends ConsumerWidget {
  const DpsEnemyPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final enemy = ref.watch(dpsControllerProvider.select((c) => c.enemy));
    final controller = ref.read(dpsControllerProvider);
    final entry = switch (enemy.enemyId) {
      null => null,
      final id => ref.watch(enemyCodexProvider).valueOrNull?[id],
    };

    Future<void> pick() async {
      final picked = await showDpsEnemyPicker(context, selected: entry);
      if (picked != null) {
        controller.setEnemy(
          dpsEnemyOf(
            picked,
            enemyLevels(picked).firstOrNull ?? 0,
            count: controller.enemy.count,
          ),
        );
      }
    }

    return RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: RdHeading(i18n.t('dps.enemy.title'))),
              RdButton(
                key: const Key('dps-enemy-reset'),
                label: i18n.t('dps.enemy.reset'),
                variant: RdButtonVariant.ghost,
                height: 36,
                onPressed: enemy == const DpsEnemy()
                    ? null
                    : () => controller.setEnemy(const DpsEnemy()),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (entry == null)
            RdButton(
              key: const Key('dps-enemy-pick'),
              label: i18n.t('dps.enemy.pick'),
              icon: Icons.search,
              variant: RdButtonVariant.tonal,
              expand: true,
              onPressed: pick,
            )
          else
            _PickedEnemy(
              i18n: i18n,
              entry: entry,
              level: enemy.enemyLevel,
              onPick: pick,
              onLevel: (level) => controller.setEnemy(
                dpsEnemyOf(entry, level, count: enemy.count),
              ),
            ),
          const SizedBox(height: 12),
          _Stepper(
            id: 'def',
            i18n: i18n,
            label: i18n.t('stages.col.def'),
            value: enemy.defense,
            max: DpsEnemy.maxDefense,
            step: 50,
            onChanged: (value) =>
                controller.setEnemy(enemy.withValues(defense: value)),
          ),
          const SizedBox(height: 8),
          _Stepper(
            id: 'res',
            i18n: i18n,
            label: i18n.t('stages.col.res'),
            value: enemy.resistance,
            max: DpsEnemy.maxResistance,
            step: 5,
            onChanged: (value) =>
                controller.setEnemy(enemy.withValues(resistance: value)),
          ),
          const SizedBox(height: 8),
          _Stepper(
            id: 'hp',
            i18n: i18n,
            label: i18n.t('stages.col.hp'),
            value: enemy.hp,
            min: 1,
            max: DpsEnemy.maxHp,
            step: 1000,
            onChanged: (value) =>
                controller.setEnemy(enemy.withValues(hp: value)),
          ),
          const SizedBox(height: 8),
          _Stepper(
            id: 'count',
            i18n: i18n,
            label: i18n.t('dps.enemy.count'),
            value: enemy.count,
            min: 1,
            max: DpsEnemy.maxCount,
            step: 1,
            onChanged: (value) => controller.setEnemy(enemy.withCount(value)),
          ),
        ],
      ),
    );
  }
}

/// How many wounded allies are in range of the healers.
class DpsAllyPanel extends ConsumerWidget {
  const DpsAllyPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final allies = ref.watch(dpsControllerProvider.select((c) => c.allies));
    return RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RdHeading(i18n.t('dps.allies.title')),
          const SizedBox(height: 10),
          _Stepper(
            id: 'allies',
            i18n: i18n,
            label: i18n.t('dps.allies.count'),
            value: allies,
            min: 1,
            max: dpsMaxAllies,
            step: 1,
            onChanged: ref.read(dpsControllerProvider).setAllies,
          ),
          const SizedBox(height: 8),
          Text(i18n.t('dps.allies.note'), style: RdText.muted),
        ],
      ),
    );
  }
}

/// The archive entry the values came from, with its level variants.
class _PickedEnemy extends StatelessWidget {
  const _PickedEnemy({
    required this.i18n,
    required this.entry,
    required this.level,
    required this.onPick,
    required this.onLevel,
  });

  final NexusI18n i18n;
  final EnemyEntry entry;
  final int level;
  final VoidCallback onPick;
  final ValueChanged<int> onLevel;

  @override
  Widget build(BuildContext context) {
    final levels = enemyLevels(entry);
    return RdInset(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              EnemyPortrait(
                enemyId: entry.enemyId,
                code: entry.enemyIndex,
                size: 44,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: RdColors.text,
                      ),
                    ),
                    const SizedBox(height: 4),
                    EnemyRankPill(i18n: i18n, levelType: entry.levelType),
                  ],
                ),
              ),
              RdIconButton(
                key: const Key('dps-enemy-pick'),
                icon: Icons.swap_horiz,
                tooltip: i18n.t('dps.enemy.change'),
                onPressed: onPick,
              ),
            ],
          ),
          if (levels.length > 1) ...[
            const SizedBox(height: 10),
            Wrap(
              key: const Key('dps-enemy-levels'),
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final value in levels)
                  RdChip(
                    label: value == 0
                        ? i18n.t('enemies.level.base')
                        : i18n.t('enemies.level.reinforced', {'level': value}),
                    selected: value == level,
                    onPressed: () => onLevel(value),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// A number with a button on each side; [step] is what they change it by.
class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.id,
    required this.i18n,
    required this.label,
    required this.value,
    required this.max,
    required this.step,
    required this.onChanged,
    this.min = 0,
  });

  final String id;
  final NexusI18n i18n;
  final String label;
  final int value;
  final int min;
  final int max;
  final int step;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    // To the next round number, so that a picked enemy's odd values do not
    // stay odd: 837 goes to 850, not to 887.
    final up = (value ~/ step + 1) * step;
    final down = ((value + step - 1) ~/ step - 1) * step;
    return Row(
      children: [
        SizedBox(
          width: 84,
          child: Text(
            label,
            maxLines: 2,
            style: const TextStyle(fontSize: 13, color: RdColors.text2),
          ),
        ),
        RdStepButton(
          key: Key('dps-enemy-$id-down'),
          increase: false,
          tooltip: i18n.t('dps.enemy.decrease', {'stat': label}),
          width: 44,
          height: 44,
          onPressed: value > min ? () => onChanged(down.clamp(min, max)) : null,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: RdNumberInput(
            key: Key('dps-enemy-$id'),
            value: value,
            min: min,
            max: max,
            semanticLabel: label,
            onChanged: onChanged,
          ),
        ),
        const SizedBox(width: 8),
        RdStepButton(
          key: Key('dps-enemy-$id-up'),
          increase: true,
          tooltip: i18n.t('dps.enemy.increase', {'stat': label}),
          width: 44,
          height: 44,
          onPressed: value < max ? () => onChanged(up.clamp(min, max)) : null,
        ),
      ],
    );
  }
}

/// Lets the user pick an enemy of the archive: a sheet on phones, a dialog on
/// wider windows. Null when it is closed without a choice.
Future<EnemyEntry?> showDpsEnemyPicker(
  BuildContext context, {
  EnemyEntry? selected,
}) =>
    showRdSheet<EnemyEntry>(
      context: context,
      maxWidth: 620,
      dialogMaxHeight: 760,
      builder: (_) => _EnemyPicker(selected: selected),
    );

class _EnemyPicker extends ConsumerStatefulWidget {
  const _EnemyPicker({this.selected});

  final EnemyEntry? selected;

  @override
  ConsumerState<_EnemyPicker> createState() => _EnemyPickerState();
}

class _EnemyPickerState extends ConsumerState<_EnemyPicker> {
  final _query = TextEditingController();
  final _list = ScrollController();
  EnemyFilters _filters = const EnemyFilters();

  @override
  void dispose() {
    _query.dispose();
    _list.dispose();
    super.dispose();
  }

  void _set(EnemyFilters filters) {
    setState(() => _filters = filters);
    if (_list.hasClients) {
      _list.jumpTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final codex = ref.watch(enemyCodexProvider).orLoading;
    return RdSheetFrame(
      title: i18n.t('dps.enemy.pick'),
      closeLabel: i18n.t('common.close'),
      sheetHeight: MediaQuery.sizeOf(context).height * 0.88,
      scrollable: false,
      child: switch (codex) {
        AsyncData(value: final codex?) => _content(i18n, codex),
        AsyncData() => _state(
            RdStatePanel(
              kind: RdStateKind.empty,
              title: i18n.t('dps.enemy.missing'),
              action: RdButton(
                label: i18n.t('kit.retry'),
                variant: RdButtonVariant.tonal,
                onPressed: () => ref.invalidate(regionSnapshotOfProvider),
              ),
            ),
          ),
        AsyncError(:final error) => _state(
            ToolFailureView(
              i18n: i18n,
              error: error,
              onRetry: () => ref.invalidate(regionSnapshotOfProvider),
            ),
          ),
        _ => _state(RdToolLoading(i18n: i18n)),
      },
    );
  }

  Widget _state(Widget child) => Align(
        alignment: Alignment.topCenter,
        heightFactor: 1,
        child: SingleChildScrollView(child: child),
      );

  Widget _content(NexusI18n i18n, EnemyCodex codex) {
    final enemies = codex.search(_filters);
    final ranks = _filters.of(EnemyFacet.rank);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RdSearchField(
          key: const Key('dps-enemy-search'),
          controller: _query,
          hintText: i18n.t('dps.enemy.search'),
          onChanged: (text) => _set(_filters.withQuery(text)),
          onCleared: () => _set(_filters.withQuery('')),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final rank in codex.options(EnemyFacet.rank))
                    RdChip(
                      key: Key('dps-enemy-rank-$rank'),
                      label: i18n.t('stages.levelType.$rank'),
                      selected: ranks.contains(rank),
                      onPressed: () => _set(
                        _filters.withFacet(
                          EnemyFacet.rank,
                          ranks.contains(rank)
                              ? ({...ranks}..remove(rank))
                              : {...ranks, rank},
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              i18n.t('dps.enemy.found', {'count': enemies.length}),
              style: RdText.small,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: enemies.isEmpty
              ? _state(
                  RdStatePanel(
                    kind: RdStateKind.empty,
                    title: i18n.t('dps.enemy.none'),
                  ),
                )
              : ListView.builder(
                  controller: _list,
                  itemExtent: _EnemyTile.heightOf(context),
                  itemCount: enemies.length,
                  itemBuilder: (context, index) => _EnemyTile(
                    i18n: i18n,
                    enemy: enemies[index],
                    selected:
                        enemies[index].enemyId == widget.selected?.enemyId,
                    onTap: () => Navigator.of(context).pop(enemies[index]),
                  ),
                ),
        ),
      ],
    );
  }
}

class _EnemyTile extends StatelessWidget {
  const _EnemyTile({
    required this.i18n,
    required this.enemy,
    required this.selected,
    required this.onTap,
  });

  final NexusI18n i18n;
  final EnemyEntry enemy;
  final bool selected;
  final VoidCallback onTap;

  static const _gap = 6.0;

  /// With the gap under it; larger text needs more than the portrait.
  static double heightOf(BuildContext context) =>
      _gap + math.max(62, 8 + MediaQuery.textScalerOf(context).scale(39));

  @override
  Widget build(BuildContext context) {
    final stats = enemyBaseStats(enemy);
    final code = enemy.enemyIndex;
    return Padding(
      padding: const EdgeInsets.only(bottom: _gap),
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? RdColors.accentSoft : RdColors.surface3,
          borderRadius: BorderRadius.circular(RdRadii.inner),
          child: InkWell(
            key: Key('dps-enemy-${enemy.enemyId}'),
            borderRadius: BorderRadius.circular(RdRadii.inner),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  EnemyPortrait(enemyId: enemy.enemyId, code: code, size: 44),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          [if (code != null) code, enemy.name].join(' '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: RdColors.text,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          [
                            '${i18n.t('stages.col.def')} '
                                '${formatWholeNumber(stats.def)}',
                            '${i18n.t('stages.col.res')} '
                                '${formatStageWhole(stats.magicResistance)}',
                            '${i18n.t('stages.col.hp')} '
                                '${formatWholeNumber(stats.maxHp)}',
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: RdText.small,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  EnemyRankPill(i18n: i18n, levelType: enemy.levelType),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
