import '../../domain/packs/events.dart';
import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';

/// The stage list's top-level groups, from the zone type.
enum StageCategory {
  main('stages.category.main'),
  event('stages.category.event'),
  annihilation('stages.category.annihilation'),

  /// The weekly stages for LMD, battle records and the like.
  supplies('stages.category.supplies'),

  /// The weekly stages for chips.
  chips('stages.category.chips'),

  /// The Stationary Security Service.
  security('stages.category.security'),

  /// A zone type this app does not know yet; the list has no such group
  /// while there is none.
  other('stages.category.other');

  const StageCategory(this.labelKey);

  final String labelKey;

  static StageCategory of(StageSummary stage) {
    switch (stage.zoneType) {
      // The two tutorial battles are played on the way through the main
      // story.
      case 'MAINLINE' || 'MAINLINE_ACTIVITY' || 'MAINLINE_RETRO' || 'GUIDE':
        return main;
      case 'ACTIVITY' || 'SIDESTORY' || 'BRANCHLINE':
        return event;
      case 'CAMPAIGN':
        return annihilation;
      case 'WEEKLY':
        return _weekly(stage);
      case 'CLIMB_TOWER':
        return security;
      case null:
        return switch (stage.stageType) {
          'MAIN' || 'SUB' || 'SPECIAL_STORY' || 'GUIDE' => main,
          'ACTIVITY' => event,
          'CAMPAIGN' => annihilation,
          'DAILY' => _weekly(stage),
          'CLIMB_TOWER' => security,
          _ => other,
        };
      default:
        return other;
    }
  }

  /// The zone table has one type for both kinds of weekly stages; the ids
  /// tell them apart (`pro_a_1` against `wk_kc_1`).
  static StageCategory _weekly(StageSummary stage) =>
      stage.stageId.startsWith('pro_') ? chips : supplies;
}

/// The variants of one operation the list switches between.
enum StageDifficulty {
  /// The story environment of the later mainline episodes (`EASY`): the
  /// normal stage's map with rules that help the player. Only a stage's page
  /// offers it. The lists and searches leave it out, as each would repeat the
  /// stage's code and name.
  story('stages.difficulty.story'),
  normal('stages.difficulty.normal'),
  tough('stages.difficulty.tough'),
  challenge('stages.difficulty.challenge'),

  /// The six-star stages of the later mainline episodes.
  sixStar('stages.difficulty.sixStar'),

  /// The Emergency Supply floor of a Stationary Security Service floor
  /// (the stage whose id ends in `_ex`).
  emergency('stages.difficulty.emergency');

  const StageDifficulty(this.labelKey);

  final String labelKey;

  /// Every stage has one today. The type leaves room for a variant that a
  /// later version of the game adds and nothing should list.
  static StageDifficulty? of(StageSummary stage) {
    if (stage.diffGroup == 'EASY') {
      return story;
    }
    if (stage.difficulty == 'SIX_STAR') {
      return sixStar;
    }
    if (stage.stageType == 'CLIMB_TOWER' && stage.stageId.endsWith('_ex')) {
      return emergency;
    }
    if (stage.isChallengeMode) {
      return challenge;
    }
    return stage.diffGroup == 'TOUGH' ? tough : normal;
  }
}

/// The event a stage zone belongs to, as the stage pages show it.
class StageEvent {
  const StageEvent({
    required this.id,
    required this.name,
    required this.startTime,
    this.isPermanent = false,
  });

  final String id;
  final String name;

  /// Epoch seconds.
  final int startTime;

  /// Whether its stages can be played after the event: its permanent record
  /// is open, or it is a mode without an end.
  final bool isPermanent;

  @override
  bool operator ==(Object other) =>
      other is StageEvent &&
      other.id == id &&
      other.name == name &&
      other.startTime == startTime &&
      other.isPermanent == isPermanent;

  @override
  int get hashCode => Object.hash(id, name, startTime, isPermanent);
}

