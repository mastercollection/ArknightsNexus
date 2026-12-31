import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data_sources/region_code.dart';
import '../../domain/packs/events.dart';
import '../../domain/packs/level_index.dart';
import '../../domain/stage.dart';
import '../../services/level_index_service.dart';
import '../../services/normalizers/stage_rune_applier.dart';
import '../events/events_providers.dart';
import '../shared/region_async.dart';
import '../shared/region_snapshot_providers.dart';
import '../stages/stage_format.dart';

/// The groups the stages of an enemy are listed in, in this order.
enum AppearanceGroupKind {
  main,
  event,
  annihilation,
  supplies,

  /// Stationary Security Service.
  sss,
  other;

  static AppearanceGroupKind of(StageSummary stage) =>
      switch (StageCategory.of(stage)) {
        StageCategory.main => main,
        StageCategory.event => event,
        StageCategory.annihilation => annihilation,
        StageCategory.supplies || StageCategory.chips => supplies,
        StageCategory.security => sss,
        StageCategory.other => other,
      };
}

/// Where the level index has levels that no stage of the stage table plays,
/// by the folder of the level file.
enum AppearanceMode {
  integratedStrategies,
  paradox,
  reclamation,
  contingency,
  hologram,
  stronghold,
  tutorial,

  /// Maps of an event that its stage list leaves out (April Fools' events,
  /// the drawn maps of a co-op event).
  event,
  other;

  static AppearanceMode of(String levelId) {
    final folders = levelIndexKey(levelId).split('/');
    if (folders.first == 'activities') {
      return folders.length > 1 && folders[1].contains('autochess')
          ? stronghold
          : event;
    }
    return switch (folders.length > 1 ? folders[1] : '') {
      'roguelike' => integratedStrategies,
      'memory' => paradox,
      'sandbox' => reclamation,
      'rune' || 'crisis' => contingency,
      'recalrune' => hologram,
      'training' => tutorial,
      _ => other,
    };
  }
}

/// The trials of a boss event ("Trials for Navigator") that repeat one code
/// and name with a level file each. The team trial between the first two
/// plays the file of [basic].
enum AppearanceTrial {
  basic,
  spectacular,

  /// The hardest one, of the last operation only; the tables do not name it.
  last;

  static final _pattern = RegExp(r'^act\d+bossrush_(ex|fin)?\d+$');

  /// Null for a stage of anything else.
  static AppearanceTrial? of(String stageId) {
    final match = _pattern.firstMatch(stageId);
    return match == null
        ? null
        : switch (match.group(1)) {
            'ex' => spectacular,
            'fin' => last,
            _ => basic,
          };
  }
}

/// How sure the level file is that an enemy comes.
enum AppearanceSpawn {
  /// The waves spawn it in every run.
  fixed,

  /// Only a random draw, a branch of the battle or a hidden group spawns it,
  /// and nothing in the level file says that it happens on this stage.
  possible,

  /// The level names it and spawns it nowhere: another enemy summons it, a
  /// rule outside the file places it, or it is a leftover.
  listed,
}

/// Where a level says otherwise than the enemy table about whether an enemy
/// counts towards the number of enemies of the stage.
enum AppearanceCounting {
  /// The enemy counts, but not here.
  notHere,

  /// The enemy does not count, but here it does.
  onlyHere,
}

/// One stage an enemy appears in: a difficulty of an [AppearanceRow].
class AppearanceVariant {
  const AppearanceVariant({
    required this.stage,
    required this.spawn,
    this.count = 0,
    this.more = false,
    this.level = 0,
    this.maySwap = false,
    this.counting,
    this.difficulty,
    this.trial,
    this.map,
    this.label,
  });

  final StageSummary stage;
  final AppearanceSpawn spawn;

  /// What the fixed waves of the stage spawn; 0 unless [spawn] is
  /// [AppearanceSpawn.fixed].
  final int count;

  /// Whether optional spawns may add to [count].
  final bool more;

  /// The reinforcement level the stage uses; 0 is the plain enemy.
  final int level;

  /// Whether a rule of the level puts another enemy in the place of this
  /// one, or this one in the place of another, on one of two difficulties
  /// the stage table does not tell apart (co-op events): [count] then holds
  /// for the waves as written only.
  final bool maySwap;

