import 'dart:convert';

import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/services/operator_stats.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final operators = {
    for (final entry in jsonDecode(_fixture) as List)
      (entry as Map)['id'] as String:
          OperatorDetail.fromJson(Map<String, Object?>.from(entry)),
  };
  final exusiai = operators['char_103_angel']!;
  final greyy = operators['char_253_greyy']!;
  final hoshiguma = operators['char_136_hsguma']!;
  final nightingale = operators['char_179_cgbird']!;
  final amiya = operators['char_002_amiya']!;

  group('operatorStatsAt', () {
    test('gives the first and the last level of a phase as the table has them',
        () {
      final first = operatorStatsAt(exusiai, 0, 1)!;
      expect(first.hp, 711);
      expect(first.attack, 183);
      expect(first.dpCost, 12);

      final last = operatorStatsAt(exusiai, 2, 90)!;
      expect(last.hp, 1673);
      expect(last.attack, 540);
      expect(last.defense, 161);
      expect(last.dpCost, 14);
    });

    test('interpolates and rounds the levels between', () {
      // 1016 + (1338 - 1016) * 39 / 79 = 1174.96
      expect(operatorStatsAt(exusiai, 1, 40)!.hp, 1175);
      // 437 + (540 - 437) * 44 / 89 = 487.92
      expect(operatorStatsAt(exusiai, 2, 45)!.attack, 488);
    });

    test('limits the elite and the level to what the operator has', () {
      expect(operatorStatsAt(greyy, 9, 999)!.hp, 1537);
      expect(operatorStatsAt(greyy, -1, 0)!.hp, 629);
    });

    test('keeps an attack interval the table gives to two decimals', () {
      expect(operatorStatsAt(nightingale, 2, 90)!.attackInterval, 2.85);
    });

    test('is null without stats', () {
      const empty = OperatorDetail(
        id: 'x',
        name: 'x',
        codename: 'x',
        rarity: 1,
        profession: 'Guard',
        branch: '',
        thumbnailHue: 0,
        quote: '',
        archetypeDescription: '',
      );
      expect(operatorStatsAt(empty, 0, 1), isNull);
      expect(operatorEffectiveStats(empty, elite: 0, level: 1), isNull);
    });
  });

  group('operatorTrustBonus', () {
    test('adds the whole bonus at 100% and no more above it', () {
      expect(
        operatorTrustBonus(exusiai, 100),
        const OperatorStatBonus(attack: 90),
      );
      expect(
        operatorTrustBonus(exusiai, 200),
        const OperatorStatBonus(attack: 90),
      );
      expect(
        operatorTrustBonus(hoshiguma, 100),
        const OperatorStatBonus(attack: 60, defense: 60),
      );
      expect(operatorTrustBonus(greyy, 100), const OperatorStatBonus(hp: 300));
    });

    test('adds a rounded share below 100%', () {
      expect(
        operatorTrustBonus(exusiai, 50),
        const OperatorStatBonus(attack: 45),
      );
      // 90 * 0.33 = 29.7
      expect(
        operatorTrustBonus(exusiai, 33),
        const OperatorStatBonus(attack: 30),
      );
      expect(operatorTrustBonus(greyy, 25), const OperatorStatBonus(hp: 75));
    });

    test('adds nothing at 0%', () {
      expect(operatorTrustBonus(exusiai, 0), OperatorStatBonus.none);
      expect(operatorTrustBonus(exusiai, -5).isEmpty, isTrue);
    });
  });

  group('operatorPotentialBonus', () {
    test('rank 1 adds nothing', () {
      expect(operatorPotentialBonus(exusiai, 1), OperatorStatBonus.none);
    });

    test('adds every rank up to the chosen one', () {
      expect(
        operatorPotentialBonus(exusiai, 2),
        const OperatorStatBonus(dpCost: -1),
      );
      // Rank 3 improves a talent.
      expect(
        operatorPotentialBonus(exusiai, 3),
        const OperatorStatBonus(dpCost: -1),
      );
      expect(
        operatorPotentialBonus(exusiai, 4),
        const OperatorStatBonus(dpCost: -1, attack: 27),
      );
      expect(
        operatorPotentialBonus(exusiai, 6),
        const OperatorStatBonus(dpCost: -2, attack: 27),
      );
    });

    test('reads every attribute the potentials use', () {
      expect(
        operatorPotentialBonus(greyy, 6),
        const OperatorStatBonus(
          dpCost: -2,
          redeployTime: -10,
          attackSpeed: 6,
        ),
      );
      expect(
        operatorPotentialBonus(hoshiguma, 6),
        const OperatorStatBonus(dpCost: -2, defense: 30),
      );
      expect(
        operatorPotentialBonus(nightingale, 6),
        const OperatorStatBonus(
          dpCost: -2,
          redeployTime: -4,
          resistance: 10,
        ),
      );
    });
  });

  group('operatorModuleBonus', () {
    test('adds the stage it is asked for, not the stages before it', () {
      expect(
        operatorModuleBonus(exusiai, 'uniequip_002_angel', 1),
        const OperatorStatBonus(hp: 110, attack: 27),
      );
      expect(
        operatorModuleBonus(exusiai, 'uniequip_002_angel', 3),
        const OperatorStatBonus(hp: 190, attack: 41),
      );
    });

    test('reads every attribute the module stages use', () {
      expect(
        operatorModuleBonus(greyy, 'uniequip_002_greyy', 3),
        const OperatorStatBonus(dpCost: -8, hp: 170, attackSpeed: 5),
      );
      expect(
        operatorModuleBonus(hoshiguma, 'uniequip_002_hsguma', 2),
        const OperatorStatBonus(attack: 62, defense: 90, block: 1),
      );
      expect(
        operatorModuleBonus(nightingale, 'uniequip_002_cgbird', 3),
        const OperatorStatBonus(attack: 65, resistance: 5),
      );
    });

    test('adds nothing for no module, the original one or a missing stage', () {
      expect(operatorModuleBonus(exusiai, null, 3), OperatorStatBonus.none);
      expect(
        operatorModuleBonus(exusiai, 'uniequip_001_angel', 1),
        OperatorStatBonus.none,
      );
      expect(
        operatorModuleBonus(exusiai, 'uniequip_002_angel', 4),
        OperatorStatBonus.none,
      );
      expect(
        operatorModuleBonus(exusiai, 'uniequip_002_greyy', 1),
        OperatorStatBonus.none,
      );
    });
  });

  group('operatorStatModules', () {
    test('lists the modules with stat stages, without the original one', () {
      expect(
        [for (final module in operatorStatModules(exusiai)) module.uniEquipId],
        ['uniequip_002_angel', 'uniequip_003_angel'],
      );
      expect(
        [for (final module in operatorStatModules(greyy)) module.typeIcon],
        ['spc-y'],
      );
    });

    test("leaves out the modules of Amiya's other forms", () {
      expect(
        [for (final module in amiya.modules) module.uniEquipId],
        containsAll(['uniequip_002_amiya2', 'uniequip_002_amiya3']),
      );
      expect(
        [for (final module in operatorStatModules(amiya)) module.uniEquipId],
        ['uniequip_002_amiya'],
      );
    });

    test('goes by the form a module names, when it names one', () {
      // Newer snapshots have `tmplId`; the id of the module then says
      // nothing any more.
      final module = amiya.modules
          .firstWhere((module) => module.uniEquipId == 'uniequip_002_amiya');
      OperatorDetail withForm(String form) => OperatorDetail.fromJson({
            ...amiya.toJson(),
            'modules': [
              {
                ...module.toJson(),
                'uniEquipId': 'uniequip_009_x',
                'tmplId': form
              },
            ],
          });

      expect(operatorStatModules(withForm(amiya.id)), hasLength(1));
      expect(operatorStatModules(withForm('char_1001_amiya2')), isEmpty);
    });

    test('a module opens at its promotion and level', () {
      final module = operatorStatModules(greyy).single;
      expect(module.unlockLevel, 40);
      expect(operatorModuleUsableAt(module, 2, 40), isTrue);
      expect(operatorModuleUsableAt(module, 2, 39), isFalse);
      expect(operatorModuleUsableAt(module, 1, 60), isFalse);
    });
  });

  group('operatorEffectiveStats', () {
    test('without a bonus it is the stats at the level', () {
      final stats = operatorEffectiveStats(exusiai, elite: 2, level: 90)!;
      expect(stats.bonus.isEmpty, isTrue);
      expect(stats.hp, 1673);
      expect(stats.attack, 540);
      expect(stats.attackSpeed, 100);
      expect(stats.effectiveAttackInterval, 1.0);
    });

    test('adds trust, potential and module to the level stats', () {
      // Exusiai at Elite 2 level 90 with full trust shows 630 ATK in game.
      expect(
        operatorEffectiveStats(exusiai, elite: 2, level: 90, trust: 100)!
            .attack,
        630,
      );
      final stats = operatorEffectiveStats(
        exusiai,
        elite: 2,
        level: 90,
        trust: 100,
        potentialRank: 6,
        moduleId: 'uniequip_002_angel',
        moduleStage: 3,
      )!;
      expect(stats.attack, 540 + 90 + 27 + 41);
      expect(stats.hp, 1673 + 190);
      expect(stats.defense, 161);
      expect(stats.dpCost, 12);
      expect(stats.trust, const OperatorStatBonus(attack: 90));
      expect(stats.potential, const OperatorStatBonus(dpCost: -2, attack: 27));
      expect(stats.module, const OperatorStatBonus(hp: 190, attack: 41));
    });

    test("a module of Amiya's other forms adds nothing to the Caster", () {
      OperatorEffectiveStats amiyaWith(String moduleId) =>
          operatorEffectiveStats(
            amiya,
            elite: 2,
            level: 80,
            trust: 100,
            potentialRank: 6,
            moduleId: moduleId,
            moduleStage: 3,
          )!;

      final own = amiyaWith('uniequip_002_amiya');
      expect(own.attack, 612 + 70 + 30 + 50);
      expect(own.hp, 1480 + 200 + 200 + 150);
      // The Guard's module gives ATK and RES, the Medic's HP and ATK.
      for (final other in ['uniequip_002_amiya2', 'uniequip_002_amiya3']) {
        final stats = amiyaWith(other);
        expect(stats.module, OperatorStatBonus.none, reason: other);
        expect(stats.attack, 612 + 70 + 30, reason: other);
        expect(stats.resistance, 20, reason: other);
      }
    });

    test('adds cost, redeploy time, block count and resistance', () {
      final caster = operatorEffectiveStats(
        greyy,
        elite: 2,
        level: 70,
        trust: 100,
        potentialRank: 6,
        moduleId: 'uniequip_002_greyy',
        moduleStage: 3,
      )!;
      expect(caster.hp, 1537 + 300 + 170);
      expect(caster.dpCost, 32 - 2 - 8);
      expect(caster.redeployTime, 60);
      expect(caster.attackSpeed, 111);
      expect(caster.attackInterval, 2.9);
      expect(caster.effectiveAttackInterval, closeTo(2.9 * 100 / 111, 1e-9));

      final defender = operatorEffectiveStats(
        hoshiguma,
        elite: 2,
        level: 90,
        moduleId: 'uniequip_002_hsguma',
        moduleStage: 3,
      )!;
      expect(defender.block, 4);
      expect(defender.defense, 723 + 100);

      final medic = operatorEffectiveStats(
        nightingale,
        elite: 2,
        level: 90,
        potentialRank: 4,
        moduleId: 'uniequip_002_cgbird',
        moduleStage: 1,
      )!;
      expect(medic.resistance, 5 + 10 + 5);
      expect(medic.redeployTime, 66);
    });
  });
}

