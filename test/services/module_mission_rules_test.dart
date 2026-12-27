import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/operator_facets.dart';
import 'package:arknight_nexus/domain/packs/level_index.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/services/module_mission_rules.dart';
import 'package:flutter_test/flutter_test.dart';

const _fixtures = 'test/features/modules/fixtures';

/// Rows of the EN `missionList` (53.2.0): every template, with every shape
/// of parameters it occurs with.
List<OperatorModuleMission> _loadMissions() => [
      for (final row in jsonDecode(
        File('$_fixtures/en_missions.json').readAsStringSync(),
      ) as List)
        OperatorModuleMission.fromJson(row),
    ];

/// How the sentences write the number of battles.
bool _saysNumber(String sentence, int number) =>
    RegExp('(^|[^0-9,])${_grouped(number)}(\$|[^0-9])').hasMatch(sentence);

String _grouped(int number) =>
    '$number'.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (match) => ',');

ModuleStageMission _mission(
  String operatorId,
  String template,
  List<String> params, {
  String profession = 'Guard',
  String position = 'MELEE',
  int rarity = 5,
  String stage = 'main_01-01',
}) {
  return ModuleStageMission(
    operator: OperatorDetail(
      id: operatorId,
      name: operatorId,
      codename: '',
      quote: '',
      archetypeDescription: '',
      rarity: rarity,
      profession: profession,
      branch: '',
      thumbnailHue: 0,
      facets: OperatorFacets(position: position),
    ),
    module: OperatorModule(
      uniEquipId: 'uniequip_002_$operatorId',
      uniEquipName: '',
      uniEquipIcon: '',
      typeIcon: '',
      unlockEvolvePhase: 'PHASE_2',
      charId: operatorId,
      unlockLevel: 50,
      isSpecialEquip: false,
    ),
    mission: OperatorModuleMission(
      id: '$operatorId-$template',
      template: 'Equipment$template',
      params: ['3', stage, ...params],
      jumpStageId: stage,
    ),
  );
}

/// A mission that restricts nothing.
ModuleStageMission _free(
  String id, {
  String profession = 'Guard',
  String position = 'MELEE',
  int rarity = 5,
}) =>
    _mission(
      id,
      'DamageStage',
      [id, '1000', '0'],
      profession: profession,
      position: position,
      rarity: rarity,
    );

