import 'package:flutter/foundation.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/packs/ra_anchor.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../enemies/enemies_tool.dart';
import '../../enemies/enemy_providers.dart';
import '../../enemies/enemy_widgets.dart';
import '../../shared/number_format.dart';
import '../../shared/region_async.dart';
import 'ra_anchor_events_tab.dart';
import 'ra_anchor_index.dart';
import 'ra_anchor_map_screen.dart';
import 'ra_anchor_paths.dart';
import 'ra_anchor_providers.dart';
import 'ra_anchor_shops_tab.dart';
import 'ra_anchor_widgets.dart';

/// `/tools/ra/anchor/stage/:stageId`: a scenario or a frontier stage.
class RaAnchorStageScreen extends ConsumerWidget {
  const RaAnchorStageScreen({required this.stageId, super.key});

  static const routeName = 'ra-anchor-stage';

  final String stageId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return RaAnchorPage(
      title: (index) => switch (index?.stage(stageId)) {
        final stage? => '${stage.code} ${stage.name}',
        null => i18n.t('ra_anchor.tab.stages'),
      },
      backTab: RaAnchorTab.stages,
      builder: (context, index) => switch (index.stage(stageId)) {
        final stage? => _StageView(index: index, stage: stage, i18n: i18n),
        null => null,
      },
    );
  }
}

class _StageView extends StatelessWidget {
  const _StageView({
    required this.index,
    required this.stage,
    required this.i18n,
  });

