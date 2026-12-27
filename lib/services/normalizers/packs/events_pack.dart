import '../../../core/errors/app_failure.dart';
import '../../../data_sources/region_code.dart';
import '../../../domain/packs/events.dart';
import '../../../domain/packs/pack_spec.dart';
import '../../../domain/stage.dart';
import '../../../raw_models/events_activity_table.dart';
import '../../../raw_models/events_campaign_table.dart';
import '../../../raw_models/events_item_table.dart';
import '../../../raw_models/events_names.dart';
import '../../../raw_models/events_retro_table.dart';
import '../../../raw_models/events_stage_table.dart';
import '../../../raw_models/events_zone_table.dart';

/// The event index of a region; see [EventsData].
const eventsPack = EventsPackSpec();

/// The missions of every event: they have another shape than the index (one
/// data type per pack) and only an event's page reads them.
const eventsMissionsPack = EventsMissionsPackSpec();

const _activityTable = 'activity_table.json';
const _retroTable = 'retro_table.json';
const _zoneTable = 'zone_table.json';
const _stageTable = 'stage_table.json';
const _itemTable = 'item_table.json';
const _characterTable = 'character_table.json';
const _buildingData = 'building_data.json';
const _climbTowerTable = 'climb_tower_table.json';
const _campaignTable = 'campaign_table.json';

final class EventsPackSpec extends PackSpec<EventsData> {
  const EventsPackSpec();

  @override
  String get id => 'events';

  @override
  int get formatVersion => 1;

  /// 2: [EventsData.modeWindows]. 3: [EventsData.recordCosts],
  /// [EventsData.recordRewards] and [UpcomingEvent.farmStages]. 4: H14-1 to
  /// H14-4 in the zones of `act1mainss`.
  @override
  int get buildRevision => 4;

  @override
  List<String> get tables => const [
        _activityTable,
        _retroTable,
        _zoneTable,
        _stageTable,
        _itemTable,
        _characterTable,
        _buildingData,
        _climbTowerTable,
        _campaignTable,
      ];

  /// The regions ahead of [region] name the events it has not had yet, and
  /// what their stages drop.
  @override
  List<RegionCode> sourceRegions(RegionCode region) => aheadRegionsOf(region);

  @override
  List<String> get sourceTables => const [_activityTable, _stageTable];

  @override
  Map<String, EventsData> normalize(PackInput input) {
    return {'': _EventsNormalizer(input).build()};
  }

  @override
  Map<String, Object?> encode(EventsData data) => data.toJson();

  @override
  EventsData decode(Map<String, Object?> json) => EventsData.fromJson(json);
}

final class EventsMissionsPackSpec extends PackSpec<EventMissionsData> {
  const EventsMissionsPackSpec();

  @override
  String get id => 'events_missions';

  @override
  int get formatVersion => 1;

  @override
  List<String> get tables => const [
        _activityTable,
        _itemTable,
        _characterTable,
        _buildingData,
      ];

  @override
  Map<String, EventMissionsData> normalize(PackInput input) {
    final activity = _activityOf(input);
    final names = _RewardNames.of(input.tables);
    final byId = {
      for (final mission in activity.missions) mission.id: mission,
    };
    final byEvent = <String, List<RawEventMission>>{};
    for (final mission in activity.missions) {
      if (activity.basicInfo.containsKey(mission.missionGroup)) {
        (byEvent[mission.missionGroup] ??= []).add(mission);
      }
    }

    final used = <String, String>{};
    final missions = <String, List<EventMission>>{};
    for (final MapEntry(key: eventId, value: unordered) in byEvent.entries) {
      // The group lists its missions in the game's order; a mission it does
      // not list goes after them, by its sort id.
      final grouped = <RawEventMission>[
        for (final id in activity.missionGroups[eventId] ?? const <String>[])
          if (byId[id] case final mission? when mission.missionGroup == eventId)
            mission,
      ];
      final listed = {for (final mission in grouped) mission.id};
      final rest = [
        for (final mission in unordered)
          if (!listed.contains(mission.id)) mission,
      ]..sort((a, b) => a.sortId.compareTo(b.sortId));
      missions[eventId] = [
        for (final mission in [...grouped, ...rest])
          EventMission(
            description: stripEventMarkup(mission.description),
            rewards: [
              for (final reward in mission.rewards)
                if (reward.id.isNotEmpty)
                  EventReward(
                    type: reward.type,
                    id: reward.id,
                    count: reward.count,
                  ),
            ],
          ),
      ];
      for (final mission in unordered) {
        for (final reward in mission.rewards) {
          if (names.of(reward.id) case final name?) {
            used[reward.id] = name;
          }
        }
      }
    }
    return {'': EventMissionsData(missions: missions, names: used)};
  }

  @override
  Map<String, Object?> encode(EventMissionsData data) => data.toJson();

  @override
  EventMissionsData decode(Map<String, Object?> json) =>
      EventMissionsData.fromJson(json);
}

final _markup = RegExp(r'</?color[^>]*>|<[@$][^>]*>|</>');

