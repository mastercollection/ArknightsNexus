import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/packs/ra_sand.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import 'ra_sand_crafts_tab.dart';
import 'ra_sand_detail_page.dart';
import 'ra_sand_dishes_tab.dart';
import 'ra_sand_links.dart';
import 'ra_sand_providers.dart';
import 'ra_sand_races_tab.dart';
import 'ra_sand_routes.dart';
import 'ra_sand_shop_tab.dart';
import 'ra_sand_widgets.dart';

/// `/tools/ra/sand/items/:itemId`: an item with everything it is made of,
/// used in and come by, each a link to its own page.
class RaSandItemScreen extends ConsumerWidget {
  const RaSandItemScreen({required this.itemId, super.key});

  static const routeName = 'ra-sand-item';

  final String itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return RaSandDetailPage<RaSandCatalogue>(
      i18n: i18n,
      tab: RaSandTab.items,
      data: ref.watch(raSandCatalogueProvider),
      onRetry: () => ref.invalidate(raSandCatalogueOfProvider),
      title: (catalogue) => catalogue.item(itemId)?.name,
      builder: (catalogue) {
        // The page is complete without these two but for their links.
        final links = raSandLinksOf(
          itemId,
          catalogue,
          regions: ref.watch(raSandRegionsProvider).valueOrNull,
          rift: ref.watch(raSandRiftProvider).valueOrNull,
        );
        final chain = catalogue.chainOf(itemId);
        final food = catalogue.food(itemId);
        final material = catalogue.foodMaterial(itemId);
        final item = catalogue.item(itemId)!;
        return [
          _Head(catalogue: catalogue, item: item, i18n: i18n),
          if (chain.isNotEmpty)
            _Making(
              catalogue: catalogue,
              chain: chain,
              itemId: itemId,
              i18n: i18n,
            ),
          if (food != null) ...[
            _Variants(food: food, catalogue: catalogue, i18n: i18n),
            _Recipes(food: food, catalogue: catalogue, i18n: i18n),
          ],
          if (catalogue.races.racerOfItem(itemId) case final racer?)
            _Racer(races: catalogue.races, racer: racer, i18n: i18n),
          if (_Sources.has(links))
            _Sources(catalogue: catalogue, links: links, i18n: i18n),
          if (_Uses.has(links, material))
            _Uses(
              catalogue: catalogue,
              links: links,
              material: material,
              i18n: i18n,
            ),
          if (links.offers.isNotEmpty)
            RaSandSection(
              title: i18n.t('ra_sand.item.price'),
              note: i18n.t('ra_sand.shop.note'),
              children: [
                RaSandPrices(catalogue: catalogue, offers: links.offers),
              ],
            ),
          if (links.buys.isNotEmpty)
            RaSandSection(
              title: i18n.t('ra_sand.item.buys'),
              children: [
                RaSandMoreChips(
                  i18n: i18n,
                  children: [
                    for (final id in {
                      for (final offer in links.buys) offer.itemId,
                    })
                      RaSandItemChip(catalogue: catalogue, itemId: id),
                  ],
                ),
              ],
            ),
          if (itemId == catalogue.drinkItemId)
            _DrinkSources(catalogue: catalogue, i18n: i18n)
          else if (catalogue.drinkPoints[itemId] case final points?)
            _DrinkPoints(catalogue: catalogue, points: points, i18n: i18n),
        ];
      },
    );
  }
}

class _Head extends StatelessWidget {
  const _Head({
    required this.catalogue,
    required this.item,
    required this.i18n,
  });

