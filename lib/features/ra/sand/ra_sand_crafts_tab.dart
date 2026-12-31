import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/packs/ra_sand.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../ra_browse.dart';
import 'ra_sand_providers.dart';
import 'ra_sand_routes.dart';
import 'ra_sand_widgets.dart';

/// What can be built or made, one card for all levels of a building.
class RaSandCraftsTab extends ConsumerWidget {
  const RaSandCraftsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final search = ref.watch(raSandSearchProvider)!;
    final catalogue = search.catalogue;
    final kinds = ref.watch(raSandCraftKindsProvider);
    final tags = ref.watch(raSandCraftTagsProvider);
    final found = search.crafts();
    bool ofKind(List<RaSandCraft> levels) =>
        kinds.isEmpty || kinds.contains(levels.first.kind);
    bool ofTag(List<RaSandCraft> levels) =>
        tags.isEmpty || tags.contains(levels.first.tag);
    final shown = [
      for (final levels in found)
        if (ofKind(levels) && ofTag(levels)) levels,
    ];
    // The chips are about what is built, so a picked one leaves these out.
    final smelting = kinds.isEmpty && tags.isEmpty
        ? search.smelting()
        : const <RaSandAlchemy>[];
    return RaSandTabBody(
      filters: [
        RaChipBar<RaSandCraftKind>(
          name: 'sand-kind',
          selected: kinds,
          onChanged: (kinds) =>
              ref.read(raSandCraftKindsProvider.notifier).state = kinds,
          options: [
            for (final kind in RaSandCraftKind.values)
              (
                value: kind,
                label: i18n.t('ra_sand.craft.${kind.name}'),
                count: found
                    .where(ofTag)
                    .where((levels) => levels.first.kind == kind)
                    .length,
              ),
          ],
        ),
        RaChipBar<String>(
          name: 'sand-tag',
          selected: tags,
          onChanged: (tags) =>
              ref.read(raSandCraftTagsProvider.notifier).state = tags,
          options: [
            for (final MapEntry(key: tag, value: name)
                in catalogue.tags.entries)
              (
                value: tag,
                label: name,
                count: found
                    .where(ofKind)
                    .where((levels) => levels.first.tag == tag)
                    .length,
              ),
          ],
        ),
      ],
      child: shown.isEmpty && smelting.isEmpty
          ? RaSandNothing(i18n: i18n)
          : RaSandList(
              name: 'crafts',
              groups: [
                if (shown.isNotEmpty)
                  RaSandGroup(
                    count: shown.length,
                    builder: (context, index) => _CraftCard(
                      catalogue: catalogue,
                      levels: shown[index],
                      i18n: i18n,
                    ),
                  ),
                if (smelting.isNotEmpty)
                  RaSandGroup(
                    header: RaSandHeader(
                      title: i18n.t('ra_sand.smelting'),
                      note: i18n.t('ra_sand.smeltingNote'),
                    ),
                    count: smelting.length,
                    builder: (context, index) => RaSandAlchemyCard(
                      catalogue: catalogue,
                      recipe: smelting[index],
                    ),
                  ),
              ],
            ),
    );
  }
}

class _CraftCard extends StatelessWidget {
  const _CraftCard({
    required this.catalogue,
    required this.levels,
    required this.i18n,
  });

  final RaSandCatalogue catalogue;
  final List<RaSandCraft> levels;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final craft = levels.first;
    final item = catalogue.item(craft.itemId);
    return RaSandCard(
      key: ValueKey('ra-sand-craft-${craft.itemId}'),
      onTap: () => context.push(raSandItemPath(craft.itemId)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RaSandItemIcon(item: item, trapId: craft.trapId, size: 48),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  levels.length > 1 && craft.baseName.isNotEmpty
                      ? craft.baseName
                      : item?.name ?? craft.itemId,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: RdText.sectionTitle.copyWith(fontSize: 14),
                ),
                const SizedBox(height: 3),
                Text(
                  [
                    i18n.t('ra_sand.craft.${craft.kind.name}'),
                    if (catalogue.tags[craft.tag] case final tag?) tag,
                    if (levels.length > 1)
                      i18n.t('ra_sand.craft.levels', {'count': levels.length}),
                    if (craft.isHidden) i18n.t('ra_sand.craft.hidden'),
                  ].join(' · '),
                  style: RdText.small,
                ),
                if (item != null && item.usage.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    raSandOneLine(item.usage),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: RaSandText.body.copyWith(fontSize: 12.5),
                  ),
                ],
                const SizedBox(height: 6),
                Text(
                  [
                    for (final entry in craft.materials)
                      '${catalogue.nameOf(entry.itemId)} ${entry.count}',
                  ].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: RdText.small.copyWith(
                    color: RdColors.accentText,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A recipe of the smelter, with links to its items.
class RaSandAlchemyCard extends StatelessWidget {
  const RaSandAlchemyCard({
    required this.catalogue,
    required this.recipe,
    super.key,
  });

  final RaSandCatalogue catalogue;
  final RaSandAlchemy recipe;

  @override
  Widget build(BuildContext context) => RaSandCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final entry in recipe.materials)
                  RaSandItemChip(
                    catalogue: catalogue,
                    itemId: entry.itemId,
                    trailing: '×${entry.count}',
                  ),
                const Icon(
                  Icons.arrow_forward,
                  size: 16,
                  color: RdColors.text3,
                ),
                RaSandItemChip(
                  catalogue: catalogue,
                  itemId: recipe.itemId,
                  trailing: '×${recipe.ratio}',
                ),
              ],
            ),
            if (recipe.unlock.isNotEmpty) ...[
              const SizedBox(height: 8),
              RaSandText(recipe.unlock, style: RaSandText.story),
            ],
          ],
        ),
      );
}