  /// Null where the enemy counts as the enemy table says.
  final AppearanceCounting? counting;

  /// What tells the variant from the others of its row: its difficulty, or
  /// one of [trial], [map] and [label] where stages of one difficulty share
  /// the row. All are null for a row that is only the ordinary stage.
  final StageDifficulty? difficulty;

  final AppearanceTrial? trial;

  /// The place, from 1, among the maps the stage table gives one code and
  /// name.
  final int? map;

  /// The code or name that tells the variant from the others.
  final String? label;

  AppearanceVariant _marked({
    StageDifficulty? difficulty,
    AppearanceTrial? trial,
    int? map,
    String? label,
  }) =>
      AppearanceVariant(
        stage: stage,
        spawn: spawn,
        count: count,
        more: more,
        level: level,
        maySwap: maySwap,
        counting: counting,
        difficulty: difficulty,
        trial: trial,
        map: map,
        label: label,
      );
}

/// One operation with its variants: the stages that share a level file, and
/// the ones that play a file of their own under the same code (Adverse
/// Environment, Emergency Supply, the trials of a boss event).
class AppearanceRow {
  const AppearanceRow(this.variants);

  /// Never empty, the ordinary stage first.
  final List<AppearanceVariant> variants;

  StageSummary get stage => variants.first.stage;
}

/// The rows of one episode, event, tower or supply zone.
class AppearanceZone {
  const AppearanceZone({
    required this.title,
    required this.rows,
    this.closedTower,
  });

  /// Null where the group needs no heading of its own (Annihilation, whose
  /// stage codes are the regions) and for a [closedTower].
  final String? title;

  /// The number of a Stationary Security Service tower the game has closed:
  /// the tower table drops it and its name, its stages stay.
  final int? closedTower;
  final List<AppearanceRow> rows;
}

class AppearanceGroup {
  const AppearanceGroup({required this.kind, required this.zones});

  final AppearanceGroupKind kind;
  final List<AppearanceZone> zones;

  /// Its rows: an operation counts once, whatever its variants.
  int get count => zones.fold(0, (sum, zone) => sum + zone.rows.length);

  /// The first [limit] rows, without the zones that then are empty.
  List<AppearanceZone> firstRows(int limit) {
    final shown = <AppearanceZone>[];
    var left = limit;
    for (final zone in zones) {
      if (left <= 0) {
        break;
      }
      final rows = zone.rows.take(left).toList();
      left -= rows.length;
      shown.add(
        AppearanceZone(
          title: zone.title,
          closedTower: zone.closedTower,
          rows: rows,
        ),
      );
    }
    return shown;
  }
}

/// Where one enemy appears.
class EnemyAppearances {
  const EnemyAppearances({this.groups = const [], this.modeLevels = const {}});

  /// Without the empty ones.
  final List<AppearanceGroup> groups;

  /// The levels no stage of the table plays, by their `levelIndexKey`, per
  /// mode in the order of [AppearanceMode].
  final Map<AppearanceMode, List<String>> modeLevels;

  /// How many [modeLevels] each mode has.
  Map<AppearanceMode, int> get modes => {
        for (final MapEntry(key: mode, value: levels) in modeLevels.entries)
          mode: levels.length,
      };

  int get count => groups.fold(0, (sum, group) => sum + group.count);

  Iterable<AppearanceVariant> get variants => [
        for (final group in groups)
          for (final zone in group.zones)
            for (final row in zone.rows) ...row.variants,
      ];
}

/// The level index of a region joined with its stages: where each enemy
/// appears. [notCounted] are the enemies the enemy table leaves out of the
/// number of enemies of a stage.
class EnemyAppearanceIndex {
  EnemyAppearanceIndex({
    required List<StageSummary> stages,
    required LevelIndex index,
    this.events,
    Set<String> notCounted = const {},
  })  : _index = index,
        _notCounted = notCounted,
        _stages = [
          for (final stage in stages)
            // A story environment stage names a level file that does not
            // exist; the game plays the standard stage's.
            if (stage.levelId != null && stage.diffGroup != 'EASY') stage,
        ];

  /// Names and dates of the event zones; null without the events pack.
  final EventsData? events;
  final LevelIndex _index;
  final Set<String> _notCounted;

