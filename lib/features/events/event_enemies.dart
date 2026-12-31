import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/packs/events.dart';
import '../../domain/packs/level_index.dart';
import '../../domain/region_snapshot.dart';
import '../../domain/stage.dart';
import '../../services/level_index_service.dart';
import '../shared/region_async.dart';
import '../shared/region_snapshot_providers.dart';
import 'events_providers.dart';

/// An enemy of an event with the number of the event's stages it is in.
class EventEnemy {
  const EventEnemy({required this.enemy, required this.stageCount});

  final EnemyEntry enemy;

  /// A stage counts once, on whichever difficulties the enemy is in it: its
  /// Challenge Mode plays the same level, its Adverse Environment version one
  /// of its own.
  final int stageCount;
}

/// The enemies of an event's stages.
class EventEnemyRoster {
  const EventEnemyRoster({
    this.enemies = const [],
    this.variantCount = 0,
    this.missingStages = 0,
    this.hasAdverse = false,
  });

  /// Bosses first, then elites; of one rank the enemy of more stages first,
  /// then in the order of the archive.
  final List<EventEnemy> enemies;

  /// How many enemies the levels name under ids the region's enemy tables
  /// do not have: a level's own copy of an enemy (`enemy_1303_mhshep_a`).
  /// They have no name and no page, so [enemies] leaves them out.
  final int variantCount;

  /// The stages with a battle whose level the index lacks; an Adverse
  /// Environment version whose own level is missing is one more.
  final int missingStages;

  /// Whether Adverse Environment stages are in it, which the page's list of
  /// stages leaves out.
  final bool hasAdverse;

  static const empty = EventEnemyRoster();

  bool get isEmpty => enemies.isEmpty;
}

/// The level files of [event]'s stages, by stage id. A stage without a
/// battle, or one the region's stage table does not have, has none.
///
/// The Adverse Environment stages (`diffGroup` `TOUGH`) of a main story
/// chapter have level files of their own, some with enemies no other stage
/// has, and [EventEntry.zones] leaves those out that are the copy of another
/// stage. Their files are added to the stage of the same code; one without
/// such a stage (H14-1, in an older pack) stands under its own id.
Map<String, Set<String>> eventLevelIds(
  EventEntry event,
  Iterable<StageSummary> stages,
) {
  final zones = {for (final zone in event.zones) zone.zoneId};
  final listed = _battlesOf(event);
  final levelIds = <String, Set<String>>{};
  final byCode = <(String, String), String>{};
  final adverse = <(StageSummary, String)>[];
  for (final stage in stages) {
    final levelId = stage.levelId;
    if (levelId == null) {
      continue;
    }
    if (listed.contains(stage.stageId)) {
      levelIds[stage.stageId] = {levelId};
      byCode[(stage.zoneId, stage.code)] = stage.stageId;
    } else if (stage.diffGroup == 'TOUGH' && zones.contains(stage.zoneId)) {
      adverse.add((stage, levelId));
    }
  }
  for (final (stage, levelId) in adverse) {
    final id = byCode[(stage.zoneId, stage.code)] ?? stage.stageId;
    (levelIds[id] ??= {}).add(levelId);
  }
  return levelIds;
}

/// The stages with a battle the event's page lists.
Set<String> _battlesOf(EventEntry event) => {
      for (final zone in event.zones)
        for (final stage in zone.stages)
          if (!stage.isStory) stage.stageId,
    };

/// Joins the stages of [event] with the level index.
///
/// Every enemy a level names counts, whether the waves always spawn it, only
/// on some difficulty or in a random draw, or another enemy summons it. The
/// spawns a level does not name ([LevelIndexEntry.unnamedSpawns]) do not:
/// they may be left over from another level.
///
/// [levelIds] is from [eventLevelIds], [levels] from
/// [LevelIndexService.levels].
EventEnemyRoster eventEnemyRoster({
  required EventEntry event,
  required Map<String, Set<String>> levelIds,
  required Map<String, LevelIndexEntry> levels,
  required Iterable<EnemyEntry> enemies,
}) {
  final listed = _battlesOf(event);
  final counts = <String, int>{};
  var missing = 0;
  var hasAdverse = false;
  for (final stageId in {...listed, ...levelIds.keys}) {
    final found = <String>{};
    // Behind the stage's own level, and under other ids: Adverse Environment.
    for (final (index, levelId) in (levelIds[stageId] ?? const {''}).indexed) {
      final level = levels[levelIndexKey(levelId)];
      if (level == null) {
        missing++;
        continue;
      }
      hasAdverse = hasAdverse || index > 0 || !listed.contains(stageId);
      found.addAll(level.enemies.map((enemy) => enemy.enemyId));
    }
    for (final enemyId in found) {
      counts[enemyId] = (counts[enemyId] ?? 0) + 1;
    }
  }
  if (counts.isEmpty) {
    return EventEnemyRoster(missingStages: missing);
  }
  final found = [
    for (final enemy in enemies)
      if (counts[enemy.enemyId] case final count?)
        EventEnemy(enemy: enemy, stageCount: count),
  ]..sort(_compare);
  return EventEnemyRoster(
    enemies: found,
    variantCount: counts.length - found.length,
    missingStages: missing,
    hasAdverse: hasAdverse,
  );
}

int _compare(EventEnemy a, EventEnemy b) {
  final byRank = _rank(a.enemy).compareTo(_rank(b.enemy));
  if (byRank != 0) {
    return byRank;
  }
  final byCount = b.stageCount.compareTo(a.stageCount);
  if (byCount != 0) {
    return byCount;
  }
  final bySort = a.enemy.sortId.compareTo(b.enemy.sortId);
  return bySort != 0 ? bySort : a.enemy.enemyId.compareTo(b.enemy.enemyId);
}

int _rank(EnemyEntry enemy) => switch (enemy.levelType) {
      'BOSS' => 0,
      'ELITE' => 1,
      _ => 2,
    };

/// The enemies of one event of a region; only read by the event's page,
/// since it loads the shards of the level index the event's levels are in
/// (for most events `activities`, some 0.5 MB).
///
/// Fails with `PackUnavailableFailure` where the index cannot be had. Empty
/// for an event without a level in the index.
final eventEnemiesOfProvider =
    FutureProvider.family<EventEnemyRoster, (RegionCode, String)>((ref, key) {
  final (region, eventId) = key;
  ref.watch(dataRevisionProvider);
  final service = ref.watch(levelIndexServiceProvider);
  final events = ref.watch(eventsDataOfProvider(region).future);
  final snapshot = ref.watch(regionSnapshotOfProvider(region).future);
  return retriedOnReturn(ref, region, () async {
    final event = (await events).event(eventId);
    final loaded = await snapshot;
    if (event == null || loaded == null) {
      return EventEnemyRoster.empty;
    }
    return _load(service, region, event, loaded);
  });
});

Future<EventEnemyRoster> _load(
  LevelIndexService service,
  RegionCode region,
  EventEntry event,
  RegionSnapshot snapshot,
) async {
  final levelIds = eventLevelIds(event, snapshot.stages);
  if (levelIds.isEmpty) {
    return EventEnemyRoster.empty;
  }
  return eventEnemyRoster(
    event: event,
    levelIds: levelIds,
    levels: await service.levels(
      region,
      levelIds.values.expand((ids) => ids),
    ),
    enemies: snapshot.enemies,
  );
}

/// [eventEnemiesOfProvider] of the selected region.
final eventEnemiesProvider = ofSelectedRegionFamily(eventEnemiesOfProvider);