/// [text] without the game's rich-text tags (`<color=#d51c47>`,
/// `<@act.missionTips>`, `</>`); angle brackets the text itself uses
/// (`<Ruby Wing>`) stay.
String stripEventMarkup(String text) => text.replaceAll(_markup, '').trim();

RawEventsActivityTable _activityOf(PackInput input) {
  final json = input.tables[_activityTable];
  if (json == null || json['basicInfo'] is! Map) {
    throw const ParseFailure(
      'activity_table.json has no `basicInfo`',
      source: _activityTable,
    );
  }
  return RawEventsActivityTable.fromJson(json);
}

/// The display name of anything a reward list can name.
final class _RewardNames {
  const _RewardNames(this.items, this.operators, this.furniture);

  factory _RewardNames.of(Map<String, Map<String, Object?>> tables) {
    return _RewardNames(
      RawEventsItemTable.fromJson(tables[_itemTable] ?? const {}).items,
      RawEventsNames.operators(tables[_characterTable] ?? const {}),
      RawEventsNames.furniture(tables[_buildingData] ?? const {}),
    );
  }

  final Map<String, RawEventsItem> items;
  final Map<String, String> operators;
  final Map<String, String> furniture;

  /// Null for what these tables do not name (outfits, profile pictures).
  String? of(String id) {
    final item = items[id]?.name;
    if (item != null && item.isNotEmpty) {
      return item;
    }
    return operators[id] ?? furniture[id];
  }

  /// [itemNames] false leaves out the name of what the item table names:
  /// the app has every item of the region already.
  EventReward reward(RawEventReward raw, {bool itemNames = true}) {
    return EventReward(
      type: raw.type,
      id: raw.id,
      count: raw.count,
      name: !itemNames && items.containsKey(raw.id)
          ? null
          // An outfit is named after its operator; the page says it is one.
          : of(raw.id) ?? operators[_operatorOfSkin(raw.id)],
    );
  }
}

/// `char_277_sqrrel@ghost#1` is an outfit of `char_277_sqrrel`.
String _operatorOfSkin(String skinId) {
  final at = skinId.indexOf('@');
  return at < 0 ? skinId : skinId.substring(0, at);
}

const _signInTypes = {
  'LOGIN_ONLY',
  'PRAY_ONLY',
  'BLESS_ONLY',
  'GRID_GACHA',
  'GRID_GACHA_V2',
  'FLIP_ONLY',
  'UNIQUE_ONLY',
  'SWITCH_ONLY',
  'FLOAT_PARADE',
};

bool _isSignIn(RawEventBasicInfo info) =>
    info.type.contains('CHECKIN') || _signInTypes.contains(info.type);

final _sideStoryId = RegExp(r'^act\d+(side|sre)$');
final _vignetteId = RegExp(r'^act\d+mini$');
final _mainStoryId = RegExp(r'^act\d+mainss$');

/// How the game files [info]. [retroType] is the type of its permanent
/// record and [storySetType] that of its entry in the story archive, when it
/// has them; an upcoming event of another region has neither.
EventKind eventKindOf(
  RawEventBasicInfo info, {
  String? retroType,
  String? storySetType,
}) {
  if (info.type == 'TYPE_MAINSS' || _mainStoryId.hasMatch(info.id)) {
    return EventKind.mainStory;
  }
  switch (retroType) {
    case 'SIDESTORY':
      return EventKind.sideStory;
    case 'BRANCHLINE':
      return EventKind.intermezzo;
  }
  if (info.type == 'MINISTORY' ||
      info.type == 'TYPE_ACT4D0' ||
      info.displayType == 'MINISTORY' ||
      storySetType == 'COLLECT' ||
      _vignetteId.hasMatch(info.id)) {
    return EventKind.vignette;
  }
  if (info.displayType == 'BRANCHLINE') {
    return EventKind.intermezzo;
  }
  // `DEFAULT` events with the side story banner are game modes on trial.
  if ((info.displayType == 'SIDESTORY' && info.type != 'DEFAULT') ||
      storySetType == 'SS' ||
      _sideStoryId.hasMatch(info.id)) {
    return EventKind.sideStory;
  }
  if (_isSignIn(info)) {
    return EventKind.signIn;
  }
  return info.hasStage ? EventKind.special : EventKind.other;
}

final class _EventsNormalizer {
  _EventsNormalizer(this.input)
      : activity = _activityOf(input),
        retro = RawEventsRetroTable.fromJson(
          input.tables[_retroTable] ?? const {},
        ),
        zones = RawEventsZoneTable.fromJson(
          input.tables[_zoneTable] ?? const {},
        ),
        stages = RawEventsStageTable.fromJson(
          input.tables[_stageTable] ?? const {},
        ),
        campaign = RawEventsCampaignTable.fromJson(
          input.tables[_campaignTable] ?? const {},
        ),
        names = _RewardNames.of(input.tables);

