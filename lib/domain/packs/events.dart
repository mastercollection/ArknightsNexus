import '../stage.dart';

/// What kind of event the game files an event as.
enum EventKind {
  /// A side story: a story event with its own stages and shop.
  sideStory,

  /// An intermezzo: a story event the main story builds on.
  intermezzo,

  /// A vignette: a short story collection with drops in regular stages.
  vignette,

  /// A chapter of the main story that opens as an event.
  mainStory,

  /// Any other event with stages (Trials for Navigator, contests, modes on
  /// trial).
  special,

  /// Sign-in and login rewards.
  signIn,

  /// Mission lists, support campaigns and the rest.
  other;

  static EventKind parse(Object? name) {
    for (final kind in values) {
      if (kind.name == name) {
        return kind;
      }
    }
    return other;
  }
}

/// Where the stages, zones and drops of an event come from.
enum EventStageSource {
  /// The event's own zones in the stage table: what its run had.
  own,

  /// Its permanent record. The stage table gave the event's zones to the
  /// rerun, and the record's drops are the record's, not the run's.
  record,

  /// The zones of its rerun: the stage table has nothing else for an event
  /// whose rerun took its zones and which has no record yet.
  rerun;

  static EventStageSource parse(Object? name) {
    for (final source in values) {
      if (source.name == name) {
        return source;
      }
    }
    return own;
  }
}

/// One reward as the game's tables list it.
final class EventReward {
  const EventReward({
    required this.type,
    required this.id,
    this.count = 1,
    this.name,
  });

  /// `MATERIAL`, `ACTIVITY_ITEM`, `CHAR`, `FURN`, `CHAR_SKIN`,
  /// `PLAYER_AVATAR`, ...
  final String type;
  final String id;
  final int count;

  /// The name, when the tables the pack reads have one. The mission pack
  /// keeps names in [EventMissionsData.names] instead.
  final String? name;

  factory EventReward.fromJson(Object? json) {
    final list = json! as List;
    return EventReward(
      type: list[0] as String,
      id: list[1] as String,
      count: (list[2] as num).toInt(),
      name: list.length > 3 ? list[3] as String? : null,
    );
  }

  List<Object?> toJson() => [type, id, count, if (name != null) name];
}

/// A stage of an event zone.
final class EventStage {
  const EventStage({
    required this.stageId,
    required this.code,
    this.isStory = false,
    this.openAt,
  });

  /// The id in the region's stage table; Challenge Mode variants are left
  /// out.
  final String stageId;
  final String code;

  /// A stage without a battle.
  final bool isStory;

  /// Epoch seconds, when the stage opened later than its zone.
  final int? openAt;

  factory EventStage.fromJson(Object? json) {
    final list = json! as List;
    return EventStage(
      stageId: list[0] as String,
      code: list[1] as String,
      isStory: list.length > 2 && list[2] == 1,
      openAt: list.length > 3 ? (list[3] as num?)?.toInt() : null,
    );
  }

  List<Object?> toJson() => [
        stageId,
        code,
        if (isStory || openAt != null) isStory ? 1 : 0,
        if (openAt != null) openAt,
      ];
}

/// A part of an event with its own stage list.
final class EventZone {
  const EventZone({
    required this.zoneId,
    this.name,
    this.unlockText,
    this.openAt,
    this.stages = const [],
  });

  final String zoneId;
  final String? name;

  /// The condition the game shows on the zone while it is locked; null for
  /// a zone that only says "Locked".
  final String? unlockText;

  /// Epoch seconds; null for a zone of a permanent record.
  final int? openAt;
  final List<EventStage> stages;

  factory EventZone.fromJson(Object? json) {
    final map = json! as Map;
    return EventZone(
      zoneId: map['id'] as String,
      name: map['name'] as String?,
      unlockText: map['unlock'] as String?,
      openAt: (map['openAt'] as num?)?.toInt(),
      stages: _list(map['stages'], EventStage.fromJson),
    );
  }

  Map<String, Object?> toJson() => {
        'id': zoneId,
        if (name != null) 'name': name,
        if (unlockText != null) 'unlock': unlockText,
        if (openAt != null) 'openAt': openAt,
        if (stages.isNotEmpty)
          'stages': [for (final stage in stages) stage.toJson()],
      };
}

