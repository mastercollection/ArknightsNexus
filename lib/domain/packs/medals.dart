/// The data of the `medals` pack: the medal book of a region and the medals
/// the regions ahead already have.
///
/// Texts are clean: line breaks are real ones and there is no markup. Names
/// in angle brackets (`<불을 쫓는 낙엽>`) are part of the text, so nothing may
/// parse it as markup again.
library;

/// A page of the medal book. The regions divide it differently, so a page is
/// known only by the id and the name the table gives it.
final class MedalType {
  const MedalType({
    required this.id,
    required this.name,
    this.unreleasedSource,
  });

  final String id;
  final String name;

  /// The region a page comes from that the region's own book lacks.
  final String? unreleasedSource;

  factory MedalType.fromJson(Object? json) {
    final map = json! as Map;
    return MedalType(
      id: map['id'] as String,
      name: map['name'] as String,
      unreleasedSource: map['src'] as String?,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        if (unreleasedSource != null) 'src': unreleasedSource,
      };
}

/// An event that gives medals.
final class MedalEvent {
  const MedalEvent({
    required this.id,
    required this.name,
    required this.startTime,
    this.isRerun = false,
    this.unreleasedSource,
  });

  final String id;
  final String name;

  /// Seconds since 1970, in the region the event comes from.
  final int startTime;
  final bool isRerun;
  final String? unreleasedSource;

  factory MedalEvent.fromJson(Object? json) {
    final map = json! as Map;
    return MedalEvent(
      id: map['id'] as String,
      name: map['name'] as String,
      startTime: map['start'] as int,
      isRerun: map['rerun'] == 1,
      unreleasedSource: map['src'] as String?,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'start': startTime,
        if (isRerun) 'rerun': 1,
        if (unreleasedSource != null) 'src': unreleasedSource,
      };
}

/// Medals that belong together, mostly those of one event.
final class MedalSet {
  const MedalSet({
    required this.id,
    required this.typeId,
    required this.name,
    this.description = '',
    this.medalIds = const [],
    this.eventIds = const [],
    this.unreleasedSource,
  });

  /// `medalGroupId`.
  final String id;

  /// The page of the book it is on.
  final String typeId;
  final String name;
  final String description;

  /// In the game's order, each advanced medal behind the one it betters.
  final List<String> medalIds;

  /// The events that give the set, newest first, then those only a region
  /// ahead has.
  final List<String> eventIds;
  final String? unreleasedSource;

  factory MedalSet.fromJson(Object? json) {
    final map = json! as Map;
    return MedalSet(
      id: map['id'] as String,
      typeId: map['type'] as String,
      name: map['name'] as String,
      description: map['text'] as String? ?? '',
      medalIds: _strings(map['medals']),
      eventIds: _strings(map['events']),
      unreleasedSource: map['src'] as String?,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'type': typeId,
        'name': name,
        if (description.isNotEmpty) 'text': description,
        'medals': medalIds,
        if (eventIds.isNotEmpty) 'events': eventIds,
        if (unreleasedSource != null) 'src': unreleasedSource,
      };
}

/// A time in which a medal can be earned, in seconds since 1970.
final class MedalPeriod {
  const MedalPeriod({this.start, this.end});

  /// Null when the table does not say since when.
  final int? start;

  /// Null when it has no end.
  final int? end;

  bool contains(int epochSeconds) =>
      (start == null || epochSeconds >= start!) &&
      (end == null || epochSeconds < end!);

  factory MedalPeriod.fromJson(Object? json) {
    final list = json! as List;
    return MedalPeriod(start: list[0] as int?, end: list[1] as int?);
  }

  Object toJson() => [start, end];

  @override
  bool operator ==(Object other) =>
      other is MedalPeriod && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'MedalPeriod($start, $end)';
}

final class Medal {
  const Medal({
    required this.id,
    required this.name,
    required this.typeId,
    this.setId,
    this.rank = 0,
    this.condition = '',
    this.description = '',
    this.requiredIds = const [],
    this.advancedId,
    this.originId,
    this.isHidden = false,
    this.periods,
    this.eventIds = const [],
    this.operatorId,
    this.storySetId,
    this.unreleasedSource,
  });

  final String id;
  final String name;

  /// The page of the book it is on ([MedalType.id]).
  final String typeId;

  /// Null for a medal of no set.
  final String? setId;

  /// 1 to 3, best last; 0 for a grade nobody knows. An advanced medal has
  /// the 2 its grade `T2D5` starts with.
  final int rank;

  /// How to get it, in the game's words. Empty for most medals that come
  /// with other medals: then [requiredIds] says it.
  final String condition;
  final String description;

  /// The medals it takes to get this one.
  final List<String> requiredIds;

