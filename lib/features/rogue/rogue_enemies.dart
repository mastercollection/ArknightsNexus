import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/packs/level_index.dart';
import '../../domain/packs/rogue_guide.dart';
import '../../domain/stage.dart';
import '../../services/level_index_service.dart';
import '../shared/region_async.dart';
import '../shared/region_snapshot_providers.dart';
import 'rogue_filter.dart';
import 'rogue_providers.dart';

/// The mode whose grades make enemies stronger; the others have no such rule.
const rogueGradedMode = 'NORMAL';

/// An enemy of a theme at one reinforcement level, with the operations it is
/// in.
final class RogueEnemy {
  const RogueEnemy({
    required this.enemyId,
    required this.level,
    required this.name,
    required this.appearances,
    this.entry,
    this.variantOf,
    this.copyNumber,
  });

  final String enemyId;

  /// Its level in the enemy table; an enemy an operation uses at two levels
  /// is listed twice.
  final int level;
  final String name;

  /// What the region's enemy list says of it; null for an enemy only level
  /// files define.
  final EnemyEntry? entry;

  /// The listed enemy whose name it is shown with, when [entry] is null: its
  /// id with one more ending is a copy some level changes.
  final EnemyEntry? variantOf;

  /// Tells the copies of [variantOf] in the theme apart, from 1; null when
  /// there is one. Ours: the data has no names for them.
  final int? copyNumber;

  /// In the guide's order.
  final List<RogueEnemyAppearance> appearances;

  String get key => '$enemyId|$level';

  /// Whether only level files define it.
  bool get isVariant => entry == null;

  /// Its own numbers; null when only a level file has them.
  EnemyStats? get stats => entry?.levels[level];

  String? get levelType => (entry ?? variantOf)?.levelType;
}

/// An enemy in one operation, over the operation's level files.
final class RogueEnemyAppearance {
  const RogueEnemyAppearance({required this.operation, required this.spots});

  final RogueOperation operation;

  /// Never empty.
  final List<RogueEnemySpot> spots;

  /// Those that are played at the difficulty and can have the enemy there.
  List<RogueEnemySpot> spotsAt({required bool emergency}) => [
        for (final spot in spots)
          if ((!emergency || spot.layout.emergencyId != null) &&
              !spot.isOnlyAtOtherThan(emergency: emergency))
            spot,
      ];
}

/// An enemy in one level file.
final class RogueEnemySpot {
  const RogueEnemySpot({
    required this.layout,
    required this.number,
    required this.enemy,
    required this.level,
  });

  final RogueLayout layout;

  /// The number of the layout in its operation, from 1.
  final int number;
  final LevelIndexEnemy enemy;
  final LevelIndexEntry level;

  /// The spawns every run has at the difficulty.
  int countAt({required bool emergency}) =>
      enemy.countWith(level.hiddenGroupsOn(_difficulty(emergency)));

  /// Whether more may come: by chance, by an event of the battle or in a
  /// group that something outside the level file turns on. A group the file
  /// keeps for the other difficulty does not count.
  bool get mayHaveMore =>
      enemy.randomCount > 0 ||
      enemy.branchCount > 0 ||
      enemy.hiddenCounts.keys
          .any((group) => !level.hiddenGroups.containsKey(group));

  /// Whether the enemy only comes at the other difficulty.
  bool isOnlyAtOtherThan({required bool emergency}) =>
      !enemy.isOnlyNamed && !mayHaveMore && countAt(emergency: emergency) == 0;

  /// Whether the level changes the enemy: its numbers, abilities or name.
  bool get isChanged => enemy.overridden || enemy.ownData;

  /// Whether that changes HP, ATK, DEF or RES: the enemy table's do not hold
  /// here.
  bool get changesStats => enemy.changesStats;

  /// Whether the numbers the app has are those before a rule of the level.
  bool isBeforeRules({required bool emergency}) =>
      emergency || enemy.changedByRules;

  static String _difficulty(bool emergency) =>
      emergency ? 'FOUR_STAR' : 'NORMAL';
}

/// Whether a rule of the level changes the numbers of any of [appearances].
bool rogueBeforeRules(
  Iterable<RogueEnemyAppearance> appearances, {
  required bool emergency,
}) =>
    appearances.any(
      (appearance) => appearance
          .spotsAt(emergency: emergency)
          .any((spot) => spot.isBeforeRules(emergency: emergency)),
    );