void main() {
  group('ModuleMissionRule', () {
    final missions = _loadMissions();

    ModuleMissionRule ruleOf(String id) => ModuleMissionRule.of(
          missions.singleWhere((mission) => mission.id == id),
        );

    test('reads every template of the tables', () {
      expect({for (final m in missions) m.template}, hasLength(32));
      for (final mission in missions) {
        final rule = ModuleMissionRule.of(mission);
        expect(rule.isUnknown, isFalse, reason: mission.id);
        expect(rule.formId, startsWith('char_'), reason: mission.id);
      }
    });

    test('a mission with a stage has a rating, one without a stage has not',
        () {
      for (final mission in missions) {
        final rule = ModuleMissionRule.of(mission);
        final sentence = mission.description;
        if (mission.jumpStageId == null) {
          expect(rule.stars, isNull, reason: mission.id);
          expect(rule.kills, isNull, reason: mission.id);
          expect(sentence, isNot(contains('rating')));
        } else {
          expect(sentence, contains('${rule.stars}-star rating'));
          expect(rule.battles, isNull, reason: mission.id);
        }
      }
    });

    test('the number of battles is the one the sentence says', () {
      final perBattle = RegExp(r'(\d+) (battles|operations)');
      for (final mission in missions) {
        final said = perBattle.firstMatch(mission.description)?.group(1);
        expect(
          ModuleMissionRule.of(mission).battles,
          mission.jumpStageId == null && said != null ? int.parse(said) : null,
          reason: '${mission.id}: ${mission.description}',
        );
      }
    });

    test('kill targets are the numbers the sentence says', () {
      final killWords = RegExp('defeat|fall', caseSensitive: false);
      for (final mission in missions) {
        final kills = ModuleMissionRule.of(mission).kills;
        final sentence = mission.description
            .replaceAll('no Operators to be defeated', '')
            .replaceAll('cannot retreat or be defeated', '');
        if (mission.jumpStageId == null) {
          continue;
        }
        expect(
          kills != null,
          killWords.hasMatch(sentence),
          reason: '${mission.id}: $sentence',
        );
        if (kills == null) {
          continue;
        }
        // "must defeat Skullshatterer" says one without a number.
        if (kills.total > 1) {
          expect(_saysNumber(sentence, kills.total), isTrue, reason: sentence);
        }
        if (kills.named > 1) {
          expect(_saysNumber(sentence, kills.named), isTrue, reason: sentence);
        }
      }
    });

    test('squad caps and professions are the ones the sentence says', () {
      const names = {
        'Vanguard',
        'Guard',
        'Defender',
        'Sniper',
        'Caster',
        'Medic',
        'Supporter',
        'Specialist',
      };
      for (final mission in missions) {
        final rule = ModuleMissionRule.of(mission);
        if (rule.kind != ModuleMissionKind.squad) {
          continue;
        }
        final squad = rule.squad;
        final sentence = mission.description;
        final read = {
          ...squad.bannedProfessions,
          if (squad.trait == ModuleSquadTrait.profession) ...squad.allowed.keys,
        };
        expect(
          // "only a non-Support Deepcolor may be in the squad": the class
          // of a rule for nobody is not in the sentence.
          squad.maxOthers == 0 ? <String>{} : read,
          {
            for (final name in names)
              if (sentence.contains(RegExp('\\b$name\\b'))) name,
          },
          reason: sentence,
        );
        expect(
          squad.bannedProfessions.isNotEmpty,
          sentence.contains('cannot include any') ||
              sentence.contains('not allowed'),
          reason: sentence,
        );
        // "a squad of at most 3 units" counts the operator, "only 7
        // Operators are allowed for the remaining units" does not.
        final squadCap = RegExp('at most (\\d+) unit').firstMatch(sentence);
        final othersCap =
            RegExp('(only|include) (\\d+) (other )?Operator').firstMatch(
          sentence,
        );
        final expected = squadCap != null
            ? int.parse(squadCap.group(1)!) - 1
            : othersCap != null
                ? int.parse(othersCap.group(2)!)
                : null;
        expect(squad.maxOthers, expected, reason: sentence);
      }
    });

    test('positions, rarities, deployment and survival', () {
      final swire = missions.singleWhere(
        (m) => m.template == 'EquipmentSquadPos' && m.params.last == '1,MELEE',
      );
      final position = ModuleMissionRule.of(swire).squad;
      expect(position.trait, ModuleSquadTrait.position);
      expect(position.allowed, {'MELEE': 1});
      expect(position.maxOthers, 1);

      ModuleSquadRule first(String template) => ModuleMissionRule.of(
            missions.firstWhere((m) => m.template == 'Equipment$template'),
          ).squad;
      expect(first('SquadStar').trait, ModuleSquadTrait.rarity);
      expect(first('SquadStar').allowed, {'3': null});
      expect(first('SquadStarStage').allowed, {'3': null});
      expect(first('SquadProStage').allowed, {'Guard': null});
      expect(first('SquadNoAnyDead').nobodyFalls, isTrue);
      expect(first('DeployOneNoEvac').deployOrder, 1);
      expect(first('StageDeployCntAndSpec').maxOthersDeployed, 4);
      expect(first('StageDeployCntAndSpec').maxOthers, isNull);
    });

    test('named enemies, skills and events that are no kill', () {
      final bully = ruleOf('uniequip_002_mostma_2').kills!;
      expect((bully.total, bully.named), (8, 1));
      expect(bully.enemyIds, {'enemy_1058_traink'});

      // Two enemies of which either counts.
      final either = missions.firstWhere(
        (m) =>
            m.template == 'EquipmentEventStageKill' &&
            m.params[4].contains(';'),
      );
      expect(
        ModuleMissionRule.of(either).kills!.enemyIds,
        {'enemy_1272_nhtank', 'enemy_1273_stmgun'},
      );

      // The operator or its summon: one enemy.
      final phantom = missions.firstWhere(
        (m) => m.jumpStageId == 'main_03-06' && m.params[3].contains('token'),
      );
      expect(
        ModuleMissionRule.of(phantom).kills!.enemyIds,
        {'enemy_1023_jmage'},
      );

      // A fall into a pit takes the enemy away, a bind does not.
      final rope = ruleOf('uniequip_002_rope_2');
      expect(rope.kills!.enemyIds, {'enemy_1502_crowns'});
      final bind = ModuleMissionRule.of(
        missions
            .firstWhere((m) => m.params.contains('SIMPLE,*,output_unmovable')),
      );
      expect(bind.kills, isNull);
      expect(bind.kind, ModuleMissionKind.event);

      final cutter = missions.firstWhere(
        (m) => m.params.any((param) => param.contains('skchr_cutter_2,')),
      );
      expect(ModuleMissionRule.of(cutter).skillIds, {'skchr_cutter_2'});
    });

    test('what it cannot read is unknown, not an error', () {
      ModuleMissionRule of(String template, List<String> params) =>
          ModuleMissionRule.of(
            OperatorModuleMission(
              id: 'x',
              template: template,
              params: params,
              jumpStageId: 'main_01-01',
            ),
          );
      const stage = ['3', 'main_01-01', 'char_1'];
      expect(of('EquipmentSomethingNew', stage).isUnknown, isTrue);
      expect(of('SquadNum', [...stage, '4']).isUnknown, isTrue);
      expect(of('EquipmentSquadNum', stage).isUnknown, isTrue);
      expect(of('EquipmentSquadNum', const []).isUnknown, isTrue);
      expect(of('EquipmentSquadPro', [...stage, '1,GUNNER']).isUnknown, isTrue);
      expect(of('EquipmentSquadProEx', [...stage, '']).isUnknown, isTrue);
      expect(
        of('EquipmentEventStageMore', [...stage, 'OTHER,*', '3']).isUnknown,
        isTrue,
      );
      // Another stage than the one the mission links to.
      expect(
        of('EquipmentSquadNoAnyDead', ['3', 'main_02-01', 'char_1']).isUnknown,
        isTrue,
      );
      // A template of the other group: it has no stage to be about.
      expect(of('EquipmentSkillCast', stage).isUnknown, isTrue);
    });
  });

  group('moduleMissionsShareRun', () {
    final medicBan = _mission('a', 'SquadProEx', ['a', 'MEDIC']);

    test('a banned profession keeps the others out, not the operator', () {
      final medic = _free('m', profession: 'Medic');
      expect(moduleMissionsShareRun([medicBan, _free('g')]), isTrue);
      expect(moduleMissionsShareRun([medicBan, medic]), isFalse);
      final medicWithBan = _mission(
        'b',
        'SquadProEx',
        ['b', 'MEDIC'],
        profession: 'Medic',
      );
      expect(moduleMissionsShareRun([medicWithBan, _free('g')]), isTrue);
      // The rule of one, broken by the other.
      expect(moduleMissionsShareRun([medicWithBan, medicBan]), isFalse);
    });

    test('an "only" rule has to allow each of the others', () {
      final vanguards = _mission('a', 'SquadPro', ['a', '1,PIONEER']);
      final one = _free('v1', profession: 'Vanguard');
      final two = _free('v2', profession: 'Vanguard');
      expect(moduleMissionsShareRun([vanguards, one]), isTrue);
      expect(moduleMissionsShareRun([vanguards, _free('g')]), isFalse);
      expect(moduleMissionsShareRun([vanguards, one, two]), isFalse);

      final noLimit = _mission('a', 'SquadPro', ['a', '999,PIONEER']);
      expect(moduleMissionsShareRun([noLimit, one, two]), isTrue);
      // Each allows only the other's kind of operator, or not.
      final backV = _mission(
        'v',
        'SquadPro',
        ['v', '13,WARRIOR'],
        profession: 'Vanguard',
      );
      expect(moduleMissionsShareRun([noLimit, backV]), isTrue);
      final backS =
          _mission('v', 'SquadPro', ['v', '13,SNIPER'], profession: 'Vanguard');
      expect(moduleMissionsShareRun([noLimit, backS]), isFalse);

      final alone = _mission('a', 'SquadPro', ['a', '0,SNIPER']);
      final sniper = _free('s', profession: 'Sniper');
      expect(moduleMissionsShareRun([alone, sniper]), isFalse);
    });

    test('positions and rarities', () {
      final ranged = _mission('a', 'SquadPos', ['a', '13,RANGED']);
      expect(
        moduleMissionsShareRun([ranged, _free('r', position: 'RANGED')]),
        isTrue,
      );
      expect(moduleMissionsShareRun([ranged, _free('m')]), isFalse);
      final threeStars = _mission('a', 'SquadStar', ['a', '13,3'], rarity: 4);
      expect(
        moduleMissionsShareRun([threeStars, _free('r', rarity: 3)]),
        isTrue,
      );
      expect(moduleMissionsShareRun([threeStars, _free('m')]), isFalse);
    });

    test('squad and deployment caps count operators, not missions', () {
      final cap = _mission('a', 'SquadNum', ['a', '2']);
      final deployed = _mission('a', 'StageDeployCntAndSpec', ['a', '2']);
      final others = [_free('b'), _free('c'), _free('d')];
      for (final rule in [cap, deployed]) {
        expect(
          moduleMissionsShareRun([rule, ...others.take(2)]),
          isTrue,
        );
        expect(moduleMissionsShareRun([rule, ...others]), isFalse);
        // A second mission of an operator who is there already.
        expect(
          moduleMissionsShareRun([rule, ...others.take(2), _free('b')]),
          isTrue,
        );
      }
      final many = [for (var i = 0; i < 13; i++) _free('o$i')];
      expect(moduleMissionsShareRun(many.sublist(1)), isTrue);
      // The thirteenth place is for a support unit, whose missions do not
      // count.
      expect(moduleMissionsShareRun(many), isFalse);
    });

    test('only one operator can be deployed first', () {
      final first = _mission('a', 'DeployOneNoEvac', ['a', '1']);
      final alsoFirst = _mission('b', 'DeployOneNoEvac', ['b', '1']);
      expect(moduleMissionsShareRun([first, _free('b')]), isTrue);
      expect(moduleMissionsShareRun([first, alsoFirst]), isFalse);
    });

    test('one operator brings one skill and one form', () {
      ModuleStageMission skill(String ids) =>
          _mission('a', 'SkillCastStage', [ids, '2', 'char_a']);
      expect(
        moduleMissionsShareRun(
          [skill('skchr_a_1;skchr_a_2'), skill('skchr_a_2')],
        ),
        isTrue,
      );
      expect(
        moduleMissionsShareRun([skill('skchr_a_1'), skill('skchr_a_2')]),
        isFalse,
      );

      ModuleStageMission amiya(String form) => _mission(
            'char_002_amiya',
            'SquadNoAnyDead',
            [form],
            profession: 'Caster',
            position: 'RANGED',
          );
      final caster = amiya('char_002_amiya');
      final guard = amiya('char_1001_amiya2');
      final medic = amiya('char_1037_amiya3');
      expect((guard.profession, guard.position), ('Guard', 'MELEE'));
      expect((medic.profession, medic.position), ('Medic', 'RANGED'));
      expect(moduleMissionsShareRun([caster, guard]), isFalse);
      // Another operator's ban meets the form, not the operator.
      expect(moduleMissionsShareRun([medicBan, caster]), isTrue);
      expect(moduleMissionsShareRun([medicBan, medic]), isFalse);
    });

    test('an unknown mission runs alone', () {
      final unknown = _mission('u', 'SomethingNew', ['u']);
      expect(moduleMissionsShareRun([unknown]), isTrue);
      expect(moduleMissionsShareRun([unknown, _free('b')]), isFalse);
    });
  });

  group('packModuleRuns', () {
    test('uses as few runs as the rules allow', () {
      // a and b fit together, but then c and d are left, who each want a
      // Guard: first come, first served needs three runs.
      final a = _mission('a', 'SquadNum', ['a', '1']);
      final b = _mission('b', 'SquadNum', ['b', '1']);
      final c =
          _mission('c', 'SquadPro', ['c', '1,WARRIOR'], profession: 'Medic');
      final d =
          _mission('d', 'SquadPro', ['d', '1,WARRIOR'], profession: 'Sniper');
      final runs = packModuleRuns([a, b, c, d]);
      expect(runs, hasLength(2));
      expect([for (final run in runs) run.missions.length], [2, 2]);
      for (final run in runs) {
        expect(moduleMissionsShareRun(run.missions), isTrue);
      }
    });

    test('every mission is in one run, larger runs first', () {
      final missions = [
        _mission('u', 'SomethingNew', ['u']),
        _free('a'),
        _free('b'),
      ];
      final runs = packModuleRuns(missions);
      expect(
        [
          for (final run in runs)
            [for (final mission in run.missions) mission.operator.id],
        ],
        [
          ['a', 'b'],
          ['u'],
        ],
      );
      expect(packModuleRuns(const []), isEmpty);
    });
  });

  group('ModuleRun.room', () {
    ModuleRunRoom room(List<ModuleStageMission> missions) =>
        ModuleRun(missions).room;

    test('without rules the rest of the squad is free', () {
      final free = room([_free('a'), _free('b')]);
      expect(free.slots, 11);
      expect(free.professions, isNull);
      expect(free.bannedProfessions, isEmpty);
      expect(free.nobodyFalls, isFalse);
    });

    test('caps, bans and "only" rules add up', () {
      final result = room([
        _mission('a', 'SquadNum', ['a', '4']),
        _mission('b', 'SquadPro', ['b', '13,WARRIOR;13,MEDIC;13,TANK']),
        _mission('c', 'SquadProEx', ['c', 'MEDIC']),
        _mission('c', 'SquadNoAnyDead', ['c']),
        _mission('b', 'DeployOneNoEvac', ['b', '1']),
      ]);
      // Four beside `a`, two of them `b` and `c`.
      expect(result.slots, 2);
      expect(result.professions, {'Guard', 'Defender'});
      expect(result.bannedProfessions, isEmpty);
      expect(result.nobodyFalls, isTrue);
      expect(result.firstDeployed!.operator.id, 'b');
    });

    test('no value left means no free place', () {
      final result = room([
        _mission('a', 'SquadPro', ['a', '13,WARRIOR']),
        _mission('b', 'SquadProEx', ['b', 'WARRIOR'], profession: 'Guard'),
      ]);
      expect(result.slots, 0);
      expect(
        room([
          _mission('a', 'SquadPro', ['a', '0,SNIPER']),
        ]).slots,
        0,
      );
    });
  });

  group('kill check', () {
    LevelIndexEntry level(
      Map<String, int> counts, {
      Map<String, int> hidden = const {},
      Set<String> notCounted = const {},
    }) =>
        LevelIndexEntry(
          levelId: 'x',
          hiddenGroups: const {
            'hard': ['FOUR_STAR'],
          },
          enemies: [
            for (final MapEntry(:key, :value) in counts.entries)
              LevelIndexEnemy(
                enemyId: key,
                fixedCount: value,
                hiddenCounts: {
                  if (hidden[key] case final count?) 'hard': count,
                },
                notCounted: notCounted.contains(key),
              ),
          ],
        );
    ModuleStageMission kills(String id, int count) =>
        _mission(id, 'CharKilledStage', [id, '$count', id]);
    ModuleStageMission named(String id, String enemy, int count) => _mission(
          id,
          'EventStageMore',
          [id, 'DEATHDETAIL,char_$id,$enemy', '$count'],
        );
    ModuleKillCheck check(
      List<ModuleStageMission> missions,
      LevelIndexEntry entry, {
      String difficulty = 'NORMAL',
    }) =>
        ModuleRun(missions).killCheck(entry, difficulty);

    test('adds up the operators and warns in two levels', () {
      final missions = [kills('a', 30), kills('b', 30), kills('c', 20)];
      final tight = check(missions, level({'enemy_1': 83}));
      expect(tight.total!.asked, 80);
      expect(tight.total!.fixed, 83);
      expect(tight.total!.level, ModuleKillLevel.tight);
      expect(tight.clears, 1);
      final short = check(missions, level({'enemy_1': 79}));
      expect(short.total!.level, ModuleKillLevel.short);
      expect(short.clears, 2);
      final fine = check(missions, level({'enemy_1': 200}));
      expect(fine.total!.level, ModuleKillLevel.fine);
    });

    test('the target of a single operator is the game\'s own number', () {
      final one = check([kills('a', 30)], level({'enemy_1': 20}));
      expect(one.total!.level, ModuleKillLevel.fine);
      expect(one.clears, 1);
    });

    test('kills of a named enemy are checked on their own', () {
      final result = check(
        [
          named('a', 'enemy_boss', 1),
          named('b', 'enemy_boss', 1),
          named('c', 'enemy_boss', 1),
          kills('d', 5),
        ],
        level({'enemy_boss': 1, 'enemy_1': 60}),
      );
      expect(result.total!.asked, 8);
      expect(result.total!.level, ModuleKillLevel.fine);
      final boss = result.named.single;
      expect(boss.enemyIds, {'enemy_boss'});
      expect((boss.asked, boss.fixed), (3, 1));
      expect(boss.level, ModuleKillLevel.short);
      // One clear per operator: the boss falls once.
      expect(result.clears, 3);
    });

    test('a kill counts for every mission of its operator', () {
      final result = check(
        [kills('a', 10), named('a', 'enemy_1', 4), named('a', 'enemy_2', 3)],
        level({'enemy_1': 9, 'enemy_2': 9}),
      );
      expect(result.total!.asked, 10);
      final more = check(
        [kills('a', 5), named('a', 'enemy_1', 4), named('a', 'enemy_2', 3)],
        level({'enemy_1': 9, 'enemy_2': 9}),
      );
      expect(more.total!.asked, 7);
    });

    test('hidden groups count on their difficulty only', () {
      final entry = level({'enemy_1': 10}, hidden: {'enemy_1': 5});
      expect(check([kills('a', 3)], entry).total!.fixed, 10);
      expect(
        check([kills('a', 3)], entry, difficulty: 'FOUR_STAR').total!.fixed,
        15,
      );
    });

    test('enemies the game does not count are left out, and counted', () {
      final missions = [kills('a', 10), kills('b', 8)];
      // Data of before the flag: every enemy counts.
      final before = check(missions, level({'enemy_1': 20, 'enemy_2': 6}));
      expect((before.total!.fixed, before.uncounted), (26, 0));

      final entry = level(
        {'enemy_1': 20, 'enemy_2': 6},
        hidden: {'enemy_2': 2},
        notCounted: {'enemy_2'},
      );
      final after = check(missions, entry);
      expect((after.total!.fixed, after.uncounted), (20, 6));
      expect(before.total!.level, ModuleKillLevel.fine);
      expect(after.total!.level, ModuleKillLevel.tight);
      final hard = check(missions, entry, difficulty: 'FOUR_STAR');
      expect((hard.total!.fixed, hard.uncounted), (20, 8));

      // A mission that names one of them has its own count.
      expect(check([named('a', 'enemy_2', 5)], entry).named.single.fixed, 6);
      // With nothing else in the waves there is no total to compare with.
      expect(
        check(missions, level({'enemy_2': 6}, notCounted: {'enemy_2'})).total,
        isNull,
      );
    });

    test('an enemy the fixed waves do not have is not compared', () {
      final result = check(
        [named('a', 'enemy_boss', 1), named('b', 'enemy_boss', 1)],
        level({'enemy_1': 60}),
      );
      expect(result.named, isEmpty);
      expect(result.clears, 1);
    });

    test('without a kill mission there is nothing to compare', () {
      final result = check([_free('a')], level({'enemy_1': 60}));
      expect(result.total, isNull);
      expect(result.named, isEmpty);
    });
  });

  // KR 53.2.0, cut down to the operators of stages 3-1 and 3-8.
  group('real stages', () {
    final snapshot = RegionSnapshot.fromJson(
      Map<String, Object?>.from(
        jsonDecode(File('$_fixtures/kr_snapshot.json').readAsStringSync())
            as Map,
      ),
    );
    final index = LevelIndex([
      LevelIndexShard.fromJson(
        Map<String, Object?>.from(
          jsonDecode(File('$_fixtures/kr_level_index.json').readAsStringSync())
              as Map,
        ),
      ),
    ]);
    List<ModuleStageMission> missionsOf(String stageId) => [
          for (final operator in snapshot.operators)
            for (final module in operator.modules)
              for (final mission in module.missions)
                if (mission.jumpStageId == stageId)
                  ModuleStageMission(
                    operator: operator,
                    module: module,
                    mission: mission,
                  ),
        ];

    test('3-1: five runs, because five squad rules exclude each other', () {
      final runs = packModuleRuns(missionsOf('main_03-01'));
      expect(runs, hasLength(5));
      expect(runs.expand((run) => run.missions), hasLength(11));
      // Scene takes one Sniper beside her at most, and the only one here
      // wants Vanguards.
      final scene = runs.singleWhere(
        (run) => run.missions.any((m) => m.operator.id == 'char_336_folivo'),
      );
      expect(scene.missions, hasLength(1));
      expect(scene.room.slots, 1);
      expect(scene.room.professions, {'Sniper'});

      final killers = runs.singleWhere(
        (run) => run.missions.any((m) => m.operator.id == 'char_4126_fuze'),
      );
      final check = killers.killCheck(
        index.level('obt/main/level_main_03-01')!,
        'NORMAL',
      );
      expect((check.total!.asked, check.total!.fixed), (80, 83));
      expect(check.total!.level, ModuleKillLevel.tight);
    });

    test('3-8: one Skullshatterer for many, and two forms of Amiya', () {
      final missions = missionsOf('main_03-08');
      expect(missions, hasLength(12));
      final runs = packModuleRuns(missions);
      expect(runs, hasLength(2));
      final boss = runs.first
          .killCheck(index.level('obt/main/level_main_03-08')!, 'NORMAL')
          .named
          .single;
      expect(boss.enemyIds, {'enemy_1500_skulsr'});
      expect(boss.fixed, 1);
      expect(boss.level, ModuleKillLevel.short);
      expect(boss.clears, boss.asked);
    });
  });
}
