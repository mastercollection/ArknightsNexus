import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/packs/ra_anchor.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import 'ra_anchor_index.dart';
import 'ra_anchor_items_tab.dart';
import 'ra_anchor_paths.dart';
import 'ra_anchor_providers.dart';
import 'ra_anchor_shops_tab.dart';
import 'ra_anchor_stage_screen.dart';
import 'ra_anchor_widgets.dart';

/// The animals that are caught on the stages, and those that live in the
/// base.
class RaAnchorAnimalsTab extends ConsumerWidget {
  const RaAnchorAnimalsTab({required this.index, super.key});

  final RaAnchorIndex index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final query = ref.watch(raAnchorQueryProvider);
    final wild = index.search(index.guide.animals, query);
    final base = index.search(index.guide.baseAnimals, query);
    return RaAnchorSections(
      tab: RaAnchorTab.animals,
      sections: [
        RaAnchorSectionView(
          id: 'wild',
          title: i18n.t('ra_anchor.animals.wild'),
          count: wild.length,
          builder: () => RaAnchorList(
            name: 'animals-wild',
            i18n: i18n,
            groups: [
              RaAnchorGroup(
                title: i18n.t('ra_anchor.type.ANIMAL'),
                note: i18n.t('ra_anchor.animals.wildNote'),
                count: wild.length,
                minTileWidth: 380,
                builder: (place) => _AnimalCard(index, wild[place], i18n),
              ),
            ],
          ),
        ),
        RaAnchorSectionView(
          id: 'base',
          title: i18n.t('ra_anchor.animals.base'),
          count: base.length,
          builder: () => RaAnchorList(
            name: 'animals-base',
            i18n: i18n,
            groups: [
              for (final shiny in [false, true])
                if ([
                  for (final animal in base)
                    if (animal.isShiny == shiny) animal,
                ]
                    case final group)
                  RaAnchorGroup(
                    title: i18n.t(
                      shiny
                          ? 'ra_anchor.animals.shiny'
                          : 'ra_anchor.type.BASEANIMAL',
                    ),
                    count: group.length,
                    builder: (place) =>
                        _BaseAnimalCard(index, group[place].itemId, i18n),
                  ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A wild animal: where it is met, and what the two forms of a caught one
/// give.
class _AnimalCard extends StatelessWidget {
  const _AnimalCard(this.index, this.animal, this.i18n);

  final RaAnchorIndex index;
  final RaAnchorAnimal animal;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    Widget form(String itemId, String? note) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RaAnchorItemChip(index: index, itemId: itemId, note: note),
            if (index.item(itemId)?.usage case final usage?
                when usage.isNotEmpty) ...[
              const SizedBox(height: 4),
              RaAnchorText(usage),
            ],
          ],
        );
    return RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RaAnchorEnemyChip(animal.enemyId),
          RaAnchorCaption(i18n.t('ra_anchor.animals.caught')),
          form(animal.itemId, null),
          const SizedBox(height: 10),
          form(
            animal.shinyItemId,
            animal.shinyChance > 0 ? raAnchorPercent(animal.shinyChance) : null,
          ),
        ],
      ),
    );
  }
}

class _BaseAnimalCard extends StatelessWidget {
  const _BaseAnimalCard(this.index, this.itemId, this.i18n);

  final RaAnchorIndex index;
  final String itemId;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final item = index.item(itemId);
    if (item == null) {
      return const SizedBox.shrink();
    }
    final good = index.baseGoodOf(itemId);
    return RaAnchorItemCard(
      item: item,
      extra: good == null
          ? null
          : Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final fact in raAnchorBaseGoodFacts(i18n, index, good))
                  RdPill(label: fact),
              ],
            ),
    );
  }
}
