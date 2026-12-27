import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/operator_facets.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/raw_models/enemy_database.dart';
import 'package:arknight_nexus/raw_models/enemy_handbook.dart';
import 'package:arknight_nexus/raw_models/level_data.dart';
import 'package:arknight_nexus/services/normalizers/stage_normalizer.dart';

/// Twenty-one operators of the KR tables, by id, with only what the
/// simulator reads: position, branch, and the ranges and range changes of
/// phases, skills, talents and modules (`fixtures/operators_kr.json`).
///
/// [moduleRanges] false leaves out `OperatorModule.attackRange`, as data from
/// before snapshot schema 11 does.
Map<String, OperatorDetail> simOperators({bool moduleRanges = true}) {
  final json = jsonDecode(
    File('test/services/sim/fixtures/operators_kr.json').readAsStringSync(),
  ) as Map<String, Object?>;
  final grids = json['ranges']! as Map<String, Object?>;

  OperatorRange? range(Object? id) => id == null
      ? null
      : OperatorRange(
          id: id as String,
          grids: [
            for (final grid in grids[id]! as List<Object?>)
              OperatorRangeGrid(
                row: (grid! as List<Object?>)[0]! as int,
                col: (grid as List<Object?>)[1]! as int,
              ),
          ],
        );
  List<OperatorBlackboardEntry> blackboard(Object? extend) => [
        if ((extend! as num) != 0)
          OperatorBlackboardEntry(
            key: 'ability_range_forward_extend',
            value: (extend as num).toDouble(),
          ),
      ];
  Iterable<Map<String, Object?>> maps(Object? list) =>
      (list! as List<Object?>).cast<Map<String, Object?>>();

  OperatorDetail operator(Map<String, Object?> o) => OperatorDetail(
        id: o['id']! as String,
        name: o['name']! as String,
        codename: '',
        rarity: o['rarity']! as int,
        profession: o['profession']! as String,
        branch: o['branch']! as String,
        thumbnailHue: 0,
        quote: '',
        archetypeDescription: '',
        facets: OperatorFacets(
          position: o['position']! as String,
          subProfessionId: o['subProfessionId']! as String,
        ),
        stats: [
          for (final (index, id) in (o['ranges']! as List<Object?>).indexed)
            OperatorStatProgression(
              level: index + 1,
              min: _noStats,
              max: _noStats,
              range: range(id),
            ),
        ],
        talents: [
          for (final t in maps(o['talents']))
            OperatorTalent(
              groupKey: t['group']! as String,
              name: '',
              description: '',
              elite: t['elite']! as int,
              level: 1,
              requiredPotentialRank: t['rank']! as int,
              blackboard: blackboard(t['extend']),
            ),
        ],
        skills: [
          for (final s in maps(o['skills']))
            OperatorSkill(
              id: s['id']! as String,
              iconId: s['iconId'] as String?,
              name: s['name']! as String,
              recoveryType: '',
              activationType: '',
              description: '',
              unlockElite: s['elite']! as int,
              levels: [
                for (final (index, l)
                    in (s['levels']! as List<Object?>).indexed)
                  OperatorSkillLevel(
                    level: index + 1,
                    spCost: 0,
                    initialSp: 0,
                    duration: 0,
                    description: '',
                    range: range((l! as List<Object?>)[0]),
                    blackboard: blackboard((l as List<Object?>)[1]),
                  ),
              ],
            ),
        ],
        modules: [
          for (final m in maps(o['modules']))
            OperatorModule(
              uniEquipId: m['id']! as String,
              uniEquipName: m['name']! as String,
              uniEquipIcon: '',
              typeIcon: '',
              typeName2: m['type']! as String,
              unlockEvolvePhase: m['elite']! as String,
              charId: o['id']! as String,
              unlockLevel: 1,
              isSpecialEquip: m['special']! as bool,
              attackRange: moduleRanges ? range(m['attackRange']) : null,
              battlePhases: [
                for (final (index, stage) in maps(m['stages']).indexed)
                  OperatorModuleBattlePhase(
                    equipLevel: index + 1,
                    parts: [
                      OperatorModuleBattlePart(
                        target: '',
                        traitCandidates: [
                          for (final t in maps(stage['traits']))
                            OperatorTraitCandidate(
                              description: '',
                              elite: t['elite']! as int,
                              level: 1,
                              requiredPotentialRank: t['rank']! as int,
                              blackboard: blackboard(t['extend']),
                              range: range(t['range']),
                            ),
                        ],
                        talentCandidates: [
                          for (final t in maps(stage['talents']))
                            OperatorTalentCandidate(
                              name: '',
                              description: '',
                              elite: t['elite']! as int,
                              level: 1,
                              requiredPotentialRank: t['rank']! as int,
                              blackboard: blackboard(t['extend']),
                              range: range(t['range']),
                            ),
                        ],
                      ),
                    ],
                  ),
              ],
            ),
        ],
      );

  return {
    for (final o in maps(json['operators'])) o['id']! as String: operator(o),
  };
}

const _noStats = OperatorStatPoint(
  hp: 0,
  attack: 0,
  defense: 0,
  resistance: 0,
  redeployTime: 0,
  dpCost: 0,
  block: 0,
  attackInterval: 1,
);

/// The battle of a level file of `test/support/fixtures/stage`.
StageDetail simStageDetail(
  String file, {
  String stageId = 'stage',
  String difficulty = 'NORMAL',
}) {
  Map<String, Object?> read(String name) => jsonDecode(
        File('test/support/fixtures/stage/$name').readAsStringSync(),
      ) as Map<String, Object?>;
  const normalizer = StageNormalizer();
  final enemies = normalizer.enemies(
    RawEnemyDatabase.fromJson(read('enemy_database.json')),
    RawEnemyHandbookTable.fromJson(read('enemy_handbook_table.json')),
  );
  return normalizer.detail(
    stageId,
    RawLevelData.fromJson(read(file)),
    {for (final enemy in enemies) enemy.enemyId: enemy},
    difficulty: difficulty,
  );
}