  /// The better version of this medal, and the one this medal betters.
  final String? advancedId;
  final String? originId;

  /// Its name and condition are a surprise in the game.
  final bool isHidden;

  /// When it can be earned; null when the table sets no limit, empty when it
  /// is over and the table does not say since when. For an unreleased medal
  /// null too: the dates would be another region's.
  final List<MedalPeriod>? periods;

  /// The events that give it. A medal of a set has those of the set.
  final List<String> eventIds;

  /// Whose operator record the medal is for, and the story set of it.
  final String? operatorId;
  final String? storySetId;
  final String? unreleasedSource;

  bool get isAdvanced => originId != null;
  bool get isUnreleased => unreleasedSource != null;

  factory Medal.fromJson(Object? json) {
    final map = json! as Map;
    final story = map['story'] as List?;
    return Medal(
      id: map['id'] as String,
      name: map['name'] as String,
      typeId: map['type'] as String,
      setId: map['set'] as String?,
      rank: map['rank'] as int? ?? 0,
      condition: map['how'] as String? ?? '',
      description: map['text'] as String? ?? '',
      requiredIds: _strings(map['needs']),
      advancedId: map['up'] as String?,
      originId: map['of'] as String?,
      isHidden: map['hidden'] == 1,
      periods: switch (map['periods']) {
        final List<Object?> periods => [
            for (final period in periods) MedalPeriod.fromJson(period),
          ],
        _ => null,
      },
      eventIds: _strings(map['events']),
      operatorId: story?[0] as String?,
      storySetId: story?[1] as String?,
      unreleasedSource: map['src'] as String?,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'type': typeId,
        if (setId != null) 'set': setId,
        if (rank != 0) 'rank': rank,
        if (condition.isNotEmpty) 'how': condition,
        if (description.isNotEmpty) 'text': description,
        if (requiredIds.isNotEmpty) 'needs': requiredIds,
        if (advancedId != null) 'up': advancedId,
        if (originId != null) 'of': originId,
        if (isHidden) 'hidden': 1,
        if (periods case final periods?)
          'periods': [for (final period in periods) period.toJson()],
        if (eventIds.isNotEmpty) 'events': eventIds,
        if (storySetId != null) 'story': [operatorId, storySetId],
        if (unreleasedSource != null) 'src': unreleasedSource,
      };
}

final class MedalsData {
  MedalsData({
    this.types = const [],
    this.sets = const [],
    this.events = const [],
    this.medals = const [],
  });

  /// In the book's order, then those only a region ahead has.
  final List<MedalType> types;

  /// The region's own, newest first, then those of the regions ahead, which
  /// are the next to come first.
  final List<MedalSet> sets;
  final List<MedalEvent> events;

  /// The region's own page by page, then those of the regions ahead. An
  /// advanced medal follows the one it betters.
  final List<Medal> medals;

  late final Map<String, MedalType> _types = {
    for (final type in types) type.id: type,
  };
  late final Map<String, MedalSet> _sets = {
    for (final set in sets) set.id: set,
  };
  late final Map<String, MedalEvent> _events = {
    for (final event in events) event.id: event,
  };
  late final Map<String, Medal> _medals = {
    for (final medal in medals) medal.id: medal,
  };
  late final Map<String, MedalSet> _setOfEvent = {
    for (final set in sets)
      for (final eventId in set.eventIds) eventId: set,
  };

  MedalType? type(String id) => _types[id];
  MedalSet? set(String? id) => _sets[id];
  MedalEvent? event(String id) => _events[id];
  Medal? medal(String? id) => _medals[id];

  /// The set the event [eventId] gives; null when it gives none.
  MedalSet? setOfEvent(String eventId) => _setOfEvent[eventId];

  /// The medals of [set] in its order.
  List<Medal> medalsOf(MedalSet set) => [
        for (final id in set.medalIds)
          if (_medals[id] case final medal?) medal,
      ];

  factory MedalsData.fromJson(Map<String, Object?> json) {
    List<T> all<T>(String key, T Function(Object? json) read) => [
          for (final entry in json[key] as List? ?? const []) read(entry),
        ];
    return MedalsData(
      types: all('types', MedalType.fromJson),
      sets: all('sets', MedalSet.fromJson),
      events: all('events', MedalEvent.fromJson),
      medals: all('medals', Medal.fromJson),
    );
  }

  Map<String, Object?> toJson() => {
        'types': [for (final type in types) type.toJson()],
        'sets': [for (final set in sets) set.toJson()],
        'events': [for (final event in events) event.toJson()],
        'medals': [for (final medal in medals) medal.toJson()],
      };
}

List<String> _strings(Object? json) =>
    (json as List?)?.cast<String>() ?? const [];