  final RaSandCatalogue catalogue;
  final RaSandItem item;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final craft = catalogue.craft(item.id);
    return RdCard.tile(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RaSandItemIcon(
            item: item,
            trapId: craft?.trapId ?? '',
            size: context.rdLayout == RdLayout.compact ? 56 : 72,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    RdPill(label: i18n.t('ra_sand.type.${item.type.name}')),
                    if (catalogue.tags[craft?.tag] case final tag?)
                      RdPill(label: tag),
                    if (item.rarity > 0)
                      RdPill(
                        label: i18n.t('ra_sand.item.rarity', {
                          'rarity': item.rarity,
                        }),
                        textColor: raSandRarityColor(item.rarity),
                      ),
                  ],
                ),
                if (item.usage.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  RaSandText(
                    item.usage,
                    style: RaSandText.body.copyWith(
                      fontSize: 14,
                      color: RdColors.text,
                    ),
                  ),
                ],
                RaSandInBattle(
                  item.inBattle,
                  shown: [item.usage],
                  numbersOnly: false,
                ),
                if (item.text.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  RaSandText(item.text, style: RaSandText.story),
                ],
                if (item.obtain.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 3),
                        child: Icon(
                          Icons.place_outlined,
                          size: 15,
                          color: RdColors.accentHover,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(child: RaSandText(item.obtain.trim())),
                    ],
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

/// What a caught slug is worth in a race.
class _Racer extends StatelessWidget {
  const _Racer({required this.races, required this.racer, required this.i18n});

  final RaSandRaces races;
  final RaSandRacer racer;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => RaSandSection(
        title: i18n.t('ra_sand.tab.races'),
        note: i18n.t('ra_sand.race.valuesNote'),
        children: [
          RaSandRaceValues(races: races, racer: racer),
          if (racer.wildId.isNotEmpty)
            RaSandBlock(
              label: i18n.t('ra_sand.race.wild'),
              child: RaSandEnemyChip(
                key: ValueKey('ra-sand-from-${racer.wildId}'),
                enemyId: racer.wildId,
              ),
            ),
          RaSandBlock(
            label: i18n.t('ra_sand.race.racer'),
            child: RaSandEnemyChip(enemyId: racer.id),
          ),
        ],
      );
}

/// How it is made, each level of a building with what the next one takes.
class _Making extends StatelessWidget {
  const _Making({
    required this.catalogue,
    required this.chain,
    required this.itemId,
    required this.i18n,
  });

  final RaSandCatalogue catalogue;
  final List<RaSandCraft> chain;
  final String itemId;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => RaSandSection(
        title: i18n.t(
          chain.length > 1 ? 'ra_sand.craft.chain' : 'ra_sand.craft.title',
        ),
        children: [
          for (final (index, craft) in chain.indexed) ...[
            if (index > 0) const Divider(height: 24, color: RdColors.line),
            _level(context, craft),
          ],
        ],
      );

  Widget _level(BuildContext context, RaSandCraft craft) {
    final own = craft.itemId == itemId;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (chain.length > 1)
          own
              ? Text(
                  catalogue.nameOf(craft.itemId),
                  style: RdText.sectionTitle.copyWith(
                    fontSize: 14,
                    color: RdColors.accentText,
                  ),
                )
              : RaSandLinkChip(
                  key: ValueKey('ra-sand-level-${craft.itemId}'),
                  label: catalogue.nameOf(craft.itemId),
                  onTap: () => context.push(raSandItemPath(craft.itemId)),
                ),
        if (craft.materials.isNotEmpty)
          RaSandBlock(
            label: craft.output > 1
                ? i18n.t('ra_sand.craft.materialsFor', {
                    'count': craft.output,
                  })
                : i18n.t('ra_sand.craft.materials'),
            child: RaSandChips.counts(catalogue, craft.materials),
          ),
        if (craft.upgrade.isNotEmpty)
          RaSandBlock(
            label: i18n.t('ra_sand.craft.upgrade'),
            child: RaSandChips.counts(catalogue, craft.upgrade),
          ),
        const SizedBox(height: 4),
        if (craft.unlock.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 3),
                  child: Icon(
                    Icons.lock_open_outlined,
                    size: 14,
                    color: RdColors.text3,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: RaSandText(
                    craft.unlock,
                    style: RaSandText.body.copyWith(fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ),
        RaSandFacts([
          if (craft.repairCost > 0)
            (
              i18n.t('ra_sand.craft.repair'),
              '${craft.repairCost} ${_goldName()}',
            ),
          if (craft.refund > 0 && craft.kind != RaSandCraftKind.tactical)
            (i18n.t('ra_sand.craft.refund'), '${craft.refund}%'),
        ]),
        if (craft.isHidden)
          Text(i18n.t('ra_sand.craft.hiddenNote'), style: RaSandText.story),
      ],
    );
  }