  final PackInput input;
  final RawEventsActivityTable activity;
  final RawEventsRetroTable retro;
  final RawEventsZoneTable zones;
  final RawEventsStageTable stages;
  final RawEventsCampaignTable campaign;
  final _RewardNames names;

  late final Map<String, RawEventBasicInfo> infos = activity.basicInfo;

  /// Every run of a record, to the record.
  late final Map<String, RawEventsRetroAct> retroOfEvent = {
    for (final act in retro.retroActs.values)
      for (final id in act.linkedActIds) id: act,
  };

  late final Map<String, RawEventsStorySet> storySetOfEvent = {
    for (final set in stages.storySets) ...{
      if (set.activityId case final id?) id: set,
      if (set.reopenActivityId case final id?) id: set,
    },
  };

  late final Map<String, int> zoneOrder = {
    for (final (index, id) in zones.zones.keys.indexed) id: index,
  };

  /// The stages a player picks, by zone: no Challenge Mode and no copies in
  /// the Story or Adverse Environment.
  late final Map<String, List<RawEventsStage>> stagesByZone =
      _byZone(stages.stages.values);
  late final Map<String, List<RawEventsStage>> recordStagesByZone =
      _byZone(retro.stages.values);

  late final Map<String, List<String>> zonesOfEvent = _group(
    activity.zoneToActivity.entries.map((e) => (e.value, e.key)),
  );
  late final Map<String, List<String>> zonesOfRecord = _group(
    retro.zoneToRetro.entries.map((e) => (e.value, e.key)),
  );

  /// Stages named after an event (`act17d0_01`), by that event: all an
  /// event without zones of its own has.
  late final Map<String, List<RawEventsStage>> stagesByPrefix = () {
    final byPrefix = <String, List<RawEventsStage>>{};
    for (final stage in stages.stages.values) {
      final cut = stage.stageId.indexOf('_');
      if (cut <= 0 || !stage.isBaseStage) {
        continue;
      }
      final prefix = stage.stageId.substring(0, cut);
      if (infos.containsKey(prefix)) {
        (byPrefix[prefix] ??= []).add(stage);
      }
    }
    return byPrefix;
  }();

  late final Map<String, String> unlockTexts = _unlockTexts();

  /// Rerun to first run, and back.
  final originalOf = <String, String>{};
  final rerunOf = <String, String>{};

  EventsData build() {
    _linkRuns();
    final operatorsOf = _operatorsByEvent();
    final missionCounts = <String, int>{};
    for (final mission in activity.missions) {
      missionCounts.update(
        mission.missionGroup,
        (count) => count + 1,
        ifAbsent: () => 1,
      );
    }
    final timelines = <String, List<EventTimeNode>>{};
    for (final theme in activity.themes) {
      // One node only repeats the event's start.
      if (theme.timeNodes.length > 1 && infos.containsKey(theme.funcId)) {
        timelines[theme.funcId] = [
          for (final node in theme.timeNodes)
            EventTimeNode(at: node.ts, title: stripEventMarkup(node.title)),
        ];
      }
    }

    final events = <EventEntry>[];
    final usedRetros = <String>{};
    for (final info in infos.values) {
      final record = retroOfEvent[info.id];
      final storySet = storySetOfEvent[info.id];
      final kind = eventKindOf(
        info,
        retroType: record?.type,
        storySetType: storySet?.type,
      );
      final (source, eventZones) = _zonesOf(info);
      if (record != null) {
        usedRetros.add(record.retroId);
      }
      var operators = operatorsOf[info.id] ?? const <EventOperator>[];
      if (operators.isEmpty) {
        // A rerun offers what the first run gave.
        operators = operatorsOf[originalOf[info.id]] ?? const [];
      }
      // The archive files the blurb under the first run; a rerun's page
      // reads it from there.
      final description = storySet?.activityId == info.id
          ? storySet?.description?.trim()
          : null;
      events.add(
        EventEntry(
          id: info.id,
          name: _oneLine(info.name),
          kind: kind,
          type: info.type,
          startTime: info.startTime,
          endTime: info.endTime,
          rewardEndTime: info.rewardEndTime > info.endTime
              ? info.rewardEndTime
              : info.endTime,
          isRerun: info.isReplicate,
          originalId: originalOf[info.id],
          rerunId: rerunOf[info.id],
          description:
              description == null || description.isEmpty ? null : description,
          zones: eventZones,
          stageSource: source,
          currencies: _currenciesOf(info.id),
          drops: _dropsOf(eventZones, source),
          operators: operators,
          timeline: timelines[info.id] ?? const [],
          retroId: record?.retroId,
          signIn: kind == EventKind.signIn ? _signInOf(info.id) : null,
          missionCount: missionCounts[info.id] ?? 0,
        ),
      );
    }
    events.sort((a, b) {
      final byStart = b.startTime.compareTo(a.startTime);
      return byStart != 0 ? byStart : a.id.compareTo(b.id);
    });

    return EventsData(
      events: events,
      upcoming: _upcoming(),
      retros: {
        for (final act in retro.retroActs.values)
          if (usedRetros.contains(act.retroId)) act.retroId: _retroOf(act),
      },
      zoneNames: {
        // SSS towers and Annihilation regions: zones of no event.
        ...RawEventsNames.towers(input.tables[_climbTowerTable] ?? const {}),
        ...campaign.zoneNames,
      },
      annihilations: _annihilations(),
      modeWindows: _modeWindows(),
      recordCosts: _recordCosts(),
      recordRewards: _recordRewards(),
    );
  }