/// An item that exists only for one event: its currency, tokens, clues.
final class EventCurrency {
  const EventCurrency({
    required this.itemId,
    required this.name,
    this.iconId,
  });

  final String itemId;
  final String name;

  /// The icon's id when it is not [itemId] (a rerun reuses the icon of the
  /// first run).
  final String? iconId;

  factory EventCurrency.fromJson(Object? json) {
    final list = json! as List;
    return EventCurrency(
      itemId: list[0] as String,
      name: list[1] as String,
      iconId: list.length > 2 ? list[2] as String? : null,
    );
  }

  List<Object?> toJson() => [itemId, name, if (iconId != null) iconId];
}

/// An upgrade material of tier 3 or higher that the event's stages drop.
final class EventDrop {
  const EventDrop({
    required this.itemId,
    this.stageIds = const [],
    this.isRare = false,
  });

  final String itemId;

  /// The stages that drop it, in zone order.
  final List<String> stageIds;

  /// Only a rare extra drop of those stages, never their regular one.
  final bool isRare;

  factory EventDrop.fromJson(Object? json) {
    final list = json! as List;
    return EventDrop(
      itemId: list[0] as String,
      stageIds: _strings(list[1]),
      isRare: list.length > 2 && list[2] == 1,
    );
  }

  List<Object?> toJson() => [itemId, stageIds, if (isRare) 1];
}

/// An operator an event gives, or whose outfit it gives.
final class EventOperator {
  const EventOperator({required this.id, this.name, this.skinId});

  /// The operator's id.
  final String id;

  /// Null when the region's character table does not have the operator (an
  /// upcoming event of another region).
  final String? name;

  /// Set when the reward is this outfit and not the operator.
  final String? skinId;

  bool get isOutfit => skinId != null;

  factory EventOperator.fromJson(Object? json) {
    final list = json! as List;
    return EventOperator(
      id: list[0] as String,
      name: list.length > 1 ? list[1] as String? : null,
      skinId: list.length > 2 ? list[2] as String? : null,
    );
  }

  List<Object?> toJson() => [
        id,
        if (name != null || skinId != null) name,
        if (skinId != null) skinId,
      ];
}

/// A dated line of the event's banner: when a part of it opens.
final class EventTimeNode {
  const EventTimeNode({required this.at, required this.title});

  /// Epoch seconds.
  final int at;
  final String title;

  factory EventTimeNode.fromJson(Object? json) {
    final list = json! as List;
    return EventTimeNode(
      at: (list[0] as num).toInt(),
      title: list[1] as String,
    );
  }

  List<Object?> toJson() => [at, title];
}

/// What a sign-in or login event gives when every day is collected.
final class EventSignIn {
  const EventSignIn({this.days = 0, this.totals = const []});

  /// Orundum, as the sign-in lists name it.
  static const orundumId = '4003';

  /// Number of rewards to collect, one a day.
  final int days;

  /// The sum of every day's rewards, by item.
  final List<EventReward> totals;

  /// Orundum over the whole event; 0 when it gives none.
  int get orundum {
    for (final reward in totals) {
      if (reward.id == orundumId) {
        return reward.count;
      }
    }
    return 0;
  }

  factory EventSignIn.fromJson(Object? json) {
    final map = json! as Map;
    return EventSignIn(
      days: (map['days'] as num?)?.toInt() ?? 0,
      totals: _list(map['totals'], EventReward.fromJson),
    );
  }

  Map<String, Object?> toJson() => {
        'days': days,
        'totals': [for (final reward in totals) reward.toJson()],
      };
}

/// A reward of a permanent record, for a number of stars.
final class EventTrailReward {
  const EventTrailReward({required this.stars, required this.reward});

  final int stars;
  final EventReward reward;

  factory EventTrailReward.fromJson(Object? json) {
    final list = json! as List;
    return EventTrailReward(
      stars: (list[0] as num).toInt(),
      reward: EventReward.fromJson(list[1]),
    );
  }

  List<Object?> toJson() => [stars, reward.toJson()];
}