  final RaAnchorIndex index;
  final RaAnchorStage stage;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final notice = raAnchorSourceNotice(i18n, index.guide);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (notice != null) ...[notice, const SizedBox(height: 12)],
        RaAnchorColumns(
          left: [
            _overview(context),
            if (index.mapsOf(stage).isNotEmpty) _maps(context),
            _Enemies(stage: stage, i18n: i18n),
          ],
          right: [
            _targets(),
            _rewards(),
            if (stage.startItems.isNotEmpty)
              RaAnchorSection(
                title: i18n.t('ra_anchor.stage.start'),
                child: RaAnchorAmounts(index: index, amounts: stage.startItems),
              ),
            if (index.shopsOf(stage.id) case final shops when shops.isNotEmpty)
              _shops(context, shops),
            if (stage.taskSlots.isNotEmpty) _tasks(),
          ],
        ),
      ],
    );
  }

  Widget _overview(BuildContext context) {
    final previous = index.stage(stage.previousId ?? '');
    return RaAnchorSection(
      title: i18n.t('ra_anchor.stage.overview'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RaAnchorText(stage.text),
          const SizedBox(height: 12),
          RaAnchorFacts(
            facts: [
              (i18n.t('ra_anchor.stage.length'), '${stage.days}'),
              if (stage.daySeconds > 0)
                (
                  i18n.t('ra_anchor.stage.dayTime'),
                  i18n.secondsValue(stage.daySeconds),
                ),
              (i18n.t('ra_anchor.stage.squad'), '${stage.squadMax}'),
              (
                i18n.t('ra_anchor.stage.recruits'),
                '${stage.firstRecruits} + ${stage.dailyRecruits}',
              ),
              if (stage.isFrontier)
                (
                  i18n.t('ra_anchor.stage.difficulty'),
                  'Lv.0–${stage.maxDifficulty}',
                ),
            ],
          ),
          if (stage.goal.isNotEmpty) ...[
            RaAnchorCaption(i18n.t('ra_anchor.stage.firstDay')),
            RaAnchorText(stage.goal),
          ],
          if (previous != null) ...[
            RaAnchorCaption(i18n.t('ra_anchor.stage.previous')),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: RdChip(
                label: '${previous.code} ${previous.name}',
                onPressed: () => context.push(raAnchorStagePath(previous.id)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _maps(BuildContext context) {
    final maps = index.mapsOf(stage);
    if (stage.isFrontier) {
      return RaAnchorSection(
        title: i18n.t('ra_anchor.stage.maps'),
        note: i18n.t(
          index.hasInferredMaps(stage)
              ? 'ra_anchor.stage.poolInferred'
              : 'ra_anchor.stage.pool',
          {'count': maps.length},
        ),
        child: RaAnchorFoldedWrap(
          i18n: i18n,
          limit: 12,
          children: [
            for (final mapId in maps)
              RdChip(
                key: ValueKey('ra-anchor-map-$mapId'),
                label: raAnchorMapName(i18n, index, mapId, stage.id),
                onPressed: () => context.push(
                  raAnchorMapPath(mapId, stageId: stage.id),
                ),
              ),
          ],
        ),
      );
    }
    return RaAnchorSection(
      title: i18n.t('ra_anchor.stage.maps'),
      note: i18n.t('ra_anchor.stage.gridNote'),
      child: _MapGrid(index: index, stage: stage, i18n: i18n),
    );
  }

  Widget _targets() {
    return RaAnchorSection(
      title: i18n.t('ra_anchor.stage.targets'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RaAnchorFacts(
            facts: [
              for (final (day, target) in stage.dayTargets.indexed)
                (
                  i18n.t('ra_anchor.stage.dayNumber', {'day': day + 1}),
                  '$target',
                ),
            ],
          ),
          if (stage.milestones.isNotEmpty) ...[
            RaAnchorCaption(i18n.t('ra_anchor.stage.milestones')),
            for (final (place, milestone) in stage.milestones.indexed) ...[
              if (place > 0) const SizedBox(height: 8),
              _milestone(milestone),
            ],
          ],
        ],
      ),
    );
  }

  Widget _milestone(RaAnchorMilestone milestone) {
    final pools = index.guide.blueprintPools;
    final offered = pools[milestone.poolId] ?? const [];
    // Null without a refresh; the pool may be the same one.
    final refreshed = pools[milestone.refreshPoolId];
    return RdInset(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            i18n.t(
              milestone.target == 0
                  ? 'ra_anchor.stage.milestoneStart'
                  : 'ra_anchor.stage.milestone',
              {'score': milestone.target, 'count': milestone.choices},
            ),
            style: RdText.caption,
          ),
          const SizedBox(height: 8),
          RaAnchorItemWrap(
            index: index,
            i18n: i18n,
            limit: 4,
            itemIds: offered,
          ),
          if (refreshed != null)
            if (setEquals(refreshed.toSet(), offered.toSet())) ...[
              const SizedBox(height: 8),
              Text(i18n.t('ra_anchor.stage.refresh'), style: RdText.small),
            ] else ...[
              RaAnchorCaption(
                i18n.t(
                  'ra_anchor.stage.refreshPool',
                  {'count': refreshed.length},
                ),
              ),
              RaAnchorItemWrap(
                index: index,
                i18n: i18n,
                limit: 4,
                itemIds: refreshed,
              ),
            ],
        ],
      ),
    );
  }

  Widget _rewards() {
    Widget factors(List<RaAnchorFactor> factors) => Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final factor in factors)
              RaAnchorItemChip(
                index: index,
                itemId: factor.itemId,
                note: '×${formatPlanNumber(factor.factor)}',
              ),
          ],
        );
    return RaAnchorSection(
      title: i18n.t('ra_anchor.rewards'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (stage.firstRewards.isNotEmpty) ...[
            RaAnchorCaption(i18n.t('ra_anchor.stage.first'), first: true),
            RaAnchorAmounts(index: index, amounts: stage.firstRewards),
          ],
          if (stage.factors.isNotEmpty) ...[
            RaAnchorCaption(
              i18n.t('ra_anchor.stage.factors'),
              first: stage.firstRewards.isEmpty,
            ),
            factors(stage.factors),
          ],
          if (stage.hardFactors.isNotEmpty) ...[
            RaAnchorCaption(i18n.t('ra_anchor.stage.hardFactors')),
            factors(stage.hardFactors),
          ],
          if (stage.factors.isNotEmpty || stage.hardFactors.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              i18n.t('ra_anchor.stage.factorNote'),
              style: RdText.small.copyWith(height: 1.45),
            ),
          ],
        ],
      ),
    );
  }

  Widget _shops(
    BuildContext context,
    List<(RaAnchorShop, RaAnchorShopStage)> shops,
  ) =>
      RaAnchorSection(
        title: i18n.t('ra_anchor.tab.shops'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (place, (shop, shown)) in shops.indexed) ...[
              if (place > 0) const SizedBox(height: 8),
              RaAnchorTapCard(
                key: ValueKey('ra-anchor-shop-${shop.id}'),
                onTap: () => context.push(raAnchorShopPath(shop.id)),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            raAnchorLabel(i18n, 'shopKind', shop.kind),
                            style: RdText.body
                                .copyWith(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            raAnchorShopShown(i18n, shop, shown),
                            style: RdText.small,
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right,
                      size: 20,
                      color: RdColors.text3,
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      );

  Widget _tasks() {
    final open = stage.taskSlots.where((slot) => slot.tasks.isEmpty).length;
    final fixed = {for (final slot in stage.taskSlots) ...slot.tasks};
    final drawn = [
      for (final id in stage.taskPool)
        if (!fixed.contains(id))
          if (index.task(id) case final task?) task,
    ];
    return RaAnchorSection(
      title: i18n.t('ra_anchor.events.tasks'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final slot in stage.taskSlots)
            for (final id in slot.tasks)
              if (index.task(id) case final task?) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    i18n.t('ra_anchor.stage.taskDay', {'day': slot.day}),
                    style: RdText.small,
                  ),
                ),
                RaAnchorTaskCard(
                  task: task,
                  index: index,
                  i18n: i18n,
                  showStages: false,
                ),
                const SizedBox(height: 10),
              ],
          if (drawn.isNotEmpty && open > 0)
            _DrawnTasks(
              title: i18n.t(
                'ra_anchor.stage.taskPool',
                {'slots': open, 'count': drawn.length},
              ),
              tasks: drawn,
              index: index,
              i18n: i18n,
            ),
        ],
      ),
    );
  }
}