  /// Whether the index says of any enemy that it does not count. One built
  /// before it knew says it of none, and then its silence about an enemy the
  /// table leaves out means nothing.
  late final bool _knowsCounting = _index.levels.values
      .any((level) => level.enemies.any((enemy) => enemy.notCounted));

  AppearanceCounting? _countingOf(LevelIndexEnemy? enemy) {
    if (enemy == null || !_knowsCounting) {
      return null;
    }
    final usually = _notCounted.contains(enemy.enemyId);
    return enemy.notCounted == usually
        ? null
        : usually
            ? AppearanceCounting.onlyHere
            : AppearanceCounting.notHere;
  }

  /// The stages with a level, in the order of the stage table.
  final List<StageSummary> _stages;

  /// The stages that play a level file, by [levelIndexKey].
  late final Map<String, List<StageSummary>> _byLevel = () {
    final byLevel = <String, List<StageSummary>>{};
    for (final stage in _stages) {
      (byLevel[levelIndexKey(stage.levelId!)] ??= []).add(stage);
    }
    return byLevel;
  }();

  late final Map<String, int> _levelOrder = {
    for (final (order, key) in _byLevel.keys.indexed) key: order,
  };

  /// The maps that share zone, code, name and difficulty and are different
  /// level files, in the order of the stage table: the place of each stage
  /// among them, from 1. Stages that share nothing are not in it.
  late final Map<String, int> _twins = () {
    final levels = <String, List<String>>{};
    String nameOf(StageSummary stage) =>
        '${_operationOf(stage)}|${stage.name}|${StageDifficulty.of(stage)}';
    for (final stage in _stages) {
      final same = levels[nameOf(stage)] ??= [];
      final key = levelIndexKey(stage.levelId!);
      if (!same.contains(key)) {
        same.add(key);
      }
    }
    return {
      for (final stage in _stages)
        if (levels[nameOf(stage)] case final same? when same.length > 1)
          stage.stageId: same.indexOf(levelIndexKey(stage.levelId!)) + 1,
    };
  }();

  static String _operationOf(StageSummary stage) =>
      '${stage.zoneId}|${stage.code}';

  /// How many level files the stage table names and the index lacks: the
  /// upstream data has no file for some old events, so an enemy may appear
  /// in stages the lists do not have.
  late final int missingLevels =
      _byLevel.keys.where((key) => !_index.levels.containsKey(key)).length;

  final _cache = <String, EnemyAppearances>{};

  EnemyAppearances of(String enemyId) =>
      _cache[enemyId] ??= _appearances(enemyId);

  EnemyAppearances _appearances(String enemyId) {
    final rows = <_LevelRow>[];
    final modeLevels = <AppearanceMode, List<String>>{};
    void add(LevelIndexEntry level, LevelIndexEnemy? enemy) {
      if (_notMaps.contains(level.levelId)) {
        return;
      }
      final stages = _byLevel[level.levelId];
      if (stages == null) {
        (modeLevels[AppearanceMode.of(level.levelId)] ??= [])
            .add(level.levelId);
        return;
      }
      final variants = _levelVariants(level, enemy, stages);
      if (variants.isNotEmpty) {
        rows.add(_LevelRow(_levelOrder[level.levelId]!, variants));
      }
    }

    for (final appearance in _index.appearancesOf(enemyId)) {
      add(appearance.level, appearance.enemy);
    }
    for (final level in _index.unnamedSpawnsOf(enemyId)) {
      add(level, null);
    }
    rows.sort((a, b) => a.order.compareTo(b.order));

    return EnemyAppearances(
      groups: _groups(_operations(rows)),
      modeLevels: {
        for (final mode in AppearanceMode.values)
          if (modeLevels[mode] case final levels?) mode: levels,
      },
    );
  }

  /// Files that lie among the levels and hold enemy data for them: nobody
  /// plays them.
  static const _notMaps = {
    'activities/act1autochess/level_autochess_enemy_data',
  };