  /// What a record copy costs where the stage table, which has the event's
  /// own stage, says something else: an event paid with tickets costs
  /// sanity in its record, and a few stages were given another price.
  Map<String, int> _recordCosts() {
    return {
      for (final MapEntry(key: id, value: copy) in retro.stages.entries)
        if (stages.stages[id] case final stage?
            when stage.apCost != copy.apCost)
          id: copy.apCost,
    };
  }

  /// The reward list of a record copy where it is not the event's.
  Map<String, List<StageReward>> _recordRewards() {
    // The two tables do not always list the same rewards in one order.
    String keyOf(RawEventsStage stage) => ([
          for (final drop in stage.drops)
            '${drop.type}|${drop.id}|${drop.dropType}|${drop.occPercent}',
        ]..sort())
            .join('\n');

    return {
      for (final MapEntry(key: id, value: copy) in retro.stages.entries)
        if (stages.stages[id] case final stage?
            when keyOf(stage) != keyOf(copy))
          id: [
            for (final drop in copy.drops)
              StageReward(
                type: drop.type,
                id: drop.id,
                dropType: drop.dropType,
                occPercent: drop.occPercent,
              ),
          ],
    };
  }

  /// The stages a player picks from each zone's map. Four of chapter 14
  /// (H14-1 to H14-4) exist in the Adverse Environment only: no other stage
  /// of the zone has their code, so they are no copy.
  Map<String, List<RawEventsStage>> _byZone(Iterable<RawEventsStage> all) {
    final byZone = <String, List<RawEventsStage>>{};
    final base = {
      for (final stage in all)
        if (stage.isBaseStage) (stage.zoneId, stage.code),
    };
    for (final stage in all) {
      final isPicked = stage.isBaseStage ||
          stage.isAdverse && !base.contains((stage.zoneId, stage.code));
      if (isPicked && stage.zoneId.isNotEmpty) {
        (byZone[stage.zoneId] ??= []).add(stage);
      }
    }
    return byZone;
  }

  /// Zone ids by owner, each list in the zone table's order.
  Map<String, List<String>> _group(Iterable<(String, String)> ownerAndZone) {
    final byOwner = <String, List<String>>{};
    for (final (owner, zone) in ownerAndZone) {
      (byOwner[owner] ??= []).add(zone);
    }
    const last = 1 << 30;
    for (final list in byOwner.values) {
      list.sort((a, b) {
        final byIndex = (zoneOrder[a] ?? last).compareTo(zoneOrder[b] ?? last);
        return byIndex != 0 ? byIndex : a.compareTo(b);
      });
    }
    return byOwner;
  }

  void _linkRuns() {
    void link(String? original, String? rerun) {
      if (original == null ||
          rerun == null ||
          original == rerun ||
          !infos.containsKey(original) ||
          !infos.containsKey(rerun)) {
        return;
      }
      if (originalOf.containsKey(rerun) || rerunOf.containsKey(original)) {
        return;
      }
      originalOf[rerun] = original;
      rerunOf[original] = rerun;
    }

    for (final act in retro.retroActs.values) {
      final runs = [
        for (final id in act.linkedActIds)
          if (infos[id] case final info?) info,
      ]..sort((a, b) => a.startTime.compareTo(b.startTime));
      if (runs.length >= 2) {
        link(runs.first.id, runs.last.id);
      }
    }
    for (final set in stages.storySets) {
      link(set.activityId, set.reopenActivityId);
    }
    // A rerun keeps the stage ids of the first run in its own zones.
    for (final info in infos.values) {
      if (!info.isReplicate || originalOf.containsKey(info.id)) {
        continue;
      }
      for (final zone in zonesOfEvent[info.id] ?? const <String>[]) {
        for (final stage in stagesByZone[zone] ?? const <RawEventsStage>[]) {
          final cut = stage.stageId.indexOf('_');
          if (cut > 0) {
            link(stage.stageId.substring(0, cut), info.id);
          }
        }
      }
    }
  }

