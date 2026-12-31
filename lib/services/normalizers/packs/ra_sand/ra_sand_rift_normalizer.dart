import '../../../../domain/packs/ra_sand.dart';
import '../../../../raw_models/ra_sand_table.dart';

/// The effects of the team [id] by level. The table does not link them; the
/// ids have the team and the level.
List<String> _teamEffects(RawSandRow season, String id, int levels) {
  final effects = [
    for (var level = 1; level <= levels; level++)
      season.effectText(
        '${RawSandTable.topicId}_${id}_lv${'$level'.padLeft(2, '0')}',
      ),
  ];
  return effects.every((text) => text.isEmpty) ? const [] : effects;
}

/// The rifts: what they ask for, how hard they get and what they are like.
RaSandRift normalizeRaSandRift(RawSandTable table) {
  final season = table.season!;
  final constants = season.row('riftConst');
  final rewards = season.row('riftRewardDisplayData');
  final replaced = season.row('enemyReplaceData');

  List<RaSandNamed> named(String key, {String name = 'desc', String? text}) => [
        for (final row in season.rows(key))
          RaSandNamed(
            id: row.text('id'),
            name: row.text(name),
            text: text == null ? '' : row.text(text),
          ),
      ];

  RaSandLadder ladder(String riftId, String name) => RaSandLadder(
        id: riftId,
        name: name,
        steps: [
          for (final row in season.rows('riftDifficultyData'))
            if (row.text('riftId') == riftId)
              RaSandStep(
                level: row.number('difficultyLevel'),
                text: row.text('desc'),
                rewards: rewards.strings(row.text('rewardGroupId')),
              ),
        ]..sort((a, b) => a.level.compareTo(b.level)),
      );

  return RaSandRift(
    goals: [
      for (final row in season.rows('riftMainTargetData'))
        RaSandGoal(
          id: row.text('id'),
          title: row.text('title'),
          text: row.text('desc'),
          story: row.text('storyDesc'),
          days: row.number('targetDayCount'),
        ),
    ],
    sideGoals: named('riftSubTargetData', name: 'name', text: 'desc'),
    ladders: [
      ladder(
        constants.text('randomDungeonId'),
        constants.text('randomDungeonTypeName'),
      ),
      ladder(
        constants.text('huntDungeonId'),
        constants.text('preyDungeonTypeName'),
      ),
    ],
    fixed: [
      for (final row in season.rows('fixedRiftData'))
        RaSandFixedRift(
          id: row.text('riftId'),
          name: row.text('riftName'),
          rewards: rewards.strings(row.text('rewardGroupId')),
        ),
    ],
    fixedName: constants.text('fixedDungeonTypeName'),
    terrains: named('riftTerrainParamData'),
    climates: named('riftClimateParamData'),
    factions: [
      for (final row in season.rows('riftEnemyParamData'))
        RaSandFaction(
          id: row.text('id'),
          name: row.text('desc'),
          // `sandbox_1_enemy_seaborn` puts `rift_seaborn` in place.
          replaces: replaced.texts('rift_${row.text('id').split('_').last}'),
        ),
    ],
    effects: named('riftGlobalEffectData'),
    teams: [
      for (final id in season.row('riftTeamBuffData').json.keys)
        if (season.row('riftTeamBuffData').rows(id)
            case [final first, ...] && final levels)
          RaSandTeam(
            id: id,
            name: first.text('teamName'),
            text: first.text('teamDesc'),
            levels: [for (final level in levels) level.text('buffDesc')],
            inBattle: _teamEffects(season, id, levels.length),
          ),
    ],
    teamText: constants.text('noTeamDescription'),
  );
}
