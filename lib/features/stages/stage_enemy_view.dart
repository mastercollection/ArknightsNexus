import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/enemy_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../enemies/enemies_tool.dart';
import '../enemies/enemy_format.dart';
import '../enemies/enemy_immunity.dart';
import '../enemies/enemy_providers.dart';
import '../enemies/enemy_section_widgets.dart';
import '../enemies/enemy_widgets.dart';
import '../shared/number_format.dart';
import '../tools/tool_registry.dart';
import 'stage_format.dart';

// The number formats and the immunity lookup moved to the enemy codex,
// which shares them; the stage pages keep finding them here.
export '../enemies/enemy_format.dart' show formatStageDecimal, formatStageWhole;
export '../enemies/enemy_immunity.dart' show StageImmunityInfo, immunityTerms;

/// Everything the stage knows of one enemy: archive text, the stats the
/// table leaves out, statuses, abilities, skills and talents. The enemy
/// table and the playback show the same panel, from the same [StageEnemy].
///
/// The numbers are the stage's own ([StageEnemy.stats]); the blocks are the
/// ones of the enemy codex. What only the archive knows (which ability
/// lines are headings or fall to Silence, the linked enemies, the battle
/// terms) comes from the region snapshot once it is loaded; until then, and
/// without it, the panel shows the stage's plain lines.
class StageEnemyDetails extends ConsumerWidget {
  const StageEnemyDetails({
    required this.i18n,
    required this.enemy,
    this.immunity = const StageImmunityInfo(),
    this.inset = true,
    this.onClose,
    this.codexLink = true,
    super.key,
  });

  final NexusI18n i18n;
  final StageEnemy enemy;

  /// Draws its own surface and header (the PC panel, the playback); a
  /// phone card already has both.
  final bool inset;

  /// Adds a close button to the header.
  final VoidCallback? onClose;