  (EventStageSource, List<EventZone>) _zonesOf(RawEventBasicInfo info) {
    // A first run keeps its zone ids after its rerun, but the stages moved
    // to the rerun's zones: only zones that still have stages count.
    final own = zonesOfEvent[info.id];
    if (own != null && own.any(stagesByZone.containsKey)) {
      return (
        EventStageSource.own,
        [
          for (final zone in own)
            _zone(
              zone,
              stagesByZone[zone] ?? const [],
              runStart: info.startTime,
            ),
        ],
      );
    }
    final recordZones = zonesOfRecord[retroOfEvent[info.id]?.retroId];
    if (recordZones != null && recordZones.isNotEmpty) {
      return (
        EventStageSource.record,
        [
          for (final zone in recordZones)
            _zone(zone, recordStagesByZone[zone] ?? const []),
        ],
      );
    }
    final named = stagesByPrefix[info.id];
    if (named == null || named.isEmpty) {
      return (EventStageSource.own, const []);
    }
    final byZone = <String, List<RawEventsStage>>{};
    for (final stage in named) {
      (byZone[stage.zoneId] ??= []).add(stage);
    }
    final rerun = rerunOf[info.id];
    if (rerun != null &&
        byZone.keys.every((zone) => activity.zoneToActivity[zone] == rerun)) {
      // Every stage sits in a zone the rerun owns now.
      final ordered = _group(byZone.keys.map((zone) => ('', zone)))['']!;
      return (
        EventStageSource.rerun,
        [for (final zone in ordered) _zone(zone, byZone[zone]!)],
      );
    }
    // No zone is the event's (early vignettes put their stages into main
    // story zones), so the stages form one unnamed part.
    return (
      EventStageSource.own,
      [
        EventZone(
          zoneId: '',
          stages: [for (final stage in named) _stage(stage)],
        ),
      ],
    );
  }

  /// [runStart] is the start of the run the zone's dates belong to; null
  /// when the zone's dates are not this event's (a record never closes, a
  /// rerun's zones carry the rerun's dates).
  EventZone _zone(
    String zoneId,
    List<RawEventsStage> zoneStages, {
    int? runStart,
  }) {
    final zone = zones.zones[zoneId];
    final start = runStart == null ? 0 : zones.zoneValidInfo[zoneId]?.startTs;
    final openAt = start != null && start > 0 ? start : null;
    final name = zone?.nameSecond?.trim() ?? zone?.nameFirst?.trim();
    return EventZone(
      zoneId: zoneId,
      name: name == null || name.isEmpty ? null : name,
      unlockText: unlockTexts[zoneId],
      openAt: openAt,
      stages: [
        for (final stage in zoneStages)
          _stage(
            stage,
            laterThan: runStart == null ? null : openAt ?? runStart,
          ),
      ],
    );
  }

  /// A stage's own opening time is kept only when it is [laterThan] its
  /// zone's.
  EventStage _stage(RawEventsStage stage, {int? laterThan}) {
    final start = laterThan == null
        ? null
        : stages.stageValidInfo[stage.stageId]?.startTs;
    return EventStage(
      stageId: stage.stageId,
      code: stage.code,
      isStory: stage.isStoryOnly,
      openAt: start != null && start > laterThan! ? start : null,
    );
  }

  /// A text has to be on this many zones to be taken for a stock label; a
  /// condition written without quotes for one zone of one event is not.
  static const _stockLabelMin = 3;

  /// What a condition names its stage or zone with: a stage code has digits
  /// (`1-10`, `GT-3`), a zone's name is quoted or bracketed.
  static final _namesSomething = RegExp(r'''[0-9０-９\[\]「」『』【】《》<>"'‘’“”]''');

  /// The condition each zone shows while it is locked, from whichever shape
  /// the event's own data has it in.
  Map<String, String> _unlockTexts() {
    final texts = <String, String>{};
    void read(String? zoneId, Object? entry) {
      if (zoneId == null ||
          entry is! Map ||
          !activity.zoneToActivity.containsKey(zoneId)) {
        return;
      }
      for (final key in const ['unlockText', 'unlockTip', 'lockedText']) {
        final value = entry[key];
        if (value is String) {
          final text = stripEventMarkup(value);
          if (text.isNotEmpty) {
            texts.putIfAbsent(zoneId, () => text);
            return;
          }
        }
      }
    }

    for (final detail in activity.details.values) {
      for (final MapEntry(:key, :value) in detail.entries) {
        if (!key.startsWith('zone')) {
          continue;
        }
        if (value is Map) {
          for (final MapEntry(key: zoneKey, value: entry) in value.entries) {
            final id = entry is Map ? entry['zoneId'] : null;
            read(id is String ? id : '$zoneKey', entry);
          }
        } else if (value is List) {
          for (final entry in value) {
            final id = entry is Map ? entry['zoneId'] : null;
            read(id is String ? id : null, entry);
          }
        }
      }
    }
    // Zones with no condition carry one of the game's stock labels
    // ("Locked", "Stage not yet available"): no information once the event
    // opened. A condition names a stage or a zone; a stock label is the
    // same on several zones and names neither.
    final counts = <String, int>{};
    for (final text in texts.values) {
      counts.update(text, (count) => count + 1, ifAbsent: () => 1);
    }
    final zoneNames = <String>{
      for (final zone in zones.zones.values)
        for (final name in [zone.nameFirst, zone.nameSecond])
          if (name != null && name.trim().length > 1) name.trim(),
    };
    final stock = <String>{
      for (final MapEntry(key: text, value: count) in counts.entries)
        if (count >= _stockLabelMin &&
            !_namesSomething.hasMatch(text) &&
            !zoneNames.any(text.contains))
          text,
    };
    texts.removeWhere((zone, text) => stock.contains(text));
    return texts;
  }