/// The permanent record of an event: where it can be played after its runs.
final class EventRetro {
  const EventRetro({
    required this.retroId,
    required this.name,
    required this.startTime,
    this.trailStartTime,
    this.trail = const [],
  });

  final String retroId;
  final String name;

  /// When the record opened, in epoch seconds.
  final int startTime;

  /// When its star rewards opened, when it has any.
  final int? trailStartTime;
  final List<EventTrailReward> trail;

  factory EventRetro.fromJson(Object? json) {
    final map = json! as Map;
    return EventRetro(
      retroId: map['id'] as String,
      name: map['name'] as String,
      startTime: (map['start'] as num).toInt(),
      trailStartTime: (map['trailStart'] as num?)?.toInt(),
      trail: _list(map['trail'], EventTrailReward.fromJson),
    );
  }

  Map<String, Object?> toJson() => {
        'id': retroId,
        'name': name,
        'start': startTime,
        if (trailStartTime != null) 'trailStart': trailStartTime,
        if (trail.isNotEmpty)
          'trail': [for (final reward in trail) reward.toJson()],
      };
}

/// The tables have no flag for a mode that stays: its end is a placeholder
/// decades away (2099). No event runs for years, so a period this long is
/// taken for "no end".
const _permanentSeconds = 5 * 365 * 24 * 60 * 60;

/// One event of the region, as its activity table lists it.
final class EventEntry {
  const EventEntry({
    required this.id,
    required this.name,
    required this.kind,
    required this.type,
    required this.startTime,
    required this.endTime,
    int? rewardEndTime,
    this.isRerun = false,
    this.originalId,
    this.rerunId,
    this.description,
    this.zones = const [],
    this.stageSource = EventStageSource.own,
    this.currencies = const [],
    this.drops = const [],
    this.operators = const [],
    this.timeline = const [],
    this.retroId,
    this.signIn,
    this.missionCount = 0,
  }) : rewardEndTime = rewardEndTime ?? endTime;

  final String id;
  final String name;
  final EventKind kind;

  /// The table's own type (`TYPE_ACT9D0`, `CHECKIN_ONLY`, ...).
  final String type;

  /// Epoch seconds. [endTime] is the table's own, also when it is only a
  /// placeholder; see [isPermanent].
  final int startTime;
  final int endTime;

  /// Until when rewards can be claimed; [endTime] when the table gives no
  /// later time.
  final int rewardEndTime;
  final bool isRerun;

  /// For a rerun: the first run, when the tables link the two.
  final String? originalId;

  /// For a first run: its rerun.
  final String? rerunId;

  /// The story archive's blurb.
  final String? description;
  final List<EventZone> zones;

  /// Where [zones] and [drops] come from.
  final EventStageSource stageSource;
  final List<EventCurrency> currencies;
  final List<EventDrop> drops;

  /// The operators the event gives, mission rewards first.
  final List<EventOperator> operators;

  /// Empty unless the banner dates more than the event's start.
  final List<EventTimeNode> timeline;

  /// Key into [EventsData.retros].
  final String? retroId;
  final EventSignIn? signIn;

  /// Number of missions in the mission pack.
  final int missionCount;

  /// Stages with a battle.
  int get stageCount {
    var count = 0;
    for (final zone in zones) {
      for (final stage in zone.stages) {
        if (!stage.isStory) {
          count++;
        }
      }
    }
    return count;
  }

  bool get hasStages => zones.any((zone) => zone.stages.isNotEmpty);

  /// Whether the event has no end: a mode that stays once it opened. Its
  /// [endTime] is a placeholder, not a date to show or to count down to.
  /// Inferred from the length of the period; the tables do not say it.
  bool get isPermanent => endTime - startTime > _permanentSeconds;

  /// Whether the event runs at [epochSeconds].
  bool isOpenAt(int epochSeconds) =>
      startTime <= epochSeconds && epochSeconds <= endTime;

  /// Whether the event is over but its rewards can still be claimed.
  bool isClaimableAt(int epochSeconds) =>
      endTime < epochSeconds && epochSeconds <= rewardEndTime;