  /// Whether the panel links to the enemy's codex page. A host that already
  /// shows such a link next to the panel turns it off.
  final bool codexLink;
  final StageImmunityInfo immunity;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onClose = this.onClose;
    final stats = enemy.stats;
    final description = enemy.description;
    // No spinner and no error here: the panel is complete without the
    // archive, which only refines it.
    final codex = ref.watch(enemyCodexProvider).valueOrNull;
    final entry = codex?[enemy.enemyId];
    final codexOpen = ref.watch(nexusToolsProvider).any(
          (tool) => tool.id == enemiesTool.id && tool.available,
        );
    final terms = ref.watch(enemyTermsProvider).valueOrNull ?? const {};
    final lines = entry != null
        ? enemyAbilityLines(entry)
        : [for (final text in enemy.abilities) EnemyAbilityLine(text: text)];
    final linked = entry == null || codex == null
        ? const <EnemyEntry>[]
        : codex.linked(entry);
    final interval = enemyAttackInterval(stats);
    final values = <(String, String)>[
      (
        'stages.damage',
        enemy.damageType.isEmpty
            ? '-'
            : enemy.damageType
                .map((type) => i18n.t('stages.damage.$type'))
                .join(' · '),
      ),
      ('stages.col.motion', i18n.t('stages.motion.${stats.motion}')),
      (
        'stages.col.interval',
        interval == null
            ? '-'
            : i18n.t('stages.seconds', {
                'value': formatStageDecimal(interval),
              }),
      ),
      ('stages.col.weight', '${stats.massLevel}'),
      ('stages.col.lifeReduce', '${stats.lifePointReduce}'),
      (
        'stages.col.hpRegen',
        stats.hpRecoveryPerSec <= 0
            ? '-'
            : formatStageDecimal(stats.hpRecoveryPerSec),
      ),
    ];
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (inset) ...[
          Row(
            children: [
              StageEnemyIcon(enemy: enemy, size: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(enemy.name, style: RdText.sectionTitle),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (enemy.enemyIndex != null) enemy.enemyIndex!,
                        i18n.t('stages.levelType.${enemy.levelType}'),
                        '×${enemy.count}',
                      ].join(' · '),
                      style: RdText.small,
                    ),
                  ],
                ),
              ),
              if (onClose != null)
                RdIconButton(
                  icon: Icons.close,
                  tooltip: i18n.t('stages.closeEnemy'),
                  filled: false,
                  size: 40,
                  onPressed: onClose,
                ),
            ],
          ),
          const SizedBox(height: 12),
          _Stats(i18n: i18n, stats: stats),
          const SizedBox(height: 12),
        ],
        if (description != null && description.trim().isNotEmpty) ...[
          Text(
            plainStageText(description),
            style: RdText.secondary.copyWith(fontSize: 13, height: 1.5),
          ),
          const SizedBox(height: 12),
        ],
        Wrap(
          spacing: 18,
          runSpacing: 8,
          children: [
            for (final (key, value) in values) EnemyFact(i18n.t(key), value),
          ],
        ),
        const SizedBox(height: 14),
        Text(i18n.t('enemies.section.status'), style: RdText.small),
        const SizedBox(height: 6),
        EnemyStatusPanel(
          // Another enemy starts with no status opened.
          key: ValueKey(enemy.enemyId),
          i18n: i18n,
          immunities: stats.immunities,
          info: immunity,
        ),
        const SizedBox(height: 14),
        Text(i18n.t('stages.abilities'), style: RdText.small),
        const SizedBox(height: 6),
        EnemyAbilityList(i18n: i18n, lines: lines, terms: terms),
        if (linked.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(i18n.t('enemies.section.linked'), style: RdText.small),
          const SizedBox(height: 6),
          EnemyLinkedEnemies(
            i18n: i18n,
            enemies: linked,
            onOpen: (linked) => context.push(enemyPath(linked.enemyId)),
          ),
        ],
        if (EnemyParameterTable.hasContent(stats)) ...[
          const SizedBox(height: 12),
          EnemyParameterTable(i18n: i18n, stats: stats),
        ],
        // Only for an enemy the codex has a page for.
        if (codexLink && entry != null && codexOpen) ...[
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: RdButton(
              key: const Key('stage-enemy-open-codex'),
              label: i18n.t('enemies.open'),
              icon: Icons.menu_book_outlined,
              variant: RdButtonVariant.ghost,
              height: 40,
              onPressed: () => context.push(enemyPath(enemy.enemyId)),
            ),
          ),
        ],
      ],
    );
    if (!inset) {
      return body;
    }
    return RdInset(padding: const EdgeInsets.all(16), child: body);
  }
}

/// The table's stats, for the panel the playback opens.
class _Stats extends StatelessWidget {
  const _Stats({required this.i18n, required this.stats});

  final NexusI18n i18n;
  final EnemyStats stats;

  @override
  Widget build(BuildContext context) {
    final values = [
      ('stages.col.hp', formatWholeNumber(stats.maxHp)),
      ('stages.col.atk', formatWholeNumber(stats.atk)),
      ('stages.col.def', formatWholeNumber(stats.def)),
      ('stages.col.res', formatStageWhole(stats.magicResistance)),
      ('stages.col.block', '${stats.blockCnt}'),
      ('stages.col.speed', formatStageDecimal(stats.moveSpeed)),
      ('stages.col.range', formatEnemyRange(i18n, stats)),
    ];
    return Wrap(
      spacing: 18,
      runSpacing: 8,
      children: [
        for (final (key, value) in values) EnemyFact(i18n.t(key), value),
      ],
    );
  }
}

class StageEnemyIcon extends StatelessWidget {
  const StageEnemyIcon({required this.enemy, required this.size, super.key});

  final StageEnemy enemy;
  final double size;

  @override
  Widget build(BuildContext context) {
    return EnemyPortrait(
      enemyId: enemy.enemyId,
      code: enemy.enemyIndex,
      size: size,
    );
  }
}

class StageLevelPill extends StatelessWidget {
  const StageLevelPill({
    required this.i18n,
    required this.levelType,
    super.key,
  });

  final NexusI18n i18n;
  final String levelType;

  @override
  Widget build(BuildContext context) {
    return EnemyRankPill(i18n: i18n, levelType: levelType);
  }
}
