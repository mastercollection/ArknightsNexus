import 'dart:math' as math;

import '../../../core/errors/app_failure.dart';
import '../../../data_sources/region_code.dart';
import '../../../domain/packs/pack_spec.dart';
import '../../../domain/packs/tower.dart';
import '../../../raw_models/medal_table.dart';
import '../../../raw_models/tower_climb_table.dart';
import '../operator_normalizer.dart' show humanizeProfession;

/// Stationary Security Service of a region; see [TowerData].
const towerPack = TowerPackSpec();

const _towerTable = 'climb_tower_table.json';
const _medalTable = 'medal_table.json';
const _enemyHandbook = 'enemy_handbook_table.json';

final class TowerPackSpec extends PackSpec<TowerData> {
  const TowerPackSpec();

  @override
  String get id => 'tower';

  @override
  int get formatVersion => 1;

  @override
  List<String> get tables => const [_towerTable, _medalTable, _enemyHandbook];

  /// The regions ahead of [region] have the areas and seasons to come.
  @override
  List<RegionCode> sourceRegions(RegionCode region) => aheadRegionsOf(region);

  @override
  Map<String, TowerData> normalize(PackInput input) {
    return {'': _TowerNormalizer(input).build()};
  }

  @override
  Map<String, Object?> encode(TowerData data) => data.toJson();

  @override
  TowerData decode(Map<String, Object?> json) => TowerData.fromJson(json);
}

/// The tables of one region, and what they say in the pack's words.
final class _RegionTables {
  _RegionTables(Map<String, Map<String, Object?>> tables, {this.source})
      : raw = RawTowerTable.fromJson(tables[_towerTable] ?? const {}),
        enemyNames = rawTowerEnemyNames(tables[_enemyHandbook] ?? const {}) {
    final table = RawMedalTable.fromJson(tables[_medalTable] ?? const {});
    for (final medal in table.medals) {
      // `PassTower`: the area, the `perfect` flag, the emergency flag.
      if (medal.template != 'PassTower' || medal.params.isEmpty) {
        continue;
      }
      bool flag(int index) =>
          medal.params.length > index && medal.params[index] == '1';
      (medals[medal.params.first] ??= []).add(
        TowerMedal(
          id: medal.id,
          name: towerText(medal.name),
          kind: flag(1)
              ? TowerMedalKind.perfect
              : flag(2)
                  ? TowerMedalKind.emergency
                  : TowerMedalKind.clear,
          hidden: medal.isHidden,
          obtain: towerText(medal.obtain),
          description: towerText(medal.description),
        ),
      );
    }
    for (final list in medals.values) {
      list.sort((a, b) => a.kind.index.compareTo(b.kind.index));
    }
  }

  /// The region these tables are of when it is not the pack's own.
  final RegionCode? source;
  final RawTowerTable raw;
  final Map<String, String> enemyNames;

  /// By area id, the retired areas included.
  final medals = <String, List<TowerMedal>>{};

  String? get _sourceId => source?.value;

  late final List<RawTower> sortedTowers = raw.towers.values.toList()
    ..sort((a, b) => a.sortId.compareTo(b.sortId));

  Tower tower(RawTower tower) {
    final bossId = tower.bossId;
    return Tower(
      id: tower.id,
      name: towerText(tower.name),
      isTraining: tower.towerType == 'TRAINING',
      client: towerText(tower.subName),
      description: towerText(tower.desc),
      dangerText: towerText(tower.dangerDesc),
      emergencyText: towerText(tower.hardModeDesc),
      floors: _floors(tower),
      ladder: [
        for (final task in tower.taskInfo)
          TowerLadderStep(
            floor: task.levelNum,
            rewards: _rewards(task.rewards),
          ),
      ],
      bossId: bossId,
      bossName: enemyNames[bossId],
      cardId: tower.cardId,
      curseCardIds: tower.curseCardIds.toSet().toList(),
      medals: medals[tower.id] ?? const [],
      unreleasedSource: _sourceId,
    );
  }

