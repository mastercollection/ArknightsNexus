import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/packs/ra_anchor.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../shared/region_snapshot_providers.dart';
import 'ra_anchor_buildings_tab.dart';
import 'ra_anchor_index.dart';
import 'ra_anchor_paths.dart';
import 'ra_anchor_recipes_tab.dart';
import 'ra_anchor_stage_screen.dart';
import 'ra_anchor_widgets.dart';

/// `/tools/ra/anchor/item/:itemId`: an item, where it comes from and what it
/// is good for.
class RaAnchorItemScreen extends ConsumerWidget {
  const RaAnchorItemScreen({required this.itemId, super.key});

  static const routeName = 'ra-anchor-item';

  final String itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return RaAnchorPage(
      title: (index) =>
          index?.item(itemId)?.name ?? i18n.t('ra_anchor.tab.items'),
      backTab: RaAnchorTab.items,
      builder: (context, index) => switch (index.item(itemId)) {
        final item? => _ItemView(index: index, item: item, i18n: i18n),
        null => null,
      },
    );
  }
}

class _ItemView extends StatelessWidget {
  const _ItemView({
    required this.index,
    required this.item,
    required this.i18n,
  });

  final RaAnchorIndex index;
  final RaAnchorItem item;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final id = item.id;
    final chain = index.chainOf(id);
    final sources = _sources(context);
    final uses = _uses(context);
    // The only text of this page that is not the region's own.
    final notice = index.spice(id) == null
        ? null
        : raAnchorSourceNotice(i18n, index.guide);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (notice != null) ...[notice, const SizedBox(height: 12)],
        RaAnchorColumns(
          left: [
            _summary(),
            if (chain.length > 1) _chain(context, chain),
          ],
          right: [
            if (sources.isNotEmpty)
              RaAnchorSection(
                title: i18n.t('ra_anchor.item.sources'),
                child: _stack(sources),
              ),
            if (uses.isNotEmpty)
              RaAnchorSection(
                title: i18n.t('ra_anchor.item.uses'),
                child: _stack(uses),
              ),
          ],
        ),
      ],
    );
  }

  /// Parts with their captions; the first needs no room above it.
  Widget _stack(List<(String, Widget)> parts) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (place, (caption, child)) in parts.indexed) ...[
            if (place > 0) const SizedBox(height: 14),
            Text(
              caption,
              style: RdText.small.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            child,
          ],
        ],
      );

  Widget _summary() {
    final field = index.fieldBuilding(item.id);
    final base = index.baseBuilding(item.id);
    final spice = index.spice(item.id);
    final dish = index.dish(item.id);
    final facts = [
      if (field != null) ...[
        (
          i18n.t('ra_anchor.kind'),
          raAnchorLabel(i18n, 'fieldKind', field.kind),
        ),
        ...raAnchorFieldFacts(i18n, field),
      ],
      if (base != null) ...[
        (i18n.t('ra_anchor.kind'), raAnchorLabel(i18n, 'baseKind', base.kind)),
        if (base.score > 0)
          (i18n.t('ra_anchor.constructScore'), '${base.score}'),
        for (final limit in base.limits)
          (
            i18n.t('ra_anchor.limitAt', {'level': limit.baseLevel}),
            '${limit.count}',
          ),
      ],
      if (spice != null && spice.attribute.isNotEmpty)
        (
          i18n.t('ra_anchor.kind'),
          raAnchorLabel(i18n, 'attribute', spice.attribute),
        ),
      if (dish != null && dish.attributes.isNotEmpty)
        (
          i18n.t('ra_anchor.kind'),
          dish.attributes
              .map((id) => raAnchorLabel(i18n, 'attribute', id))
              .join(', '),
        ),
    ];
    return RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              RaAnchorItemIcon(item: item, size: 64),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.name, style: RdText.mobileTitle),
                    const SizedBox(height: 6),
                    RdPill(label: raAnchorLabel(i18n, 'type', item.type)),
                  ],
                ),
              ),
            ],
          ),
          if (item.usage.isNotEmpty) ...[
            const SizedBox(height: 14),
            RaAnchorText(
              item.usage,
              style: const TextStyle(
                fontSize: 14,
                height: 1.6,
                color: RdColors.text,
              ),
            ),
          ],
          if (spice != null) ...[
            RaAnchorCaption(i18n.t('ra_anchor.item.spice')),
            RaAnchorText(spice.text),
          ],
          if (item.description.isNotEmpty) ...[
            const SizedBox(height: 10),
            RaAnchorText(
              item.description,
              style: const TextStyle(
                fontSize: 13,
                height: 1.6,
                color: RdColors.text3,
              ),
            ),
          ],
          if (facts.isNotEmpty) ...[
            const SizedBox(height: 14),
            RaAnchorFacts(facts: facts),
          ],
        ],
      ),
    );
  }

  Widget _chain(BuildContext context, List<RaAnchorBaseBuilding> chain) {
    return RaAnchorSection(
      title: i18n.t('ra_anchor.item.upgrades'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (place, level) in chain.indexed) ...[
            if (place > 0) const SizedBox(height: 8),
            Material(
              color: level.itemId == item.id
                  ? RdColors.accentSoft
                  : RdColors.surface3,
              borderRadius: BorderRadius.circular(RdRadii.inner),
              child: InkWell(
                borderRadius: BorderRadius.circular(RdRadii.inner),
                onTap: level.itemId == item.id
                    ? null
                    // The levels take each other's place: back leads out.
                    : () => context.replace(raAnchorItemPath(level.itemId)),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 10,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Lv.${level.level}',
                            style: RdText.body
                                .copyWith(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            '${i18n.t('ra_anchor.constructScore')} '
                            '${level.score}',
                            style: RdText.small,
                          ),
                        ],
                      ),
                      if (index.item(level.itemId)?.usage case final usage?
                          when usage.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        RaAnchorText(usage),
                      ],
                      if (level.upgradeTo != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          [
                            i18n.t('ra_anchor.item.toNext'),
                            if (level.upgradeBaseLevel > 0)
                              '${i18n.t('ra_anchor.baseLevel')} '
                                  '${level.upgradeBaseLevel}',
                          ].join(' · '),
                          style: RdText.small,
                        ),
                        const SizedBox(height: 6),
                        RaAnchorAmounts(
                          index: index,
                          amounts: level.upgradeCost,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<(String, Widget)> _sources(BuildContext context) {
    final id = item.id;
    final drops = index.dropsOf(id);
    return [
      if (item.obtain.isNotEmpty)
        (i18n.t('ra_anchor.item.obtain'), RaAnchorText(item.obtain)),
      for (final line in index.processesMaking(id))
        (
          i18n.t('ra_anchor.recipes.processing'),
          RaAnchorProcessLevels(index: index, line: line, i18n: i18n),
        ),
      if (index.blueprintMaking(id) case final blueprint?)
        (
          [
            i18n.t('ra_anchor.item.materials'),
            if (blueprint.count > 1)
              i18n.t('ra_anchor.makes', {'count': blueprint.count}),
            if (blueprint.refundPercent > 0)
              i18n.t(
                'ra_anchor.item.refund',
                {'percent': blueprint.refundPercent},
              ),
          ].join(' · '),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RaAnchorAmounts(index: index, amounts: blueprint.materials),
              const SizedBox(height: 6),
              RaAnchorItemChip(index: index, itemId: blueprint.itemId),
            ],
          ),
        ),
      if (index.dish(id) case final dish?)
        (
          i18n.t('ra_anchor.item.ingredients'),
          RaAnchorAmounts(index: index, amounts: raAnchorIngredients(dish)),
        ),
      if (drops.isNotEmpty)
        (
          i18n.t('ra_anchor.item.drops'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (drop, row) in drops) _DropChip(drop, row, i18n),
            ],
          ),
        ),
      if (index.stagesStartingWith(id) case final stages when stages.isNotEmpty)
        (
          i18n.t('ra_anchor.item.startsIn'),
          _StageChips(stages: stages, i18n: i18n),
        ),
      if (index.stagesOffering(id) case final stages when stages.isNotEmpty)
        (
          i18n.t('ra_anchor.item.offeredIn'),
          _StageChips(stages: stages, i18n: i18n),
        ),
      if (index.stagesOfferingAfterRefresh(id) case final stages
          when stages.isNotEmpty)
        (
          i18n.t('ra_anchor.item.offeredAfterRefresh'),
          _StageChips(stages: stages, i18n: i18n),
        ),
      if (index.tasksGiving(id) case final tasks when tasks.isNotEmpty)
        (
          i18n.t('ra_anchor.item.rewardOf', {'count': tasks.length}),
          _stagesOf(tasks),
        ),
    ];
  }

  List<(String, Widget)> _uses(BuildContext context) {
    final id = item.id;
    (String, Widget) chips(String key, Iterable<String> ids) => (
          i18n.t(key),
          RaAnchorItemWrap(
            index: index,
            i18n: i18n,
            itemIds: {...ids}.toList(),
          ),
        );
    final lines = index.processesTaking(id);
    final made = [
      for (final line in lines)
        if (line.outputId case final output?) output,
    ];
    final prosperity = [
      for (final line in lines)
        if (line.outputId == null) line,
    ];
    final built = [for (final e in index.blueprintsTaking(id)) e.outputId];
    final dishes = [for (final e in index.dishesTaking(id)) e.itemId];
    final upgrades = [
      for (final e in index.upgradesTaking(id))
        index.chainOf(e.itemId).first.itemId,
    ];
    final tasks = index.tasksTaking(id);
    return [
      if (index.blueprint(id) case final blueprint?)
        chips('ra_anchor.item.builds', [blueprint.outputId]),
      if (made.isNotEmpty) chips('ra_anchor.recipes.processing', made),
      for (final line in prosperity)
        (
          i18n.t('ra_anchor.process.prosperity'),
          RaAnchorProcessLevels(index: index, line: line, i18n: i18n),
        ),
      if (built.isNotEmpty) chips('ra_anchor.item.buildsWith', built),
      if (dishes.isNotEmpty) chips('ra_anchor.dishes', dishes),
      if (upgrades.isNotEmpty) chips('ra_anchor.item.upgrades', upgrades),
      if (tasks.isNotEmpty)
        (
          i18n.t('ra_anchor.item.tasks', {'count': tasks.length}),
          _stagesOf(tasks),
        ),
    ];
  }

  /// The stages whose task boards can have one of [tasks], in their order.
  Widget _stagesOf(List<RaAnchorTask> tasks) {
    final ids = {
      for (final task in tasks)
        for (final stage in index.stagesOfTask(task.id)) stage.id,
    };
    return _StageChips(
      stages: [
        for (final stage in index.guide.stages)
          if (ids.contains(stage.id)) stage,
      ],
      i18n: i18n,
    );
  }
}