/// The enemies of the operations of [guide]. [levels] is the level index by
/// [levelIndexKey]; an operation it lacks has no enemies here.
List<RogueEnemy> buildRogueEnemies(
  RogueGuide guide,
  Map<String, LevelIndexEntry> levels,
  Iterable<EnemyEntry> enemies,
) {
  final entries = {for (final enemy in enemies) enemy.enemyId: enemy};
  final found = <(String, int), List<RogueEnemyAppearance>>{};
  for (final operation in guide.operations) {
    final spots = <(String, int), List<RogueEnemySpot>>{};
    for (final (index, layout) in operation.layouts.indexed) {
      final level = levels[levelIndexKey(layout.levelId)];
      for (final enemy in level?.enemies ?? const <LevelIndexEnemy>[]) {
        (spots[(enemy.enemyId, enemy.level)] ??= []).add(
          RogueEnemySpot(
            layout: layout,
            number: index + 1,
            enemy: enemy,
            level: level!,
          ),
        );
      }
    }
    for (final MapEntry(:key, :value) in spots.entries) {
      (found[key] ??= [])
          .add(RogueEnemyAppearance(operation: operation, spots: value));
    }
  }

  EnemyEntry? variantOf(String id) {
    for (var end = id.lastIndexOf('_'); end > 0;) {
      final shorter = id.substring(0, end);
      if (entries[shorter] case final entry?) {
        return entry;
      }
      end = shorter.lastIndexOf('_');
    }
    return null;
  }

  final copies = <String, List<String>>{};
  for (final id in {for (final (id, _) in found.keys) id}) {
    if (entries[id] == null) {
      if (variantOf(id) case final entry?) {
        (copies[entry.enemyId] ??= []).add(id);
      }
    }
  }
  int? copyNumber(String id, EnemyEntry? of) => switch (copies[of?.enemyId]) {
        final ids? when ids.length > 1 => ids.indexOf(id) + 1,
        _ => null,
      };

  final rows = [
    for (final MapEntry(key: (id, level), value: appearances) in found.entries)
      () {
        final entry = entries[id];
        final variant = entry == null ? variantOf(id) : null;
        return RogueEnemy(
          enemyId: id,
          level: level,
          name: (entry ?? variant)?.name ?? id,
          entry: entry,
          variantOf: variant,
          copyNumber: copyNumber(id, variant),
          appearances: appearances,
        );
      }(),
  ];
  // The archive's order; what it does not list goes last.
  int order(RogueEnemy row) => switch ((row.entry ?? row.variantOf)?.sortId) {
        null || 0 => 1 << 30,
        final sortId => sortId,
      };
  final position = {for (final (i, row) in rows.indexed) row.key: i};
  return rows
    ..sort((a, b) {
      for (final compared in [
        order(a).compareTo(order(b)),
        // A copy stands behind the enemy it copies.
        (a.entry == null ? 1 : 0).compareTo(b.entry == null ? 1 : 0),
        a.enemyId == b.enemyId ? a.level.compareTo(b.level) : 0,
      ]) {
        if (compared != 0) {
          return compared;
        }
      }
      return position[a.key]!.compareTo(position[b.key]!);
    });
}

/// The enemies of a theme, by region and theme id. The level index is built
/// from the files of the region itself, so operations only a region ahead
/// has are not in it.
final rogueEnemiesOfProvider =
    FutureProvider.family<List<RogueEnemy>, (RegionCode, String)>(
        (ref, key) async {
  final (region, _) = key;
  ref.watch(dataRevisionProvider);
  final index = ref.watch(levelIndexServiceProvider);
  final guide = (await ref.watch(rogueGuideOfProvider(key).future)).released();
  final snapshot = await ref.watch(regionSnapshotOfProvider(region).future);
  return retriedOnReturn(ref, region, () async {
    final levels = await index.levels(region, [
      for (final operation in guide.operations)
        for (final layout in operation.layouts) layout.levelId,
    ]);
    return buildRogueEnemies(guide, levels, snapshot?.enemies ?? const []);
  });
});

/// [rogueEnemiesOfProvider] of the selected region.
final rogueEnemiesProvider = ofSelectedRegionFamily(rogueEnemiesOfProvider);

/// What the enemies tab shows and for which moment of a run it estimates.
@immutable
class RogueEnemyFilter {
  const RogueEnemyFilter({
    this.query = '',
    this.section,
    this.levelType,
    this.grade = 0,
    this.floor = 1,
    this.emergency = false,
  });

