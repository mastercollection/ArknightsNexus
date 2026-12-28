import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/enemy_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedLabel;
import '../shared/region_async.dart';
import '../shared/region_snapshot_providers.dart';
import 'enemies_screen.dart';
import 'enemies_tool.dart';
import 'enemy_immunity.dart';
import 'enemy_providers.dart';
import 'enemy_widgets.dart';
import 'sections/enemy_sections.dart';

/// `/tools/enemies/:enemyId`: one enemy. A wide window shows it in the pane
/// next to the list ([EnemiesWorkspace]); a narrower one as its own page.
class EnemyDetailScreen extends ConsumerWidget {
  const EnemyDetailScreen({required this.enemyId, super.key});

  static const routeName = 'enemy-detail';

  final String enemyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (enemiesMasterDetail(context)) {
      return EnemiesWorkspace(selectedId: enemyId);
    }
    final i18n = ref.watch(i18nProvider);
    final codex = ref.watch(enemyCodexProvider).valueOrNull;
    final enemy = codex == null
        ? null
        : codex[enemyId] ?? ref.watch(enemyAheadProvider).valueOrNull?[enemyId];
    return RdToolPage(
      title: enemy?.name ?? i18n.t('enemies.tool.title'),
      backTooltip: i18n.t('kit.back'),
      backFallback: enemiesTool.path,
      child: EnemyDetailView(
        enemyId: enemyId,
        // Pushed like the page itself, so back returns to this enemy.
        onOpenEnemy: (enemy) => context.push(enemyPath(enemy.enemyId)),
        onBackToList: () => toolBack(context, fallback: enemiesTool.path),
      ),
    );
  }
}

/// Everything the archive has on one enemy, of the region or of one ahead: its facts and description, the
/// level picker, and the blocks of [enemySections]. It does not scroll; the
/// page or the pane around it does.
class EnemyDetailView extends ConsumerStatefulWidget {
  const EnemyDetailView({
    required this.enemyId,
    this.onOpenEnemy,
    this.onBackToList,
    super.key,
  });

  final String enemyId;

  /// Opens a linked enemy.
  final ValueChanged<EnemyEntry>? onOpenEnemy;

  /// The way out when the id names no enemy.
  final VoidCallback? onBackToList;

  @override
  ConsumerState<EnemyDetailView> createState() => _EnemyDetailViewState();
}

class _EnemyDetailViewState extends ConsumerState<EnemyDetailView> {
  /// The level shown; 0 is the base one.
  int _level = 0;

  @override
  void didUpdateWidget(EnemyDetailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enemyId != widget.enemyId) {
      _level = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final codexState = ref.watch(enemyCodexProvider).orLoading;
    if (codexState.hasError && !codexState.hasValue) {
      return ToolFailureView(
        i18n: i18n,
        error: codexState.error!,
        onRetry: () => ref.invalidate(regionSnapshotOfProvider),
      );
    }
    if (!codexState.hasValue) {
      return RdToolLoading(i18n: i18n);
    }
    final codex = codexState.value;
    if (codex == null) {
      return EnemyNoData(i18n: i18n);
    }
    final own = codex[widget.enemyId];
    // Asked only for an id the region does not know.
    final aheadState =
        own == null ? ref.watch(enemyAheadProvider).orLoading : null;
    if (aheadState != null && !aheadState.hasValue) {
      return aheadState.hasError
          ? ToolFailureView(
              i18n: i18n,
              error: aheadState.error!,
              onRetry: () => retryEnemiesAhead(ref),
            )
          : RdToolLoading(i18n: i18n);
    }
    final ahead = aheadState?.value;
    final enemy = own ?? ahead?[widget.enemyId];
    if (enemy == null) {
      final onBackToList = widget.onBackToList;
      return RdStatePanel(
        kind: RdStateKind.empty,
        title: i18n.t('enemies.notFound'),
        message: i18n.t('common.missing.message'),
        action: onBackToList == null
            ? null
            : RdButton(
                label: i18n.t('enemies.backToList'),
                variant: RdButtonVariant.tonal,
                onPressed: onBackToList,
              ),
      );
    }

    final levels = enemyLevels(enemy);
    final level = levels.contains(_level) ? _level : 0;
    final base = enemyBaseStats(enemy);
    final data = EnemySectionData(
      i18n: i18n,
      codex: codex,
      enemy: enemy,
      level: level,
      stats: enemy.levels[level] ?? base,
      base: base,
      terms: ahead == null
          ? ref.watch(enemyTermsProvider).valueOrNull ?? const {}
          : ref.watch(enemyAheadTermsProvider),
      immunity: ref.watch(enemyImmunityInfoProvider).valueOrNull ??
          const StageImmunityInfo(),
      onOpenEnemy: widget.onOpenEnemy,
      ahead: ahead,
    );
    final blocks = <Widget>[];
    for (final section in enemySections) {
      final content = section.build(context, data);
      if (content != null) {
        blocks.add(
          EnemySectionCard(
            key: Key('enemy-section-${section.id}'),
            title: i18n.t(section.titleKey),
            child: content,
          ),
        );
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Header(
          i18n: i18n,
          codex: codex,
          enemy: enemy,
          stats: data.stats,
          unreleasedSource: ahead?.sourceOf(enemy.enemyId),
        ),
        if (levels.length > 1) ...[
          const SizedBox(height: 12),
          RdSegmented<int>(
            semanticLabel: i18n.t('enemies.level.label'),
            selected: level,
            onChanged: (next) => setState(() => _level = next),
            segments: [
              for (final value in levels)
                RdSegment(
                  value,
                  enemyLevelLabel(i18n, value),
                  key: Key('enemy-level-$value'),
                ),
            ],
          ),
        ],
        for (final block in blocks) ...[
          const SizedBox(height: 12),
          block,
        ],
      ],
    );
  }
}

