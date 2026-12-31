import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'actions_search_source.dart';
import 'autochess_search_source.dart';
import 'crisis_search_source.dart';
import 'enemies_search_source.dart';
import 'events_search_source.dart';
import 'gallery_search_source.dart';
import 'items_search_source.dart';
import 'medals_search_source.dart';
import 'operators_search_source.dart';
import 'ra_search_source.dart';
import 'rogue_search_source.dart';
import 'search_source.dart';
import 'skins_search_source.dart';
import 'sss_search_source.dart';
import 'stages_search_source.dart';
import 'stories_search_source.dart';
import 'tools_search_source.dart';

/// Everything the palette can search, in the order of its groups. A source
/// stays hidden until its own `available` says otherwise.
const List<SearchSource> searchSources = [
  OperatorsSearchSource(),
  ItemsSearchSource(),
  StagesSearchSource(),
  EnemiesSearchSource(),
  EventsSearchSource(),
  StoriesSearchSource(),
  RogueSearchSource(),
  SkinsSearchSource(),
  GallerySearchSource(),
  SssSearchSource(),
  RaSearchSource(),
  CrisisSearchSource(),
  MedalsSearchSource(),
  AutochessSearchSource(),
  ToolsSearchSource(),
  ActionsSearchSource(),
];

/// The registered sources. Tests override this; nothing reads
/// `searchSources` directly except this provider.
final searchSourcesProvider =
    Provider<List<SearchSource>>((ref) => searchSources);

/// The sources that have something to find now.
final availableSearchSourcesProvider = Provider<List<SearchSource>>(
  (ref) => [
    for (final source in ref.watch(searchSourcesProvider))
      if (source.available(ref)) source,
  ],
);

/// What one source finds: its id and the folded needle.
typedef SearchRequest = ({String sourceId, String needle});

/// The hits of one source for one needle; again when the data it reads
/// changes.
final searchResultsProvider = FutureProvider.autoDispose
    .family<List<SearchHit>, SearchRequest>((ref, request) async {
  for (final source in ref.watch(availableSearchSourcesProvider)) {
    if (source.id == request.sourceId) {
      return source.search(ref, request.needle);
    }
  }
  return const [];
});
