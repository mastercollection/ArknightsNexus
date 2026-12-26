import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/packs/events.dart';
import '../../domain/packs/level_index.dart';
import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/level_index_service.dart';
import '../../services/normalizers/stage_rune_applier.dart';
import '../events/events_providers.dart';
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

  static AppearanceGroupKind of(StageSummary stage) {
    switch (StageCategory.of(stage)) {
      case StageCategory.main:
        return main;
      case StageCategory.event:
        return event;
      case StageCategory.other:
        return switch (stage.stageType) {
          'CAMPAIGN' => annihilation,
          'DAILY' => supplies,
          'CLIMB_TOWER' => sss,
          _ => other,
        };
    }
  }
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

/// One stage an enemy appears in: a difficulty of an [AppearanceRow].
class AppearanceVariant {
  const AppearanceVariant({
    required this.stage,
    required this.spawn,
    this.count = 0,
    this.more = false,
    this.level = 0,
    this.difficulty,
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

  /// What tells the variant from the others of its row: its difficulty, or
  /// [label] where two stages play one level at the same difficulty. Both
  /// are null for a row that is only the ordinary stage.
  final StageDifficulty? difficulty;

  /// The code or name that tells the variant from the others.
  final String? label;
}

/// One operation with its variants: the stages that share a level file, and
/// the ones that play a file of their own under the same code (Adverse
/// Environment, Emergency Supply).
class AppearanceRow {
  const AppearanceRow(this.variants);

  /// Never empty, the ordinary stage first.
  final List<AppearanceVariant> variants;

  StageSummary get stage => variants.first.stage;
}

/// The rows of one episode, event, tower or supply zone.
class AppearanceZone {
  const AppearanceZone({required this.title, required this.rows});

  /// Null where the group needs no heading of its own (Annihilation, whose
  /// stage codes are the regions).
  final String? title;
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
      shown.add(AppearanceZone(title: zone.title, rows: rows));
    }
    return shown;
  }
}

/// Where one enemy appears.
class EnemyAppearances {
  const EnemyAppearances({this.groups = const [], this.modes = const {}});

  /// Without the empty ones.
  final List<AppearanceGroup> groups;

  /// The levels no stage of the table plays, counted per mode in the order
  /// of [AppearanceMode].
  final Map<AppearanceMode, int> modes;

  int get count => groups.fold(0, (sum, group) => sum + group.count);

  Iterable<AppearanceVariant> get variants => [
        for (final group in groups)
          for (final zone in group.zones)
            for (final row in zone.rows) ...row.variants,
      ];
}

/// The level index of a region joined with its stages: where each enemy
/// appears.
class EnemyAppearanceIndex {
  EnemyAppearanceIndex({
    required List<StageSummary> stages,
    required LevelIndex index,
    this.events,
  })  : _index = index,
        _stages = [
          for (final stage in stages)
            // A story environment stage names a level file that does not
            // exist; the game plays the standard stage's.
            if (stage.levelId != null && stage.diffGroup != 'EASY') stage,
        ];

  /// Names and dates of the event zones; null without the events pack.
  final EventsData? events;
  final LevelIndex _index;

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
    final modeCounts = <AppearanceMode, int>{};
    void add(LevelIndexEntry level, LevelIndexEnemy? enemy) {
      final stages = _byLevel[level.levelId];
      if (stages == null) {
        final mode = AppearanceMode.of(level.levelId);
        modeCounts[mode] = (modeCounts[mode] ?? 0) + 1;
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
      modes: {
        for (final mode in AppearanceMode.values)
          if (modeCounts[mode] case final count?) mode: count,
      },
    );
  }

