import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/app_failure.dart';
import '../../../data_sources/region_code.dart';
import '../../../domain/packs/ra_anchor.dart';
import '../../../domain/packs/search_data.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../enemies/enemies_tool.dart';
import '../../ra/anchor/ra_anchor_paths.dart';
import '../../ra/anchor/ra_anchor_providers.dart';
import '../../ra/anchor/ra_anchor_season.dart';
import '../../ra/ra_tool.dart';
import '../../ra/sand/ra_sand_providers.dart';
import '../../ra/sand/ra_sand_routes.dart';
import '../../ra/sand/ra_sand_season.dart';
import '../../ra/sand/ra_sand_widgets.dart' show raSandTypeIcon;
import '../../tools/nexus_tool.dart';
import '../../tools/tool_registry.dart';
import '../search_match.dart';
import 'packed_search_data.dart';
import 'search_source.dart';

/// The items, enemies and events of both seasons of Reclamation Algorithm by
/// name. Every row says which season it is of.
class RaSearchSource extends SearchSource {
  const RaSearchSource();

  @override
  String get id => 'ra';

  @override
  String get titleKey => 'ra.tool.title';

  @override
  IconData get icon => raTool.icon;

  /// Its pages belong to a tool.
  @override
  bool available(Ref ref) => ref.watch(nexusToolsProvider).offers(raTool);

  @override
  Future<List<SearchHit>> search(Ref ref, String needle) async {
    if (needle.isEmpty) {
      return const [];
    }
    return searchHitsOf(await ref.watch(raSearchIndexProvider.future), needle);
  }

  @override
  Iterable<FutureProvider<Object?>> loads(WidgetRef ref, RegionCode region) => {
        ...super.loads(ref, region),
        ...packedSearchLoads(
          ref,
          region,
          _sandOf,
          () => [
            raSandCatalogueOfProvider(region),
            raSandRegionsOfProvider(region),
            raSandEventsOfProvider(region),
          ],
        ),
        ...packedSearchLoads(ref, region, _anchorOf, () {
          final anchor = raAnchorIndexOfProvider(region);
          final stages = ref.exists(anchor)
              ? ref.watch(anchor).valueOrNull?.guide.stages
              : null;
          return [
            anchor,
            for (final stage in stages ?? const <RaAnchorStage>[])
              if (raAnchorEnemiesOfProvider((region, stage.id))
                  case final enemies when !_isUnpublished(ref, enemies))
                enemies,
          ];
        }),
      };

  static SearchRaSand? _sandOf(SearchData data) => data.sand;
  static SearchRaAnchor? _anchorOf(SearchData data) => data.anchor;

  /// The enemies of most stages are in the level index, which only the
  /// published site has. Where it is missing, trying again does not help, and
  /// the enemies are still found as enemies.
  static bool _isUnpublished(
    WidgetRef ref,
    FutureProvider<Object?> provider,
  ) =>
      ref.exists(provider) &&
      switch (ref.watch(provider).error) {
        PackUnavailableFailure(:final reason) =>
          reason == PackUnavailableReason.notPublished,
        _ => false,
      };

  @override
  Future<SearchHit?> find(Ref ref, String hitId) async {
    final hit = (await ref.watch(raSearchIndexProvider.future))[hitId];
    if (hit != null) {
      return hit.value;
    }
    final region = ref.watch(regionProvider);
    final Object? packed = hitId.startsWith('$_sand/')
        ? await packedSearchPart(ref, region, _sandOf)
        : await packedSearchPart(ref, region, _anchorOf);
    if (packed != null) {
      return null;
    }
    // Missing because its part could not be loaded is not missing.
    await switch (hitId.split('/')) {
      [_sand, 'item', ...] =>
        ref.watch(raSandCatalogueOfProvider(region).future),
      [_sand, 'enemy', ...] =>
        ref.watch(raSandRegionsOfProvider(region).future),
      [_sand, 'event', ...] => ref.watch(raSandEventsOfProvider(region).future),
      _ => ref.watch(raAnchorIndexOfProvider(region).future),
    };
    if (hitId.startsWith('$_anchor/enemy/')) {
      final anchor = await ref.watch(raAnchorIndexOfProvider(region).future);
      await Future.wait([
        for (final stage in anchor.guide.stages)
          ref.watch(raAnchorEnemiesOfProvider((region, stage.id)).future),
      ]);
    }
    return null;
  }

