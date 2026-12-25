import 'dart:convert';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/operator_facets.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/services/region_source.dart';
import 'package:flutter_test/flutter_test.dart';

// The places that rebuild a snapshot object field by field drop whatever
// they do not list. These objects have every field set to something other
// than its default, so a dropped field shows as a missing or changed key.
void main() {
  group('OperatorDetail.asUnreleased', () {
    test('keeps everything but the source and the recruitment mark', () {
      final json = _json(_detail.toJson());
      final borrowed = _json(_detail.asUnreleased('cn').toJson());

      expect(borrowed.keys, json.keys);
      for (final key in json.keys) {
        if (key == 'unreleasedSource' || key == 'facets') {
          continue;
        }
        expect(borrowed[key], json[key], reason: key);
      }
      expect(json['unreleasedSource'], 'en');
      expect(borrowed['unreleasedSource'], 'cn');
      // The pool that offers the operator is the source region's.
      expect(
        borrowed['facets'],
        {
          ...json['facets']! as Map<String, Object?>,
        }..remove('recruitable'),
      );
    });

    test('the object under test has no field at its default', () {
      // Every key `toJson` can write is written, and no value is empty.
      final json = _json(_detail.toJson());
      expect(json.keys, containsAll(['facets', 'baseSkills', 'trustBonus']));
      for (final MapEntry(:key, :value) in json.entries) {
        expect(_isDefault(value), isFalse, reason: key);
      }
      expect(json['facets'], hasLength(18));
    });
  });

  group('the summary of a snapshot', () {
    test('carries every summary field of the detail', () {
      final summary = NormalizedRegion.fromSnapshot(
        RegionSnapshot(
          schemaVersionValue: RegionSnapshot.schemaVersion,
          region: RegionCode.kr,
          sourceRevision: 'etag',
          sourceVersion: const DataVersion(versionControl: '68.2.0'),
          fetchedAt: DateTime.utc(2026, 5, 17),
          operators: const [_detail],
        ),
      ).summary.operators.single;

      final json = _json(summary.toJson());
      final detail = _json(_detail.toJson());
      expect(json.keys, [
        'id',
        'name',
        'rarity',
        'profession',
        'branch',
        'teams',
        'nations',
        'groups',
        'baTags',
        'baApplied',
        'thumbnailHue',
        'releaseOrder',
        'unreleasedSource',
        'codename',
        'tags',
        'facets',
      ]);
      for (final key in json.keys) {
        expect(json[key], detail[key], reason: key);
      }
    });
  });

  group('ItemEntry', () {
    test('copyWith keeps everything but the count it is given', () {
      final json = _json(_item.toJson());
      for (final MapEntry(:key, :value) in json.entries) {
        expect(_isDefault(value), isFalse, reason: key);
      }

      expect(_json(_item.copyWith().toJson()), json);
      final counted = _json(_item.copyWith(ownedCount: 12).toJson());
      expect(counted, {...json, 'ownedCount': 12});
    });

    test('asUnreleased keeps everything but the source and the stages', () {
      final json = _json(_item.toJson());
      final borrowed = _json(_item.asUnreleased('cn').toJson());

      expect(borrowed.keys, json.keys);
      for (final key in json.keys) {
        if (const {
          'unreleasedSource',
          'stageDropList',
          'buildingProductList',
        }.contains(key)) {
          continue;
        }
        expect(borrowed[key], json[key], reason: key);
      }
      expect(borrowed['unreleasedSource'], 'cn');
      // Where the source region drops or crafts it says nothing here.
      expect(borrowed['stageDropList'], isEmpty);
      expect(borrowed['buildingProductList'], isEmpty);
      expect(borrowed['expValue'], 2000);
    });
  });
}