  List<TowerFloor> _floors(RawTower tower) {
    final emergencyByLayer = {
      for (final id in tower.hardLevels)
        if (raw.levels[id] case final level?) level.layerNum: level,
    };
    return [
      for (final id in tower.levels)
        if (raw.levels[id] case final level?)
          _floor(level, emergencyByLayer[level.layerNum]),
    ];
  }

  TowerFloor _floor(RawTowerLevel level, RawTowerLevel? emergency) {
    final normal = _stage(level);
    return TowerFloor(
      number: level.layerNum,
      code: level.code,
      name: towerText(level.name),
      kind: switch (level.levelType) {
        'BOSS' => TowerFloorKind.boss,
        'HIGHLEVEL' => TowerFloorKind.high,
        _ => TowerFloorKind.normal,
      },
      normal: normal,
      emergency: emergency == null
          ? null
          : _stage(emergency, normalDescription: normal.description),
    );
  }

  TowerStage _stage(RawTowerLevel level, {String? normalDescription}) {
    final (danger, description) = splitTowerDanger(level.desc);
    return TowerStage(
      stageId: level.id,
      danger: danger,
      description: description == normalDescription ? '' : description,
      drops: [
        for (final drop in level.drops)
          if (drop.itemId.isNotEmpty)
            TowerDrop(
              itemId: drop.itemId,
              min: drop.minCount,
              max: math.max(drop.minCount, drop.maxCount),
            ),
      ],
    );
  }

  TowerCard card(RawTowerCard card) => TowerCard(
        id: card.id,
        name: towerText(card.name),
        description: towerText(card.desc),
        towerId: card.linkedTowerId,
        modules: [
          for (final id in card.subCardIds)
            if (raw.subCards[id] case final sub?)
              TowerModule(
                id: sub.id,
                name: towerText(sub.name),
                description: towerText(sub.desc),
              ),
        ],
        unreleasedSource: _sourceId,
      );

  TowerModule curseCard(RawTowerCard card) => TowerModule(
        id: card.id,
        name: towerText(card.name),
        description: towerText(card.desc),
        unreleasedSource: _sourceId,
      );

  TowerSeason season(RawTowerSeason season) => TowerSeason(
        id: season.id,
        number: season.seasonNum,
        name: towerText(season.name),
        start: season.startTs,
        end: season.endTs,
        towerIds: season.towers,
        returningTowerIds: season.replicatedTowers.toSet(),
        cardIds: season.seasonCards,
        missions: _missions(season.id),
        unreleasedSource: _sourceId,
      );

  /// The missions of a season: in its group's order, then any the group does
  /// not list, by sort id.
  List<TowerMission> _missions(String seasonId) {
    final listed = raw.missionGroups[seasonId] ?? const <String>[];
    final rest = [
      for (final mission in raw.missions.values)
        if (mission.missionGroup == seasonId && !listed.contains(mission.id))
          mission,
    ]..sort((a, b) => a.sortId.compareTo(b.sortId));
    return [
      for (final mission in [
        for (final id in listed)
          if (raw.missions[id] case final mission?) mission,
        ...rest,
      ])
        TowerMission(
          description: towerText(mission.description),
          rewards: _rewards(mission.rewards),
        ),
    ];
  }

  List<TowerReward> _rewards(List<RawTowerItem> items) => [
        for (final item in items)
          if (item.id.isNotEmpty)
            TowerReward(itemId: item.id, count: item.count),
      ];
}

final class _TowerNormalizer {
  _TowerNormalizer(PackInput input)
      : own = _RegionTables(_checked(input.tables)),
        ahead = [
          for (final MapEntry(:key, :value) in input.sources.entries)
            _RegionTables(value.tables, source: key),
        ];

  static Map<String, Map<String, Object?>> _checked(
    Map<String, Map<String, Object?>> tables,
  ) {
    if (tables[_towerTable]?['towers'] is! Map) {
      throw const ParseFailure(
        'climb_tower_table.json has no `towers`',
        source: _towerTable,
      );
    }
    return tables;
  }

  final _RegionTables own;
  final List<_RegionTables> ahead;