  /// [hitId] is `<season>/<item|enemy|event>/<id>`. Relaunch Anchor has no
  /// pages of its own for enemies: like that season's pages, a hit opens the
  /// enemy archive.
  @override
  String locationOf(String hitId) => switch (hitId.split('/')) {
        [_sand, 'item', final id] => raSandItemPath(id),
        [_sand, 'enemy', final id] => raSandEnemyPath(id),
        [_sand, 'event', final id] => raSandEncounterPath(id),
        [_anchor, 'item', final id] => raAnchorItemPath(id),
        [_anchor, 'enemy', final id] => enemyPath(id),
        [_anchor, 'event', _] => raAnchorTabPath(RaAnchorTab.events),
        _ => raTool.path,
      };

  /// An event of Relaunch Anchor is a card on the season's page: the page
  /// opens at the events, with the search for this one typed in.
  @override
  void open(BuildContext context, SearchHit hit) {
    if (hit.id.startsWith('$_anchor/event/')) {
      unawaited(context.push(raAnchorScenesPath(hit.title)));
    } else {
      super.open(context, hit);
    }
  }
}

const _sand = 'sand';
const _anchor = 'anchor';

/// What of the seasons is loaded; a null part could not be.
class RaSearchData {
  const RaSearchData({
    this.sand,
    this.anchor,
    this.hasEnemies = true,
    this.enemyNames = const {},
  });

  final SearchRaSand? sand;
  final SearchRaAnchor? anchor;

  /// Whether the app has pages for the enemies of Relaunch Anchor.
  final bool hasEnemies;

  /// By id, from the region's snapshot; an enemy without one is not found.
  final Map<String, String> enemyNames;
}

/// A part that cannot be loaded is left out; the others do not wait for it
/// to come back.
final raSearchIndexOfProvider =
    FutureProvider.family<SearchIndex<SearchHit>, RegionCode>(
        (ref, region) async {
  final i18n = ref.watch(i18nProvider);
  final seasons = {
    for (final season in ref.watch(raAvailableSeasonsProvider)) season.id,
  };
  final hasSand = seasons.contains(raSandSeason.id);
  final hasAnchor = seasons.contains(raAnchorSeason.id);
  final hasEnemies = ref.watch(nexusToolsProvider).offers(enemiesTool);
  Future<T?> part<T>(bool wanted, FutureProvider<T> provider) async {
    if (!wanted) {
      return null;
    }
    try {
      return await ref.watch(provider.future);
    } catch (_) {
      return null;
    }
  }

  Future<SearchRaSand?> sandPart() async {
    if (!hasSand) {
      return null;
    }
    final packed = await packedSearchPart(ref, region, RaSearchSource._sandOf);
    if (packed != null) {
      return packed;
    }
    final (catalogue, regions, events) = await (
      part(true, raSandCatalogueOfProvider(region)),
      part(true, raSandRegionsOfProvider(region)),
      part(true, raSandEventsOfProvider(region)),
    ).wait;
    return SearchRaSand.of(
      catalogue: catalogue,
      regions: regions,
      events: events,
    );
  }

  Future<SearchRaAnchor?> anchorPart() async {
    if (!hasAnchor) {
      return null;
    }
    final packed =
        await packedSearchPart(ref, region, RaSearchSource._anchorOf);
    if (packed != null) {
      return packed;
    }
    final guide = (await part(true, raAnchorIndexOfProvider(region)))?.guide;
    if (guide == null) {
      return null;
    }
    final stages = hasEnemies ? guide.stages : const <RaAnchorStage>[];
    final enemies = await Future.wait([
      for (final stage in stages)
        part(true, raAnchorEnemiesOfProvider((region, stage.id))),
    ]);
    return SearchRaAnchor.of(
      guide,
      enemyStages: SearchRaAnchor.enemyStagesOf([
        for (final (index, stage) in stages.indexed)
          (stage, enemies[index] ?? const []),
      ]),
    );
  }

  final (sand, anchor, names) = await (
    sandPart(),
    anchorPart(),
    part(true, raSandNamesOfProvider(region)),
  ).wait;
  return raSearchIndex(
    RaSearchData(
      sand: sand,
      anchor: anchor,
      hasEnemies: hasEnemies,
      enemyNames: names?.enemies ?? const {},
    ),
    i18n,
  );
});

final raSearchIndexProvider = FutureProvider<SearchIndex<SearchHit>>(
  (ref) => ref.watch(raSearchIndexOfProvider(ref.watch(regionProvider)).future),
);

/// The items, then the enemies, then the events, each those of Relaunch
/// Anchor first: the newer season, as on the tool's first page.
SearchIndex<SearchHit> raSearchIndex(RaSearchData data, NexusI18n i18n) {
  final hits = withTwinIds([
    ..._anchorItems(data, i18n),
    ..._sandItems(data, i18n),
    ..._anchorEnemies(data, i18n),
    ..._sandEnemies(data, i18n),
    ..._anchorEvents(data, i18n),
    ..._sandEvents(data, i18n),
  ]);
  return SearchIndex([
    for (final hit in hits)
      SearchEntry(
        // Two encounters with one title show the ids of the table, without
        // what this source puts before them.
        hit.copyWith(
          subtitle: hit.subtitle.replaceFirst(hit.id, hit.id.split('/').last),
        ),
        id: hit.id,
        names: [hit.title],
      ),
  ]);
}