  factory EventEntry.fromJson(Object? json) {
    final map = json! as Map;
    final signIn = map['signIn'];
    return EventEntry(
      id: map['id'] as String,
      name: map['name'] as String,
      kind: EventKind.parse(map['kind']),
      type: map['type'] as String? ?? '',
      startTime: (map['start'] as num).toInt(),
      endTime: (map['end'] as num).toInt(),
      rewardEndTime: (map['rewardEnd'] as num?)?.toInt(),
      isRerun: map['rerun'] == true,
      originalId: map['original'] as String?,
      rerunId: map['rerunId'] as String?,
      description: map['desc'] as String?,
      zones: _list(map['zones'], EventZone.fromJson),
      stageSource: EventStageSource.parse(map['stageSource']),
      currencies: _list(map['currencies'], EventCurrency.fromJson),
      drops: _list(map['drops'], EventDrop.fromJson),
      operators: _list(map['operators'], EventOperator.fromJson),
      timeline: _list(map['timeline'], EventTimeNode.fromJson),
      retroId: map['retro'] as String?,
      signIn: signIn == null ? null : EventSignIn.fromJson(signIn),
      missionCount: (map['missions'] as num?)?.toInt() ?? 0,
    );
  }

  /// Only the fields that differ from their defaults.
  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'kind': kind.name,
        'type': type,
        'start': startTime,
        'end': endTime,
        if (rewardEndTime != endTime) 'rewardEnd': rewardEndTime,
        if (isRerun) 'rerun': true,
        if (originalId != null) 'original': originalId,
        if (rerunId != null) 'rerunId': rerunId,
        if (description != null) 'desc': description,
        if (zones.isNotEmpty)
          'zones': [for (final zone in zones) zone.toJson()],
        if (stageSource != EventStageSource.own)
          'stageSource': stageSource.name,
        if (currencies.isNotEmpty)
          'currencies': [for (final entry in currencies) entry.toJson()],
        if (drops.isNotEmpty)
          'drops': [for (final drop in drops) drop.toJson()],
        if (operators.isNotEmpty)
          'operators': [for (final entry in operators) entry.toJson()],
        if (timeline.isNotEmpty)
          'timeline': [for (final node in timeline) node.toJson()],
        if (retroId != null) 'retro': retroId,
        if (signIn != null) 'signIn': signIn!.toJson(),
        if (missionCount != 0) 'missions': missionCount,
      };
}

/// An event a region ahead of this one has and this one does not yet.
final class UpcomingEvent {
  const UpcomingEvent({
    required this.id,
    required this.name,
    required this.kind,
    required this.type,
    required this.sourceStartTime,
    required this.sourceEndTime,
    this.estimatedStartTime,
    this.isRerun = false,
    this.hasStages = false,
    this.operatorIds = const [],
    this.farmStages = const [],
    required this.unreleasedSource,
  });

  final String id;

  /// The official name in the source region's language.
  final String name;
  final EventKind kind;
  final String type;

  /// When it ran in the source region, in epoch seconds.
  final int sourceStartTime;
  final int sourceEndTime;

  /// Whether it has no end in the source region; see
  /// [EventEntry.isPermanent].
  bool get isPermanent => sourceEndTime - sourceStartTime > _permanentSeconds;

  /// An estimate, never a date the game gave: [sourceStartTime] plus the
  /// usual delay between the two regions. Null without enough shared events
  /// to measure the delay.
  final int? estimatedStartTime;
  final bool isRerun;
  final bool hasStages;

  /// The operators its missions give, by id.
  final List<String> operatorIds;

  /// Its stages that cost sanity and drop upgrade materials of tier 3 or
  /// higher, as the source region has them, in the table's order. Empty
  /// for an event without such drops, and in a pack written before the
  /// field was added.
  final List<UpcomingFarmStage> farmStages;

  /// Region code (`en` or `cn`) the entry comes from.
  final String unreleasedSource;