/// Exusiai, Greyy, Hoshiguma, Nightingale and Amiya from the KR tables, cut
/// down to what the stats read: level key frames, trust, potentials and module
/// stages. Amiya's list holds the modules of her other forms, as the tables do.
const _fixture = r'''
[
 {
  "id":"char_103_angel","name":"엑시아","codename":"Exusiai","rarity":6,"profession":"Sniper","branch":"명사수","thumbnailHue":191,"quote":"","archetypeDescription":"",
  "eliteCaps":[50,80,90],
  "trustBonus":{"atk":90},
  "stats":[
    {"level":1,"min":{"hp":711,"attack":183,"defense":57,"resistance":0,"redeployTime":70,"dpCost":12,"block":1,"attackInterval":1.0},"max":{"hp":1016,"attack":305,"defense":95,"resistance":0,"redeployTime":70,"dpCost":12,"block":1,"attackInterval":1.0}},
    {"level":2,"min":{"hp":1016,"attack":305,"defense":95,"resistance":0,"redeployTime":70,"dpCost":14,"block":1,"attackInterval":1.0},"max":{"hp":1338,"attack":437,"defense":136,"resistance":0,"redeployTime":70,"dpCost":14,"block":1,"attackInterval":1.0}},
    {"level":3,"min":{"hp":1338,"attack":437,"defense":136,"resistance":0,"redeployTime":70,"dpCost":14,"block":1,"attackInterval":1.0},"max":{"hp":1673,"attack":540,"defense":161,"resistance":0,"redeployTime":70,"dpCost":14,"block":1,"attackInterval":1.0}}
  ],
  "potentials":[
    {"rank":2,"description":"배치 코스트 -1","modifiers":[{"attribute":"COST","value":-1.0}]},
    {"rank":3,"description":"제1재능 강화"},
    {"rank":4,"description":"공격력 +27","modifiers":[{"attribute":"ATK","value":27.0}]},
    {"rank":5,"description":"배치 코스트 -1","modifiers":[{"attribute":"COST","value":-1.0}]},
    {"rank":6,"description":"제2재능 강화"}
  ],
  "modules":[
    {"uniEquipId":"uniequip_001_angel","uniEquipName":"엑시아의 배지","uniEquipIcon":"original","typeIcon":"original","unlockEvolvePhase":"PHASE_0","charId":"char_103_angel","unlockLevel":0,"isSpecialEquip":false,"battlePhases":[]},
    {"uniEquipId":"uniequip_002_angel","uniEquipName":"엑시아의 걸작","uniEquipIcon":"uniequip_002_angel","typeIcon":"mar-x","unlockEvolvePhase":"PHASE_2","charId":"char_103_angel","unlockLevel":60,"isSpecialEquip":false,"battlePhases":[{"equipLevel":1,"attributeBlackboard":[{"key":"max_hp","value":110.0},{"key":"atk","value":27.0}]},{"equipLevel":2,"attributeBlackboard":[{"key":"max_hp","value":160.0},{"key":"atk","value":35.0}]},{"equipLevel":3,"attributeBlackboard":[{"key":"max_hp","value":190.0},{"key":"atk","value":41.0}]}]},
    {"uniEquipId":"uniequip_003_angel","uniEquipName":"웰컴 투 펭귄 로지스틱스","uniEquipIcon":"uniequip_003_angel","typeIcon":"mar-y","unlockEvolvePhase":"PHASE_2","charId":"char_103_angel","unlockLevel":60,"isSpecialEquip":false,"battlePhases":[{"equipLevel":1,"attributeBlackboard":[{"key":"atk","value":26.0},{"key":"def","value":26.0}]},{"equipLevel":2,"attributeBlackboard":[{"key":"atk","value":37.0},{"key":"def","value":37.0}]},{"equipLevel":3,"attributeBlackboard":[{"key":"atk","value":43.0},{"key":"def","value":43.0}]}]}
  ]
 },
 {
  "id":"char_253_greyy","name":"그레이","codename":"Greyy","rarity":4,"profession":"Caster","branch":"스플래시 캐스터","thumbnailHue":238,"quote":"","archetypeDescription":"",
  "eliteCaps":[45,60,70],
  "trustBonus":{"maxHp":300},
  "stats":[
    {"level":1,"min":{"hp":629,"attack":324,"defense":52,"resistance":10,"redeployTime":70,"dpCost":29,"block":1,"attackInterval":2.9},"max":{"hp":899,"attack":457,"defense":79,"resistance":10,"redeployTime":70,"dpCost":29,"block":1,"attackInterval":2.9}},
    {"level":2,"min":{"hp":899,"attack":457,"defense":79,"resistance":15,"redeployTime":70,"dpCost":32,"block":1,"attackInterval":2.9},"max":{"hp":1168,"attack":587,"defense":109,"resistance":15,"redeployTime":70,"dpCost":32,"block":1,"attackInterval":2.9}},
    {"level":3,"min":{"hp":1168,"attack":587,"defense":109,"resistance":20,"redeployTime":70,"dpCost":32,"block":1,"attackInterval":2.9},"max":{"hp":1537,"attack":699,"defense":130,"resistance":20,"redeployTime":70,"dpCost":32,"block":1,"attackInterval":2.9}}
  ],
  "potentials":[
    {"rank":2,"description":"배치 코스트 -1","modifiers":[{"attribute":"COST","value":-1.0}]},
    {"rank":3,"description":"재배치 시간 -4초","modifiers":[{"attribute":"RESPAWN_TIME","value":-4.0}]},
    {"rank":4,"description":"공격 속도 +6","modifiers":[{"attribute":"ATTACK_SPEED","value":6.0}]},
    {"rank":5,"description":"재배치 시간 -6초","modifiers":[{"attribute":"RESPAWN_TIME","value":-6.0}]},
    {"rank":6,"description":"배치 코스트 -1","modifiers":[{"attribute":"COST","value":-1.0}]}
  ],
  "modules":[
    {"uniEquipId":"uniequip_001_greyy","uniEquipName":"그레이의 배지","uniEquipIcon":"original","typeIcon":"original","unlockEvolvePhase":"PHASE_0","charId":"char_253_greyy","unlockLevel":0,"isSpecialEquip":false,"battlePhases":[]},
    {"uniEquipId":"uniequip_002_greyy","uniEquipName":"새로운 시작","uniEquipIcon":"uniequip_002_greyy","typeIcon":"spc-y","unlockEvolvePhase":"PHASE_2","charId":"char_253_greyy","unlockLevel":40,"isSpecialEquip":false,"battlePhases":[{"equipLevel":1,"attributeBlackboard":[{"key":"cost","value":-8.0},{"key":"max_hp","value":75.0},{"key":"attack_speed","value":3.0}]},{"equipLevel":2,"attributeBlackboard":[{"key":"cost","value":-8.0},{"key":"max_hp","value":135.0},{"key":"attack_speed","value":4.0}]},{"equipLevel":3,"attributeBlackboard":[{"key":"cost","value":-8.0},{"key":"max_hp","value":170.0},{"key":"attack_speed","value":5.0}]}]}
  ]
 },
 {
  "id":"char_136_hsguma","name":"호시구마","codename":"Hoshiguma","rarity":6,"profession":"Defender","branch":"프로텍터","thumbnailHue":323,"quote":"","archetypeDescription":"",
  "eliteCaps":[50,80,90],
  "trustBonus":{"atk":60,"def":60},
  "stats":[
    {"level":1,"min":{"hp":1602,"attack":221,"defense":257,"resistance":0,"redeployTime":70,"dpCost":19,"block":3,"attackInterval":1.2},"max":{"hp":2165,"attack":284,"defense":384,"resistance":0,"redeployTime":70,"dpCost":19,"block":3,"attackInterval":1.2}},
    {"level":2,"min":{"hp":2165,"attack":284,"defense":384,"resistance":0,"redeployTime":70,"dpCost":21,"block":3,"attackInterval":1.2},"max":{"hp":2849,"attack":356,"defense":527,"resistance":0,"redeployTime":70,"dpCost":21,"block":3,"attackInterval":1.2}},
    {"level":3,"min":{"hp":2849,"attack":356,"defense":527,"resistance":0,"redeployTime":70,"dpCost":23,"block":3,"attackInterval":1.2},"max":{"hp":3850,"attack":430,"defense":723,"resistance":0,"redeployTime":70,"dpCost":23,"block":3,"attackInterval":1.2}}
  ],
  "potentials":[
    {"rank":2,"description":"배치 코스트 -1","modifiers":[{"attribute":"COST","value":-1.0}]},
    {"rank":3,"description":"제1재능 강화"},
    {"rank":4,"description":"방어력 +30","modifiers":[{"attribute":"DEF","value":30.0}]},
    {"rank":5,"description":"배치 코스트 -1","modifiers":[{"attribute":"COST","value":-1.0}]},
    {"rank":6,"description":"제2재능 강화"}
  ],
  "modules":[
    {"uniEquipId":"uniequip_001_hsguma","uniEquipName":"호시구마의 배지","uniEquipIcon":"original","typeIcon":"original","unlockEvolvePhase":"PHASE_0","charId":"char_136_hsguma","unlockLevel":0,"isSpecialEquip":false,"battlePhases":[]},
    {"uniEquipId":"uniequip_003_hsguma","uniEquipName":"호신 부적","uniEquipIcon":"uniequip_003_hsguma","typeIcon":"pro-x","unlockEvolvePhase":"PHASE_2","charId":"char_136_hsguma","unlockLevel":60,"isSpecialEquip":false,"battlePhases":[{"equipLevel":1,"attributeBlackboard":[{"key":"max_hp","value":125.0},{"key":"def","value":85.0}]},{"equipLevel":2,"attributeBlackboard":[{"key":"max_hp","value":165.0},{"key":"def","value":115.0}]},{"equipLevel":3,"attributeBlackboard":[{"key":"max_hp","value":200.0},{"key":"def","value":140.0}]}]},
    {"uniEquipId":"uniequip_002_hsguma","uniEquipName":"친구들의 선물","uniEquipIcon":"uniequip_002_hsguma","typeIcon":"pro-y","unlockEvolvePhase":"PHASE_2","charId":"char_136_hsguma","unlockLevel":60,"isSpecialEquip":false,"battlePhases":[{"equipLevel":1,"attributeBlackboard":[{"key":"atk","value":50.0},{"key":"def","value":70.0},{"key":"block_cnt","value":1.0}]},{"equipLevel":2,"attributeBlackboard":[{"key":"atk","value":62.0},{"key":"def","value":90.0},{"key":"block_cnt","value":1.0}]},{"equipLevel":3,"attributeBlackboard":[{"key":"atk","value":70.0},{"key":"def","value":100.0},{"key":"block_cnt","value":1.0}]}]}
  ]
 },
 {
  "id":"char_179_cgbird","name":"나이팅게일","codename":"Nightingale","rarity":6,"profession":"Medic","branch":"멀티 타겟 메딕","thumbnailHue":304,"quote":"","archetypeDescription":"",
  "eliteCaps":[50,80,90],
  "trustBonus":{"atk":70},
  "stats":[
    {"level":1,"min":{"hp":796,"attack":132,"defense":80,"resistance":5,"redeployTime":70,"dpCost":16,"block":1,"attackInterval":2.85},"max":{"hp":1076,"attack":210,"defense":107,"resistance":5,"redeployTime":70,"dpCost":16,"block":1,"attackInterval":2.85}},
    {"level":2,"min":{"hp":1076,"attack":210,"defense":107,"resistance":5,"redeployTime":70,"dpCost":18,"block":1,"attackInterval":2.85},"max":{"hp":1346,"attack":280,"defense":140,"resistance":5,"redeployTime":70,"dpCost":18,"block":1,"attackInterval":2.85}},
    {"level":3,"min":{"hp":1346,"attack":280,"defense":140,"resistance":5,"redeployTime":70,"dpCost":18,"block":1,"attackInterval":2.85},"max":{"hp":1705,"attack":350,"defense":169,"resistance":5,"redeployTime":70,"dpCost":18,"block":1,"attackInterval":2.85}}
  ],
  "potentials":[
    {"rank":2,"description":"배치 코스트 -1","modifiers":[{"attribute":"COST","value":-1.0}]},
    {"rank":3,"description":"재배치 시간 -4초","modifiers":[{"attribute":"RESPAWN_TIME","value":-4.0}]},
    {"rank":4,"description":"마법 저항 +10","modifiers":[{"attribute":"MAGIC_RESISTANCE","value":10.0}]},
    {"rank":5,"description":"제1재능 강화"},
    {"rank":6,"description":"배치 코스트 -1","modifiers":[{"attribute":"COST","value":-1.0}]}
  ],
  "modules":[
    {"uniEquipId":"uniequip_001_cgbird","uniEquipName":"나이팅게일의 배지","uniEquipIcon":"original","typeIcon":"original","unlockEvolvePhase":"PHASE_0","charId":"char_179_cgbird","unlockLevel":0,"isSpecialEquip":false,"battlePhases":[]},
    {"uniEquipId":"uniequip_002_cgbird","uniEquipName":"'갇혀버린 희망'","uniEquipIcon":"uniequip_002_cgbird","typeIcon":"rin-x","unlockEvolvePhase":"PHASE_2","charId":"char_179_cgbird","unlockLevel":60,"isSpecialEquip":false,"battlePhases":[{"equipLevel":1,"attributeBlackboard":[{"key":"atk","value":40.0},{"key":"magic_resistance","value":5.0}]},{"equipLevel":2,"attributeBlackboard":[{"key":"atk","value":55.0},{"key":"magic_resistance","value":5.0}]},{"equipLevel":3,"attributeBlackboard":[{"key":"atk","value":65.0},{"key":"magic_resistance","value":5.0}]}]},
    {"uniEquipId":"uniequip_003_cgbird","uniEquipName":"'밤의 노래'","uniEquipIcon":"uniequip_003_cgbird","typeIcon":"rin-y","unlockEvolvePhase":"PHASE_2","charId":"char_179_cgbird","unlockLevel":60,"isSpecialEquip":false,"battlePhases":[{"equipLevel":1,"attributeBlackboard":[{"key":"max_hp","value":160.0},{"key":"attack_speed","value":5.0}]},{"equipLevel":2,"attributeBlackboard":[{"key":"max_hp","value":195.0},{"key":"attack_speed","value":6.0}]},{"equipLevel":3,"attributeBlackboard":[{"key":"max_hp","value":220.0},{"key":"attack_speed","value":7.0}]}]}
  ]
 },
 {
  "id":"char_002_amiya","name":"아미야","codename":"Amiya","rarity":5,"profession":"Caster","branch":"코어 캐스터","thumbnailHue":199,"quote":"","archetypeDescription":"",
  "eliteCaps":[50,70,80],
  "trustBonus":{"maxHp":200,"atk":70},
  "stats":[
    {"level":1,"min":{"hp":699,"attack":276,"defense":48,"resistance":10,"redeployTime":70,"dpCost":18,"block":1,"attackInterval":1.6},"max":{"hp":958,"attack":390,"defense":81,"resistance":10,"redeployTime":70,"dpCost":18,"block":1,"attackInterval":1.6}},
    {"level":2,"min":{"hp":958,"attack":390,"defense":81,"resistance":15,"redeployTime":70,"dpCost":20,"block":1,"attackInterval":1.6},"max":{"hp":1198,"attack":514,"defense":110,"resistance":15,"redeployTime":70,"dpCost":20,"block":1,"attackInterval":1.6}},
    {"level":3,"min":{"hp":1198,"attack":514,"defense":110,"resistance":20,"redeployTime":70,"dpCost":20,"block":1,"attackInterval":1.6},"max":{"hp":1480,"attack":612,"defense":121,"resistance":20,"redeployTime":70,"dpCost":20,"block":1,"attackInterval":1.6}}
  ],
  "potentials":[
    {"rank":2,"description":"최대 HP +200","modifiers":[{"attribute":"MAX_HP","value":200.0}]},
    {"rank":3,"description":"배치 코스트 -1","modifiers":[{"attribute":"COST","value":-1.0}]},
    {"rank":4,"description":"공격력 +30","modifiers":[{"attribute":"ATK","value":30.0}]},
    {"rank":5,"description":"배치 코스트 -1","modifiers":[{"attribute":"COST","value":-1.0}]},
    {"rank":6,"description":"재능 강화"}
  ],
  "modules":[
    {"uniEquipId":"uniequip_001_amiya","uniEquipName":"아미야의 배지","uniEquipIcon":"uniequip_001_amiya","typeIcon":"original","unlockEvolvePhase":"PHASE_0","charId":"char_002_amiya","unlockLevel":0,"isSpecialEquip":false,"battlePhases":[]},
    {"uniEquipId":"uniequip_002_amiya2","uniEquipName":"조율해야 할 분노","uniEquipIcon":"uniequip_002_amiya2","typeIcon":"aft-x","unlockEvolvePhase":"PHASE_2","charId":"char_002_amiya","unlockLevel":50,"isSpecialEquip":false,"battlePhases":[{"equipLevel":1,"attributeBlackboard":[{"key":"atk","value":26.0},{"key":"magic_resistance","value":3.0}]},{"equipLevel":2,"attributeBlackboard":[{"key":"atk","value":38.0},{"key":"magic_resistance","value":4.0}]},{"equipLevel":3,"attributeBlackboard":[{"key":"atk","value":45.0},{"key":"magic_resistance","value":4.0}]}]},
    {"uniEquipId":"uniequip_002_amiya3","uniEquipName":"그을림 자국의 치마","uniEquipIcon":"uniequip_002_amiya3","typeIcon":"inc-x","unlockEvolvePhase":"PHASE_2","charId":"char_002_amiya","unlockLevel":50,"isSpecialEquip":false,"battlePhases":[{"equipLevel":1,"attributeBlackboard":[{"key":"max_hp","value":100.0},{"key":"atk","value":25.0}]},{"equipLevel":2,"attributeBlackboard":[{"key":"max_hp","value":130.0},{"key":"atk","value":35.0}]},{"equipLevel":3,"attributeBlackboard":[{"key":"max_hp","value":150.0},{"key":"atk","value":40.0}]}]},
    {"uniEquipId":"uniequip_002_amiya","uniEquipName":"DWDB-221E","uniEquipIcon":"uniequip_002_amiya","typeIcon":"ccr-y","unlockEvolvePhase":"PHASE_2","charId":"char_002_amiya","unlockLevel":50,"isSpecialEquip":false,"battlePhases":[{"equipLevel":1,"attributeBlackboard":[{"key":"max_hp","value":100.0},{"key":"atk","value":30.0}]},{"equipLevel":2,"attributeBlackboard":[{"key":"max_hp","value":130.0},{"key":"atk","value":40.0}]},{"equipLevel":3,"attributeBlackboard":[{"key":"max_hp","value":150.0},{"key":"atk","value":50.0}]}]}
  ]
 }
]
''';
