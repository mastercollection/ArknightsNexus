import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data_sources/region_code.dart';
import '../../../domain/packs/search_data.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../shared/app_prefs.dart';
import '../../sss/sss_providers.dart';
import '../../sss/sss_tool.dart';
import '../../tools/nexus_tool.dart';
import '../../tools/tool_registry.dart';
import '../search_match.dart';
import 'packed_search_data.dart';
import 'search_source.dart';

/// The areas of Stationary Security Service by name, boss and client.
class SssSearchSource extends SearchSource {
  const SssSearchSource();

  @override
  String get id => 'sss';

  @override
  String get titleKey => 'sss.tool.title';

  @override
  IconData get icon => sssTool.icon;

  /// Its pages belong to a tool.
  @override
  bool available(Ref ref) => ref.watch(nexusToolsProvider).offers(sssTool);

  @override
  Future<List<SearchHit>> search(Ref ref, String needle) async {
    if (needle.isEmpty) {
      return const [];
    }
    final includeUnreleased = ref.watch(includeUnreleasedProvider);
    return searchHitsOf(
      await ref.watch(sssSearchIndexProvider.future),
      needle,
      include: (hit) => includeUnreleased || hit.unreleasedSource == null,
    );
  }

  @override
  Iterable<FutureProvider<Object?>> loads(WidgetRef ref, RegionCode region) =>
      packedSearchLoads(ref, region, _part, () => [sssPackProvider(region)]);

  static List<SearchTower>? _part(SearchData data) => data.towers;

  @override
  Future<SearchHit?> find(Ref ref, String hitId) async =>
      (await ref.watch(sssSearchIndexProvider.future))[hitId]?.value;

  @override
  String locationOf(String hitId) => sssTowerPath(hitId);
}

final sssSearchIndexProvider =
    FutureProvider<SearchIndex<SearchHit>>((ref) async {
  final i18n = ref.watch(i18nProvider);
  final region = ref.watch(regionProvider);
  return sssSearchIndex(
    await packedSearchPart(ref, region, SssSearchSource._part) ??
        SearchTower.listOf(await ref.watch(sssPackProvider(region).future)),
    i18n,
  );
});

/// The areas in the table's order, the training grounds after the others.
SearchIndex<SearchHit> sssSearchIndex(List<SearchTower> all, NexusI18n i18n) {
  final towers = [
    for (final training in [false, true])
      for (final tower in all)
        if (tower.isTraining == training) tower,
  ];
  final hits = withTwinIds([
    for (final tower in towers)
      SearchHit(
        sourceId: 'sss',
        id: tower.id,
        title: tower.name,
        subtitle: searchSubtitle([
          if (tower.isTraining) i18n.t('sss.areas.training'),
          tower.bossName,
          if (tower.client.isNotEmpty)
            i18n.t('sss.area.client', {'name': tower.client}),
        ]),
        unreleasedSource: tower.unreleasedSource,
      ),
  ]);
  return SearchIndex([
    for (final (index, tower) in towers.indexed)
      SearchEntry(
        hits[index],
        id: tower.id,
        names: [tower.name],
        details: [tower.bossName ?? '', tower.client],
      ),
  ]);
}