  factory UpcomingEvent.fromJson(Object? json) {
    final map = json! as Map;
    return UpcomingEvent(
      id: map['id'] as String,
      name: map['name'] as String,
      kind: EventKind.parse(map['kind']),
      type: map['type'] as String? ?? '',
      sourceStartTime: (map['start'] as num).toInt(),
      sourceEndTime: (map['end'] as num).toInt(),
      estimatedStartTime: (map['estimate'] as num?)?.toInt(),
      isRerun: map['rerun'] == true,
      hasStages: map['stages'] == true,
      operatorIds: _strings(map['operators']),
      farmStages: _list(map['farm'], UpcomingFarmStage.fromJson),
      unreleasedSource: map['unreleasedSource'] as String,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'kind': kind.name,
        'type': type,
        'start': sourceStartTime,
        'end': sourceEndTime,
        if (estimatedStartTime != null) 'estimate': estimatedStartTime,
        if (isRerun) 'rerun': true,
        if (hasStages) 'stages': true,
        if (operatorIds.isNotEmpty) 'operators': operatorIds,
        if (farmStages.isNotEmpty)
          'farm': [for (final stage in farmStages) stage.toJson()],
        'unreleasedSource': unreleasedSource,
      };
}

/// A stage of an [UpcomingEvent] worth its sanity for materials.
final class UpcomingFarmStage {
  const UpcomingFarmStage({
    required this.stageId,
    required this.code,
    required this.sanity,
    required this.drops,
  });

  /// The stage's id in the source region. A rerun has the ids of the first
  /// run, which this region may know.
  final String stageId;
  final String code;
  final int sanity;
  final List<UpcomingFarmDrop> drops;

  factory UpcomingFarmStage.fromJson(Object? json) {
    final list = json! as List;
    return UpcomingFarmStage(
      stageId: list[0] as String,
      code: list[1] as String,
      sanity: (list[2] as num).toInt(),
      drops: _list(list[3], UpcomingFarmDrop.fromJson),
    );
  }

  List<Object?> toJson() => [
        stageId,
        code,
        sanity,
        [for (final drop in drops) drop.toJson()],
      ];
}

/// A material an [UpcomingFarmStage] drops as its own drop.
final class UpcomingFarmDrop {
  const UpcomingFarmDrop({
    required this.itemId,
    required this.occPercent,
    this.isRare = false,
  });

  final String itemId;

  /// The game's word for how often it drops: `ALWAYS`, `ALMOST`, `USUAL`,
  /// `OFTEN` or `SOMETIMES`. No number stands behind it.
  final String occPercent;

  /// The stage's rare extra (`SPECIAL`), not its regular drop.
  final bool isRare;

  factory UpcomingFarmDrop.fromJson(Object? json) {
    final list = json! as List;
    return UpcomingFarmDrop(
      itemId: list[0] as String,
      occPercent: list[1] as String,
      isRare: list.length > 2 && list[2] == 1,
    );
  }

  List<Object?> toJson() => [itemId, occPercent, if (isRare) 1];
}

/// The reward of an Annihilation kill count reached for the first time.
final class AnnihilationStep {
  const AnnihilationStep({required this.kills, this.rewards = const []});

  final int kills;
  final List<EventReward> rewards;

  factory AnnihilationStep.fromJson(Object? json) {
    final list = json! as List;
    return AnnihilationStep(
      kills: (list[0] as num).toInt(),
      rewards: _list(list[1], EventReward.fromJson),
    );
  }

  List<Object?> toJson() => [
        kills,
        [for (final reward in rewards) reward.toJson()],
      ];
}

/// A period in epoch seconds; [end] is null for "never closes".
final class EventWindow {
  const EventWindow({required this.start, this.end});

  final int start;
  final int? end;

  bool contains(int epochSeconds) =>
      start <= epochSeconds && (end == null || epochSeconds <= end!);

  factory EventWindow.fromJson(Object? json) {
    final list = json! as List;
    return EventWindow(
      start: (list[0] as num).toInt(),
      end: list.length > 1 ? (list[1] as num?)?.toInt() : null,
    );
  }

  List<Object?> toJson() => [start, if (end != null) end];
}

/// An Annihilation operation: its first-clear ladder and, for a rotating
/// one, when it is the open one.
final class AnnihilationEntry {
  const AnnihilationEntry({
    required this.stageId,
    this.ladder = const [],
    this.windows = const [],
  });

  final String stageId;
  final List<AnnihilationStep> ladder;
  final List<EventWindow> windows;

