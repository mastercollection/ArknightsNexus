/// The Integrated Strategies themes of a region, the newest first.
final class RogueIndex {
  const RogueIndex({required this.topics});

  final List<RogueTopic> topics;

  /// Null for a theme the region does not have.
  RogueTopic? topic(String topicId) {
    for (final topic in topics) {
      if (topic.id == topicId) {
        return topic;
      }
    }
    return null;
  }

  factory RogueIndex.fromJson(Map<String, Object?> json) => RogueIndex(
        topics: [
          for (final topic in json['topics']! as List)
            RogueTopic.fromJson((topic as Map).cast()),
        ],
      );

  Map<String, Object?> toJson() => {
        'topics': [for (final topic in topics) topic.toJson()],
      };
}

/// One theme as the theme list shows it.
final class RogueTopic {
  const RogueTopic({
    required this.id,
    required this.name,
    required this.line,
    required this.startAt,
    required this.counts,
    this.ahead = const {},
  });

  /// `rogue_1`; also the shard of its guide and its events.
  final String id;
  final String name;

  /// The game's tagline.
  final String line;

  /// When the theme first opened, in epoch seconds.
  final int startAt;
  final RogueCounts counts;

  /// What a region that is ahead adds to [counts], by region code. Counted
  /// like [counts], and only there for what the region itself lacks.
  final Map<String, RogueCounts> ahead;

  factory RogueTopic.fromJson(Map<String, Object?> json) => RogueTopic(
        id: json['id']! as String,
        name: json['name']! as String,
        line: json['line'] as String? ?? '',
        startAt: (json['start']! as num).toInt(),
        counts: RogueCounts.fromJson(json['counts']),
        ahead: {
          for (final MapEntry(key: source, value: counts)
              in (json['ahead'] as Map? ?? const {}).entries)
            source as String: RogueCounts.fromJson(counts),
        },
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'line': line,
        'start': startAt,
        'counts': counts.toJson(),
        if (ahead.isNotEmpty)
          'ahead': {
            for (final MapEntry(key: source, value: counts) in ahead.entries)
              source: counts.toJson(),
          },
      };
}

/// How many entries the guide of a theme lists. An emergency operation, a
/// graded version of a collectible, a version of an encounter and an upgraded
/// squad count with the entry they belong to.
final class RogueCounts {
  const RogueCounts({
    this.operations = 0,
    this.relics = 0,
    this.events = 0,
    this.squads = 0,
    this.endings = 0,
  });

  final int operations;
  final int relics;
  final int events;
  final int squads;
  final int endings;

  bool get isEmpty => operations + relics + events + squads + endings == 0;

  RogueCounts operator -(RogueCounts other) => RogueCounts(
        operations: operations - other.operations,
        relics: relics - other.relics,
        events: events - other.events,
        squads: squads - other.squads,
        endings: endings - other.endings,
      );

  factory RogueCounts.fromJson(Object? json) {
    final list = [for (final n in json! as List) (n as num).toInt()];
    return RogueCounts(
      operations: list[0],
      relics: list[1],
      events: list[2],
      squads: list[3],
      endings: list[4],
    );
  }

  List<int> toJson() => [operations, relics, events, squads, endings];
}