  /// The [stages] of [level] the enemy appears in; [enemy] is null when the
  /// level spawns it without naming it.
  List<AppearanceVariant> _levelVariants(
    LevelIndexEntry level,
    LevelIndexEnemy? enemy,
    List<StageSummary> stages,
  ) {
    final difficulties = {
      for (final stage in stages) stageRuneDifficulty(stage),
    };
    // The harder half of a co-op event shares the files of the easier one,
    // and the stage table calls both NORMAL: what the file has for a
    // difficulty no stage claims belongs to one of them, unknown which.
    // What it has for NORMAL as well is in both.
    final unclaimed = {
      for (final difficulty in ['FOUR_STAR', 'SIX_STAR'])
        if (!difficulties.contains(difficulty) &&
            _differsFromNormal(level, difficulty))
          difficulty,
    };
    final sixStar = difficulties.contains('SIX_STAR');
    final counting = _countingOf(enemy);
    final variants = <AppearanceVariant>[];
    final seen = <String>{};
    for (final stage in stages) {
      // The team stage of a boss event repeats the ordinary one in
      // everything the list shows.
      if (!seen.add(
        '${stage.zoneId}|${stage.code}|${stage.name}|'
        '${StageDifficulty.of(stage)}',
      )) {
        continue;
      }
      final variant = _variant(
        level,
        enemy,
        stage,
        difficulty: stageRuneDifficulty(stage),
        unclaimed: unclaimed,
        sixStarShares: sixStar,
        counting: counting,
      );
      if (variant != null) {
        variants.add(variant);
      }
    }
    return variants;
  }

  /// Whether a rule of [level] names [difficulty] for a group or a
  /// replacement it does not have on NORMAL.
  static bool _differsFromNormal(LevelIndexEntry level, String difficulty) {
    if (level.hiddenGroups.values.any(
      (masks) => masks.contains(difficulty) && !masks.contains('NORMAL'),
    )) {
      return true;
    }
    final own = level.replacements[difficulty];
    final normal = level.replacementsOn('NORMAL');
    return own != null &&
        {...own.keys, ...normal.keys}.any((from) => own[from] != normal[from]);
  }

  /// Null when the level spawns the enemy on other difficulties only.
  /// [unclaimed] are the difficulties the stage may play instead of
  /// [difficulty]. [sixStarShares] says that a six-star stage plays the
  /// level too.
  static AppearanceVariant? _variant(
    LevelIndexEntry level,
    LevelIndexEnemy? enemy,
    StageSummary stage, {
    required String difficulty,
    required Set<String> unclaimed,
    required bool sixStarShares,
    required AppearanceCounting? counting,
  }) {
    if (enemy == null) {
      return AppearanceVariant(stage: stage, spawn: AppearanceSpawn.possible);
    }
    final known = unclaimed.isEmpty;
    // Only what holds on every difficulty it may be.
    final on = level.hiddenGroupsOn(difficulty);
    final swaps = {...level.replacementsOn(difficulty)};
    final maybeSwaps = <(String, String)>{};
    for (final other in unclaimed) {
      on.retainAll(level.hiddenGroupsOn(other));
      final there = level.replacementsOn(other);
      for (final MapEntry(key: from, value: to) in there.entries) {
        if (swaps[from] != to) {
          maybeSwaps.add((from, to));
        }
      }
      for (final MapEntry(key: from, value: to) in {...swaps}.entries) {
        if (there[from] != to) {
          maybeSwaps.add((from, to));
          swaps.remove(from);
        }
      }
    }

    // The entries whose spawns are this enemy: its own, unless a rule puts
    // another in its place, and those it takes the place of.
    final sources = [
      for (final source in level.enemies)
        if ((swaps[source.enemyId] ?? source.enemyId) == enemy.enemyId) source,
    ];
    final count = sources.fold(0, (sum, source) => sum + source.countWith(on));
    // A group no rule of the level turns on: in a level with a six-star
    // stage one of the conditions the player picks there does, elsewhere
    // something outside the file.
    final unruled = !sixStarShares || difficulty == 'SIX_STAR';
    final optional = sources.any(
      (source) =>
          source.randomCount > 0 ||
          source.branchCount > 0 ||
          source.hiddenCounts.keys.any(
            (group) =>
                !on.contains(group) &&
                (!known || unruled && !level.hiddenGroups.containsKey(group)),
          ),
    );
    bool comes(String enemyId) => level.enemy(enemyId)?.isOnlyNamed == false;
    final maySwap = maybeSwaps.any(
      (swap) =>
          (swap.$1 == enemy.enemyId || swap.$2 == enemy.enemyId) &&
          comes(swap.$1),
    );
    final AppearanceSpawn spawn;
    if (count > 0) {
      spawn = AppearanceSpawn.fixed;
    } else if (optional || maySwap) {
      spawn = AppearanceSpawn.possible;
    } else if (enemy.isOnlyNamed &&
        sources.every((source) => source.isOnlyNamed)) {
      spawn = AppearanceSpawn.listed;
    } else {
      return null;
    }
    return AppearanceVariant(
      stage: stage,
      spawn: spawn,
      count: count,
      more: count > 0 && optional,
      level: enemy.level,
      maySwap: maySwap,
      counting: counting,
    );
  }