  bool isOpenAt(int epochSeconds) =>
      windows.any((window) => window.contains(epochSeconds));
}

/// The permanent modes that open in seasons.
enum EventModeKind {
  /// Integrated Strategies.
  integratedStrategies,

  /// Contingency Contract.
  contingencyContract,

  /// Reclamation Algorithm.
  reclamationAlgorithm;

  /// Null for a mode this version does not know.
  static EventModeKind? tryParse(Object? name) {
    for (final kind in values) {
      if (kind.name == name) {
        return kind;
      }
    }
    return null;
  }
}

/// A season of a permanent mode: a theme of Integrated Strategies, a
/// contract, a theme of Reclamation Algorithm. The activity table lists its
/// banner but no event for it.
final class EventModeWindow {
  const EventModeWindow({
    required this.id,
    required this.kind,
    required this.start,
    required this.end,
    required this.nodes,
    this.topicId,
  });

  final String id;
  final EventModeKind kind;

  /// Epoch seconds; the window is open at [end] too.
  final int start;
  final int end;

  /// The theme of Integrated Strategies (`rogue_6`) it opens; null for the
  /// other modes.
  final String? topicId;

  /// The dated lines of the banner, earliest first and never empty.
  final List<EventTimeNode> nodes;

  /// The first line of the banner. The table has no name for a season; this
  /// is the sentence the game announces it with, name included.
  String get name => nodes.first.title;

  /// Whether it has no end; see [EventEntry.isPermanent].
  bool get isPermanent => end - start > _permanentSeconds;

  bool isOpenAt(int epochSeconds) =>
      start <= epochSeconds && epochSeconds <= end;

  /// The line of the banner that applies at [epochSeconds], when it is a
  /// later one than [name].
  String? noticeAt(int epochSeconds) {
    String? notice;
    for (final node in nodes.skip(1)) {
      if (node.at <= epochSeconds) {
        notice = node.title;
      }
    }
    return notice;
  }

  /// Null for a mode this version does not know, or without a name.
  static EventModeWindow? tryParse(Object? json) {
    final map = json! as Map;
    final kind = EventModeKind.tryParse(map['kind']);
    final nodes = _list(map['nodes'], EventTimeNode.fromJson);
    if (kind == null || nodes.isEmpty) {
      return null;
    }
    return EventModeWindow(
      id: map['id'] as String,
      kind: kind,
      start: (map['start'] as num).toInt(),
      end: (map['end'] as num).toInt(),
      topicId: map['topic'] as String?,
      nodes: nodes,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'kind': kind.name,
        'start': start,
        'end': end,
        if (topicId != null) 'topic': topicId,
        'nodes': [for (final node in nodes) node.toJson()],
      };
}

/// The `events` pack: every event of a region, the events regions ahead of
/// it already had, the seasons of the permanent modes, and the names other
/// pages need for event, tower and Annihilation zones.
final class EventsData {
  EventsData({
    this.events = const [],
    this.upcoming = const [],
    this.retros = const {},
    this.zoneNames = const {},
    this.annihilations = const [],
    this.modeWindows = const [],
    this.recordCosts = const {},
    this.recordRewards = const {},
  });

  /// Newest first.
  final List<EventEntry> events;

  /// Soonest first.
  final List<UpcomingEvent> upcoming;

  /// By record id.
  final Map<String, EventRetro> retros;

  /// Names of the zones that are not event zones: an SSS tower's name by
  /// its zone id, an Annihilation zone's region name.
  final Map<String, String> zoneNames;
  final List<AnnihilationEntry> annihilations;

  /// The recent seasons of the permanent modes, soonest first. Empty in a
  /// pack written before they were added.
  final List<EventModeWindow> modeWindows;

  /// The sanity cost of a stage in its permanent record, by stage id. Only
  /// where it differs from the stage table's; a stage that is missing here
  /// costs the same in both.
  final Map<String, int> recordCosts;

  /// Every reward a stage gives in its permanent record, by stage id. Only
  /// where the list differs from the stage table's, which is the event's.
  final Map<String, List<StageReward>> recordRewards;

