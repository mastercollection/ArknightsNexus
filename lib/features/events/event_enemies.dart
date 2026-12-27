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

  /// The stages the event's page lists: a Challenge Mode variant plays the
  /// level of its stage and is not counted again.
  final int stageCount;
}

/// The enemies of an event's stages.
class EventEnemyRoster {
  const EventEnemyRoster({
    this.enemies = const [],
    this.variantCount = 0,
    this.missingStages = 0,
  });

  /// Bosses first, then elites; of one rank the enemy of more stages first,
  /// then in the order of the archive.
  final List<EventEnemy> enemies;

  /// How many enemies the levels name under ids the region's enemy tables
  /// do not have: a level's own copy of an enemy (`enemy_1303_mhshep_a`).
  /// They have no name and no page, so [enemies] leaves them out.
  final int variantCount;

  /// The stages with a battle whose level the index lacks.
  final int missingStages;

  static const empty = EventEnemyRoster();

  bool get isEmpty => enemies.isEmpty;
}

/// The level files of [event]'s stages, by stage id. A stage without a
/// battle, or one the region's stage table does not have, has none.
Map<String, String> eventLevelIds(
  EventEntry event,
  Iterable<StageSummary> stages,
) {
  final wanted = {
    for (final zone in event.zones)
      for (final stage in zone.stages) stage.stageId,
  };
  return {
    for (final stage in stages)
      if (stage.levelId case final levelId? when wanted.contains(stage.stageId))
        stage.stageId: levelId,
  };
}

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
  required Map<String, String> levelIds,
  required Map<String, LevelIndexEntry> levels,
  required Iterable<EnemyEntry> enemies,
}) {
  final counts = <String, int>{};
  final seen = <String>{};
  var missing = 0;
  for (final zone in event.zones) {
    for (final stage in zone.stages) {
      if (stage.isStory || !seen.add(stage.stageId)) {
        continue;
      }
      final level = levels[levelIndexKey(levelIds[stage.stageId] ?? '')];
      if (level == null) {
        missing++;
        continue;
      }
      for (final enemy in level.enemies) {
        counts[enemy.enemyId] = (counts[enemy.enemyId] ?? 0) + 1;
      }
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
    levels: await service.levels(region, levelIds.values),
    enemies: snapshot.enemies,
  );
}

/// [eventEnemiesOfProvider] of the selected region.
final eventEnemiesProvider = ofSelectedRegionFamily(eventEnemiesOfProvider);