/// The tasks a stage draws from: up to a hundred, so a few at a time.
class _DrawnTasks extends StatefulWidget {
  const _DrawnTasks({
    required this.title,
    required this.tasks,
    required this.index,
    required this.i18n,
  });

  final String title;
  final List<RaAnchorTask> tasks;
  final RaAnchorIndex index;
  final NexusI18n i18n;

  @override
  State<_DrawnTasks> createState() => _DrawnTasksState();
}

class _DrawnTasksState extends State<_DrawnTasks> {
  static const _page = 10;
  var _shown = 3;

  @override
  Widget build(BuildContext context) {
    final left = widget.tasks.length - _shown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.title, style: RdText.small),
        const SizedBox(height: 6),
        for (final task in widget.tasks.take(_shown)) ...[
          RaAnchorTaskCard(
            task: task,
            index: widget.index,
            i18n: widget.i18n,
            showStages: false,
          ),
          const SizedBox(height: 10),
        ],
        if (left > 0)
          RdButton(
            key: const ValueKey('ra-anchor-more-tasks'),
            label: widget.i18n.t('ra_anchor.more', {'count': left}),
            icon: Icons.expand_more,
            onPressed: () => setState(() => _shown += _page),
          ),
      ],
    );
  }
}

/// The maps of a scenario where they lie. The table has only their order; the
/// edges of neighbouring maps fit each other when it is read in rows of three
/// from the top left, which no text of the game confirms.
class _MapGrid extends StatelessWidget {
  const _MapGrid({
    required this.index,
    required this.stage,
    required this.i18n,
  });

  final RaAnchorIndex index;
  final RaAnchorStage stage;
  final NexusI18n i18n;

  static const _columns = 3;