/// A stage as the open permanent record (Record Restoration) of its event
/// has it: see [StageZoneNames.recordOf].
class StageRecord {
  const StageRecord({
    required this.stage,
    required this.costKnown,
    required this.rewardsKnown,
    required this.ownCost,
    required this.ownRewards,
  });

  /// With the sanity cost and the rewards of the record, as far as they are
  /// known.
  final StageSummary stage;

  /// Whether the cost of [stage] is the record's, and not only the event's
  /// because nothing says what the record's is.
  final bool costKnown;

  /// The same for its rewards.
  final bool rewardsKnown;

  /// Whether the record costs another amount than the event did. The EXP
  /// and LMD of [stage] are then [_gainPerSanity] of that cost, an estimate:
  /// the pack does not list them.
  final bool ownCost;

  /// Whether the record gives other rewards than the event did.
  final bool ownRewards;

  /// The EXP, and the LMD, the record gives for a point of sanity. In the
  /// tables of every region this holds for each stage whose record costs
  /// another amount (`stage_records_full_data_test.dart` checks it).
  static const _gainPerSanity = 10;

  /// [table] is the stage of the region's table, which is the event's own.
  /// The pack lists only what differs from it; an empty list says that the
  /// pack has none, not that nothing differs.
  factory StageRecord.of(StageSummary table, EventsData events) {
    final cost = events.recordCosts[table.stageId];
    final rewards = events.recordRewards[table.stageId];
    final ownCost = cost != null && cost != table.apCost;
    return StageRecord(
      stage: cost == null && rewards == null
          ? table
          : StageSummary(
              stageId: table.stageId,
              code: table.code,
              name: table.name,
              zoneId: table.zoneId,
              zoneName: table.zoneName,
              zoneType: table.zoneType,
              stageType: table.stageType,
              difficulty: table.difficulty,
              diffGroup: table.diffGroup,
              levelId: table.levelId,
              apCost: cost ?? table.apCost,
              dangerLevel: table.dangerLevel,
              bossMark: table.bossMark,
              description: table.description,
              rewards: rewards ?? table.rewards,
              expGain: ownCost ? cost * _gainPerSanity : table.expGain,
              goldGain: ownCost ? cost * _gainPerSanity : table.goldGain,
              hardStageId: table.hardStageId,
              sixStarStageId: table.sixStarStageId,
              sixStarRules: table.sixStarRules,
            ),
      costKnown: events.recordCosts.isNotEmpty,
      rewardsKnown: events.recordRewards.isNotEmpty,
      ownCost: ownCost,
      ownRewards: rewards != null,
    );
  }
}

/// What the stage pages call a zone. The stage table names most of them;
/// the rest (events of one zone, Annihilation, the Stationary Security
/// Service) have their names in the `events` pack.
class StageZoneNames {
  const StageZoneNames(this.i18n, {this.events, this.nowSeconds = 0});

  final NexusI18n i18n;

  /// Null while the pack is loading or not available: a zone without a name
  /// of its own then shows its id.
  final EventsData? events;

  /// Decides whether a permanent record is open already, in epoch seconds.
  final int nowSeconds;

  static final _towerPattern = RegExp(r'^tower_n_(\d+)$');

  /// The zone's own name: a part of an event keeps it ([labelOf] adds the
  /// event).
  String nameOf(StageSummary stage) {
    final own = stage.zoneName;
    if (own != null && own.trim().isNotEmpty) {
      return own;
    }
    if (stage.zoneType == 'GUIDE') {
      return i18n.t('stages.zone.tutorial');
    }
    final events = this.events;
    if (events == null) {
      return stage.zoneId;
    }
    final event = events.eventOfZone(stage.zoneId);
    if (event != null && event.zones.length > 1) {
      // One of several parts of an event, and the tables name only others.
      final index =
          event.zones.indexWhere((zone) => zone.zoneId == stage.zoneId);
      return i18n.t('events.detail.zone.unnamed', {'index': index + 1});
    }
    final title = events.zoneTitle(stage.zoneId);
    if (title != null && title.trim().isNotEmpty) {
      return title;
    }
    // The tower table drops an area when it closes, its stages stay.
    final tower = _towerPattern.firstMatch(stage.zoneId);
    return tower == null
        ? stage.zoneId
        : i18n.t('stages.zone.closedTower', {'n': int.parse(tower.group(1)!)});
  }