  final String query;

  /// A section of the operations tab; null for all.
  final String? section;

  /// `NORMAL`, `ELITE`, `BOSS`; null for all.
  final String? levelType;

  /// The difficulty grade and how many floors into the run the estimate is.
  final int grade;
  final int floor;

  /// The emergency versions of the operations.
  final bool emergency;

  RogueEnemyFilter copyWith({
    String? query,
    String? Function()? section,
    String? Function()? levelType,
    int? grade,
    int? floor,
    bool? emergency,
  }) =>
      RogueEnemyFilter(
        query: query ?? this.query,
        section: section == null ? this.section : section(),
        levelType: levelType == null ? this.levelType : levelType(),
        grade: grade ?? this.grade,
        floor: floor ?? this.floor,
        emergency: emergency ?? this.emergency,
      );
}

final rogueEnemyFilterProvider =
    StateProvider.autoDispose.family<RogueEnemyFilter, String>(
  (ref, topicId) => const RogueEnemyFilter(),
);

/// The section of the operations tab [operation] is in.
String rogueSectionOf(RogueOperation operation) =>
    operation.floor == null ? operation.group.name : 'floor${operation.floor}';

/// By operation id, a number for each operation of [guide] that shares its
/// name with another, from 1 in the order of the operations tab.
Map<String, int> rogueSameNameNumbers(RogueGuide guide) {
  final byName = <String, List<String>>{};
  for (final operation in guide.operations) {
    (byName[operation.name] ??= []).add(operation.id);
  }
  return {
    for (final ids in byName.values)
      if (ids.length > 1)
        for (final (index, id) in ids.indexed) id: index + 1,
  };
}

/// The appearances of [enemy] that [filter] asks for.
List<RogueEnemyAppearance> rogueAppearancesOf(
  RogueEnemy enemy,
  RogueEnemyFilter filter,
) =>
    [
      for (final appearance in enemy.appearances)
        if ((filter.section == null ||
                rogueSectionOf(appearance.operation) == filter.section) &&
            appearance.spotsAt(emergency: filter.emergency).isNotEmpty)
          appearance,
    ];

/// For how many of an enemy's operations the numbers of the enemy table are
/// the right ones.
enum RogueTableNumbers {
  /// No operation changes them.
  all,

  /// Some operations change them, see [RogueEnemySpot.changesStats].
  some,

  /// Every operation changes them: the table's numbers, and an estimate made
  /// from them, are right in none of them.
  none,
}

/// [RogueTableNumbers] over [appearances] at the difficulty.
RogueTableNumbers rogueTableNumbersOf(
  Iterable<RogueEnemyAppearance> appearances, {
  required bool emergency,
}) {
  final spots = [
    for (final appearance in appearances)
      ...appearance.spotsAt(emergency: emergency),
  ];
  final changed = spots.where((spot) => spot.changesStats).length;
  return switch (changed) {
    0 => RogueTableNumbers.all,
    _ when changed == spots.length => RogueTableNumbers.none,
    _ => RogueTableNumbers.some,
  };
}

/// The enemies [filter] leaves, each with the operations it asks for.
/// [anyType] ignores the rank, for the counts beside its options.
List<(RogueEnemy, List<RogueEnemyAppearance>)> applyRogueEnemyFilter(
  List<RogueEnemy> enemies,
  RogueEnemyFilter filter, {
  bool anyType = false,
}) {
  final query = filter.query.trim().toLowerCase();
  return [
    for (final enemy in enemies)
      if ((anyType ||
              filter.levelType == null ||
              enemy.levelType == filter.levelType) &&
          (query.isEmpty ||
              enemy.name.toLowerCase().contains(query) ||
              // A variant is found by the code of the enemy it copies.
              ((enemy.entry ?? enemy.variantOf)?.enemyIndex?.toLowerCase() ==
                  query) ||
              enemy.enemyId.contains(query)))
        if (rogueAppearancesOf(enemy, filter) case final appearances
            when appearances.isNotEmpty)
          (enemy, appearances),
  ];
}

/// The rules in effect at [grade]: each grade adds its own to those below.
List<RogueGrade> rogueGradesUpTo(RogueMode mode, int grade) => [
      for (final entry in mode.grades)
        if (entry.grade <= grade && stripRogueMarkup(entry.rule).isNotEmpty)
          entry,
    ];
