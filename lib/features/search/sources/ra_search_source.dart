import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/app_failure.dart';
import '../../../data_sources/region_code.dart';
import '../../../domain/packs/ra_anchor.dart';
import '../../../domain/packs/ra_sand.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../enemies/enemies_tool.dart';
import '../../ra/anchor/ra_anchor_index.dart';
import '../../ra/anchor/ra_anchor_paths.dart';
import '../../ra/anchor/ra_anchor_providers.dart';
import '../../ra/anchor/ra_anchor_season.dart';
import '../../ra/ra_tool.dart';
import '../../ra/sand/ra_sand_links.dart';
import '../../ra/sand/ra_sand_providers.dart';
import '../../ra/sand/ra_sand_routes.dart';
import '../../ra/sand/ra_sand_season.dart';
import '../../ra/sand/ra_sand_widgets.dart' show raSandTrapOf, raSandTypeIcon;
import '../../tools/nexus_tool.dart';
import '../../tools/tool_registry.dart';
import '../search_match.dart';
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
  Iterable<FutureProvider<Object?>> loads(WidgetRef ref, RegionCode region) {
    final anchor = raAnchorIndexOfProvider(region);
    final stages =
        ref.exists(anchor) ? ref.watch(anchor).valueOrNull?.guide.stages : null;
    return [
      ...super.loads(ref, region),
      raSandCatalogueOfProvider(region),
      raSandRegionsOfProvider(region),
      raSandEventsOfProvider(region),
      anchor,
      for (final stage in stages ?? const <RaAnchorStage>[])
        if (raAnchorEnemiesOfProvider((region, stage.id)) case final enemies
            when !_isUnpublished(ref, enemies))
          enemies,
    ];
  }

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
    // Missing because its part could not be loaded is not missing.
    final region = ref.watch(regionProvider);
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
    if (!hit.id.startsWith('$_anchor/event/')) {
      super.open(context, hit);
      return;
    }
    final container = ProviderScope.containerOf(context, listen: false);
    final query = container.listen(raAnchorQueryProvider, (_, __) {});
    final section = container.listen(_anchorEventsSection, (_, __) {});
    final router = GoRouter.of(context);
    // A page of the season below keeps its own search when this one closes.
    container.read(_openScenesProvider).add(router.routerDelegate);
    container.read(raAnchorQueryProvider.notifier).state = hit.title;
    container.read(_anchorEventsSection.notifier).state = _anchorScenes;
    unawaited(router.push(locationOf(hit.id)));
    // From its first frame on the page holds them itself.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      query.close();
      section.close();
    });
  }
}

const _sand = 'sand';
const _anchor = 'anchor';

final _anchorEventsSection = raAnchorSectionProvider(RaAnchorTab.events);

/// The place of the scenes among the parts of the events tab.
const _anchorScenes = 1;

final _openScenesProvider = Provider<_OpenScenes>((ref) {
  final scenes = _OpenScenes(ref);
  ref.onDispose(scenes.dispose);
  return scenes;
});

/// The scenes opened from the search whose pages have not closed. The pages
/// of Relaunch Anchor share one search: when a scene's page closes, what was
/// there before it comes back.
///
/// The stack of pages says when that is. The future of the push does not: it
/// never completes once the page has changed its tab, which replaces its
/// address but keeps its page key.
class _OpenScenes {
  _OpenScenes(this._ref);

  final Ref _ref;
  GoRouterDelegate? _router;

  /// The lowest page first.
  final _scenes = <_OpenScene>[];

  /// Call before a scene is typed into the search and its page pushed.
  void add(GoRouterDelegate router) {
    if (router != _router) {
      dispose();
      _router = router..addListener(_follow);
    }
    _scenes.add(
      _OpenScene(
        below: _pagesOf(router.currentConfiguration.matches).toSet(),
        query: _ref.read(raAnchorQueryProvider),
        section: _ref.read(_anchorEventsSection),
      ),
    );
  }

  void dispose() {
    _router?.removeListener(_follow);
    _router = null;
    _scenes.clear();
  }

  static Iterable<LocalKey> _pagesOf(List<RouteMatchBase> matches) sync* {
    for (final match in matches) {
      if (match is ShellRouteMatch) {
        yield* _pagesOf(match.matches);
      } else {
        yield match.pageKey;
      }
    }
  }

  void _follow() {
    final pages = _pagesOf(_router!.currentConfiguration.matches).toSet();
    for (final (index, scene) in _scenes.indexed) {
      final page = scene.page ??= pages.difference(scene.below).firstOrNull;
      if (page != null && !pages.contains(page)) {
        // Those above it are gone with it.
        _scenes.removeRange(index, _scenes.length);
        if (_scenes.isEmpty) {
          dispose();
        }
        // The router can say so while it builds.
        scheduleMicrotask(() => _restore(scene));
        return;
      }
    }
  }

  void _restore(_OpenScene scene) {
    if (_ref.exists(raAnchorQueryProvider)) {
      _ref.read(raAnchorQueryProvider.notifier).state = scene.query;
      _ref.read(_anchorEventsSection.notifier).state = scene.section;
    }
  }
}

class _OpenScene {
  _OpenScene({
    required this.below,
    required this.query,
    required this.section,
  });

  /// The pages there were before its own.
  final Set<LocalKey> below;

