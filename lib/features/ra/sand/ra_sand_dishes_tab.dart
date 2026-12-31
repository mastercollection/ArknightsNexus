import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/packs/ra_sand.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../ra_browse.dart';
import 'ra_sand_links.dart';
import 'ra_sand_providers.dart';
import 'ra_sand_routes.dart';
import 'ra_sand_widgets.dart';

/// How many main ingredients a dish takes.
const _potSize = 3;

/// The dishes, with a pot that says what a combination gives.
class RaSandDishesTab extends ConsumerWidget {
  const RaSandDishesTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final search = ref.watch(raSandSearchProvider)!;
    final catalogue = search.catalogue;
    final traits = ref.watch(raSandFoodTraitsProvider);
    final pot = ref.watch(raSandPotProvider);
    final found = [
      for (final food in search.dishes())
        if (pot.isEmpty || raSandRecipesWith(food, pot).isNotEmpty) food,
    ];
    final shown = [
      for (final food in found)
        if (traits.isEmpty || food.traits.any(traits.contains)) food,
    ];
    final seasonings = [
      for (final material in catalogue.foodMaterials)
        if (!material.isMain) material,
    ];
    return RaSandTabBody(
      filters: [
        RaChipBar<RaSandFoodTrait>(
          name: 'sand-trait',
          selected: traits,
          onChanged: (traits) =>
              ref.read(raSandFoodTraitsProvider.notifier).state = traits,
          options: [
            for (final trait in RaSandFoodTrait.values)
              (
                value: trait,
                label: i18n.t('ra_sand.trait.${trait.name}'),
                count:
                    found.where((food) => food.traits.contains(trait)).length,
              ),
          ],
        ),
      ],
      child: RaSandList(
        name: 'dishes',
        groups: [
          RaSandGroup.single(_Pot(catalogue: catalogue, i18n: i18n)),
          if (shown.isEmpty)
            RaSandGroup.single(RaSandNothing(i18n: i18n))
          else
            RaSandGroup(
              header: RaSandHeader(
                title: i18n.t('ra_sand.tab.dishes'),
                count: shown.length,
              ),
              count: shown.length,
              builder: (context, index) => _DishCard(
                catalogue: catalogue,
                food: shown[index],
                pot: pot,
                i18n: i18n,
              ),
            ),
          if (search.isEmpty && seasonings.isNotEmpty)
            RaSandGroup(
              minWidth: 260,
              header: RaSandHeader(
                title: i18n.t('ra_sand.dish.seasonings'),
                count: seasonings.length,
                note: i18n.t('ra_sand.dish.seasoningsNote', {
                  'days': catalogue.maxFoodDays,
                }),
              ),
              count: seasonings.length,
              builder: (context, index) => _SeasoningCard(
                catalogue: catalogue,
                material: seasonings[index],
                i18n: i18n,
              ),
            ),
        ],
      ),
    );
  }
}

/// Picks up to three ingredients: the list below shows what can still come
/// of them, and three name the dish.
class _Pot extends ConsumerWidget {
  const _Pot({required this.catalogue, required this.i18n});