  String _goldName() => catalogue.alchemy.isEmpty
      ? ''
      : catalogue.nameOf(catalogue.alchemy.first.itemId);
}

/// What the dish does, plain and seasoned.
class _Variants extends StatelessWidget {
  const _Variants({
    required this.food,
    required this.catalogue,
    required this.i18n,
  });

  final RaSandFood food;
  final RaSandCatalogue catalogue;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => RaSandSection(
        title: i18n.t('ra_sand.dish.variants'),
        children: [
          RaSandFacts([
            (i18n.t('ra_sand.dish.lasts'), raSandDays(i18n, food.days)),
            if (food.traits.isNotEmpty)
              (
                i18n.t('ra_sand.dish.traits'),
                [
                  for (final trait in food.traits)
                    i18n.t('ra_sand.trait.${trait.name}'),
                ].join(' · '),
              ),
          ]),
          for (final variant in food.variants) ...[
            const SizedBox(height: 10),
            Text(
              variant.name,
              style: RdText.sectionTitle.copyWith(fontSize: 13.5),
            ),
            const SizedBox(height: 2),
            RaSandText(variant.usage),
            RaSandInBattle(
              variant.inBattle,
              shown: [variant.usage],
              guessed: variant.kind != RaSandVariantKind.plain,
            ),
            if (_seasonings(variant.kind) case final names
                when names.isNotEmpty)
              Text(
                i18n.t('ra_sand.dish.with', {'items': names}),
                style: RdText.small.copyWith(height: 1.45),
              ),
          ],
        ],
      );

  String _seasonings(RaSandVariantKind kind) => [
        if (kind != RaSandVariantKind.plain)
          for (final material in catalogue.foodMaterials)
            if (!material.isMain && material.variant == kind)
              material.effect.isEmpty
                  ? catalogue.nameOf(material.itemId)
                  : '${catalogue.nameOf(material.itemId)} '
                      '(${material.effect})',
      ].join(' · ');
}

/// The combinations that give the dish.
class _Recipes extends StatefulWidget {
  const _Recipes({
    required this.food,
    required this.catalogue,
    required this.i18n,
  });

  final RaSandFood food;
  final RaSandCatalogue catalogue;
  final NexusI18n i18n;

  @override
  State<_Recipes> createState() => _RecipesState();
}

class _RecipesState extends State<_Recipes> {
  static const _first = 10;
  var _all = false;

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final catalogue = widget.catalogue;
    final recipes = widget.food.recipes;
    final ingredients = {for (final recipe in recipes) ...recipe};
    final shown = _all || recipes.length <= _first + 2
        ? recipes
        : recipes.take(_first).toList();
    return RaSandSection(
      title: i18n.t('ra_sand.dish.recipes'),
      count: recipes.isEmpty ? null : recipes.length,
      note: recipes.isEmpty
          ? i18n.t(
              widget.food.itemId == catalogue.failedFoodId
                  ? 'ra_sand.dish.failed'
                  : 'ra_sand.dish.noRecipe',
            )
          : null,
      children: [
        if (ingredients.isNotEmpty) ...[
          RaSandChips.items(catalogue, ingredients),
          const SizedBox(height: 10),
        ],
        for (final recipe in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Text(
              raSandRecipeText(catalogue, recipe),
              style: RaSandText.body.copyWith(color: RdColors.text),
            ),
          ),
        if (shown.length < recipes.length)
          Align(
            alignment: Alignment.centerLeft,
            child: RdChip(
              key: const ValueKey('ra-sand-more-recipes'),
              label: i18n.t('ra_sand.more', {
                'count': recipes.length - shown.length,
              }),
              onPressed: () => setState(() => _all = true),
            ),
          ),
      ],
    );
  }
}

/// Where the item comes from.
class _Sources extends ConsumerWidget {
  const _Sources({
    required this.catalogue,
    required this.links,
    required this.i18n,
  });

