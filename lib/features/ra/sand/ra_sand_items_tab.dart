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

/// The item catalogue, by kind.
class RaSandItemsTab extends ConsumerWidget {
  const RaSandItemsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final search = ref.watch(raSandSearchProvider)!;
    final types = ref.watch(raSandItemTypesProvider);
    final found = search.items();
    final shown = [
      for (final item in found)
        if (types.isEmpty || types.contains(item.type)) item,
    ];
    return RaSandTabBody(
      filters: [
        RaChipBar<RaSandItemType>(
          name: 'sand-type',
          selected: types,
          onChanged: (types) =>
              ref.read(raSandItemTypesProvider.notifier).state = types,
          options: [
            for (final type in RaSandItemType.values)
              if (search.catalogue.items.any((item) => item.type == type))
                (
                  value: type,
                  label: i18n.t('ra_sand.type.${type.name}'),
                  count: found.where((item) => item.type == type).length,
                ),
          ],
        ),
      ],
      child: shown.isEmpty
          ? RaSandNothing(i18n: i18n)
          : RaSandList(
              name: 'items',
              groups: [
                RaSandGroup(
                  count: shown.length,
                  builder: (context, index) => RaSandItemCard(
                    catalogue: search.catalogue,
                    item: shown[index],
                    i18n: i18n,
                  ),
                ),
              ],
            ),
    );
  }
}

/// An item with what it does; opens its page.
class RaSandItemCard extends StatelessWidget {
  const RaSandItemCard({
    required this.catalogue,
    required this.item,
    required this.i18n,
    super.key,
  });

  final RaSandCatalogue catalogue;
  final RaSandItem item;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => RaSandCard(
        key: ValueKey('ra-sand-item-${item.id}'),
        onTap: () => context.push(raSandItemPath(item.id)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RaSandItemIcon(
              item: item,
              trapId: raSandTrapOf(catalogue, item.id),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    item.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: RdText.sectionTitle.copyWith(fontSize: 14),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    i18n.t('ra_sand.type.${item.type.name}'),
                    style: RdText.small,
                  ),
                  if (item.usage.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      raSandOneLine(item.usage),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: RaSandText.body.copyWith(fontSize: 12.5),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
}
