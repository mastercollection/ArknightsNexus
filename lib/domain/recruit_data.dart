/// What public recruitment offers in a region: its tags, the operators it
/// can return and the rarities each recruitment time allows.
///
/// Every rarity here is on the scale of `OperatorSummary.rarity` (1 to 6),
/// not the table's own 0 to 5.
class RecruitData {
  const RecruitData({
    this.tags = const [],
    this.pool = const [],
    this.bands = const [],
    this.specialTagRarities = const {},
    this.problem,
  });

  /// The tags at least one operator of [pool] answers to, in the table's
  /// order.
  final List<RecruitTag> tags;
  final List<RecruitPoolEntry> pool;

  /// Ordered by time, without gaps or overlap.
  final List<RecruitBand> bands;

  /// Tag id to the rarities it forces (Top Operator, Senior Operator).
  /// In JSON the keys are the ids as strings (`{"11": [6]}`): `jsonEncode`
  /// throws on a map with `int` keys, so [toJson] and [RecruitData.fromJson]
  /// convert.
  final Map<int, List<int>> specialTagRarities;

  /// Why the block is empty or incomplete; null when it is complete.
  final String? problem;

  /// This data with [added] at the end of the pool. An operator the pool
  /// already has stays as it is.
  RecruitData withAdded(List<RecruitPoolEntry> added) {
    final known = {for (final entry in pool) entry.operatorId};
    return RecruitData(
      tags: tags,
      pool: [
        ...pool,
        for (final entry in added)
          if (known.add(entry.operatorId)) entry,
      ],
      bands: bands,
      specialTagRarities: specialTagRarities,
      problem: problem,
    );
  }

  bool get isUsable => tags.isNotEmpty && pool.isNotEmpty;

  factory RecruitData.fromJson(Object? json) {
    if (json is! Map) {
      return const RecruitData();
    }
    final special = <int, List<int>>{};
    final rawSpecial = json['specialTagRarities'];
    if (rawSpecial is Map) {
      for (final MapEntry(:key, :value) in rawSpecial.entries) {
        final id = int.tryParse('$key');
        if (id != null) {
          special[id] = _ints(value);
        }
      }
    }
    final problem = json['problem'];
    return RecruitData(
      tags: _list(json['tags'], RecruitTag.fromJson),
      pool: _list(json['pool'], RecruitPoolEntry.fromJson),
      bands: _list(json['bands'], RecruitBand.fromJson),
      specialTagRarities: special,
      problem: problem is String ? problem : null,
    );
  }

  /// Only the fields that differ from their defaults.
  Map<String, Object?> toJson() {
    return {
      if (tags.isNotEmpty) 'tags': tags.map((entry) => entry.toJson()).toList(),
      if (pool.isNotEmpty) 'pool': pool.map((entry) => entry.toJson()).toList(),
      if (bands.isNotEmpty)
        'bands': bands.map((entry) => entry.toJson()).toList(),
      if (specialTagRarities.isNotEmpty)
        'specialTagRarities': {
          for (final entry in specialTagRarities.entries)
            '${entry.key}': entry.value,
        },
      if (problem != null) 'problem': problem,
    };
  }
}

class RecruitTag {
  const RecruitTag({required this.id, required this.name, this.group = 0});

  final int id;
  final String name;

  /// The table's `tagGroup`, as it is.
  final int group;

  factory RecruitTag.fromJson(Object? json) {
    final map = json is Map ? json : const <Object?, Object?>{};
    return RecruitTag(
      id: _int(map['id']),
      name: _string(map['name']),
      group: _int(map['group']),
    );
  }

  Map<String, Object?> toJson() {
    return {'id': id, 'name': name, if (group != 0) 'group': group};
  }
}

class RecruitPoolEntry {
  const RecruitPoolEntry({
    required this.operatorId,
    required this.rarity,
    this.tagIds = const [],
  });

  final String operatorId;

  /// Same scale as `OperatorSummary.rarity`.
  final int rarity;

  /// Every tag the operator answers to: its class, position and rarity tags
  /// and the ones the character table lists.
  final List<int> tagIds;

  factory RecruitPoolEntry.fromJson(Object? json) {
    final map = json is Map ? json : const <Object?, Object?>{};
    return RecruitPoolEntry(
      operatorId: _string(map['operatorId']),
      rarity: _int(map['rarity']),
      tagIds: _ints(map['tagIds']),
    );
  }

  Map<String, Object?> toJson() {
    return {
      'operatorId': operatorId,
      'rarity': rarity,
      if (tagIds.isNotEmpty) 'tagIds': tagIds,
    };
  }
}

/// The rarities a recruitment of [minMinutes] to [maxMinutes] can return
/// when no tag forces another.
class RecruitBand {
  const RecruitBand({
    required this.minMinutes,
    required this.maxMinutes,
    required this.minRarity,
    required this.maxRarity,
  });

  final int minMinutes;
  final int maxMinutes;
  final int minRarity;
  final int maxRarity;

  factory RecruitBand.fromJson(Object? json) {
    final map = json is Map ? json : const <Object?, Object?>{};
    return RecruitBand(
      minMinutes: _int(map['minMinutes']),
      maxMinutes: _int(map['maxMinutes']),
      minRarity: _int(map['minRarity']),
      maxRarity: _int(map['maxRarity']),
    );
  }

  Map<String, Object?> toJson() {
    return {
      'minMinutes': minMinutes,
      'maxMinutes': maxMinutes,
      'minRarity': minRarity,
      'maxRarity': maxRarity,
    };
  }
}

String _string(Object? value) => value is String ? value : '';

int _int(Object? value) => value is num ? value.toInt() : 0;

List<int> _ints(Object? value) => value is List
    ? [
        for (final entry in value)
          if (entry is num) entry.toInt(),
      ]
    : const [];

List<T> _list<T>(Object? value, T Function(Object? json) convert) {
  return value is List
      ? [
          for (final entry in value)
            if (entry is Map) convert(entry),
        ]
      : const [];
}
