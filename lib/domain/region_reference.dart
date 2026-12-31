/// A region's names for the ids other snapshot blocks carry, and a few small
/// tables the tools read. Every map may be empty: a table part the region
/// lacks leaves its map empty.
class RegionReference {
  const RegionReference({
    this.powers = const {},
    this.subProfessions = const {},
    this.rooms = const {},
    this.races = const {},
    this.enemyGrades = const [],
    this.tiles = const {},
    this.traps = const {},
    this.trapDescriptions = const {},
    this.zoneOpenDays = const {},
    this.forcedOpen = const [],
  });

  /// Factions (nations, groups and teams alike) by id.
  final Map<String, PowerInfo> powers;

  /// Branches by id.
  final Map<String, SubProfessionInfo> subProfessions;

  /// Base room names by room id (`CONTROL`, `TRADING`, ...).
  final Map<String, String> rooms;

  /// Enemy race names by race id.
  final Map<String, String> races;

  /// The stat brackets behind the enemy archive's letter grades, in the
  /// table's order (highest grade first).
  final List<EnemyGradeRow> enemyGrades;

  /// Map tiles by tile key.
  final Map<String, TileInfo> tiles;

  /// Names of the devices a level places (`trap_*`), by id.
  final Map<String, String> traps;

  /// What those of [traps] do that the game describes, by id.
  final Map<String, String> trapDescriptions;

  /// The days a zone is open, by zone id, as the table numbers them
  /// (1 is Monday, 7 is Sunday).
  final Map<String, List<int>> zoneOpenDays;

  /// The periods in which zones are open every day.
  final List<ForcedOpenPeriod> forcedOpen;

  factory RegionReference.fromJson(Object? json) {
    if (json is! Map) {
      return const RegionReference();
    }
    return RegionReference(
      powers: _mapOf(json['powers'], PowerInfo.fromJson),
      subProfessions:
          _mapOf(json['subProfessions'], SubProfessionInfo.fromJson),
      rooms: _stringMap(json['rooms']),
      races: _stringMap(json['races']),
      enemyGrades: _list(json['enemyGrades'], EnemyGradeRow.fromJson),
      tiles: _mapOf(json['tiles'], TileInfo.fromJson),
      traps: _stringMap(json['traps']),
      trapDescriptions: _stringMap(json['trapDescriptions']),
      zoneOpenDays: {
        if (json['zoneOpenDays'] case final Map days)
          for (final MapEntry(:key, :value) in days.entries)
            if (key is String && value is List) key: _ints(value),
      },
      forcedOpen: _list(json['forcedOpen'], ForcedOpenPeriod.fromJson),
    );
  }

  /// Only the fields that differ from their defaults.
  Map<String, Object?> toJson() {
    return {
      if (powers.isNotEmpty)
        'powers': powers.map((key, value) => MapEntry(key, value.toJson())),
      if (subProfessions.isNotEmpty)
        'subProfessions':
            subProfessions.map((key, value) => MapEntry(key, value.toJson())),
      if (rooms.isNotEmpty) 'rooms': rooms,
      if (races.isNotEmpty) 'races': races,
      if (enemyGrades.isNotEmpty)
        'enemyGrades': enemyGrades.map((entry) => entry.toJson()).toList(),
      if (tiles.isNotEmpty)
        'tiles': tiles.map((key, value) => MapEntry(key, value.toJson())),
      if (traps.isNotEmpty) 'traps': traps,
      if (trapDescriptions.isNotEmpty) 'trapDescriptions': trapDescriptions,
      if (zoneOpenDays.isNotEmpty) 'zoneOpenDays': zoneOpenDays,
      if (forcedOpen.isNotEmpty)
        'forcedOpen': forcedOpen.map((entry) => entry.toJson()).toList(),
    };
  }
}

class PowerInfo {
  const PowerInfo({required this.name, this.level = 0, this.order = 0});

  final String name;

  /// 0 for a nation, 1 for a group, 2 for a team.
  final int level;

  /// The game's display order.
  final int order;

  factory PowerInfo.fromJson(Object? json) {
    final map = json is Map ? json : const <Object?, Object?>{};
    return PowerInfo(
      name: _string(map['name']),
      level: _int(map['level']),
      order: _int(map['order']),
    );
  }

  Map<String, Object?> toJson() {
    return {
      'name': name,
      if (level != 0) 'level': level,
      if (order != 0) 'order': order,
    };
  }
}

class SubProfessionInfo {
  const SubProfessionInfo({required this.name, this.damageKind = ''});

