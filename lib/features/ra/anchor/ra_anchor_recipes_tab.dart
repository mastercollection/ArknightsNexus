import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/packs/ra_anchor.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import 'ra_anchor_index.dart';
import 'ra_anchor_items_tab.dart';
import 'ra_anchor_paths.dart';
import 'ra_anchor_providers.dart';
import 'ra_anchor_widgets.dart';

/// What is made from what: processing lines, blueprints and dishes.
class RaAnchorRecipesTab extends ConsumerWidget {
  const RaAnchorRecipesTab({required this.index, super.key});

  final RaAnchorIndex index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final query = ref.watch(raAnchorQueryProvider);
    final guide = index.guide;
    final lines = index.search(guide.processes, query);
    final goods = [
      for (final line in lines)
        if (line.outputId != null) line,
    ];
    final prosperity = [
      for (final line in lines)
        if (line.outputId == null) line,
    ];
    final blueprints = index.search(guide.blueprints, query);
    final dishes = index.search(guide.dishes, query);
    final spices = index.search(guide.spices, query);
    return RaAnchorSections(
      tab: RaAnchorTab.recipes,
      sections: [
        RaAnchorSectionView(
          id: 'processing',
          title: i18n.t('ra_anchor.recipes.processing'),
          count: lines.length,
          builder: () => RaAnchorList(
            name: 'processing',
            i18n: i18n,
            groups: [
              RaAnchorGroup(
                title: i18n.t('ra_anchor.process.goods'),
                count: goods.length,
                minTileWidth: 360,
                builder: (place) => _ProcessCard(index, goods[place], i18n),
              ),
              RaAnchorGroup(
                title: i18n.t('ra_anchor.process.prosperity'),
                note: i18n.t('ra_anchor.process.prosperityNote'),
                count: prosperity.length,
                minTileWidth: 360,
                builder: (place) =>
                    _ProcessCard(index, prosperity[place], i18n),
              ),
            ],
          ),
        ),
        RaAnchorSectionView(
          id: 'blueprints',
          title: i18n.t('ra_anchor.recipes.blueprints'),
          count: blueprints.length,
          builder: () => RaAnchorList(
            name: 'blueprints',
            i18n: i18n,
            groups: [
              RaAnchorGroup(
                count: blueprints.length,
                builder: (place) =>
                    _BlueprintCard(index, blueprints[place], i18n),
              ),
            ],
          ),
        ),
        RaAnchorSectionView(
          id: 'cooking',
          title: i18n.t('ra_anchor.recipes.cooking'),
          count: dishes.length + spices.length,
          builder: () => RaAnchorList(
            name: 'cooking',
            i18n: i18n,
            leading: [
              if (spices.isNotEmpty)
                if (raAnchorSourceNotice(i18n, guide) case final notice?)
                  notice,
            ],
            groups: [
              RaAnchorGroup(
                title: i18n.t('ra_anchor.spices'),
                note: i18n.t('ra_anchor.spicesNote'),
                count: spices.length,
                minTileWidth: 240,
                builder: (place) => _SpiceCard(index, spices[place], i18n),
              ),
              RaAnchorGroup(
                title: i18n.t('ra_anchor.dishes'),
                count: dishes.length,
                builder: (place) => _DishCard(index, dishes[place]),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProcessCard extends StatelessWidget {
  const _ProcessCard(this.index, this.line, this.i18n);

  final RaAnchorIndex index;
  final RaAnchorProcess line;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final outputId = line.outputId;
    final item = index.item(outputId ?? '');
    return RaAnchorTapCard(
      key: ValueKey('ra-anchor-process-${line.id}'),
      onTap:
          outputId == null ? null : () => openRaAnchorItem(context, outputId),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (outputId == null)
                const SizedBox(
                  width: 40,
                  height: 40,
                  child: Icon(Icons.trending_up, color: RdColors.text3),
                )
              else
                RaAnchorItemIcon(item: item, size: 40),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  outputId == null
                      ? i18n.t('ra_anchor.prosperity')
                      : index.nameOf(outputId),
                  style: RdText.body.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          RaAnchorProcessLevels(index: index, line: line, i18n: i18n),
        ],
      ),
    );
  }
}

/// The levels of a line: what goes in and what comes out.
class RaAnchorProcessLevels extends StatelessWidget {
  const RaAnchorProcessLevels({
    required this.index,
    required this.line,
    required this.i18n,
    super.key,
  });

  final RaAnchorIndex index;
  final RaAnchorProcess line;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (place, level) in line.levels.indexed) ...[
          if (place > 0) const SizedBox(height: 6),
          Row(
            children: [
              SizedBox(
                width: 34,
                child: Text(
                  'Lv.${level.level}',
                  style: RdText.small.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              Expanded(
                child: RaAnchorAmounts(index: index, amounts: level.materials),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child:
                    Icon(Icons.arrow_forward, size: 14, color: RdColors.text3),
              ),
              Text(
                line.outputId == null
                    ? '+${level.prosperity}'
                    : '×${level.count}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: RdColors.accentText,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _BlueprintCard extends StatelessWidget {
  const _BlueprintCard(this.index, this.blueprint, this.i18n);

  final RaAnchorIndex index;
  final RaAnchorBlueprint blueprint;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final output = index.item(blueprint.outputId);
    final materials =
        RaAnchorAmounts(index: index, amounts: blueprint.materials);
    if (output == null) {
      return RdCard.tile(child: materials);
    }
    return RaAnchorItemCard(
      item: output,
      extra: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          materials,
          if (blueprint.count > 1) ...[
            const SizedBox(height: 6),
            Text(
              i18n.t('ra_anchor.makes', {'count': blueprint.count}),
              style: RdText.small,
            ),
          ],
        ],
      ),
    );
  }
}

class _DishCard extends StatelessWidget {
  const _DishCard(this.index, this.dish);

  final RaAnchorIndex index;
  final RaAnchorDish dish;

  @override
  Widget build(BuildContext context) {
    final ingredients = RaAnchorAmounts(
      index: index,
      amounts: raAnchorIngredients(dish),
    );
    final item = index.item(dish.itemId);
    return item == null
        ? RdCard.tile(child: ingredients)
        : RaAnchorItemCard(item: item, extra: ingredients);
  }
}

/// The ingredients of [dish], each once with how often it is needed.
List<RaAnchorAmount> raAnchorIngredients(RaAnchorDish dish) {
  final counts = <String, int>{};
  for (final id in dish.ingredients) {
    counts[id] = (counts[id] ?? 0) + 1;
  }
  return [
    for (final MapEntry(:key, :value) in counts.entries)
      RaAnchorAmount(key, value),
  ];
}

class _SpiceCard extends StatelessWidget {
  const _SpiceCard(this.index, this.spice, this.i18n);

  final RaAnchorIndex index;
  final RaAnchorSpice spice;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => RaAnchorTapCard(
        onTap: () => openRaAnchorItem(context, spice.itemId),
        child: Row(
          children: [
            RaAnchorItemIcon(item: index.item(spice.itemId), size: 40),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    index.nameOf(spice.itemId),
                    style: RdText.body.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(spice.text, style: RdText.small),
                ],
              ),
            ),
          ],
        ),
      );
}
