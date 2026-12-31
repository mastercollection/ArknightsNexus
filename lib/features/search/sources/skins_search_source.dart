import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data_sources/region_code.dart';
import '../../../domain/packs/skins.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../shared/app_prefs.dart';
import '../../skins/skins_filter.dart';
import '../../skins/skins_providers.dart';
import '../../skins/skins_tool.dart';
import '../../tools/nexus_tool.dart';
import '../../tools/tool_registry.dart';
import '../search_match.dart';
import 'search_source.dart';

/// The outfits by name, operator, series and illustrator. A hit opens the
/// outfits of its operator.
class SkinsSearchSource extends SearchSource {
  const SkinsSearchSource();

  @override
  String get id => 'skins';

  @override
  String get titleKey => 'skins.tool.title';

  @override
  IconData get icon => skinsTool.icon;

  /// The outfit pages belong to a tool.
  @override
  bool available(Ref ref) => ref.watch(nexusToolsProvider).offers(skinsTool);

  @override
  Future<List<SearchHit>> search(Ref ref, String needle) async {
    if (needle.isEmpty) {
      return const [];
    }
    final includeUnreleased = ref.watch(includeUnreleasedProvider);
    return searchHitsOf(
      await ref.watch(skinsSearchIndexProvider.future),
      needle,
      include: (hit) => includeUnreleased || hit.unreleasedSource == null,
    );
  }

  @override
  Iterable<FutureProvider<Object?>> loads(WidgetRef ref, RegionCode region) =>
      [...super.loads(ref, region), skinsDataOfProvider(region)];

  @override
  Future<SearchHit?> find(Ref ref, String hitId) async =>
      (await ref.watch(skinsSearchIndexProvider.future))[hitId]?.value;

  /// The id of a hit is `<operator>/<outfit>`: the outfit's own id names the
  /// form that wears it, which for Amiya is not the operator.
  @override
  String locationOf(String hitId) => skinsOperatorPath(hitId.split('/').first);
}

final skinsSearchIndexProvider =
    FutureProvider<SearchIndex<SearchHit>>((ref) async {
  final i18n = ref.watch(i18nProvider);
  final region = ref.watch(regionProvider);
  final operators = ref
      .watch(skinOperatorsOfProvider(region).future)
      // The outfits are found without the names of their operators, too.
      .onError((_, __) => const {});
  final data = await ref.watch(skinsDataOfProvider(region).future);
  return skinsSearchIndex(data, await operators, i18n);
});

/// The outfits, newest first.
SearchIndex<SearchHit> skinsSearchIndex(
  SkinsData data,
  Map<String, SkinOperator> operators,
  NexusI18n i18n,
) {
  final hits = withTwinIds([
    for (final outfit in data.outfits)
      SearchHit(
        sourceId: 'skins',
        id: '${outfit.operatorId}/${outfit.id}',
        title: outfit.name,
        subtitle: searchSubtitle([
          operators[outfit.operatorId]?.name,
          if (outfit.formProfession case final form?) i18n.profession(form),
          outfit.series,
        ]),
        // The avatar in the outfit, the same kind of picture as an operator's.
        art: SearchArt.operator,
        artId: outfit.avatarId,
        unreleasedSource: outfit.unreleasedSource,
      ),
  ]);
  return SearchIndex([
    for (final (index, outfit) in data.outfits.indexed)
      SearchEntry(
        hits[index],
        id: hits[index].id,
        names: [outfit.name],
        details: [
          if (operators[outfit.operatorId] case final operator?) ...[
            operator.name,
            operator.codename,
          ],
          outfit.series,
          if (data.brand(outfit.brandId) case final brand?) ...[
            brand.name,
            brand.latinName,
          ],
          outfit.artist,
        ],
      ),
  ]);
}