  final RaSandCatalogue catalogue;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pot = ref.watch(raSandPotProvider);
    void set(List<String> next) =>
        ref.read(raSandPotProvider.notifier).state = next;
    final full = pot.length == _potSize;
    final dish = full
        ? catalogue.foods
            .where((food) => raSandRecipesWith(food, pot).isNotEmpty)
            .firstOrNull
        : null;
    return RdCard.tile(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: RdHeading(i18n.t('ra_sand.pot.title'))),
              if (pot.isNotEmpty)
                RdIconButton(
                  key: const ValueKey('ra-sand-pot-clear'),
                  icon: Icons.refresh,
                  tooltip: i18n.t('ra_sand.pot.clear'),
                  onPressed: () => set(const []),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            i18n.t('ra_sand.pot.note'),
            style: RdText.small.copyWith(height: 1.45),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final material in catalogue.foodMaterials)
                if (material.isMain)
                  RdChip(
                    key: ValueKey('ra-sand-pot-${material.itemId}'),
                    label: _label(material.itemId, pot),
                    selected: pot.contains(material.itemId),
                    onPressed:
                        full ? null : () => set([...pot, material.itemId]),
                  ),
            ],
          ),
          if (pot.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final (index, id) in pot.indexed)
                  RaSandLinkChip(
                    key: ValueKey('ra-sand-picked-$index'),
                    label: catalogue.nameOf(id),
                    trailing: '×',
                    onTap: () => set([...pot]..removeAt(index)),
                  ),
                if (full) ...[
                  const Icon(
                    Icons.arrow_forward,
                    size: 16,
                    color: RdColors.text3,
                  ),
                  RaSandItemChip(
                    key: const ValueKey('ra-sand-pot-dish'),
                    catalogue: catalogue,
                    itemId: dish?.itemId ?? catalogue.failedFoodId,
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _label(String id, List<String> pot) {
    final count = pot.where((pick) => pick == id).length;
    final name = catalogue.nameOf(id);
    return count > 1 ? '$name ×$count' : name;
  }
}

/// `크랩 집게 ×2 + 벼`
String raSandRecipeText(RaSandCatalogue catalogue, List<String> recipe) {
  final counts = <String, int>{};
  for (final id in recipe) {
    counts.update(id, (count) => count + 1, ifAbsent: () => 1);
  }
  return [
    for (final MapEntry(key: id, value: count) in counts.entries)
      count > 1 ? '${catalogue.nameOf(id)} ×$count' : catalogue.nameOf(id),
  ].join(' + ');
}

class _DishCard extends StatelessWidget {
  const _DishCard({
    required this.catalogue,
    required this.food,
    required this.pot,
    required this.i18n,
  });

  final RaSandCatalogue catalogue;
  final RaSandFood food;
  final List<String> pot;
  final NexusI18n i18n;

  static const _shownRecipes = 2;

  @override
  Widget build(BuildContext context) {
    final item = catalogue.item(food.itemId);
    final recipes = raSandRecipesWith(food, pot);
    final more = recipes.length - _shownRecipes;
    return RaSandCard(
      key: ValueKey('ra-sand-dish-${food.itemId}'),
      onTap: () => context.push(raSandItemPath(food.itemId)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              RaSandItemIcon(item: item, size: 32),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  item?.name ?? food.itemId,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: RdText.sectionTitle.copyWith(fontSize: 14),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                [
                  if (food.days != null) i18n.t('ra_sand.dish.lasts'),
                  raSandDays(i18n, food.days),
                ].join(' '),
                style: RdText.small,
              ),
            ],
          ),
          if (food.variants.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              raSandOneLine(food.variants.first.usage),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: RaSandText.body.copyWith(color: RdColors.text),
            ),
          ],
          const SizedBox(height: 6),
          if (recipes.isEmpty)
            Text(
              food.itemId == catalogue.failedFoodId
                  ? i18n.t('ra_sand.dish.failed')
                  : i18n.t('ra_sand.dish.noRecipe'),
              style: RdText.small,
            )
          else ...[
            for (final recipe in recipes.take(_shownRecipes))
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  raSandRecipeText(catalogue, recipe),
                  style: RdText.small.copyWith(height: 1.4),
                ),
              ),
            if (more > 0)
              Text(
                i18n.t('ra_sand.dish.more', {'count': more}),
                style: RdText.small.copyWith(color: RdColors.link),
              ),
          ],
        ],
      ),
    );
  }
}

class _SeasoningCard extends StatelessWidget {
  const _SeasoningCard({
    required this.catalogue,
    required this.material,
    required this.i18n,
  });

  final RaSandCatalogue catalogue;
  final RaSandFoodMaterial material;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => RaSandCard(
        onTap: () => context.push(raSandItemPath(material.itemId)),
        child: Row(
          children: [
            RaSandItemIcon(item: catalogue.item(material.itemId), size: 32),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    catalogue.nameOf(material.itemId),
                    style: RdText.sectionTitle.copyWith(fontSize: 13.5),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    raSandSeasoningText(i18n, material),
                    style: RdText.small.copyWith(height: 1.4),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}

/// `α · 공격력 +3%`, `β · 지속 +5일`
String raSandSeasoningText(NexusI18n i18n, RaSandFoodMaterial material) => [
      if (raSandVariantSign(material.variant) case final sign?) sign,
      if (material.effect.isNotEmpty) material.effect,
      if (material.bonusDays > 0)
        i18n.t('ra_sand.dish.bonusDays', {'count': material.bonusDays}),
    ].join(' · ');

/// The sign the game puts after a dish's name; null for the plain dish.
String? raSandVariantSign(RaSandVariantKind kind) => switch (kind) {
      RaSandVariantKind.plain => null,
      RaSandVariantKind.alpha => 'α',
      RaSandVariantKind.beta => 'β',
      RaSandVariantKind.gamma => 'γ',
    };