  final String name;

  /// See `OperatorFacets.damageKind`.
  final String damageKind;

  factory SubProfessionInfo.fromJson(Object? json) {
    final map = json is Map ? json : const <Object?, Object?>{};
    return SubProfessionInfo(
      name: _string(map['name']),
      damageKind: _string(map['damageKind']),
    );
  }

  Map<String, Object?> toJson() {
    return {
      'name': name,
      if (damageKind.isNotEmpty) 'damageKind': damageKind,
    };
  }
}

/// One letter grade of the enemy archive.
class EnemyGradeRow {
  const EnemyGradeRow({required this.grade, this.ranges = const {}});

  /// Such as `S+`.
  final String grade;

  /// The bracket per attribute, by the table's names (`maxHP`, `attack`,
  /// `def`, `magicRes`, `moveSpeed`, `attackSpeed`, ...).
  final Map<String, EnemyGradeRange> ranges;

  factory EnemyGradeRow.fromJson(Object? json) {
    final map = json is Map ? json : const <Object?, Object?>{};
    return EnemyGradeRow(
      grade: _string(map['grade']),
      ranges: _mapOf(map['ranges'], EnemyGradeRange.fromJson),
    );
  }

  Map<String, Object?> toJson() {
    return {
      'grade': grade,
      if (ranges.isNotEmpty)
        'ranges': ranges.map((key, value) => MapEntry(key, value.toJson())),
    };
  }
}

class EnemyGradeRange {
  const EnemyGradeRange({required this.min, required this.max});

  final double min;

  /// -1 for no upper bound.
  final double max;

  factory EnemyGradeRange.fromJson(Object? json) {
    final map = json is Map ? json : const <Object?, Object?>{};
    return EnemyGradeRange(
      min: _double(map['min']),
      max: _double(map['max']),
    );
  }

  Map<String, Object?> toJson() => {'min': min, 'max': max};
}

class TileInfo {
  const TileInfo({
    required this.name,
    this.description = '',
    this.isFunctional = false,
  });

  final String name;
  final String description;

  /// Whether the tile does something (the game lists those in a stage's
  /// tile legend).
  final bool isFunctional;

  factory TileInfo.fromJson(Object? json) {
    final map = json is Map ? json : const <Object?, Object?>{};
    return TileInfo(
      name: _string(map['name']),
      description: _string(map['description']),
      isFunctional: map['isFunctional'] == true,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'name': name,
      if (description.isNotEmpty) 'description': description,
      if (isFunctional) 'isFunctional': isFunctional,
    };
  }
}

class ForcedOpenPeriod {
  const ForcedOpenPeriod({
    required this.id,
    required this.startTime,
    required this.endTime,
    this.zoneIds = const [],
  });

  final String id;

  /// Epoch seconds, as the table gives them.
  final int startTime;
  final int endTime;
  final List<String> zoneIds;

  factory ForcedOpenPeriod.fromJson(Object? json) {
    final map = json is Map ? json : const <Object?, Object?>{};
    return ForcedOpenPeriod(
      id: _string(map['id']),
      startTime: _int(map['startTime']),
      endTime: _int(map['endTime']),
      zoneIds: _strings(map['zoneIds']),
    );
  }

  Map<String, Object?> toJson() {
    return {
      'id': id,
      'startTime': startTime,
      'endTime': endTime,
      if (zoneIds.isNotEmpty) 'zoneIds': zoneIds,
    };
  }
}

String _string(Object? value) => value is String ? value : '';

int _int(Object? value) => value is num ? value.toInt() : 0;

double _double(Object? value) => value is num ? value.toDouble() : 0;

List<String> _strings(Object? value) =>
    value is List ? value.whereType<String>().toList() : const [];

List<int> _ints(Object? value) => value is List
    ? [
        for (final entry in value)
          if (entry is num) entry.toInt(),
      ]
    : const [];

Map<String, String> _stringMap(Object? value) {
  return {
    if (value is Map)
      for (final MapEntry(:key, value: entry) in value.entries)
        if (key is String && entry is String) key: entry,
  };
}

Map<String, T> _mapOf<T>(Object? value, T Function(Object? json) convert) {
  return {
    if (value is Map)
      for (final MapEntry(:key, value: entry) in value.entries)
        if (key is String && entry is Map) key: convert(entry),
  };
}

List<T> _list<T>(Object? value, T Function(Object? json) convert) {
  return value is List
      ? [
          for (final entry in value)
            if (entry is Map) convert(entry),
        ]
      : const [];
}