  /// The event of an event stage; null for every other stage and without
  /// the pack. A main story episode that opened as an event stays with the
  /// main story.
  StageEvent? eventOf(StageSummary stage) {
    final events = this.events;
    if (events == null || StageCategory.of(stage) != StageCategory.event) {
      return null;
    }
    final event = events.eventOfZone(stage.zoneId);
    if (event == null) {
      return null;
    }
    return StageEvent(
      id: event.id,
      name: events.zoneTitle(stage.zoneId) ?? event.name,
      startTime: event.startTime,
      isPermanent: event.isPermanent || _isOpen(event),
    );
  }

  /// Whether the permanent record (Record Restoration) of the event [stage]
  /// belongs to is open. The stages of the region's table are the event's
  /// own: the record may drop other items and cost another amount of sanity.
  ///
  /// So it is for a main story episode that opened as an event, which has
  /// no [eventOf].
  bool hasRecord(StageSummary stage) {
    final event = events?.eventOfZone(stage.zoneId);
    return event != null && _isOpen(event);
  }

  bool _isOpen(EventEntry event) {
    final retro = events?.retros[event.retroId];
    return retro != null && retro.startTime <= nowSeconds;
  }

  /// [stage] as it is played now that its event is over and the permanent
  /// record is open. Null while the event runs, whose stages the table has,
  /// and for every stage without an open record.
  StageRecord? recordOf(StageSummary stage) {
    final events = this.events;
    final event = events?.eventOfZone(stage.zoneId);
    if (events == null || event == null || !_isOpen(event)) {
      return null;
    }
    final running = event.startTime <= nowSeconds && nowSeconds < event.endTime;
    return running ? null : StageRecord.of(stage, events);
  }

  /// The sanity cost a list shows for [stage], the same number as on its
  /// page: the record's once only that is played and its cost is another
  /// one, 0 included. Null for a stage without a cost (story, tickets).
  int? costOf(StageSummary stage) {
    final record = recordOf(stage);
    if (record != null && record.ownCost) {
      return record.stage.apCost;
    }
    return stage.apCost > 0 ? stage.apCost : null;
  }

  /// The zone where it stands alone (a search result, the stage's page):
  /// with its event in front.
  String labelOf(StageSummary stage) {
    final zone = nameOf(stage);
    final event = eventOf(stage);
    return event == null || event.name == zone ? zone : '${event.name} · $zone';
  }

  /// [labelOf] beside the stage's code and name; null while the name is not
  /// known, as an id says nothing there, and for an Annihilation operation
  /// whose code already is the region.
  String? headingOf(StageSummary stage) {
    final label = labelOf(stage);
    return label == stage.zoneId || label == stage.code ? null : label;
  }
}

/// The stages of one zone, in stage table order.
class StageZone {
  const StageZone({
    required this.zoneId,
    required this.name,
    required this.category,
    required this.stages,
    this.event,
  });

  final String zoneId;
  final String name;
  final StageCategory category;
  final List<StageSummary> stages;

  /// The event the zone is a part of, once that is known.
  final StageEvent? event;

  Set<StageDifficulty> get difficulties => {
        for (final stage in stages)
          if (StageDifficulty.of(stage) case final difficulty?) difficulty,
      };

  List<StageSummary> stagesOf(StageDifficulty difficulty) => [
        for (final stage in stages)
          if (StageDifficulty.of(stage) == difficulty) stage,
      ];
}

/// Whether the lists have [stage] in a row of its own.
bool _isListed(StageSummary stage) => switch (StageDifficulty.of(stage)) {
      null || StageDifficulty.story => false,
      _ => true,
    };

