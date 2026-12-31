import '../../../../domain/packs/ra_sand.dart';
import '../../../../raw_models/ra_sand_table.dart';

/// The sites with their rewards, the raids and the monthly challenges.
RaSandRegions normalizeRaSandRegions(RawSandTable table) {
  final season = table.season!;
  final rewards = season.row('rewardConfigData');
  final shown = rewards.rowsById('stageDetailPreviewRewardDict');
  final chances = rewards.rowsById('stageRewardDict');
  final zones = season.rowsById('zoneData');
  final constants = season.row('basicConst');
  final coins = constants.row('monthlyCoin');
  return RaSandRegions(
    sites: [
      for (final row in season.rows('stageData'))
        RaSandSite(
          id: row.text('stageId'),
          levelId: row.text('levelId'),
          name: row.text('name'),
          text: row.text('description'),
          cost: row.number('actionCost'),
          raidCost: row.number('actionCostEnemyRush'),
          rewards: _itemsOf(shown[row.text('stageId')]),
          chances: _itemsOf(chances[row.text('stageId')]),
          isTraining: _training.hasMatch(row.text('levelId')),
        ),
    ],
    zones: [
      for (final row in season.rows('zoneData'))
        if (row.flag('displayName'))
          RaSandNamed(
            id: row.text('zoneId'),
            name: row.text('zoneName'),
            text: row.text('appellation').replaceAll('\n', ' '),
          ),
    ],
    upgrades: [
      for (final row in season.rows('nodeUpgradeData'))
        RaSandSiteUpgrade(
          name: row.text('name'),
          effect: row.text('description'),
          condition: row.text('upgradeDesc'),
          inBattle: season.effectText(row.text('nodeUpgradeId')),
        ),
    ],
    raids: _raids(season, rewards),
    bosses: [
      for (final MapEntry(key: unitId, value: row)
          in rewards.rowsById('unitPreviewRewardDict').entries)
        RaSandBossReward(unitId: unitId, rewards: _itemsOf(row)),
    ],
    zoneEffects: [
      for (final MapEntry(key: id, value: row)
          in season.rowsById('nodeBuffData').entries)
        RaSandZoneEffect(
          name: row.text('name'),
          effect: row.text('description'),
          // `z_1_3_buff` lies over the zone `z_1_3`.
          zoneName:
              zones[id.replaceFirst(RegExp(r'_buff$'), '')]?.text('zoneName') ??
                  '',
          text: row.text('extra'),
        ),
    ],
    challenges: _challenges(season),
    challengeText: constants.text('monthlyRushIntro'),
    challengeCoins: coins.text('id').isEmpty
        ? null
        : RaSandCount(coins.text('id'), coins.number('count')),
  );
}

List<RaSandChallenge> _challenges(RawSandRow season) {
  final rows = season.rows('monthRushData')
    ..sort((a, b) => a.number('sortId').compareTo(b.number('sortId')));
  return [
    for (final row in rows)
      RaSandChallenge(
        id: row.text('monthlyRushId'),
        name: row.text('monthlyRushName'),
        raidId: row.text('rushGroupKey'),
        text: row.text('monthlyRushDes'),
        condition: row.text('conditionDesc'),
        // `server_sandbox_1_monthly_1` is the effect `sandbox_1_monthly_1`.
        inBattle: season.effectText(
          row.text('conditionGroup').replaceFirst(RegExp('^server_'), ''),
        ),
        weatherId: row.text('weatherId'),
        placeId: row.text('nodeId'),
        start: row.number('startTime'),
        end: row.number('endTime'),
        rewards: [
          for (final reward in row.rows('rewardItemList'))
            RaSandCount(reward.text('id'), reward.number('count')),
        ],
      ),
  ];
}

/// `level_sandbox1_06_t`, `level_sandbox1_tr01`, `level_sandbox1_tr_home`:
/// what the tutorial plays instead of the site of the same name.
final _training = RegExp(r'_(t|tr\d+|tr_home)$');

List<String> _itemsOf(RawSandRow? row) => row == null
    ? const []
    : {
        for (final reward in row.rows('rewardList')) reward.text('rewardItem'),
      }.toList();

List<RaSandRaidType> _raids(RawSandRow season, RawSandRow rewards) {
  final previews = rewards.rowsById('rushPreviewRewardDict');
  final types = season.rowsById('enemyRushTypeData');
  final special = season.row('gameConst').text('otherEnemyRushName');
  final monthly = {
    for (final row in season.rows('monthRushData'))
      row.text('rushGroupKey'): row.text('monthlyRushName'),
  };
  final groups = season.row('rushEnemyData').row('rushEnemyGroupConfigs');
  // The kinds without a name come last.
  int order(String id) => types[id]?.number('sortId') ?? 1 << 20;
  final ids = groups.json.keys.toList()
    ..sort((a, b) => order(a).compareTo(order(b)));
  return [
    for (final id in ids)
      RaSandRaidType(
        id: id,
        name: types[id]?.text('description') ?? special,
        groups: [
          for (final row in groups.rows(id))
            _raid(
              row,
              name: monthly[row.text('enemyGroupKey')] ?? '',
              rewards: _itemsOf(previews[row.text('enemyGroupKey')]),
            ),
        ],
      ),
  ];
}

RaSandRaid _raid(
  RawSandRow row, {
  required String name,
  required List<String> rewards,
}) {
  final enemies = <String, int>{};
  for (final spawn in row.rows('enemy')) {
    enemies.update(
      spawn.text('enemyKey'),
      (count) => count + spawn.number('count'),
      ifAbsent: () => spawn.number('count'),
    );
  }
  return RaSandRaid(
    id: row.text('enemyGroupKey'),
    name: name,
    enemies: enemies,
    rewards: rewards,
  );
}