  /// Room for two lines of the user's text size.
  static double _cellHeight(BuildContext context) =>
      math.max(68, 8 + MediaQuery.textScalerOf(context).scale(36));

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          children: [
            for (var row = 0; row * _columns < stage.grid.length; row++) ...[
              if (row > 0) const SizedBox(height: 6),
              Row(
                children: [
                  for (var column = 0; column < _columns; column++) ...[
                    if (column > 0) const SizedBox(width: 6),
                    Expanded(
                      child: _cell(context, row * _columns + column),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _cell(BuildContext context, int place) {
    final mapId = stage.grid.elementAtOrNull(place) ?? '';
    if (mapId.isEmpty) {
      return Container(
        height: _cellHeight(context),
        decoration: BoxDecoration(
          color: RdColors.soft2,
          borderRadius: BorderRadius.circular(RdRadii.control),
        ),
      );
    }
    final start = stage.startCells.contains(place);
    return Semantics(
      button: true,
      child: Material(
        key: ValueKey('ra-anchor-map-$mapId'),
        color: start ? RdColors.accentSoft : RdColors.surface3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RdRadii.control),
          side: BorderSide(
            color: start ? RdColors.accentLine : RdColors.border,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(RdRadii.control),
          onTap: () => context.push(raAnchorMapPath(mapId, stageId: stage.id)),
          child: SizedBox(
            height: _cellHeight(context),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  raAnchorMapName(i18n, index, mapId, stage.id),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: RdText.body.copyWith(fontWeight: FontWeight.w600),
                ),
                if (start)
                  Text(
                    i18n.t('ra_anchor.stage.startMap'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: RdText.small.copyWith(color: RdColors.accentText),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The enemies of a stage with their names in the region's language.
class _Enemies extends ConsumerWidget {
  const _Enemies({required this.stage, required this.i18n});

  final RaAnchorStage stage;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enemies = ref.watch(raAnchorEnemiesProvider(stage.id)).orLoading;
    return RaAnchorSection(
      title: i18n.t('ra_anchor.stage.enemies'),
      note: i18n.t(
        stage.isFrontier
            ? 'ra_anchor.stage.enemiesListed'
            : 'ra_anchor.stage.enemiesOfMaps',
      ),
      child: enemies.when(
        skipLoadingOnReload: true,
        loading: () => RdToolLoading(i18n: i18n, layout: RdStateLayout.inline),
        error: (error, _) => ToolFailureView(
          i18n: i18n,
          error: error,
          layout: RdStateLayout.inline,
          onRetry: () => ref.invalidate(raAnchorEnemiesOfProvider),
        ),
        data: (ids) => ids.isEmpty
            ? Text(i18n.t('ra_anchor.stage.noEnemies'), style: RdText.small)
            : RaAnchorFoldedWrap(
                i18n: i18n,
                limit: 12,
                children: [for (final id in ids) RaAnchorEnemyChip(id)],
              ),
      ),
    );
  }
}

/// An enemy that opens its page of the archive.
class RaAnchorEnemyChip extends ConsumerWidget {
  const RaAnchorEnemyChip(this.enemyId, {this.note, super.key});

  final String enemyId;
  final String? note;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enemy = ref.watch(enemyCodexProvider).valueOrNull?[enemyId];
    final note = this.note;
    return Semantics(
      button: enemy != null,
      child: Material(
        color: RdColors.surface3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RdRadii.chip),
          side: const BorderSide(color: RdColors.border),
        ),
        child: InkWell(
          key: ValueKey('ra-anchor-enemy-$enemyId'),
          borderRadius: BorderRadius.circular(RdRadii.chip),
          onTap: enemy == null ? null : () => context.push(enemyPath(enemyId)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(5, 5, 10, 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                EnemyPortrait(
                  enemyId: enemyId,
                  size: 32,
                  code: enemy?.enemyIndex,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    enemy?.name ?? enemyId,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.3,
                      color: RdColors.text,
                    ),
                  ),
                ),
                if (note != null) ...[
                  const SizedBox(width: 6),
                  Text(
                    note,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: RdColors.text2,
                    ),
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