/// [stages] grouped by zone: main story zones by episode, the others in
/// table order (which has the newest event first).
List<StageZone> stageZones(List<StageSummary> stages, StageZoneNames names) {
  final byZone = <String, List<StageSummary>>{};
  for (final stage in stages) {
    if (!_isListed(stage)) {
      continue;
    }
    (byZone[stage.zoneId] ??= []).add(stage);
  }
  final zones = [
    for (final MapEntry(key: zoneId, value: zoneStages) in byZone.entries)
      StageZone(
        zoneId: zoneId,
        name: names.nameOf(zoneStages.first),
        category: StageCategory.of(zoneStages.first),
        stages: zoneStages,
        event: names.eventOf(zoneStages.first),
      ),
  ];
  return [
    for (final category in StageCategory.values)
      ..._sorted(
        [
          for (final zone in zones)
            if (zone.category == category) zone,
        ],
        (zone) => category == StageCategory.main ? _episode(zone) : 0,
      ),
  ];
}

/// [values] by [key], those with the same key in the order they came in.
List<T> _sorted<T>(List<T> values, int Function(T value) key) {
  final order = [
    for (final (index, value) in values.indexed) (key(value), index, value),
  ]..sort(
      (a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2),
    );
  return [for (final entry in order) entry.$3];
}

final _episodePattern = RegExp(r'_(\d+)$');
final _codeEpisodePattern = RegExp(r'^(\d+)-');

/// `main_14` → 14, else the number its codes start with (`act4mainss_zone1`
/// has 17-1); the tutorial comes after the episodes.
int _episode(StageZone zone) {
  const last = 1 << 20;
  if (zone.stages.first.zoneType == 'GUIDE') {
    return last;
  }
  final byId = _episodePattern.firstMatch(zone.zoneId);
  if (byId != null) {
    return int.parse(byId.group(1)!);
  }
  for (final stage in zone.stages) {
    final byCode = _codeEpisodePattern.firstMatch(stage.code);
    if (byCode != null) {
      return int.parse(byCode.group(1)!);
    }
  }
  return last;
}

/// Where stages come from that the region does not have yet.
class StageAhead {
  const StageAhead({required this.source, this.event});

  /// The code of the region that has them (`cn`): its texts, and what the
  /// unreleased badge names.
  final String source;

  /// The event they belong to; null for the permanent modes, and while the
  /// `events` pack is missing.
  final UpcomingEvent? event;

  /// When they may come, in epoch seconds: an estimate, good for a month.
  int? get estimatedStartTime => event?.estimatedStartTime;
}

/// What the stage list offers to pick: a zone, or an event with all of its
/// zones.
class StageGroup {
  const StageGroup({
    required this.name,
    required this.zones,
    this.event,
    this.ahead,
  });

  final String name;

  /// Never empty.
  final List<StageZone> zones;
  final StageEvent? event;

  /// Set for stages the region does not have yet, which have no [event].
  final StageAhead? ahead;

  /// What a list tells its groups apart by. Two regions ahead may each have
  /// stages of one zone.
  String get key => [
        if (ahead case final ahead?) ahead.source,
        zones.first.zoneId,
      ].join('|');

  bool holds(String zoneId) => zones.any((zone) => zone.zoneId == zoneId);

  Set<StageDifficulty> get difficulties => {
        for (final zone in zones) ...zone.difficulties,
      };

  int countOf(StageDifficulty difficulty) => zones.fold(
        0,
        (sum, zone) => sum + zone.stagesOf(difficulty).length,
      );
}

/// The zones of [category] as groups: event zones under their event, the
/// event that ran last first. A zone whose event is not known is a group of
/// its own.
List<StageGroup> stageGroups(List<StageZone> zones, StageCategory category) {
  final byEvent = <String, List<StageZone>>{};
  final groups = <StageGroup>[];
  for (final zone in zones) {
    if (zone.category != category) {
      continue;
    }
    final event = zone.event;
    if (event == null) {
      groups.add(StageGroup(name: zone.name, zones: [zone]));
      continue;
    }
    final parts = byEvent[event.id];
    if (parts != null) {
      parts.add(zone);
      continue;
    }
    groups.add(
      StageGroup(
        name: event.name,
        zones: byEvent[event.id] = [zone],
        event: event,
      ),
    );
  }
  return _sorted(
    groups,
    // Groups without an event keep the table's order, after the dated ones.
    (group) => group.event == null ? 0 : -group.event!.startTime,
  );
}