  late final Map<String, EventEntry> _byId = {
    for (final event in events) event.id: event,
  };

  late final Map<String, EventEntry> _byZone = () {
    final byZone = <String, EventEntry>{};
    for (final event in events) {
      // A first run that shows its rerun's zones does not own them.
      if (event.stageSource == EventStageSource.rerun) {
        continue;
      }
      for (final zone in event.zones) {
        if (zone.zoneId.isNotEmpty) {
          byZone.putIfAbsent(zone.zoneId, () => event);
        }
      }
    }
    return byZone;
  }();

  EventEntry? event(String id) => _byId[id];

  /// An event of a region ahead that this region does not have yet.
  UpcomingEvent? upcomingEvent(String id) {
    for (final event in upcoming) {
      if (event.id == id) {
        return event;
      }
    }
    return null;
  }

  /// The event a stage's zone belongs to: the run that owns an event zone,
  /// the first run for a zone of a permanent record.
  EventEntry? eventOfZone(String zoneId) => _byZone[zoneId];

  /// What to call a zone the stage table leaves nameless: the event, the
  /// tower or the Annihilation region.
  String? zoneTitle(String zoneId) {
    final event = _byZone[zoneId];
    if (event == null) {
      return zoneNames[zoneId];
    }
    if (event.stageSource == EventStageSource.record) {
      return retros[event.retroId]?.name ?? event.name;
    }
    return event.name;
  }

  /// The events that run at [epochSeconds], the one ending first first.
  ///
  /// A mode that stays ([EventEntry.isPermanent]) has no end to count down
  /// to and is left out unless [includePermanent] is set; it then comes
  /// last.
  List<EventEntry> openAt(int epochSeconds, {bool includePermanent = false}) {
    return [
      for (final event in events)
        if (event.isOpenAt(epochSeconds) &&
            (includePermanent || !event.isPermanent))
          event,
    ]..sort((a, b) => a.endTime.compareTo(b.endTime));
  }

  AnnihilationEntry? annihilation(String stageId) {
    for (final entry in annihilations) {
      if (entry.stageId == stageId) {
        return entry;
      }
    }
    return null;
  }

  factory EventsData.fromJson(Map<String, Object?> json) {
    final ladders = _list(
      json['ladders'],
      (ladder) => _list(ladder, AnnihilationStep.fromJson),
    );
    return EventsData(
      events: _list(json['events'], EventEntry.fromJson),
      upcoming: _list(json['upcoming'], UpcomingEvent.fromJson),
      retros: {
        for (final retro in _list(json['retros'], EventRetro.fromJson))
          retro.retroId: retro,
      },
      zoneNames: {
        for (final MapEntry(:key, :value)
            in (json['zoneNames'] as Map? ?? const {}).entries)
          key as String: value as String,
      },
      annihilations: _list(json['annihilations'], (entry) {
        final list = entry! as List;
        final ladder = (list[1] as num).toInt();
        return AnnihilationEntry(
          stageId: list[0] as String,
          ladder: ladder < 0 ? const [] : ladders[ladder],
          windows:
              list.length > 2 ? _list(list[2], EventWindow.fromJson) : const [],
        );
      }),
      modeWindows: [
        ..._list(json['modeWindows'], EventModeWindow.tryParse).nonNulls,
      ],
      recordCosts: {
        for (final MapEntry(:key, :value)
            in (json['recordCosts'] as Map? ?? const {}).entries)
          key as String: (value as num).toInt(),
      },
      recordRewards: _recordRewards(json['recordRewards']),
    );
  }

  static Map<String, List<StageReward>> _recordRewards(Object? json) {
    if (json is! Map) {
      return const {};
    }
    final lists = _list(
      json['lists'],
      (list) => _list(list, (entry) {
        final fields = entry! as List;
        return StageReward(
          type: fields[0] as String,
          id: fields[1] as String,
          dropType: fields[2] as String,
          occPercent: fields[3] as String,
        );
      }),
    );
    return {
      for (final MapEntry(:key, :value)
          in (json['stages'] as Map? ?? const {}).entries)
        key as String: lists[(value as num).toInt()],
    };
  }

