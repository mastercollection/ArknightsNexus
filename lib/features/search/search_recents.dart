import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../i18n/nexus_i18n.dart';
import '../shared/app_prefs.dart';
import '../shared/region_snapshot_providers.dart';
import 'sources/search_source.dart';
import 'sources/search_sources.dart';

/// Key of the recent searches in `UserData.toolState`.
const searchStateId = 'search';

/// How many opened hits are kept.
const maxRecentSearches = 10;

/// An opened hit as it is stored: enough to draw its row again without the
/// region's data.
class RecentSearch {
  const RecentSearch({
    required this.sourceId,
    required this.hitId,
    required this.region,
    required this.title,
    this.subtitle = '',
    this.code = '',
    this.label = '',
    this.artId = '',
    this.unreleasedSource,
  });

  factory RecentSearch.of(SearchHit hit, String region) => RecentSearch(
        sourceId: hit.sourceId,
        hitId: hit.id,
        region: region,
        title: hit.title,
        subtitle: _clipped(hit.subtitle),
        code: hit.code,
        label: hit.label,
        artId: hit.artId,
        unreleasedSource: hit.unreleasedSource,
      );

  /// Null for anything that is not a stored hit: a user file may come from
  /// another version of the app, or from an editor.
  static RecentSearch? tryParse(Object? json) {
    if (json is! Map) {
      return null;
    }
    String text(String key) => switch (json[key]) {
          final String value => value,
          _ => '',
        };
    if (text('source').isEmpty || text('id').isEmpty || text('title').isEmpty) {
      return null;
    }
    return RecentSearch(
      sourceId: text('source'),
      hitId: text('id'),
      region: text('region'),
      title: text('title'),
      subtitle: text('subtitle'),
      code: text('code'),
      label: text('label'),
      artId: text('art'),
      unreleasedSource: text('unreleased').isEmpty ? null : text('unreleased'),
    );
  }

  final String sourceId;
  final String hitId;

  /// The region whose texts these are.
  final String region;
  final String title;
  final String subtitle;
  final String code;
  final String label;
  final String artId;
  final String? unreleasedSource;

  Map<String, Object?> toJson() => {
        'source': sourceId,
        'id': hitId,
        'region': region,
        'title': title,
        if (subtitle.isNotEmpty) 'subtitle': subtitle,
        if (code.isNotEmpty) 'code': code,
        if (label.isNotEmpty) 'label': label,
        if (artId.isNotEmpty) 'art': artId,
        if (unreleasedSource != null) 'unreleased': unreleasedSource,
      };

  SearchHit get hit => SearchHit(
        sourceId: sourceId,
        id: hitId,
        title: title,
        subtitle: subtitle,
        code: code,
        label: label,
        art: switch (sourceId) {
          'operators' => SearchArt.operator,
          'items' => SearchArt.item,
          'enemies' => SearchArt.enemy,
          _ => SearchArt.icon,
        },
        artId: artId,
        unreleasedSource: unreleasedSource,
      );

  /// One line of a row is all that shows.
  static String _clipped(String text) => text.runes.length <= 120
      ? text
      : String.fromCharCodes(text.runes.take(120));
}

/// The last opened hits, newest first. Reloads with [dataRevisionProvider],
/// which a user data import bumps.
class RecentSearchesNotifier extends AsyncNotifier<List<RecentSearch>> {
  @override
  Future<List<RecentSearch>> build() async {
    ref.watch(dataRevisionProvider);
    try {
      final stored =
          await ref.watch(userDataServiceProvider).readToolState(searchStateId);
      return [
        if (stored?['recent'] case final List entries)
          for (final entry in entries)
            if (RecentSearch.tryParse(entry) case final recent?) recent,
      ].take(maxRecentSearches).toList();
    } catch (error, stackTrace) {
      ref
          .read(appLoggerProvider)
          .warning('recent searches: load failed', error, stackTrace);
      return const [];
    }
  }

  /// Puts [hit] first; one that is in the list moves up.
  Future<void> add(SearchHit hit) async {
    final recent = RecentSearch.of(hit, ref.read(regionProvider).value);
    final before = await future;
    await _save(
      [
        recent,
        for (final other in before)
          if (other.sourceId != recent.sourceId || other.hitId != recent.hitId)
            other,
      ].take(maxRecentSearches).toList(),
    );
  }

  Future<void> clear() async {
    await future;
    await _save(const []);
  }

  /// The list is a convenience: one that cannot be stored (a full user file)
  /// still holds for the session.
  Future<void> _save(List<RecentSearch> recents) async {
    state = AsyncData(recents);
    try {
      await ref.read(userDataServiceProvider).writeToolState(
            searchStateId,
            recents.isEmpty
                ? null
                : {
                    'recent': [for (final recent in recents) recent.toJson()],
                  },
          );
    } catch (error, stackTrace) {
      ref
          .read(appLoggerProvider)
          .warning('recent searches: save failed', error, stackTrace);
    }
  }
}

final recentSearchesProvider =
    AsyncNotifierProvider<RecentSearchesNotifier, List<RecentSearch>>(
  RecentSearchesNotifier.new,
);

/// What a recent hit's entry is now; null when the region does not have it.
final _recentEntryProvider = FutureProvider.autoDispose
    .family<SearchHit?, ({String sourceId, String hitId})>((ref, recent) async {
  for (final source in ref.watch(availableSearchSourcesProvider)) {
    if (source.id == recent.sourceId) {
      return source.find(ref, recent.hitId);
    }
  }
  return null;
});

/// The recent hits as the palette shows them now.
///
/// One of another region is looked up in this one, so its name follows the
/// region. One of the selected region shows at once as it was stored. It is
/// looked up as well when the region's data is loaded anyway, or when it was
/// not released: it may be by now. What this region does not have, and what
/// belongs to a source that is not available, is left out.
final recentSearchHitsProvider =
    FutureProvider.autoDispose<List<SearchHit>>((ref) async {
  final recents = await ref.watch(recentSearchesProvider.future);
  if (recents.isEmpty) {
    return const [];
  }
  final selected = ref.watch(regionProvider);
  final region = selected.value;
  final unreleased = ref.watch(includeUnreleasedProvider);
  final sources = {
    for (final source in ref.watch(availableSearchSourcesProvider))
      source.id: source,
  };
  final loaded = ref.exists(regionSnapshotOfProvider(selected)) &&
      switch (ref.watch(regionSnapshotProvider)) {
        AsyncData(:final value) => value != null,
        _ => false,
      };
  final hits = <SearchHit>[];
  for (final recent in recents) {
    final source = sources[recent.sourceId];
    if (source == null) {
      continue;
    }
    final entry = _recentEntryProvider(
      (sourceId: recent.sourceId, hitId: recent.hitId),
    );
    final SearchHit? hit;
    if (!source.usesRegionData || recent.region != region) {
      SearchHit? found;
      try {
        found = await ref.watch(entry.future);
      } catch (_) {
        // One that cannot be looked up now does not hide the others.
        found = recent.hit;
      }
      hit = found;
    } else if (loaded || recent.unreleasedSource != null) {
      hit = switch (ref.watch(entry)) {
        // Without the region's data nothing is found, which says nothing.
        AsyncData(:final value) => value ?? (loaded ? null : recent.hit),
        _ => recent.hit,
      };
    } else {
      hit = recent.hit;
    }
    if (hit != null && (unreleased || hit.unreleasedSource == null)) {
      hits.add(hit);
    }
  }
  return hits;
});