/// The stages a search can find, with the text it looks in: code, name,
/// variant, zone and event.
class StageSearch {
  /// [labelOf] is what the zone and event of a stage are called, as
  /// [StageZoneNames.labelOf] has it by default.
  StageSearch(
    List<StageSummary> stages,
    StageZoneNames names, {
    String Function(StageSummary stage)? labelOf,
  }) : _entries = [
          for (final stage in stages)
            if (StageDifficulty.of(stage) case final difficulty?
                when _isListed(stage))
              (
                stage: stage,
                code: stage.code.toLowerCase(),
                own: '${stage.code} ${stage.name}'.toLowerCase(),
                all: [
                  stage.code,
                  stage.name,
                  if (difficulty != StageDifficulty.normal)
                    names.i18n.t(difficulty.labelKey),
                  (labelOf ?? names.labelOf)(stage),
                ].join(' ').toLowerCase(),
              ),
        ];

  final List<({StageSummary stage, String code, String own, String all})>
      _entries;

  /// The stages that have every word of [query]: the code itself first,
  /// then codes that start with it, then codes and names, then zones and
  /// events; table order within each.
  List<StageSummary> find(String query) {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) {
      return const [];
    }
    final words = needle.split(RegExp(r'\s+'));
    final ranked = <List<StageSummary>>[[], [], [], []];
    for (final entry in _entries) {
      if (!words.every(entry.all.contains)) {
        continue;
      }
      final rank = entry.code == needle
          ? 0
          : entry.code.startsWith(needle)
              ? 1
              : words.every(entry.own.contains)
                  ? 2
                  : 3;
      ranked[rank].add(entry.stage);
    }
    return [for (final stages in ranked) ...stages];
  }
}

final _variantSuffix = RegExp(r'#.*$');

/// The stage whose map preview shows the map of [stage]: a variant is played
/// on the map of its normal stage, and only that one has a picture.
String mapPreviewId(StageSummary stage) {
  final id = stage.stageId.replaceFirst(_variantSuffix, '');
  if (StageDifficulty.of(stage) == StageDifficulty.emergency) {
    return id.substring(0, id.length - '_ex'.length);
  }
  for (final prefix in const ['tough_', 'easy_']) {
    if (id.startsWith(prefix)) {
      final rest = id.substring(prefix.length);
      // `easy_sub_09-1-1` is S9-1, whose normal stage is `sub_09-1-1`.
      return rest.startsWith('sub_') ? rest : 'main_$rest';
    }
  }
  return id;
}

/// The same operation at its difficulties (same zone and code), [stage]
/// among them, one stage per difficulty. Stages that share a code at the
/// same difficulty (the rounds of a boss rush, the maps of a campaign) are
/// other operations, not variants.
List<StageSummary> stageVariants(
  StageSummary stage,
  List<StageSummary> stages,
) {
  final own = StageDifficulty.of(stage);
  if (own == null) {
    return const [];
  }
  final byDifficulty = <StageDifficulty, StageSummary>{own: stage};
  for (final other in stages) {
    final difficulty = StageDifficulty.of(other);
    if (difficulty != null &&
        other.zoneId == stage.zoneId &&
        other.code == stage.code) {
      byDifficulty.putIfAbsent(difficulty, () => other);
    }
  }
  return [
    for (final difficulty in StageDifficulty.values)
      if (byDifficulty[difficulty] case final variant?) variant,
  ];
}

/// `m:ss`.
String formatStageTime(double seconds) {
  final whole = seconds.floor().clamp(0, 1 << 30);
  final minutes = whole ~/ 60;
  final rest = whole % 60;
  return '$minutes:${rest.toString().padLeft(2, '0')}';
}