  /// Joins the levels of one operation: same zone and code (as
  /// `stageVariants` does), at difficulties the row does not have yet or, for
  /// the maps of [_twins], under the same name.
  List<AppearanceRow> _operations(List<_LevelRow> levels) {
    final operations = <String, List<List<AppearanceVariant>>>{};
    final all = <List<AppearanceVariant>>[];
    for (final level in levels) {
      final stage = level.variants.first.stage;
      final same = operations.putIfAbsent(_operationOf(stage), () => []);
      final own = {
        for (final variant in level.variants) StageDifficulty.of(variant.stage),
      };
      final open = same
          .where(
            (row) =>
                _twins.containsKey(stage.stageId) &&
                    row.first.stage.name == stage.name ||
                !row.any(
                  (variant) => own.contains(StageDifficulty.of(variant.stage)),
                ),
          )
          .firstOrNull;
      if (open != null) {
        open.addAll(level.variants);
      } else {
        final row = [...level.variants];
        same.add(row);
        all.add(row);
      }
    }
    return [for (final row in all) AppearanceRow(_labelled(row))];
  }

  /// [variants] in the order of the difficulties, each with what tells it
  /// from the others.
  List<AppearanceVariant> _labelled(List<AppearanceVariant> variants) {
    final sorted = [
      for (final difficulty in StageDifficulty.values)
        for (final variant in variants)
          if (StageDifficulty.of(variant.stage) == difficulty) variant,
    ];
    // Also when it is alone: that the enemy is in one of them only is what
    // the row has to say.
    if (sorted.any((variant) => _twins.containsKey(variant.stage.stageId))) {
      return [
        for (final variant in sorted)
          if (AppearanceTrial.of(variant.stage.stageId) case final trial?)
            variant._marked(trial: trial)
          else
            variant._marked(map: _twins[variant.stage.stageId]),
      ];
    }
    if (sorted.length == 1 &&
        StageDifficulty.of(sorted.first.stage) == StageDifficulty.normal) {
      return sorted;
    }
    bool differ(Object? Function(StageSummary stage) of) =>
        {for (final variant in sorted) of(variant.stage)}.length ==
        sorted.length;
    if (differ(StageDifficulty.of)) {
      return [
        for (final variant in sorted)
          variant._marked(difficulty: StageDifficulty.of(variant.stage)),
      ];
    }
    final String Function(StageSummary stage) label =
        differ((stage) => stage.code)
            ? (stage) => stage.code
            : differ((stage) => stage.name)
                ? (stage) => stage.name
                : (stage) => '${stage.code} ${stage.name}';
    return [
      for (final variant in sorted)
        variant._marked(label: label(variant.stage)),
    ];
  }

  List<AppearanceGroup> _groups(List<AppearanceRow> rows) {
    final byKind = <AppearanceGroupKind, Map<String, _Zone>>{};
    for (final (order, row) in rows.indexed) {
      final stage = row.stage;
      final kind = AppearanceGroupKind.of(stage);
      final (key, title, rank) = _zoneOf(stage, kind);
      final zones = byKind[kind] ??= {};
      (zones[key] ??= _Zone(title, rank, order)).rows.add(row);
    }
    return [
      for (final kind in AppearanceGroupKind.values)
        if (byKind[kind] case final zones?)
          AppearanceGroup(
            kind: kind,
            zones: [
              for (final zone in zones.values.toList()..sort(_Zone.compare))
                AppearanceZone(
                  title: zone.title,
                  closedTower:
                      zone.title == null ? _closedTower(zone.rows) : null,
                  rows: zone.rows,
                ),
            ],
          ),
    ];
  }

