import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/item.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../items/items_providers.dart';
import '../../shared/app_prefs.dart';
import '../../shared/region_snapshot_providers.dart';
import '../search_match.dart';
import 'enemies_search_source.dart' show hitsWithAhead;
import 'search_source.dart';

/// Every item of the region by name, tokens and vouchers included (the item
/// list leaves those out), then the items of the regions ahead.
class ItemsSearchSource extends SearchSource {
  const ItemsSearchSource();

  @override
  String get id => 'items';

  @override
  String get titleKey => 'search.group.items';

  @override
  IconData get icon => Icons.grid_view_outlined;

  @override
  bool available(Ref ref) => true;

  @override
  Future<List<SearchHit>> search(Ref ref, String needle) async {
    if (needle.isEmpty) {
      return const [];
    }
    final unreleased = ref.watch(includeUnreleasedProvider);
    final own = ref.watch(itemsSearchIndexProvider.future);
    final ahead = ref.watch(itemsAheadSearchIndexProvider);
    final aheadLoaded = ref.watch(itemsAheadSearchIndexProvider.future);
    return hitsWithAhead(
      searchHitsOf(
        await own,
        needle,
        include: (hit) => unreleased || hit.unreleasedSource == null,
      ),
      ahead,
      aheadLoaded,
      needle,
    );
  }

  @override
  Future<SearchHit?> find(Ref ref, String hitId) async {
    // Asked again when these are there: what the region has does not wait.
    final ahead = ref.watch(itemsAheadSearchIndexProvider).valueOrNull;
    final own = await ref.watch(itemsSearchIndexProvider.future);
    return (own[hitId] ?? ahead?[hitId])?.value;
  }

  @override
  String locationOf(String hitId) => '/items/${Uri.encodeComponent(hitId)}';
}

final itemsSearchIndexProvider =
    FutureProvider<SearchIndex<SearchHit>>((ref) async {
  final snapshot = await ref.watch(
    regionSnapshotOfProvider(ref.watch(regionProvider)).future,
  );
  return itemsSearchIndex(snapshot?.items ?? const []);
});

/// The items only the regions ahead have; empty while unreleased content is
/// off.
final itemsAheadSearchIndexProvider =
    FutureProvider.autoDispose<SearchIndex<SearchHit>>((ref) async {
  final region = ref.watch(regionProvider);
  final ahead = ref.watch(itemsAheadOfProvider(region).future);
  final snapshot = await ref.watch(regionSnapshotOfProvider(region).future);
  final known = {
    for (final item in snapshot?.items ?? const <ItemEntry>[]) item.itemId,
  };
  return itemsSearchIndex([
    for (final (source, item) in await ahead)
      if (known.add(item.itemId)) item.asUnreleased(source),
  ]);
});

/// Materials first, then what can be used, then the rest (event points,
/// currencies of past modes), each in the game's order.
SearchIndex<SearchHit> itemsSearchIndex(Iterable<ItemEntry> items) {
  final sorted = items.toList()
    ..sort((a, b) {
      final byKind = _kindOrder(a).compareTo(_kindOrder(b));
      if (byKind != 0) {
        return byKind;
      }
      final byOrder = a.sortId.compareTo(b.sortId);
      return byOrder != 0 ? byOrder : a.itemId.compareTo(b.itemId);
    });
  final hits = withTwinIds([
    for (final item in sorted)
      SearchHit(
        sourceId: 'items',
        id: item.itemId,
        title: item.name,
        subtitle: searchSubtitle([
          item.usage.trim().isEmpty ? item.description : item.usage,
        ]),
        art: SearchArt.item,
        artId: item.iconId.trim().isEmpty ? item.itemId : item.iconId,
        unreleasedSource: item.unreleasedSource,
      ),
  ]);
  return SearchIndex([
    for (final hit in hits) SearchEntry(hit, id: hit.id, names: [hit.title]),
  ]);
}

int _kindOrder(ItemEntry item) => switch (item.classifyType) {
      'MATERIAL' => 0,
      'NONE' => 2,
      _ => 1,
    };