/// "Base" for level 0, "Reinforced 1" above it.
String enemyLevelLabel(NexusI18n i18n, int level) => level == 0
    ? i18n.t('enemies.level.base')
    : i18n.t('enemies.level.reinforced', {'level': level});

/// Portrait, name, code, rank, the facts the archive leads with and the
/// description.
class _Header extends StatelessWidget {
  const _Header({
    required this.i18n,
    required this.codex,
    required this.enemy,
    required this.stats,
    required this.unreleasedSource,
  });

  final NexusI18n i18n;
  final EnemyCodex codex;
  final EnemyEntry enemy;
  final EnemyStats stats;

  /// The region [enemy] comes from when the selected one does not have it.
  final String? unreleasedSource;

  @override
  Widget build(BuildContext context) {
    final code = enemy.enemyIndex;
    final description = enemy.description;
    final races = enemyRaceNames(codex, stats);
    final facts = [
      if (races.isNotEmpty) (i18n.t('enemies.facet.race'), races.join(' · ')),
      (
        i18n.t('enemies.facet.attack'),
        i18n.t('enemies.attack.${stats.applyWay}'),
      ),
      (i18n.t('stages.col.motion'), i18n.t('stages.motion.${stats.motion}')),
      (
        i18n.t('stages.damage'),
        enemy.damageType.isEmpty
            ? '-'
            : enemy.damageType
                .map((type) => i18n.t('stages.damage.$type'))
                .join(' · '),
      ),
    ];
    return RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              EnemyPortrait(enemyId: enemy.enemyId, code: code, size: 72),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        enemy.name,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: RdColors.text,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (code != null) RdPill(label: code),
                        EnemyRankPill(i18n: i18n, levelType: enemy.levelType),
                        if (enemy.notCounted)
                          RdPill(
                            key: const Key('enemy-not-counted'),
                            label: i18n.t('enemies.notCounted'),
                          ),
                        if (unreleasedSource case final source?)
                          UnreleasedBadge(label: unreleasedLabel(i18n, source)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 22,
            runSpacing: 10,
            children: [
              for (final (label, value) in facts) EnemyFact(label, value),
            ],
          ),
          if (description != null && description.trim().isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              plainEnemyText(description),
              style: RdText.secondary.copyWith(fontSize: 13, height: 1.55),
            ),
          ],
          if (enemy.notCounted) ...[
            const SizedBox(height: 12),
            RdNotice(text: i18n.t('enemies.notCounted.note')),
          ],
          if (enemy.invisibleDetail || !isArchiveEnemy(enemy)) ...[
            const SizedBox(height: 12),
            RdNotice(
              text: i18n.t(
                isArchiveEnemy(enemy)
                    ? 'enemies.note.invisible'
                    : 'enemies.note.unlisted',
              ),
            ),
          ],
        ],
      ),
    );
  }
}