  /// The heading [stage] goes under: what makes it one, its text, and its
  /// rank among the headings of the group: the lower the earlier. Equal ones
  /// keep the order of the stage table, which has newer events first, though
  /// not strictly.
  (String, String?, int) _zoneOf(StageSummary stage, AppearanceGroupKind kind) {
    final zoneName = stage.zoneName?.trim() ?? '';
    final title = zoneName.isEmpty ? null : zoneName;
    switch (kind) {
      case AppearanceGroupKind.main:
        return (stage.zoneId, title ?? stage.zoneId, _episode(stage.zoneId));
      case AppearanceGroupKind.event:
        final event = events?.eventOfZone(stage.zoneId);
        if (event == null) {
          final name = title ?? stage.zoneId;
          return ('zone:$name', name, 0);
        }
        return (
          event.id,
          events?.zoneTitle(stage.zoneId) ?? event.name,
          -event.startTime,
        );
      case AppearanceGroupKind.annihilation:
        return ('', null, 0);
      case AppearanceGroupKind.supplies || AppearanceGroupKind.sss:
        final name = title ?? events?.zoneTitle(stage.zoneId);
        return (
          stage.zoneId,
          // Without the events pack no tower has a name, closed or not.
          name ??
              (events == null || !_tower.hasMatch(stage.zoneId)
                  ? stage.zoneId
                  : null),
          0,
        );
      case AppearanceGroupKind.other:
        return (stage.zoneId, title, 0);
    }
  }

  static final _tower = RegExp(r'^tower_n_(\d+)$');

  /// The number of the tower of [rows], null for any other zone.
  static int? _closedTower(List<AppearanceRow> rows) {
    final match = _tower.firstMatch(rows.first.stage.zoneId);
    return match == null ? null : int.parse(match.group(1)!);
  }

  static final _numbered = RegExp(r'^main_(\d+)$');
  static final _numberedEvent = RegExp(r'^act(\d+)mainss');

  /// The place of a main story zone: `main_0` to `main_14`, then the
  /// chapters that opened as events (`act2mainss_zone1` is the fifteenth,
  /// and the table has the newest first).
  static int _episode(String zoneId) {
    if (_numbered.firstMatch(zoneId) case final match?) {
      return int.parse(match.group(1)!);
    }
    if (_numberedEvent.firstMatch(zoneId) case final match?) {
      return 1000 + int.parse(match.group(1)!);
    }
    return 1 << 20;
  }
}

/// The variants of one level file and its place in the stage table.
class _LevelRow {
  const _LevelRow(this.order, this.variants);

  final int order;
  final List<AppearanceVariant> variants;
}

class _Zone {
  _Zone(this.title, this.rank, this.order);

  final String? title;
  final int rank;
  final int order;
  final rows = <AppearanceRow>[];

  static int compare(_Zone a, _Zone b) {
    final byRank = a.rank.compareTo(b.rank);
    return byRank == 0 ? a.order.compareTo(b.order) : byRank;
  }
}

/// The selected region's level index joined with its stages. Fails with
/// `PackUnavailableFailure` where the index cannot be had; without the
/// events pack it goes by the zone names of the stage table.
final enemyAppearanceIndexOfProvider =
    FutureProvider.family<EnemyAppearanceIndex, RegionCode>((ref, region) {
  final service = ref.watch(levelIndexServiceProvider);
  final events = _orNull(ref.watch(eventsDataOfProvider(region).future));
  final snapshot = ref.watch(regionSnapshotOfProvider(region).future);
  return retriedOnReturn(ref, region, () async {
    final data = await snapshot;
    final index = await service.index(region);
    return EnemyAppearanceIndex(
      stages: data?.stages ?? const [],
      index: index,
      events: await events,
      notCounted: {
        for (final enemy in data?.enemies ?? const <EnemyEntry>[])
          if (enemy.notCounted) enemy.enemyId,
      },
    );
  });
});

/// [enemyAppearanceIndexOfProvider] of the selected region.
final enemyAppearanceIndexProvider =
    ofSelectedRegion(enemyAppearanceIndexOfProvider);

Future<T?> _orNull<T>(Future<T> future) async {
  try {
    return await future;
  } catch (_) {
    // The event pages show why; here only the headings are plainer.
    return null;
  }
}