class _StageChips extends StatelessWidget {
  const _StageChips({required this.stages, required this.i18n});

  final List<RaAnchorStage> stages;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => RaAnchorFoldedWrap(
        i18n: i18n,
        limit: 10,
        children: [
          for (final stage in stages)
            RdChip(
              label: stage.code,
              onPressed: () => context.push(raAnchorStagePath(stage.id)),
            ),
        ],
      );
}

class _DropChip extends ConsumerWidget {
  const _DropChip(this.drop, this.row, this.i18n);

  final RaAnchorDrop drop;
  final RaAnchorDropRow row;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final note = [
      '×${row.count}',
      if (row.chance < 1) raAnchorPercent(row.chance),
    ].join(' · ');
    return switch (drop.source) {
      RaAnchorDropSource.enemy => RaAnchorEnemyChip(drop.sourceId, note: note),
      RaAnchorDropSource.device => RdPill(
          label:
              '${ref.watch(regionReferenceProvider).valueOrNull?.traps[drop.sourceId] ?? drop.sourceId} $note',
          fontSize: 13,
        ),
      RaAnchorDropSource.rank => RdPill(
          label: '${raAnchorLabel(i18n, 'rank', drop.sourceId)} $note',
          fontSize: 13,
        ),
    };
  }
}