  final RaSandCatalogue catalogue;
  final RaSandItemLinks links;
  final NexusI18n i18n;

  static bool has(RaSandItemLinks links) =>
      links.drops.isNotEmpty ||
      links.nodes.isNotEmpty ||
      links.bosses.isNotEmpty ||
      links.caught.isNotEmpty ||
      links.madeBySmelting.isNotEmpty ||
      links.sites.isNotEmpty ||
      links.chanceSites.isNotEmpty ||
      links.riftSteps.isNotEmpty;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = ref.watch(raSandNamesProvider);
    Widget site(RaSandSite site) => RaSandLinkChip(
          key: ValueKey('ra-sand-to-${site.id}'),
          label: site.name,
          onTap: () => context.push(raSandSitePath(site.id)),
        );
    return RaSandSection(
      title: i18n.t('ra_sand.item.sources'),
      children: [
        if (links.drops.isNotEmpty)
          RaSandBlock(
            label: i18n.t('ra_sand.item.drops'),
            child: RaSandChips(
              children: [
                for (final drop in links.drops)
                  RaSandEnemyChip(
                    key: ValueKey('ra-sand-from-${drop.sourceId}'),
                    enemyId: drop.sourceId,
                    trailing: '×${drop.count}',
                  ),
              ],
            ),
          ),
        if (links.nodes.isNotEmpty)
          RaSandBlock(
            label: i18n.t('ra_sand.item.nodes'),
            child: RaSandChips(
              children: [
                for (final node in links.nodes)
                  RaSandLinkChip(
                    label: names.trap(node.sourceId),
                    trailing: '×${node.count}',
                  ),
              ],
            ),
          ),
        if (links.caught.isNotEmpty)
          RaSandBlock(
            label: i18n.t('ra_sand.item.caught'),
            child: RaSandChips(
              children: [
                for (final animal in links.caught)
                  RaSandEnemyChip(enemyId: animal.enemyId),
              ],
            ),
          ),
        if (links.madeBySmelting.isNotEmpty)
          RaSandBlock(
            label: i18n.t('ra_sand.smelting'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final recipe in links.madeBySmelting)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: RaSandAlchemyCard(
                      catalogue: catalogue,
                      recipe: recipe,
                    ),
                  ),
                Text(
                  i18n.t('ra_sand.smeltingNote'),
                  style: RdText.small.copyWith(height: 1.45),
                ),
              ],
            ),
          ),
        if (links.bosses.isNotEmpty)
          RaSandBlock(
            label: i18n.t('ra_sand.item.bosses'),
            child: RaSandMoreChips(
              i18n: i18n,
              first: 8,
              children: [
                for (final boss in links.bosses)
                  if (boss.unitId.startsWith('enemy_'))
                    RaSandEnemyChip(enemyId: boss.unitId)
                  else
                    RaSandLinkChip(label: names.trap(boss.unitId)),
              ],
            ),
          ),
        if (links.sites.isNotEmpty)
          RaSandBlock(
            label: i18n.t('ra_sand.item.sites', {
              'count': links.sites.length,
            }),
            child: RaSandMoreChips(
              i18n: i18n,
              children: [for (final entry in links.sites) site(entry)],
            ),
          ),
        if (links.chanceSites.isNotEmpty)
          RaSandBlock(
            label: i18n.t('ra_sand.item.chanceSites', {
              'count': links.chanceSites.length,
            }),
            child: RaSandMoreChips(
              i18n: i18n,
              first: 6,
              children: [for (final entry in links.chanceSites) site(entry)],
            ),
          ),
        if (links.riftSteps.isNotEmpty)
          RaSandBlock(
            label: i18n.t('ra_sand.item.rift'),
            child: Text(
              [
                for (final (ladder, steps) in links.riftSteps)
                  '${ladder.name} ${steps.map((step) => step.level).join(', ')}',
              ].join('\n'),
              style: RaSandText.body,
            ),
          ),
      ],
    );
  }
}