  List<EventCurrency> _currenciesOf(String eventId) {
    return [
      for (final id in activity.activityItems[eventId] ?? const <String>[])
        if (names.items[id] case final item? when item.name.isNotEmpty)
          EventCurrency(
            itemId: id,
            name: item.name,
            iconId:
                item.iconId.isEmpty || item.iconId == id ? null : item.iconId,
          ),
    ];
  }

  /// Whether [drop] is what its stage is farmed for: an upgrade material of
  /// tier 3 or higher that is the stage's own drop. The side drops every
  /// stage shares (`ADDITIONAL`) and the rewards of a first clear (`ONCE`,
  /// `COMPLETE`) are not. An item this region does not have yet is not
  /// either: its tier is unknown here.
  bool _isFarmed(RawEventsDrop drop) {
    final item = names.items[drop.id];
    return item != null &&
        item.classifyType == 'MATERIAL' &&
        item.itemType == 'MATERIAL' &&
        item.rarity >= 3 &&
        (drop.dropType == 'NORMAL' || drop.dropType == 'SPECIAL');
  }

  /// The materials the stages are farmed for ([_isFarmed]).
  List<EventDrop> _dropsOf(
    List<EventZone> eventZones,
    EventStageSource source,
  ) {
    final table =
        source == EventStageSource.record ? retro.stages : stages.stages;
    final regular = <String, List<String>>{};
    final rare = <String, List<String>>{};
    for (final zone in eventZones) {
      for (final stage in zone.stages) {
        final drops = table[stage.stageId]?.drops ?? const <RawEventsDrop>[];
        for (final drop in drops) {
          if (!_isFarmed(drop)) {
            continue;
          }
          final target = drop.dropType == 'SPECIAL' ? rare : regular;
          final list = target[drop.id] ??= [];
          if (!list.contains(stage.stageId)) {
            list.add(stage.stageId);
          }
        }
      }
    }
    return [
      for (final MapEntry(:key, :value) in regular.entries)
        EventDrop(itemId: key, stageIds: value),
      for (final MapEntry(:key, :value) in rare.entries)
        if (!regular.containsKey(key))
          EventDrop(itemId: key, stageIds: value, isRare: true),
    ];
  }

  /// The operators and outfits each event gives: mission rewards, then what
  /// the story archive names as its reward, then the operator of its
  /// record, then what a sign-in hands out.
  Map<String, List<EventOperator>> _operatorsByEvent() {
    final byEvent = <String, List<EventOperator>>{};
    void add(String? eventId, String operatorId, {String? skinId}) {
      final name = names.operators[operatorId];
      if (eventId == null || name == null || !infos.containsKey(eventId)) {
        return;
      }
      final list = byEvent[eventId] ??= [];
      if (!list.any((e) => e.id == operatorId && e.skinId == skinId)) {
        list.add(EventOperator(id: operatorId, name: name, skinId: skinId));
      }
    }

    void addReward(String? eventId, String type, String id) {
      if (type == 'CHAR_SKIN') {
        add(eventId, _operatorOfSkin(id), skinId: id);
      } else if (names.operators.containsKey(id)) {
        add(eventId, id);
      }
    }

    for (final mission in activity.missions) {
      for (final reward in mission.rewards) {
        if (reward.type == 'CHAR' ||
            reward.type == 'CHAR_SKIN' ||
            reward.type == 'NONE') {
          addReward(mission.missionGroup, reward.type, reward.id);
        }
      }
    }
    for (final set in stages.storySets) {
      final rewardId = set.coreRewardId;
      if (rewardId != null &&
          (set.coreRewardType == 'CHAR' || set.coreRewardType == 'CHAR_SKIN')) {
        addReward(set.activityId, set.coreRewardType, rewardId);
      }
    }
    for (final trail in retro.trails.values) {
      final related = trail.relatedChar;
      final act = retro.retroActs[trail.retroId];
      if (related == null || act == null) {
        continue;
      }
      for (final id in act.linkedActIds) {
        if (infos[id]?.isReplicate == false &&
            (byEvent[id]?.every((e) => e.isOutfit) ?? true)) {
          add(id, related);
        }
      }
    }
    for (final info in infos.values) {
      if (!_isSignIn(info)) {
        continue;
      }
      for (final reward
          in _signInOf(info.id)?.totals ?? const <EventReward>[]) {
        if (reward.type == 'CHAR' || reward.type == 'CHAR_SKIN') {
          addReward(info.id, reward.type, reward.id);
        }
      }
    }
    return byEvent;
  }

