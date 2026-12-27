import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../data_sources/region_code.dart';
import '../../shared/region_snapshot_providers.dart';
import '../search_match.dart';

/// The picture a hit's row starts with.
enum SearchArt { icon, operator, item, enemy }

/// One line of the search palette.
class SearchHit {
  const SearchHit({
    required this.sourceId,
    required this.id,
    required this.title,
    this.subtitle = '',
    this.code = '',
    this.label = '',
    this.art = SearchArt.icon,
    this.artId = '',
    this.icon,
    this.unreleasedSource,
    this.rank = SearchRank.contained,
  });

  /// The [SearchSource] that made it, and what it calls the entry.
  final String sourceId;
  final String id;
  final String title;
  final String subtitle;

  /// Set in the monospace face before the title (`1-7`).
  final String code;

  /// A badge after the texts (`Challenge`).
  final String label;
  final SearchArt art;

  /// The id of the picture; unused for [SearchArt.icon].
  final String artId;

  /// Null shows the icon of the source.
  final IconData? icon;

  /// The region an unreleased entry's text comes from.
  final String? unreleasedSource;

  /// How it matched the search that found it.
  final SearchRank rank;

  SearchHit copyWith({String? subtitle, SearchRank? rank}) => SearchHit(
        sourceId: sourceId,
        id: id,
        title: title,
        subtitle: subtitle ?? this.subtitle,
        code: code,
        label: label,
        art: art,
        artId: artId,
        icon: icon,
        unreleasedSource: unreleasedSource,
        rank: rank ?? this.rank,
      );
}

/// Something the palette can find. The palette lists the sources of
/// `search_sources.dart` in their order, one group each.
///
/// [available], [search] and [find] run inside a provider: what they watch
/// (the region, its data) runs them again.
abstract class SearchSource {
  const SearchSource();

  /// Also stored with a recent search: never rename one.
  String get id;

  /// The group's heading.
  String get titleKey;

  /// For hits without a picture of their own.
  IconData get icon;

  /// False hides the source and its recent hits.
  bool available(Ref ref);

  /// Every hit of [needle] (from [searchFold]), best first. Called with an
  /// empty needle when nothing is typed: only sources that need no game data
  /// have something to offer then.
  Future<List<SearchHit>> search(Ref ref, String needle);

  /// The entry [hitId] of an earlier hit in the current region; null when it
  /// has none.
  Future<SearchHit?> find(Ref ref, String hitId);

  /// What the hits are made of, as [region]'s entries: what failed of it is
  /// loaded again when the user asks for it. Leaves unread what no search
  /// has asked for.
  Iterable<FutureProvider<Object?>> loads(WidgetRef ref, RegionCode region) =>
      [regionSnapshotOfProvider(region)];

  /// Whether [find] needs the region's data. While that is not loaded, a
  /// recent hit of the same region is shown as it was stored instead.
  bool get usesRegionData => true;

  /// The page of [hitId]. A source whose hits are not all pages overrides
  /// [open] as well.
  String locationOf(String hitId);

  /// Opens [hit]. The palette is closed by now; [context] is the shell's, so
  /// it outlasts the pages and messages and sheets work with it.
  void open(BuildContext context, SearchHit hit) =>
      GoRouter.of(context).push(locationOf(hit.id));
}

/// The stub of a source a later item builds.
abstract class UnavailableSearchSource extends SearchSource {
  const UnavailableSearchSource();

  @override
  bool available(Ref ref) => false;

  @override
  Future<List<SearchHit>> search(Ref ref, String needle) async => const [];

  @override
  Future<SearchHit?> find(Ref ref, String hitId) async => null;

  @override
  String locationOf(String hitId) => '/tools';
}

/// Parts of a hit's second line, on one line, without the empty ones and
/// without repeats (a branch can be named like its class).
String searchSubtitle(Iterable<String?> parts) => {
      for (final part in parts)
        if (part != null && part.trim().isNotEmpty)
          part.replaceAll(_lineBreaks, ' ').trim(),
    }.join(' · ');

final _lineBreaks = RegExp(r'(\\n|\s)+');

/// The hits of [needle] in [index]. A hit found by something its row does not
/// say (a skill, a faction) names it after its second line. [include] leaves
/// entries out.
List<SearchHit> searchHitsOf(
  SearchIndex<SearchHit> index,
  String needle, {
  bool Function(SearchHit hit)? include,
}) {
  return [
    for (final (entry, match) in index.search(needle))
      if (include == null || include(entry.value))
        entry.value.copyWith(
          rank: match.rank,
          subtitle: switch (match.detail) {
            final detail? when !entry.value.subtitle.contains(detail) =>
              searchSubtitle([entry.value.subtitle, detail]),
            _ => null,
          },
        ),
  ];
}

/// [hits] with the id added to the second line of those whose rows would read
/// the same: the tables have 25 items named 'Headhunting Data Contract' and
/// boss stages in three versions, and nothing else tells them apart.
List<SearchHit> withTwinIds(List<SearchHit> hits) {
  String row(SearchHit hit) =>
      [hit.code, hit.title, hit.subtitle, hit.label].join('\n');
  final counts = <String, int>{};
  for (final hit in hits) {
    counts.update(row(hit), (count) => count + 1, ifAbsent: () => 1);
  }
  return [
    for (final hit in hits)
      counts[row(hit)] == 1
          ? hit
          : hit.copyWith(subtitle: searchSubtitle([hit.id, hit.subtitle])),
  ];
}