Map<String, Object?> _json(Map<String, Object?> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, Object?>;

bool _isDefault(Object? value) =>
    value == null ||
    value == 0 ||
    value == false ||
    value == '' ||
    (value is List && value.isEmpty) ||
    (value is Map && value.isEmpty);

const _item = ItemEntry(
  itemId: '2004',
  name: 'Strategic Battle Record',
  description: 'A record',
  rarity: 'TIER_5',
  iconId: 'sprite_exp_card_t4',
  sortId: 10004,
  usage: 'Gives EXP',
  obtainApproach: 'Stages',
  classifyType: 'NORMAL',
  itemType: 'CARD_EXP',
  ownedCount: 7,
  stageDropList: [
    ItemStageDrop(stageId: 'wk_kc_5', stageCode: 'LS-5', occPer: 'ALWAYS'),
  ],
  buildingProductList: [
    ItemBuildingProduct(roomType: 'MANUFACTURE', formulaId: '4'),
  ],
  unreleasedSource: 'en',
  expValue: 2000,
);

const _range = OperatorRange(
  id: '3-6',
  grids: [OperatorRangeGrid(row: 1, col: 2)],
);

const _blackboard = [
  OperatorBlackboardEntry(key: 'atk', value: 0.5, valueStr: '50%'),
];

const _cost = OperatorCost(
  id: '30012',
  count: 3,
  type: 'MATERIAL',
  itemName: 'Oriron',
  itemRarity: 'TIER_3',
  itemIconId: 'MTL_SL_IRON1',
  itemType: 'MATERIAL',
);

const _stat = OperatorStatPoint(
  hp: 1680,
  attack: 735,
  defense: 121,
  resistance: 20,
  redeployTime: 70,
  dpCost: 22,
  block: 1,
  attackInterval: 1.6,
  hpRecoveryPerSec: 0.5,
);

const _facets = OperatorFacets(
  position: 'RANGED',
  subProfessionId: 'corecaster',
  nationId: 'rhodes',
  groupId: 'elite',
  teamId: 'action4',
  damageKind: 'MAGICAL',
  moduleTypes: ['X', 'Y'],
  hasSpecialModule: true,
  maxHp: 1680,
  maxAtk: 735,
  maxDef: 121,
  maxCost: 22,
  obtainApproach: 'Main Story',
  recruitable: true,
  kernel: true,
  limited: true,
  isSummoner: true,
  hasAmmoSkill: true,
);

const _skill = OperatorSkill(
  id: 'skchr_amiya_1',
  iconId: 'skill_icon',
  name: 'Tactical Chant',
  recoveryType: 'auto_recovery',
  activationType: 'manual_trigger',
  description: 'ATK +50%',
  unlockElite: 1,
  unlockLevel: 30,
  upgradeCosts: [
    OperatorUpgradeCostStage(level: 8, costs: [_cost]),
  ],
  levels: [
    OperatorSkillLevel(
      level: 7,
      spCost: 30,
      initialSp: 10,
      duration: 20,
      description: 'ATK +50%',
      blackboard: _blackboard,
      range: _range,
      durationType: 'AMMO',
      rawDuration: 20,
      maxCharges: 2,
    ),
  ],
);

const _detail = OperatorDetail(
  id: 'char_002_amiya',
  name: 'Amiya',
  codename: 'Amiya-RI',
  rarity: 5,
  profession: 'Caster',
  branch: 'Core Caster',
  teams: ['Rhodes Island'],
  nations: ['Rhodes'],
  groups: ['Elite Op'],
  baTags: ['Stun'],
  baApplied: ['ba.stun'],
  thumbnailHue: 210,
  releaseOrder: 12,
  unreleasedSource: 'en',
  quote: 'A quote',
  tags: ['DPS'],
  traits: [
    OperatorTrait(
      groupKey: 'trait-1',
      description: 'Deals Arts damage',
      elite: 1,
      level: 1,
      requiredPotentialRank: 1,
      blackboard: _blackboard,
    ),
  ],
  talents: [
    OperatorTalent(
      groupKey: '1',
      name: 'Spirit Siphon',
      description: 'Recovers SP',
      elite: 1,
      level: 1,
      requiredPotentialRank: 1,
      blackboard: _blackboard,
    ),
  ],
  potentials: [
    OperatorPotential(
      rank: 2,
      description: 'Deployment cost -1',
      modifiers: [OperatorAttributeModifier(attribute: 'COST', value: -1)],
    ),
  ],
  modules: [
    OperatorModule(
      uniEquipId: 'uniequip_002_amiya',
      uniEquipName: 'Module',
      uniEquipIcon: 'icon',
      uniEquipDesc: 'A story',
      typeIcon: 'ccr-x',
      unlockEvolvePhase: 'PHASE_2',
      charId: 'char_002_amiya',
      unlockLevel: 40,
      missionList: ['mission_1'],
      unlockFavors: {'1': 4800},
      unlockFavorPercents: {'1': 100},
      itemCost: {
        '1': [_cost],
      },
      isSpecialEquip: true,
      specialEquipDesc: 'Special',
      battlePhases: [
        OperatorModuleBattlePhase(
          equipLevel: 1,
          parts: [
            OperatorModuleBattlePart(
              target: 'TRAIT',
              traitCandidates: [
                OperatorTraitCandidate(
                  description: 'Improved trait',
                  elite: 2,
                  level: 1,
                  requiredPotentialRank: 1,
                  blackboard: _blackboard,
                  range: _range,
                ),
              ],
              talentCandidates: [
                OperatorTalentCandidate(
                  name: 'Talent',
                  description: 'Improved talent',
                  elite: 2,
                  level: 1,
                  requiredPotentialRank: 1,
                  blackboard: _blackboard,
                  range: _range,
                ),
              ],
            ),
          ],
          attributeBlackboard: _blackboard,
        ),
      ],
      typeName2: 'X',
      missions: [
        OperatorModuleMission(
          id: 'mission_1',
          description: 'Use the skill 5 times',
          template: 'EquipmentSkillCast',
          params: ['char_002_amiya', '5'],
          jumpStageId: 'main_01-07',
        ),
      ],
    ),
  ],
  archetypeDescription: 'Deals Arts damage',
  eliteCaps: [50, 70, 80],
  eliteExpCosts: [
    [100, 117],
  ],
  eliteUpgradeGoldCosts: [
    [30, 36],
  ],
  eliteEvolveGoldCosts: [20000, 120000],
  eliteEvolveCosts: [
    [_cost],
  ],
  allSkillLevelUpCosts: [
    OperatorUpgradeCostStage(level: 2, costs: [_cost]),
  ],
  stats: [
    OperatorStatProgression(level: 1, min: _stat, max: _stat, range: _range),
  ],
  skills: [_skill],
  tokens: [
    OperatorToken(
      skillIds: ['skchr_amiya_1'],
      detail: OperatorDetail(
        id: 'token_10000_amiya',
        name: 'Summon',
        codename: 'Summon',
        rarity: 1,
        profession: 'Token',
        branch: 'Notchar1',
        thumbnailHue: 12,
        quote: '',
        archetypeDescription: 'Blocks 2 enemies',
      ),
    ),
  ],
  facets: _facets,
  baseSkills: [
    OperatorBaseSkill(
      buffId: 'control_tra_spd[010]',
      name: 'Cooperation',
      description: 'Order efficiency <@cc.vup>+7%</>',
      roomType: 'CONTROL',
      unlockElite: 2,
      unlockLevel: 30,
      color: '#005752',
    ),
  ],
  trustBonus: OperatorTrustBonus(maxHp: 120, atk: 25, def: 15),
);