  /// The sum of what a sign-in or login event gives; null when its data
  /// lists no rewards.
  EventSignIn? _signInOf(String eventId) {
    final detail = activity.details[eventId];
    if (detail == null) {
      return null;
    }
    final counts = <String, int>{};
    final types = <String, String>{};
    void addAll(Object? rewards) {
      if (rewards is! List) {
        return;
      }
      for (final entry in rewards) {
        if (entry is! Map) {
          continue;
        }
        final reward =
            RawEventReward.fromJson(Map<String, Object?>.from(entry));
        if (reward.id.isEmpty || reward.count <= 0) {
          continue;
        }
        types.putIfAbsent(reward.id, () => reward.type);
        counts.update(
          reward.id,
          (count) => count + reward.count,
          ifAbsent: () => reward.count,
        );
      }
    }

    Iterable<Object?> entriesOf(Object? value) => switch (value) {
          final Map<Object?, Object?> map => map.values,
          final List<Object?> list => list,
          _ => const [],
        };

    var days = 0;
    for (final key in const ['checkInList', 'checkInDict']) {
      for (final day in entriesOf(detail[key])) {
        if (day is! Map) {
          continue;
        }
        final rewards = day['itemList'] ?? day['rewardList'];
        if (rewards is List && rewards.isNotEmpty) {
          days++;
          addAll(rewards);
        }
      }
    }
    // Extra rewards of some days, on top of the daily ones.
    for (final extra in entriesOf(detail['extraCheckinList'])) {
      if (extra is Map) {
        addAll(extra['itemList']);
      }
    }
    if (days == 0) {
      // A login event gives one set once.
      addAll(detail['itemList']);
      if (counts.isNotEmpty) {
        days = 1;
      }
    }
    if (counts.isEmpty) {
      return null;
    }
    return EventSignIn(
      days: days,
      totals: [
        for (final MapEntry(key: id, value: type) in types.entries)
          names.reward(
            RawEventReward(type: type, id: id, count: counts[id]!),
            itemNames: false,
          ),
      ],
    );
  }

  EventRetro _retroOf(RawEventsRetroAct act) {
    final trail = retro.trails[act.retroId];
    return EventRetro(
      retroId: act.retroId,
      name: _oneLine(act.name),
      startTime: act.startTime,
      trailStartTime:
          trail != null && act.trailStartTime > 0 ? act.trailStartTime : null,
      trail: [
        for (final reward in trail?.rewards ?? const <RawEventsTrailReward>[])
          EventTrailReward(
            stars: reward.starCount,
            reward: names.reward(reward.reward),
          ),
      ],
    );
  }

  /// A region does not always run events in the order of the region ahead:
  /// an event missing here still counts as upcoming when no more than this
  /// many shared events started after it there.
  static const _overtakenBy = 3;

  /// The events the regions ahead already had and this one has not: only
  /// those that started there about when the newest events both have did,
  /// or later, so an old event that never came here is not announced.
  List<UpcomingEvent> _upcoming() {
    final upcoming = <UpcomingEvent>[];
    final taken = <String>{};
    for (final MapEntry(key: region, value: source) in input.sources.entries) {
      final json = source.tables[_activityTable];
      if (json == null) {
        continue;
      }
      final table = RawEventsActivityTable.fromJson(json);
      final shared = [
        for (final info in table.basicInfo.values)
          if (infos[info.id] case final own?) (source: info, own: own),
      ]..sort((a, b) => a.source.startTime.compareTo(b.source.startTime));
      if (shared.isEmpty) {
        continue;
      }
      final frontier = shared[shared.length > _overtakenBy
              ? shared.length - 1 - _overtakenBy
              : 0]
          .source
          .startTime;
      final delay = _usualDelay([
        for (final pair in shared)
          if (pair.source.hasStage) pair.own.startTime - pair.source.startTime,
      ]);
      final farmStagesOf = _farmStagesByEvent(
        table,
        source.tables[_stageTable] ?? const {},
      );
      final operatorsOf = <String, List<String>>{};
      for (final mission in table.missions) {
        for (final reward in mission.rewards) {
          if (reward.type == 'CHAR') {
            final list = operatorsOf[mission.missionGroup] ??= [];
            if (!list.contains(reward.id)) {
              list.add(reward.id);
            }
          }
        }
      }
      for (final info in table.basicInfo.values) {
        if (infos.containsKey(info.id) ||
            info.startTime < frontier ||
            !taken.add(info.id)) {
          continue;
        }
        upcoming.add(
          UpcomingEvent(
            id: info.id,
            name: _oneLine(info.name),
            kind: eventKindOf(info),
            type: info.type,
            sourceStartTime: info.startTime,
            sourceEndTime: info.endTime,
            estimatedStartTime: delay == null ? null : info.startTime + delay,
            isRerun: info.isReplicate,
            hasStages: info.hasStage,
            operatorIds: operatorsOf[info.id] ?? const [],
            farmStages: farmStagesOf[info.id] ?? const [],
            unreleasedSource: region.value,
          ),
        );
      }
    }
    upcoming.sort((a, b) {
      final byStart = (a.estimatedStartTime ?? a.sourceStartTime).compareTo(
        b.estimatedStartTime ?? b.sourceStartTime,
      );
      return byStart != 0 ? byStart : a.id.compareTo(b.id);
    });
    return upcoming;
  }