  /// Stages share a few hundred reward lists, so each distinct list is
  /// written once and a stage names it by its index.
  Map<String, Object?> _recordRewardsJson() {
    final indexes = <String, int>{};
    final lists = <Object?>[];
    final stages = <String, int>{};
    for (final MapEntry(key: stageId, value: rewards)
        in recordRewards.entries) {
      final json = [
        for (final reward in rewards)
          [reward.type, reward.id, reward.dropType, reward.occPercent],
      ];
      stages[stageId] = indexes.putIfAbsent('$json', () {
        lists.add(json);
        return lists.length - 1;
      });
    }
    return {'lists': lists, 'stages': stages};
  }

  /// Annihilation operations share a few ladders, so each distinct ladder
  /// is written once and an operation names it by its index.
  Map<String, Object?> toJson() {
    final ladders = <String, int>{};
    final ladderJson = <Object?>[];
    final annihilationJson = <Object?>[];
    for (final entry in annihilations) {
      var index = -1;
      if (entry.ladder.isNotEmpty) {
        final json = [for (final step in entry.ladder) step.toJson()];
        index = ladders.putIfAbsent('$json', () {
          ladderJson.add(json);
          return ladderJson.length - 1;
        });
      }
      annihilationJson.add([
        entry.stageId,
        index,
        if (entry.windows.isNotEmpty)
          [for (final window in entry.windows) window.toJson()],
      ]);
    }
    return {
      'events': [for (final event in events) event.toJson()],
      if (upcoming.isNotEmpty)
        'upcoming': [for (final event in upcoming) event.toJson()],
      if (retros.isNotEmpty)
        'retros': [for (final retro in retros.values) retro.toJson()],
      if (zoneNames.isNotEmpty) 'zoneNames': zoneNames,
      if (annihilationJson.isNotEmpty) 'annihilations': annihilationJson,
      if (ladderJson.isNotEmpty) 'ladders': ladderJson,
      if (modeWindows.isNotEmpty)
        'modeWindows': [for (final window in modeWindows) window.toJson()],
      if (recordCosts.isNotEmpty) 'recordCosts': recordCosts,
      if (recordRewards.isNotEmpty) 'recordRewards': _recordRewardsJson(),
    };
  }
}

/// A mission of an event.
final class EventMission {
  const EventMission({required this.description, this.rewards = const []});

  /// The mission's text, without markup.
  final String description;

  /// Without names; see [EventMissionsData.names].
  final List<EventReward> rewards;

  factory EventMission.fromJson(Object? json) {
    final list = json! as List;
    return EventMission(
      description: list[0] as String,
      rewards: list.length > 1
          ? _list(list[1], EventReward.fromJson)
          : const <EventReward>[],
    );
  }

  List<Object?> toJson() => [
        description,
        if (rewards.isNotEmpty) [for (final reward in rewards) reward.toJson()],
      ];
}

/// The `events_missions` pack: the missions of every event, in the game's
/// order.
final class EventMissionsData {
  const EventMissionsData({this.missions = const {}, this.names = const {}});

  /// By event id.
  final Map<String, List<EventMission>> missions;

  /// The name of every rewarded item, operator and piece of furniture, by
  /// id: each is rewarded many times.
  final Map<String, String> names;

  factory EventMissionsData.fromJson(Map<String, Object?> json) {
    return EventMissionsData(
      missions: {
        for (final MapEntry(:key, :value)
            in (json['missions'] as Map? ?? const {}).entries)
          key as String: _list(value, EventMission.fromJson),
      },
      names: {
        for (final MapEntry(:key, :value)
            in (json['names'] as Map? ?? const {}).entries)
          key as String: value as String,
      },
    );
  }

  Map<String, Object?> toJson() => {
        'missions': {
          for (final MapEntry(:key, :value) in missions.entries)
            key: [for (final mission in value) mission.toJson()],
        },
        'names': names,
      };
}

List<T> _list<T>(Object? json, T Function(Object? json) convert) {
  if (json is! List) {
    return const [];
  }
  return [for (final entry in json) convert(entry)];
}

List<String> _strings(Object? json) {
  if (json is! List) {
    return const [];
  }
  return [for (final entry in json) entry as String];
}