/// Lanes numbered top to bottom, then left to right by where they start,
/// the way a player reads the map.
List<int> laneOrder(List<StageLane> lanes) {
  return [for (var i = 0; i < lanes.length; i++) i]..sort((a, b) {
      final la = lanes[a].start;
      final lb = lanes[b].start;
      if (la.row != lb.row) {
        return lb.row.compareTo(la.row);
      }
      if (la.col != lb.col) {
        return la.col.compareTo(lb.col);
      }
      return a.compareTo(b);
    });
}

String laneLabel(NexusI18n i18n, StageLane lane, int number) {
  final parts = [
    i18n.t('stages.lane', {'n': number}),
  ];
  if (lane.motionMode == 'FLY') {
    parts.add(i18n.t('stages.lane.fly'));
  }
  if (!lane.fromGate) {
    parts.add(i18n.t('stages.lane.midMap'));
  }
  return parts.join(' · ');
}

final _markupPattern = RegExp(r'<@[^>]*>|</>|<\$[^>]*>');

/// A stage briefing without the game's `<@...>` style markup.
String plainStageText(String text) => text.replaceAll(_markupPattern, '');

/// A stretch of a game text in one style.
class StageTextRun {
  const StageTextRun(this.text, {this.style, this.color});

  final String text;

  /// The game's style name (`lv.item`, `lv.fs`, ...) without the `@`; null
  /// outside a styled stretch.
  final String? style;

  /// `0xAARRGGBB` of a `<color=#...>` stretch; null outside one.
  final int? color;

  @override
  bool operator ==(Object other) =>
      other is StageTextRun &&
      other.text == text &&
      other.style == style &&
      other.color == color;

  @override
  int get hashCode => Object.hash(text, style, color);

  @override
  String toString() =>
      'StageTextRun($text, $style, ${color?.toRadixString(16)})';
}

final _runPattern = RegExp(
  r'<@([^>]*)>|</>|<color=#([0-9a-fA-F]{6}(?:[0-9a-fA-F]{2})?)>|</color>'
  r'|<\$[^>]*>|</?i>',
);

/// A stage briefing, a condition or a tile text split at the game's markup:
/// `<@style>…</>` and `<color=#RRGGBB>…</color>` (also `#RRGGBBAA`). Other
/// angle brackets are the game's own (`<Originium Altar>`) and stay; the
/// two-character `\n` some tables write becomes a line break.
List<StageTextRun> stageTextRuns(String text) {
  final source = text.replaceAll(r'\n', '\n');
  final runs = <StageTextRun>[];
  final styles = <String>[];
  final colors = <int>[];
  void add(String part) {
    if (part.isEmpty) {
      return;
    }
    final style = styles.isEmpty ? null : styles.last;
    final color = colors.isEmpty ? null : colors.last;
    if (runs.isNotEmpty &&
        runs.last.style == style &&
        runs.last.color == color) {
      runs.last =
          StageTextRun(runs.last.text + part, style: style, color: color);
    } else {
      runs.add(StageTextRun(part, style: style, color: color));
    }
  }

  var at = 0;
  for (final match in _runPattern.allMatches(source)) {
    add(source.substring(at, match.start));
    at = match.end;
    final tag = match.group(0)!;
    if (match.group(1) case final style?) {
      styles.add(style);
    } else if (match.group(2) case final hex?) {
      colors.add(_argb(hex));
    } else if (tag == '</>') {
      if (styles.isNotEmpty) {
        styles.removeLast();
      }
    } else if (tag == '</color>') {
      if (colors.isNotEmpty) {
        colors.removeLast();
      }
    }
  }
  add(source.substring(at));
  return runs;
}

/// `RRGGBB` or `RRGGBBAA` as `0xAARRGGBB`.
int _argb(String hex) {
  final rgb = int.parse(hex.substring(0, 6), radix: 16);
  final alpha = hex.length == 8 ? int.parse(hex.substring(6), radix: 16) : 0xFF;
  return alpha << 24 | rgb;
}