  /// The stages of a region ahead that are farmed for materials, by the
  /// event of [activity] that owns their zone.
  Map<String, List<UpcomingFarmStage>> _farmStagesByEvent(
    RawEventsActivityTable activity,
    Map<String, Object?> stageTable,
  ) {
    final byEvent = <String, List<UpcomingFarmStage>>{};
    for (final stage
        in RawEventsStageTable.fromJson(stageTable).stages.values) {
      final eventId = activity.zoneToActivity[stage.zoneId];
      if (eventId == null ||
          infos.containsKey(eventId) ||
          !stage.isBaseStage ||
          stage.apCost <= 0) {
        continue;
      }
      final drops = [
        for (final drop in stage.drops)
          if (_isFarmed(drop))
            UpcomingFarmDrop(
              itemId: drop.id,
              occPercent: drop.occPercent,
              isRare: drop.dropType == 'SPECIAL',
            ),
      ];
      if (drops.isNotEmpty) {
        (byEvent[eventId] ??= []).add(
          UpcomingFarmStage(
            stageId: stage.stageId,
            code: stage.code,
            sanity: stage.apCost,
            drops: drops,
          ),
        );
      }
    }
    return byEvent;
  }

  /// The median delay of the newest stage events both regions had; null
  /// with fewer than three to go by.
  int? _usualDelay(List<int> delaysOldestFirst) {
    const sample = 12;
    if (delaysOldestFirst.length < 3) {
      return null;
    }
    final recent = delaysOldestFirst.length > sample
        ? delaysOldestFirst.sublist(delaysOldestFirst.length - sample)
        : [...delaysOldestFirst];
    recent.sort();
    final middle = recent.length ~/ 2;
    final median = recent.length.isOdd
        ? recent[middle]
        : (recent[middle - 1] + recent[middle]) ~/ 2;
    return median < 0 ? null : median;
  }

  static const _modeKinds = {
    'ROGUELIKE': EventModeKind.integratedStrategies,
    'CRISIS': EventModeKind.contingencyContract,
    'CRISISV2': EventModeKind.contingencyContract,
    'SANDBOX_PERM': EventModeKind.reclamationAlgorithm,
  };

  /// A season is of use while it runs; this keeps some room for a pack that
  /// is older than the app's clock.
  static const _modeWindowsKept = 60 * 24 * 60 * 60;

  static final _topicId = RegExp(r'^rogue_\d+');

  /// The seasons of the permanent modes, but for those that ended long
  /// before the newest banner of the table.
  List<EventModeWindow> _modeWindows() {
    var newest = 0;
    for (final theme in activity.themes) {
      if (theme.startTs > newest) {
        newest = theme.startTs;
      }
    }
    final windows = <EventModeWindow>[];
    for (final theme in activity.themes) {
      final kind = _modeKinds[theme.type];
      if (kind == null || theme.endTs <= newest - _modeWindowsKept) {
        continue;
      }
      final nodes = [
        for (final node in theme.timeNodes)
          if (_oneLine(stripEventMarkup(node.title)) case final title
              when title.isNotEmpty)
            EventTimeNode(at: node.ts, title: title),
      ]..sort((a, b) => a.at.compareTo(b.at));
      if (nodes.isEmpty) {
        // Nothing in the table names it.
        continue;
      }
      windows.add(
        EventModeWindow(
          id: theme.id,
          kind: kind,
          start: theme.startTs,
          end: theme.endTs,
          topicId: kind == EventModeKind.integratedStrategies
              ? _topicId.stringMatch(theme.funcId)
              : null,
          nodes: nodes,
        ),
      );
    }
    return windows
      ..sort((a, b) {
        final byStart = a.start.compareTo(b.start);
        return byStart != 0 ? byStart : a.id.compareTo(b.id);
      });
  }

  List<AnnihilationEntry> _annihilations() {
    final windows = <String, List<EventWindow>>{};
    for (final rotation in campaign.rotations) {
      (windows[rotation.stageId] ??= []).add(
        EventWindow(
          start: rotation.window.startTs,
          end: rotation.window.endTs < 0 ? null : rotation.window.endTs,
        ),
      );
    }
    return [
      for (final entry in campaign.campaigns.values)
        AnnihilationEntry(
          stageId: entry.stageId,
          ladder: [
            for (final step in entry.ladders)
              AnnihilationStep(
                kills: step.killCnt,
                rewards: [
                  for (final reward in step.rewards)
                    EventReward(
                      type: reward.type,
                      id: reward.id,
                      count: reward.count,
                    ),
                ],
              ),
          ],
          windows: windows[entry.stageId] ?? const [],
        ),
    ];
  }
}

/// Banner names break lines for the layout (`龍門開運\nおみくじ`).
String _oneLine(String name) =>
    name.replaceAll(RegExp(r'\s*[\r\n]+\s*'), ' ').trim();
