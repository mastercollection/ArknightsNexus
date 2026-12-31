import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data_sources/region_code.dart';
import '../../../domain/packs/search_data.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../medals/medals_providers.dart';
import '../../medals/medals_settings.dart';
import '../../medals/medals_tool.dart';
import '../../shared/app_prefs.dart';
import '../../tools/nexus_tool.dart';
import '../../tools/tool_registry.dart';
import '../search_match.dart';
import 'packed_search_data.dart';
import 'search_source.dart';

/// The medals of the region and those of the regions ahead that it does not
/// have yet, by their name and that of their set, and the sets themselves.
class MedalsSearchSource extends SearchSource {
  const MedalsSearchSource();

  @override
  String get id => 'medals';

  @override
  String get titleKey => 'medals.tool.title';

  @override
  IconData get icon => medalsTool.icon;

  /// The medals open in a tool.
  @override
  bool available(Ref ref) => ref.watch(nexusToolsProvider).offers(medalsTool);

  @override
  Future<List<SearchHit>> search(Ref ref, String needle) async {
    if (needle.isEmpty) {
      return const [];
    }
    final shows = _shows(ref);
    final (:index, :hidden) = await ref.watch(medalsSearchIndexProvider.future);
    return searchHitsOf(
      index,
      needle,
      include: (hit) => shows(hit, isHidden: hidden.contains(hit.id)),
    );
  }

  @override
  Iterable<FutureProvider<Object?>> loads(WidgetRef ref, RegionCode region) =>
      packedSearchLoads(
        ref,
        region,
        _part,
        () => [medalsDataOfProvider(region)],
      );

  static SearchMedals? _part(SearchData data) => data.medals;

  @override
  Future<SearchHit?> find(Ref ref, String hitId) async {
    final shows = _shows(ref);
    final (:index, :hidden) = await ref.watch(medalsSearchIndexProvider.future);
    final hit = index[hitId]?.value;
    return hit != null && shows(hit, isHidden: hidden.contains(hitId))
        ? hit
        : null;
  }

  @override
  String locationOf(String hitId) => hitId.startsWith(_setPrefix)
      ? medalGroupPath(hitId.substring(_setPrefix.length))
      : medalPath(hitId);

  /// Whether a hit, which may stand for a hidden medal, may be shown: not
  /// what the codex keeps covered, nor what the user leaves out as unreleased.
  static bool Function(SearchHit hit, {required bool isHidden}) _shows(
    Ref ref,
  ) {
    final unreleased = ref.watch(includeUnreleasedProvider);
    // Not for what else changes in them: they load while the search runs.
    ref.watch(
      medalsSettingsProvider.select((settings) => settings.coverRevision),
    );
    final settings = ref.read(medalsSettingsProvider);
    return (hit, {required isHidden}) =>
        (unreleased || hit.unreleasedSource == null) &&
        !(isHidden && settings.isHiddenCovered(hit.id));
  }
}

/// Before the id of a set, which a medal could have too.
const _setPrefix = 'set/';

/// The index, and the ids of the hidden medals in it.
final medalsSearchIndexProvider =
    FutureProvider<({SearchIndex<SearchHit> index, Set<String> hidden})>(
        (ref) async {
  final i18n = ref.watch(i18nProvider);
  final region = ref.watch(regionProvider);
  final data = await packedSearchPart(ref, region, MedalsSearchSource._part) ??
      SearchMedals.of(await ref.watch(medalsDataOfProvider(region).future));
  return (
    index: medalsSearchIndex(data, i18n),
    hidden: {
      for (final medal in data.medals)
        if (medal.isHidden) medal.id,
    },
  );
});

/// The sets, then the medals, each with its set or else its page of the book.
SearchIndex<SearchHit> medalsSearchIndex(SearchMedals data, NexusI18n i18n) {
  final hits = withTwinIds([
    for (final set in data.sets)
      SearchHit(
        sourceId: 'medals',
        id: '$_setPrefix${set.id}',
        title: set.name,
        subtitle: searchSubtitle([
          i18n.t('medals.set'),
          i18n.t('medals.count', {'count': set.count}),
        ]),
        icon: medalsTool.icon,
        unreleasedSource: set.unreleasedSource,
      ),
    for (final medal in data.medals)
      SearchHit(
        sourceId: 'medals',
        id: medal.id,
        title: medal.name,
        subtitle: searchSubtitle([medal.setName ?? medal.typeName]),
        // An advanced medal has the name of the one it betters.
        label: medal.isAdvanced ? i18n.t('medals.grade.advanced') : '',
        icon: medalsTool.icon,
        unreleasedSource: medal.unreleasedSource,
      ),
  ]);
  return SearchIndex([
    for (final (index, hit) in hits.indexed)
      SearchEntry(
        hit,
        id: hit.id,
        names: [hit.title],
        details: [
          if (index >= data.sets.length)
            data.medals[index - data.sets.length].setName ?? '',
        ],
      ),
  ]);
}