Iterable<SearchHit> _anchorItems(RaSearchData data, NexusI18n i18n) sync* {
  final season = i18n.t(raAnchorSeason.titleKey);
  for (final item in data.anchor?.items ?? const <SearchRaAnchorItem>[]) {
    final type = 'ra_anchor.type.${item.type}';
    yield SearchHit(
      sourceId: 'ra',
      id: '$_anchor/item/${item.id}',
      title: item.name,
      subtitle: searchSubtitle([season, if (i18n.has(type)) i18n.t(type)]),
      // What can be built has a picture, that of its device.
      art: item.trapId == null ? SearchArt.icon : SearchArt.operator,
      artId: item.trapId ?? '',
      icon: Icons.category_outlined,
    );
  }
}

Iterable<SearchHit> _sandItems(RaSearchData data, NexusI18n i18n) sync* {
  final season = i18n.t(raSandSeason.titleKey);
  for (final item in data.sand?.items ?? const <SearchRaSandItem>[]) {
    yield SearchHit(
      sourceId: 'ra',
      id: '$_sand/item/${item.id}',
      title: item.name,
      subtitle: searchSubtitle([
        season,
        i18n.t('ra_sand.type.${item.type.name}'),
        // Named like the common animal.
        if (item.isRare) i18n.t('search.ra.rare'),
      ]),
      art: item.trapId.isEmpty ? SearchArt.icon : SearchArt.operator,
      artId: item.trapId,
      icon: raSandTypeIcon(item.type),
    );
  }
}

/// How many stages an enemy's row names.
const _stagesShown = 3;

Iterable<SearchHit> _anchorEnemies(RaSearchData data, NexusI18n i18n) sync* {
  final enemies = data.hasEnemies ? data.anchor?.enemyStages : null;
  for (final MapEntry(key: enemyId, value: stages)
      in (enemies ?? const <String, List<String>>{}).entries) {
    if (data.enemyNames[enemyId] case final name?) {
      yield SearchHit(
        sourceId: 'ra',
        id: '$_anchor/enemy/$enemyId',
        title: name,
        subtitle: searchSubtitle([
          i18n.t(raAnchorSeason.titleKey),
          i18n.t('search.group.enemies'),
          [
            stages.take(_stagesShown).join(', '),
            if (stages.length > _stagesShown)
              '+${stages.length - _stagesShown}',
          ].join(' '),
        ]),
        art: SearchArt.enemy,
        artId: enemyId,
      );
    }
  }
}

Iterable<SearchHit> _sandEnemies(RaSearchData data, NexusI18n i18n) sync* {
  for (final enemyId in data.sand?.enemyIds ?? const <String>[]) {
    if (data.enemyNames[enemyId] case final name?) {
      yield SearchHit(
        sourceId: 'ra',
        id: '$_sand/enemy/$enemyId',
        title: name,
        subtitle: searchSubtitle([
          i18n.t(raSandSeason.titleKey),
          i18n.t('search.group.enemies'),
        ]),
        art: SearchArt.enemy,
        artId: enemyId,
      );
    }
  }
}

Iterable<SearchHit> _anchorEvents(RaSearchData data, NexusI18n i18n) sync* {
  final anchor = data.anchor;
  if (anchor == null) {
    return;
  }
  final source = anchor.textRegion;
  for (final event in anchor.events) {
    yield SearchHit(
      sourceId: 'ra',
      id: '$_anchor/event/${event.id}',
      title: event.name,
      subtitle: searchSubtitle([
        i18n.t(raAnchorSeason.titleKey),
        i18n.t('ra_anchor.events.scenes'),
      ]),
      // The season runs here, but its events are in no table of the region:
      // that is not the unreleased badge.
      label: source == i18n.region.value
          ? ''
          : i18n.t('search.textFrom', {'source': source.toUpperCase()}),
      icon: Icons.forum_outlined,
    );
  }
}

Iterable<SearchHit> _sandEvents(RaSearchData data, NexusI18n i18n) sync* {
  for (final event in data.sand?.events ?? const <SearchRaSandEvent>[]) {
    yield SearchHit(
      sourceId: 'ra',
      id: '$_sand/event/${event.id}',
      title: event.title,
      subtitle: searchSubtitle([
        i18n.t(raSandSeason.titleKey),
        i18n.t('ra_sand.tab.encounters'),
        // A quest's step has the name of the quest here.
        event.typeName,
      ]),
      icon: Icons.forum_outlined,
    );
  }
}