/// What the item goes into.
class _Uses extends StatelessWidget {
  const _Uses({
    required this.catalogue,
    required this.links,
    required this.material,
    required this.i18n,
  });

  final RaSandCatalogue catalogue;
  final RaSandItemLinks links;
  final RaSandFoodMaterial? material;
  final NexusI18n i18n;

  static bool has(RaSandItemLinks links, RaSandFoodMaterial? material) =>
      material != null ||
      links.crafts.isNotEmpty ||
      links.upgrades.isNotEmpty ||
      links.smelting.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final material = this.material;
    List<Widget> chips(List<(RaSandCraft, int)> entries) => [
          for (final (craft, count) in entries)
            RaSandItemChip(
              catalogue: catalogue,
              itemId: craft.itemId,
              trailing: '×$count',
            ),
        ];
    return RaSandSection(
      title: i18n.t('ra_sand.item.uses'),
      children: [
        if (material != null && !material.isMain)
          RaSandBlock(
            label: i18n.t('ra_sand.item.seasoning'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  raSandSeasoningText(i18n, material),
                  style: RaSandText.body.copyWith(color: RdColors.text),
                ),
                const SizedBox(height: 4),
                Text(
                  i18n.t('ra_sand.dish.seasoningsNote', {
                    'days': catalogue.maxFoodDays,
                  }),
                  style: RdText.small.copyWith(height: 1.45),
                ),
              ],
            ),
          ),
        if (links.dishes.isNotEmpty)
          RaSandBlock(
            label: i18n.t('ra_sand.item.dishes', {
              'count': links.dishes.length,
            }),
            child: RaSandMoreChips(
              i18n: i18n,
              children: [
                for (final food in links.dishes)
                  RaSandItemChip(catalogue: catalogue, itemId: food.itemId),
              ],
            ),
          ),
        if (links.crafts.isNotEmpty)
          RaSandBlock(
            label: i18n.t('ra_sand.item.crafts', {
              'count': links.crafts.length,
            }),
            child: RaSandMoreChips(i18n: i18n, children: chips(links.crafts)),
          ),
        if (links.upgrades.isNotEmpty)
          RaSandBlock(
            label: i18n.t('ra_sand.item.upgrades', {
              'count': links.upgrades.length,
            }),
            child: RaSandMoreChips(i18n: i18n, children: chips(links.upgrades)),
          ),
        if (links.smelting.isNotEmpty)
          RaSandBlock(
            label: i18n.t('ra_sand.smelting'),
            child: RaSandChips(
              children: [
                for (final recipe in links.smelting)
                  RaSandItemChip(
                    catalogue: catalogue,
                    itemId: recipe.itemId,
                    trailing: '×${recipe.ratio}',
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// How much of a drink the item makes.
class _DrinkPoints extends StatelessWidget {
  const _DrinkPoints({
    required this.catalogue,
    required this.points,
    required this.i18n,
  });

  final RaSandCatalogue catalogue;
  final int points;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => RaSandSection(
        title: i18n.t('ra_sand.drink.title'),
        note: i18n.t('ra_sand.drink.note', {'cost': catalogue.drinkCost}),
        children: [
          RaSandChips(
            children: [
              RaSandItemChip(
                catalogue: catalogue,
                itemId: catalogue.drinkItemId,
                trailing: '$points / ${catalogue.drinkCost}',
              ),
            ],
          ),
        ],
      );
}

/// What drinks are made of, the most first.
class _DrinkSources extends StatelessWidget {
  const _DrinkSources({required this.catalogue, required this.i18n});

  final RaSandCatalogue catalogue;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final entries = catalogue.drinkPoints.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return RaSandSection(
      title: i18n.t('ra_sand.drink.title'),
      count: entries.length,
      note: i18n.t('ra_sand.drink.note', {'cost': catalogue.drinkCost}),
      children: [
        RaSandMoreChips(
          i18n: i18n,
          first: 24,
          children: [
            for (final MapEntry(key: id, value: points) in entries)
              RaSandItemChip(
                catalogue: catalogue,
                itemId: id,
                trailing: '$points',
              ),
          ],
        ),
      ],
    );
  }
}