  TowerData build() {
    final towers = [for (final tower in own.sortedTowers) own.tower(tower)];
    final seasons = [
      for (final season in _sortedSeasons(own)) own.season(season),
    ];
    final cards = [
      for (final card in _sortedCards(own.raw.mainCards)) own.card(card),
    ];
    final curseCards = [
      for (final card in own.raw.curseCards.values) own.curseCard(card),
    ];

    final rules = own.raw.detailConst;
    final buffs = own.raw.tacticalBuffs.values.toList();
    _addUnreleased(towers, seasons, cards, curseCards);
    return TowerData(
      towers: towers,
      cards: cards,
      curseCards: curseCards,
      equipment: [
        for (final buff in buffs)
          TowerEquipment(
            profession: humanizeProfession(buff.profession),
            type: buff.buffType,
            description: towerText(buff.desc),
            isDefault: buff.isDefaultActive,
          ),
      ],
      seasons: seasons,
      retiredMedals: {
        for (final MapEntry(:key, :value) in own.medals.entries)
          if (isTowerArea(key) && !own.raw.towers.containsKey(key)) key: value,
      },
      rules: TowerRules(
        caps: [
          if (rules.lowerItemId.isNotEmpty)
            TowerReward(
              itemId: rules.lowerItemId,
              count: rules.lowerItemLimit,
            ),
          if (rules.higherItemId.isNotEmpty)
            TowerReward(
              itemId: rules.higherItemId,
              count: rules.higherItemLimit,
            ),
        ],
        ladderText: towerText(rules.firstClearTaskDesc),
        moduleText: towerText(rules.subCardObtainDesc),
      ),
    );
  }

  /// What the regions ahead have after this one's newest area and season,
  /// with the cards those need. An older area this region lacks was dropped
  /// here, not announced.
  void _addUnreleased(
    List<Tower> towers,
    List<TowerSeason> seasons,
    List<TowerCard> cards,
    List<TowerModule> curseCards,
  ) {
    final towerIds = {for (final tower in towers) tower.id};
    final seasonIds = {for (final season in seasons) season.id};
    final cardIds = {for (final card in cards) card.id};
    final curseIds = {for (final card in curseCards) card.id};
    final newestTower =
        own.sortedTowers.map((tower) => tower.sortId).fold(-1, math.max);
    final newestSeason =
        seasons.map((season) => season.number).fold(-1, math.max);

    for (final region in ahead) {
      final neededCards = <String>{};
      final neededCurses = <String>{};
      for (final raw in region.sortedTowers) {
        if (raw.sortId > newestTower && towerIds.add(raw.id)) {
          final tower = region.tower(raw);
          towers.add(tower);
          neededCards.addAll([if (tower.cardId case final id?) id]);
          neededCurses.addAll(tower.curseCardIds);
        }
      }
      for (final raw in _sortedSeasons(region)) {
        if (raw.seasonNum > newestSeason && seasonIds.add(raw.id)) {
          seasons.add(region.season(raw));
          neededCards.addAll(raw.seasonCards);
        }
      }
      for (final raw in _sortedCards(region.raw.mainCards)) {
        if (neededCards.contains(raw.id) && cardIds.add(raw.id)) {
          cards.add(region.card(raw));
        }
      }
      for (final raw in region.raw.curseCards.values) {
        if (neededCurses.contains(raw.id) && curseIds.add(raw.id)) {
          curseCards.add(region.curseCard(raw));
        }
      }
    }
  }

  static List<RawTowerSeason> _sortedSeasons(_RegionTables tables) =>
      tables.raw.seasons.values.toList()
        ..sort((a, b) => a.seasonNum.compareTo(b.seasonNum));

  /// Season cards first, as the table lists them.
  static List<RawTowerCard> _sortedCards(Map<String, RawTowerCard> cards) =>
      cards.values.toList()
        ..sort((a, b) {
          final bySeason = (a.type == 'SEASON' ? 0 : 1)
              .compareTo(b.type == 'SEASON' ? 0 : 1);
          return bySeason != 0 ? bySeason : a.sortId.compareTo(b.sortId);
        });
}