  /// The [stages] of [level] the enemy appears in; [enemy] is null when the
  /// level spawns it without naming it.
  static List<AppearanceVariant> _levelVariants(
    LevelIndexEntry level,
    LevelIndexEnemy? enemy,
    List<StageSummary> stages,
  ) {
    final difficulties = {
      for (final stage in stages) stageRuneDifficulty(stage),
    };
    // The harder half of a co-op event shares the files of the easier one,
    // and the stage table calls both NORMAL: groups the file turns on for a
    // difficulty no stage claims belong to one of them, unknown which.
    final unclaimed = level.hiddenGroups.values.any(
      (masks) => masks.any(
        (mask) =>
            (mask == 'FOUR_STAR' || mask == 'SIX_STAR') &&
            !difficulties.contains(mask),
      ),
    );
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
        difficulty: unclaimed ? null : stageRuneDifficulty(stage),
      );
      if (variant != null) {
        variants.add(variant);
      }
    }
    return variants;
  }

  /// Null when the level spawns the enemy on other difficulties only.
  /// [difficulty] is null when the one the stage plays is not known.
  static AppearanceVariant? _variant(
    LevelIndexEntry level,
    LevelIndexEnemy? enemy,
    StageSummary stage, {
    required String? difficulty,
  }) {
    if (enemy == null) {
      return AppearanceVariant(stage: stage, spawn: AppearanceSpawn.possible);
    }
    // Without a difficulty only the groups that are on in all of them.
    final on = level.hiddenGroupsOn(difficulty ?? levelIndexAllDifficulties);
    final count = enemy.countWith(on);
    final optional = enemy.randomCount > 0 ||
        enemy.branchCount > 0 ||
        enemy.hiddenCounts.keys.any(
          (group) =>
              !on.contains(group) &&
              (difficulty == null || !level.hiddenGroups.containsKey(group)),
        );
    final AppearanceSpawn spawn;
    if (count > 0) {
      spawn = AppearanceSpawn.fixed;
    } else if (optional) {
      spawn = AppearanceSpawn.possible;
    } else if (enemy.isOnlyNamed) {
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
    );
  }

  /// Joins the levels of one operation: same zone and code (as
  /// `stageVariants` does), at difficulties the row does not have yet. The rounds of a boss event
  /// share a code at one difficulty and stay rows of their own.
  static List<AppearanceRow> _operations(List<_LevelRow> levels) {
    final operations = <String, List<List<AppearanceVariant>>>{};
    final all = <List<AppearanceVariant>>[];
    for (final level in levels) {
      final stage = level.variants.first.stage;
      final same = operations.putIfAbsent(
        '${stage.zoneId}|${stage.code}',
        () => [],
      );
      final own = {
        for (final variant in level.variants) StageDifficulty.of(variant.stage),
      };
      final open = same
          .where(
            (row) => !row.any(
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
  static List<AppearanceVariant> _labelled(List<AppearanceVariant> variants) {
    final sorted = [
      for (final difficulty in StageDifficulty.values)
        for (final variant in variants)
          if (StageDifficulty.of(variant.stage) == difficulty) variant,
    ];
    if (sorted.length == 1 &&
        StageDifficulty.of(sorted.first.stage) == StageDifficulty.normal) {
      return sorted;
    }
    bool differ(Object? Function(StageSummary stage) of) =>
        {for (final variant in sorted) of(variant.stage)}.length ==
        sorted.length;
    final String Function(StageSummary stage)? label = differ(
      StageDifficulty.of,
    )
        ? null
        : differ((stage) => stage.code)
            ? (stage) => stage.code
            : differ((stage) => stage.name)
                ? (stage) => stage.name
                : (stage) => '${stage.code} ${stage.name}';
    return [
      for (final variant in sorted)
        AppearanceVariant(
          stage: variant.stage,
          spawn: variant.spawn,
          count: variant.count,
          more: variant.more,
          level: variant.level,
          difficulty: label == null ? StageDifficulty.of(variant.stage) : null,
          label: label?.call(variant.stage),
        ),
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
                AppearanceZone(title: zone.title, rows: zone.rows),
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
        return (
          stage.zoneId,
          title ?? events?.zoneTitle(stage.zoneId) ?? stage.zoneId,
          0,
        );
      case AppearanceGroupKind.other:
        return (stage.zoneId, title, 0);
    }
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
final enemyAppearanceIndexProvider =
    FutureProvider<EnemyAppearanceIndex>((ref) async {
  final region = ref.watch(regionProvider);
  final service = ref.watch(levelIndexServiceProvider);
  final events = _orNull(ref.watch(eventsDataProvider.future));
  final snapshot = await ref.watch(regionSnapshotProvider.future);
  final index = await service.index(region);
  return EnemyAppearanceIndex(
    stages: snapshot?.stages ?? const [],
    index: index,
    events: await events,
  );
});

Future<T?> _orNull<T>(Future<T> future) async {
  try {
    return await future;
  } catch (_) {
    // The event pages show why; here only the headings are plainer.
    return null;
  }
}
