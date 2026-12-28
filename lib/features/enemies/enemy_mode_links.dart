import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/operator.dart';
import '../../domain/packs/autochess.dart';
import '../../domain/packs/crisis_history.dart';
import '../../domain/packs/level_index.dart';
import '../../i18n/nexus_i18n.dart';
import '../autochess/autochess_links.dart';
import '../autochess/autochess_page.dart';
import '../autochess/autochess_providers.dart';
import '../autochess/autochess_tool.dart';
import '../crisis/crisis_history_providers.dart';
import '../crisis/crisis_providers.dart';
import '../crisis/crisis_tool.dart';
import '../operators/operators_common.dart' show unreleasedLabel;
import '../operators/paradox/paradox_map_screen.dart' show paradoxMapPath;
import '../ra/anchor/ra_anchor_paths.dart';
import '../ra/anchor/ra_anchor_providers.dart';
import '../ra/anchor/ra_anchor_season.dart';
import '../ra/ra_tool.dart';
import '../ra/sand/ra_sand_providers.dart';
import '../ra/sand/ra_sand_routes.dart';
import '../ra/sand/ra_sand_season.dart';
import '../rogue/rogue_providers.dart';
import '../rogue/rogue_tool.dart';
import '../shared/region_snapshot_providers.dart';
import '../tools/nexus_tool.dart';
import '../tools/tool_registry.dart';
import 'enemy_appearances.dart';

/// A page of a game mode's guide that has the enemy.
typedef EnemyModeLink = ({String label, String path});

/// Where the guides of the game modes have an enemy, by enemy id, in the
/// order of [AppearanceMode]. A mode without a guide here, one whose guide
/// cannot be loaded and one that does not have the enemy are left out.
final enemyModeLinksProvider =
    Provider.family<Map<AppearanceMode, List<EnemyModeLink>>, String>(
        (ref, enemyId) {
  final index = ref.watch(enemyAppearanceIndexProvider).valueOrNull;
  if (index == null) {
    return const {};
  }
  final levels = index.of(enemyId).modeLevels;
  final tools = ref.watch(nexusToolsProvider);
  List<String> of(AppearanceMode mode, NexusTool tool) =>
      tools.offers(tool) ? levels[mode] ?? const [] : const [];

  final links = {
    AppearanceMode.integratedStrategies: _rogue(
      ref,
      enemyId,
      of(AppearanceMode.integratedStrategies, rogueTool),
    ),
    AppearanceMode.paradox:
        _paradox(ref, levels[AppearanceMode.paradox] ?? const []),
    AppearanceMode.reclamation: [
      if (tools.offers(raTool))
        ..._reclamation(
          ref,
          enemyId,
          of(AppearanceMode.reclamation, raTool).toSet(),
        ),
    ],
    AppearanceMode.contingency:
        _contingency(ref, of(AppearanceMode.contingency, crisisTool)),
    AppearanceMode.hologram:
        _hologram(ref, of(AppearanceMode.hologram, crisisTool)),
    AppearanceMode.stronghold: _stronghold(
      ref,
      enemyId,
      levels[AppearanceMode.stronghold] ?? const [],
    ),
  };
  return {
    for (final MapEntry(key: mode, value: found) in links.entries)
      if (found.isNotEmpty) mode: found,
  };
});

/// `obt/roguelike/ro5/dlc1/...` is a map of `rogue_5`.
final _rogueLevel = RegExp(r'^obt/roguelike/ro(\d+)/');

/// One link per theme: a common enemy is in dozens of operations of each.
List<EnemyModeLink> _rogue(Ref ref, String enemyId, List<String> levels) {
  if (levels.isEmpty) {
    return const [];
  }
  final themes = {
    for (final level in levels)
      if (_rogueLevel.firstMatch(level) case final match?)
        'rogue_${match.group(1)}',
  };
  return [
    for (final topic
        in ref.watch(rogueIndexProvider).valueOrNull?.topics ?? const [])
      if (themes.contains(topic.id))
        (label: topic.name, path: rogueEnemyPath(topic.id, enemyId)),
  ];
}

/// `obt/memory/level_memory_angel_1` is the simulation of `char_103_angel`.
final _memoryLevel = RegExp(r'^obt/memory/level_memory_([^_]+)_');

/// The map of each simulation, under the name of its operator, in the order
/// of the operator list.
List<EnemyModeLink> _paradox(Ref ref, List<String> levels) {
  final codes = {
    for (final level in levels)
      if (_memoryLevel.firstMatch(level) case final match?) match.group(1)!,
  };
  if (codes.isEmpty) {
    return const [];
  }
  return [
    for (final operator
        in ref.watch(regionSnapshotProvider).valueOrNull?.operators ??
            const <OperatorDetail>[])
      if (operator.id.split('_') case [_, _, final code, ...]
          when codes.contains(code))
        (label: operator.name, path: paradoxMapPath(operator.id)),
  ];
}