  /// Its own page, once the router has it.
  LocalKey? page;

  /// What the search and the events tab were at.
  final String query;
  final int section;
}

/// What of the seasons is loaded; a null part could not be.
class RaSearchData {
  const RaSearchData({
    this.catalogue,
    this.regions,
    this.events,
    this.anchor,
    this.anchorStages = const {},
    this.enemyNames = const {},
  });

  final RaSandCatalogue? catalogue;
  final RaSandRegions? regions;
  final RaSandEvents? events;
  final RaAnchorIndex? anchor;

  /// The enemies of Relaunch Anchor, each with the codes of its stages.
  final Map<String, List<String>> anchorStages;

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

  final (catalogue, regions, events, anchor, names) = await (
    part(hasSand, raSandCatalogueOfProvider(region)),
    part(hasSand, raSandRegionsOfProvider(region)),
    part(hasSand, raSandEventsOfProvider(region)),
    part(hasAnchor, raAnchorIndexOfProvider(region)),
    part(true, raSandNamesOfProvider(region)),
  ).wait;
  final stages = hasEnemies
      ? anchor?.guide.stages ?? const <RaAnchorStage>[]
      : const <RaAnchorStage>[];
  final enemies = await Future.wait([
    for (final stage in stages)
      part(true, raAnchorEnemiesOfProvider((region, stage.id))),
  ]);
  final anchorStages = <String, List<String>>{};
  for (final (index, stage) in stages.indexed) {
    for (final enemyId in enemies[index] ?? const <String>[]) {
      (anchorStages[enemyId] ??= []).add(stage.code);
    }
  }
  return raSearchIndex(
    RaSearchData(
      catalogue: catalogue,
      regions: regions,
      events: events,
      anchor: anchor,
      anchorStages: anchorStages,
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

/// The levels of a base building that share a name are one entry, the first
/// of them: its page leads to the others.
Iterable<SearchHit> _anchorItems(RaSearchData data, NexusI18n i18n) sync* {
  final index = data.anchor;
  if (index == null) {
    return;
  }
  final repeated = <String>{};
  for (final chain in index.chains) {
    final names = <String>{};
    for (final building in chain) {
      if (!names.add(index.nameOf(building.itemId))) {
        repeated.add(building.itemId);
      }
    }
  }
  final season = i18n.t(raAnchorSeason.titleKey);
  for (final item in index.guide.items) {
    if (!repeated.contains(item.id)) {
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
}

Iterable<SearchHit> _sandItems(RaSearchData data, NexusI18n i18n) sync* {
  final catalogue = data.catalogue;
  if (catalogue == null) {
    return;
  }
  final season = i18n.t(raSandSeason.titleKey);
  final rare = {
    for (final animal in catalogue.livestock)
      if (animal.rareItemId.isNotEmpty) animal.rareItemId,
  };
  for (final item in catalogue.items) {
    final trapId = raSandTrapOf(catalogue, item.id);
    yield SearchHit(
      sourceId: 'ra',
      id: '$_sand/item/${item.id}',
      title: item.name,
      subtitle: searchSubtitle([
        season,
        i18n.t('ra_sand.type.${item.type.name}'),
        // Named like the common animal.
        if (rare.contains(item.id)) i18n.t('search.ra.rare'),
      ]),
      art: trapId.isEmpty ? SearchArt.icon : SearchArt.operator,
      artId: trapId,
      icon: raSandTypeIcon(item.type),
    );
  }
}

/// How many stages an enemy's row names.
const _stagesShown = 3;

Iterable<SearchHit> _anchorEnemies(RaSearchData data, NexusI18n i18n) sync* {
  for (final MapEntry(key: enemyId, value: stages)
      in data.anchorStages.entries) {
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
  final RaSearchData(:catalogue, :regions, :enemyNames) = data;
  if (catalogue == null || regions == null) {
    return;
  }
  for (final foe in raSandFoesOf(catalogue, regions)) {
    if (enemyNames[foe.enemyId] case final name?) {
      yield SearchHit(
        sourceId: 'ra',
        id: '$_sand/enemy/${foe.enemyId}',
        title: name,
        subtitle: searchSubtitle([
          i18n.t(raSandSeason.titleKey),
          i18n.t('search.group.enemies'),
        ]),
        art: SearchArt.enemy,
        artId: foe.enemyId,
      );
    }
  }
}

Iterable<SearchHit> _anchorEvents(RaSearchData data, NexusI18n i18n) sync* {
  final index = data.anchor;
  if (index == null) {
    return;
  }
  final source = index.guide.textRegion;
  for (final MapEntry(key: title, value: scenes)
      in index.scenesByTitle.entries) {
    yield SearchHit(
      sourceId: 'ra',
      id: '$_anchor/event/${scenes.first.id}',
      title: title,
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
  for (final encounter
      in data.events?.encounters ?? const <RaSandEncounter>[]) {
    yield SearchHit(
      sourceId: 'ra',
      id: '$_sand/event/${encounter.id}',
      title: encounter.title,
      subtitle: searchSubtitle([
        i18n.t(raSandSeason.titleKey),
        i18n.t('ra_sand.tab.encounters'),
        // A quest's step has the name of the quest here.
        encounter.typeName,
      ]),
      icon: Icons.forum_outlined,
    );
  }
}
