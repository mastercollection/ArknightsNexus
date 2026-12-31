import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/packs/ra_anchor.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import 'ra_anchor_index.dart';
import 'ra_anchor_providers.dart';
import 'ra_anchor_widgets.dart';

const raAnchorItemTypeFilter = 'type';

/// The kinds of items the filter puts together; the game has twenty, of
/// which nine are a single item.
const raAnchorItemGroups = <String, Set<String>>{
  'material': {'BUILDINGMAT', 'SPECIALMAT', 'PRODUCT'},
  'food': {'FOODMAT', 'COOKBOOK'},
  'relic': {'RELIC', 'RANDRELIC', 'TOOLKIT'},
  'building': {'BUILDING', 'TACTICAL'},
  'blueprint': {'RECIPE', 'RANDRECIPE'},
  'base': {'BASEBUILDING', 'BASETACTICAL'},
  'animal': {'ANIMAL', 'BASEANIMAL'},
  'currency': {'COIN', 'BASECOIN', 'CURRENCY', 'TECHPOINT'},
};

/// Every item of the season, in the order of the game's bag. All of it is in
/// the region's own language.
class RaAnchorItemsTab extends ConsumerWidget {
  const RaAnchorItemsTab({required this.index, super.key});

  final RaAnchorIndex index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final group = ref.watch(raAnchorFilterProvider(raAnchorItemTypeFilter));
    final types = raAnchorItemGroups[group];
    final found = index.search(
      index.guide.items,
      ref.watch(raAnchorQueryProvider),
    );
    final items = types == null
        ? found
        : found.where((item) => types.contains(item.type));
    // One heading per kind of item, in the order the kinds first appear.
    final byType = <String, List<RaAnchorItem>>{};
    for (final item in items) {
      (byType[item.type] ??= []).add(item);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RaAnchorFilterBar(
          filters: [
            RaAnchorFilter(
              name: raAnchorItemTypeFilter,
              options: [
                for (final MapEntry(key: group, value: types)
                    in raAnchorItemGroups.entries)
                  (
                    value: group,
                    label: i18n.t('ra_anchor.group.$group'),
                    count:
                        found.where((item) => types.contains(item.type)).length,
                  ),
              ],
            ),
          ],
        ),
        Expanded(
          child: RaAnchorList(
            // Another filter starts at the top.
            name: 'items-$group',
            i18n: i18n,
            groups: [
              for (final MapEntry(key: type, value: items) in byType.entries)
                RaAnchorGroup(
                  title: raAnchorLabel(i18n, 'type', type),
                  count: items.length,
                  minTileWidth: 300,
                  builder: (place) => RaAnchorItemCard(item: items[place]),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// An item with its effect in two lines.
class RaAnchorItemCard extends StatelessWidget {
  const RaAnchorItemCard({
    required this.item,
    this.extra,
    super.key,
  });

  final RaAnchorItem item;

  /// Below the effect.
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final usage = item.usage.replaceAll(RegExp(r'\s*\n\s*'), ' ');
    return RaAnchorTapCard(
      key: ValueKey('ra-anchor-item-${item.id}'),
      onTap: () => openRaAnchorItem(context, item.id),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RaAnchorItemIcon(item: item),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style: RdText.body.copyWith(fontWeight: FontWeight.w600),
                ),
                if (usage.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    usage,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: RdText.small.copyWith(height: 1.45),
                  ),
                ],
                if (extra case final extra?) ...[
                  const SizedBox(height: 8),
                  extra,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