/// The maps of the seasons, each where it was first; one no season names is
/// among those of [crisisLooseSeasonId].
List<EnemyModeLink> _contingency(Ref ref, List<String> levels) {
  final history =
      levels.isEmpty ? null : ref.watch(crisisHistoryProvider).valueOrNull;
  if (history == null) {
    return const [];
  }
  final i18n = ref.watch(i18nProvider);
  final maps = <String, (ContractSeason, ContractMap)>{};
  // The oldest season comes last, and a map of its own before one that is
  // back.
  for (final returns in [true, false]) {
    for (final season in history.seasons) {
      for (final map in season.maps) {
        if (map.returns == returns) {
          maps[levelIndexKey(map.levelId)] = (season, map);
        }
      }
    }
  }
  return [
    for (final level in levels)
      if (maps[level] case (final season, final map))
        (
          label: '${season.name} · ${map.code}',
          path: crisisHistoryMapPath(season.id, map.id),
        )
      else if (ContractMap(id: level.split('/').last) case final map
          when levelIndexKey(map.levelId) == level)
        (
          label: '${i18n.t('crisis.history.${map.kind.name}')} · ${map.code}',
          path: crisisHistoryMapPath(crisisLooseSeasonId, map.id),
        ),
  ];
}

/// The enemies of the seasons. The seasons name most of theirs in the tables
/// only, and play levels of each other, so their index is asked; without a
/// list in it (an older pack) the folder of the level tells the season.
List<EnemyModeLink> _stronghold(
  Ref ref,
  String enemyId,
  List<String> levels,
) {
  final seasons = ref.watch(autochessLinkedSeasonsProvider);
  if (seasons.isEmpty) {
    return const [];
  }
  final i18n = ref.watch(i18nProvider);
  final foes = ref.watch(autochessIndexProvider).valueOrNull?.foes ??
      const <String, AutochessFoes>{};
  bool has(AutochessSeasonInfo season) => switch (foes[season.id]) {
        final foes? =>
          foes.enemyIds.contains(enemyId) || levels.any(foes.levelIds.contains),
        null => levels.any((level) => level.contains('/${season.id}/')),
      };
  return [
    for (final season in seasons)
      if (has(season))
        (
          label: [
            autochessSeasonLabel(season),
            if (season.unreleasedSource case final source?)
              unreleasedLabel(i18n, source),
          ].join(' · '),
          path: autochessSeasonPath(season.id, page: 'enemies'),
        ),
  ];
}

/// The enemy's own page in Tales Within the Sand, and the stages of Relaunch
/// Anchor.
List<EnemyModeLink> _reclamation(Ref ref, String enemyId, Set<String> levels) {
  final i18n = ref.watch(i18nProvider);
  final seasons = {
    for (final season in ref.watch(raAvailableSeasonsProvider)) season.id,
  };
  // No level names most raiders, so the guide itself has to be asked.
  final sand = seasons.contains(raSandSeason.id)
      ? ref.watch(raSandRegionsProvider).valueOrNull
      : null;
  final inSand = sand != null &&
      (sand.sites.any(
            (site) =>
                !site.isTraining &&
                levels.contains(levelIndexKey(site.levelId)),
          ) ||
          sand.raids.any(
            (type) =>
                type.groups.any((raid) => raid.enemies.containsKey(enemyId)),
          ));
  final anchor = levels.isNotEmpty && seasons.contains(raAnchorSeason.id)
      ? ref.watch(raAnchorIndexProvider).valueOrNull?.guide
      : null;
  return [
    if (inSand)
      (label: i18n.t(raSandSeason.titleKey), path: raSandEnemyPath(enemyId)),
    if (anchor != null)
      for (final stage in anchor.stages)
        // The same enemies as the stage's page: the game's own list where
        // there is one.
        if (stage.enemies.isNotEmpty
            ? stage.enemies.contains(enemyId)
            : stage.grid.any(
                (mapId) => levels.contains(
                  levelIndexKey(anchor.maps[mapId] ?? ''),
                ),
              ))
          (label: stage.code, path: raAnchorStagePath(stage.id)),
  ];
}

List<EnemyModeLink> _hologram(Ref ref, List<String> levels) => levels.isEmpty
    ? const []
    : [
        for (final season in ref.watch(crisisSeasonsProvider))
          for (final stage in season.stages)
            if (levels.contains(levelIndexKey(stage.levelId)))
              (
                label: '${stage.code} ${stage.title}',
                path: crisisStagePath(stage.id),
              ),
      ];
