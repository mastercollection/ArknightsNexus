import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/packs/events.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../enemies/enemies_tool.dart';
import '../enemies/enemy_widgets.dart';
import '../shared/region_async.dart';
import '../tools/tool_registry.dart';
import 'event_enemies.dart';
import 'events_widgets.dart';

/// The enemies of an event's stages, each with the number of stages it is
/// in, opening its page in the enemy codex. The first few, and the rest on
/// request.
class EventEnemiesSection extends ConsumerStatefulWidget {
  const EventEnemiesSection({required this.event, super.key});

  final EventEntry event;

  /// Enemies shown before "show all".
  static const preview = 24;

  /// How many a press adds at most: the co-op events have over 400, and
  /// every tile loads a picture.
  static const step = 200;

  @override
  ConsumerState<EventEnemiesSection> createState() =>
      _EventEnemiesSectionState();
}

class _EventEnemiesSectionState extends ConsumerState<EventEnemiesSection> {
  var _limit = EventEnemiesSection.preview;

  @override
  void didUpdateWidget(EventEnemiesSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.event.id != widget.event.id) {
      _limit = EventEnemiesSection.preview;
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final async = ref.watch(eventEnemiesProvider(widget.event.id)).orLoading;
    final roster = async.valueOrNull;
    return EventSection(
      title: i18n.t('events.detail.enemies'),
      trailing:
          roster == null ? null : RdPill(label: '${roster.enemies.length}'),
      note: roster == null
          ? null
          : [
              i18n.t('events.detail.enemies.note'),
              if (roster.hasAdverse) i18n.t('events.detail.enemies.adverse'),
              if (roster.missingStages > 0)
                i18n.t(
                  'events.detail.enemies.missing',
                  {'count': roster.missingStages},
                ),
              if (roster.variantCount > 0)
                i18n.t(
                  'events.detail.enemies.variants',
                  {'count': roster.variantCount},
                ),
            ].join('\n'),
      child: async.when(
        skipLoadingOnReload: true,
        loading: () => RdToolLoading(i18n: i18n, layout: RdStateLayout.left),
        error: (error, _) => ToolFailureView(
          i18n: i18n,
          error: error,
          layout: RdStateLayout.left,
          onRetry: () => ref.invalidate(eventEnemiesOfProvider),
        ),
        data: (roster) => _grid(roster.enemies, i18n),
      ),
    );
  }

  Widget _grid(List<EventEnemy> enemies, NexusI18n i18n) {
    final linked = ref
        .watch(nexusToolsProvider)
        .any((tool) => tool.id == enemiesTool.id && tool.available);
    final total = enemies.length;
    const preview = EventEnemiesSection.preview;
    final shown = _limit < total ? _limit : total;
    // How many the next press shows.
    final next = shown + EventEnemiesSection.step;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        RdAutoGrid(
          minTileWidth: context.rdLayout == RdLayout.compact ? 148 : 200,
          gap: 8,
          equalHeight: true,
          children: [
            for (final entry in enemies.take(shown))
              _EnemyTile(entry: entry, i18n: i18n, linked: linked),
          ],
        ),
        if (total > preview) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (shown < total)
                RdButton(
                  label: next >= total
                      ? i18n.t('events.detail.missions.all', {'count': total})
                      : i18n.t(
                          'events.detail.enemies.more',
                          {'count': EventEnemiesSection.step},
                        ),
                  variant: RdButtonVariant.ghost,
                  height: 40,
                  onPressed: () => setState(() => _limit = next),
                ),
              if (shown > preview)
                RdButton(
                  label: i18n.t('events.detail.missions.less'),
                  variant: RdButtonVariant.ghost,
                  height: 40,
                  onPressed: () => setState(() => _limit = preview),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _EnemyTile extends StatelessWidget {
  const _EnemyTile({
    required this.entry,
    required this.i18n,
    required this.linked,
  });

  final EventEnemy entry;
  final NexusI18n i18n;
  final bool linked;

  @override
  Widget build(BuildContext context) {
    final enemy = entry.enemy;
    return EventLinkBox(
      target: linked ? enemyPath(enemy.enemyId) : null,
      semanticLabel: i18n.t('events.open', {'name': enemy.name}),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            EnemyPortrait(
              enemyId: enemy.enemyId,
              code: enemy.enemyIndex,
              size: 44,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    enemy.name,
                    // A narrow tile needs the end of a name to tell a variant.
                    maxLines: context.rdLayout == RdLayout.compact ? 3 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.3,
                      color: linked ? RdColors.link : RdColors.text,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (enemy.levelType != 'NORMAL')
                        EnemyRankPill(i18n: i18n, levelType: enemy.levelType),
                      Text(
                        i18n.t(
                          'events.detail.enemies.stages',
                          {'count': entry.stageCount},
                        ),
                        style: RdText.small,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
