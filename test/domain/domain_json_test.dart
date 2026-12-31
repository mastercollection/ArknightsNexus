import 'dart:convert';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/building_formula.dart';
import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/operator_facets.dart';
import 'package:arknight_nexus/domain/recruit_data.dart';
import 'package:arknight_nexus/domain/region_reference.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/domain/sync_status.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('domain JSON contracts', () {
    test('round trips item entries with camelCase fields', () {
      const item = ItemEntry(
        itemId: '30012',
        name: 'Oriron',
        description: 'Material',
        rarity: '3',
        iconId: 'MTL_SL_Orirock',
        sortId: 10,
        usage: 'Upgrade',
        obtainApproach: 'Stage',
        classifyType: 'MATERIAL',
        itemType: 'MATERIAL',
        ownedCount: 7,
        stageDropList: [
          ItemStageDrop(
            stageId: 'main_01-07',
            stageCode: '1-7',
            occPer: 'ALWAYS',
          ),
        ],
        buildingProductList: [
          ItemBuildingProduct(roomType: 'WORKSHOP', formulaId: 'formula_1'),
        ],
      );

      final json = item.toJson();
      final decoded = ItemEntry.fromJson(json);

      expect(json['itemId'], '30012');
      expect(json['stageDropList'], isA<List<Object?>>());
      expect(decoded.stageDropList.single.stageCode, '1-7');
      expect(decoded.buildingProductList.single.formulaId, 'formula_1');
    });

    test('round trips building formula bundles', () {
      const bundle = BuildingFormulaBundle(
        manufactFormulas: [
          ManufacturingFormula(
            formulaId: 'manufact_1',
            itemId: '30012',
            count: 1,
            weight: 100,
            costPoint: 60,
            formulaType: 'NORMAL',
            buffType: 'NONE',
            costs: [FormulaCost(id: 'gold', count: 100, type: 'GOLD')],
            requireRooms: [
              FormulaRoomRequirement(
                roomId: 'MANUFACTURE',
                roomLevel: 1,
                roomCount: 1,
              ),
            ],
          ),
        ],
        workshopFormulas: [
          WorkshopFormula(
            sortId: 1,
            formulaId: 'workshop_1',
            rarity: 3,
            itemId: '30013',
            count: 1,
            goldCost: 200,
            apCost: 0,
            formulaType: 'NORMAL',
            buffType: 'NONE',
            extraOutcomeRate: 0.1,
            extraOutcomeGroup: [
              FormulaExtraOutcome(weight: 1, itemId: '30012', itemCount: 1),
            ],
            costs: [FormulaCost(id: '30012', count: 2, type: 'MATERIAL')],
            requireRooms: [
              FormulaRoomRequirement(
                roomId: 'WORKSHOP',
                roomLevel: 2,
                roomCount: 1,
              ),
            ],
          ),
        ],
      );

      final decoded = BuildingFormulaBundle.fromJson(bundle.toJson());

      expect(decoded.manufactFormulas.single.costs.single.type, 'GOLD');
      expect(
        decoded.workshopFormulas.single.extraOutcomeGroup.single.itemId,
        '30012',
      );
    });

    test('round trips operator detail with nested skill and module data', () {
      final detail = OperatorDetail(
        id: 'char_002_amiya',
        name: 'Amiya',
        codename: 'Amiya',
        rarity: 5,
        profession: 'CASTER',
        branch: 'Core Caster',
        teams: const ['Rhodes Island'],
        nations: const ['Rhodes Island'],
        groups: const ['Rhodes Island'],
        baTags: const ['DPS'],
        thumbnailHue: 210,
        releaseOrder: 12,
        quote: 'Leader',
        tags: const ['Ranged'],
        traits: const [
          OperatorTrait(
            groupKey: 'trait',
            description: 'Deals Arts damage',
            elite: 0,
            level: 1,
            requiredPotentialRank: 0,
            blackboard: [OperatorBlackboardEntry(key: 'atk', value: 1.0)],
          ),
        ],
        talents: const [
          OperatorTalent(
            groupKey: 'talent',
            name: 'Absorption',
            description: 'Restores SP',
            elite: 1,
            level: 1,
            requiredPotentialRank: 0,
            blackboard: [],
          ),
        ],
        potentials: const [
          OperatorPotential(rank: 2, description: 'DP Cost -1'),
        ],
        modules: const [
          OperatorModule(
            uniEquipId: 'uniequip_002',
            uniEquipName: 'Module',
            uniEquipIcon: 'module_icon',
            typeIcon: 'X',
            unlockEvolvePhase: 'PHASE_2',
            charId: 'char_002_amiya',
            unlockLevel: 40,
            missionList: ['mission'],
            unlockFavors: {'favor': 100},
            unlockFavorPercents: {'favor': 50},
            itemCost: {
              '1': [OperatorCost(id: '30012', count: 2, type: 'MATERIAL')],
            },
            isSpecialEquip: false,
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
                        requiredPotentialRank: 0,
                        blackboard: [],
                      ),
                    ],
                    talentCandidates: [],
                  ),
                ],
                attributeBlackboard: [
                  OperatorBlackboardEntry(key: 'atk', value: 40),
                ],
              ),
            ],
          ),
        ],
        archetypeDescription: 'Core caster',
        eliteCaps: const [50, 70, 80],
        eliteExpCosts: const [
          [0, 100],
        ],
        eliteUpgradeGoldCosts: const [
          [0, 30],
        ],
        eliteEvolveGoldCosts: const [0, 20000, 120000],
        eliteEvolveCosts: const [
          [OperatorCost(id: '30012', count: 3, type: 'MATERIAL')],
        ],
        allSkillLevelUpCosts: const [
          OperatorUpgradeCostStage(
            level: 2,
            costs: [OperatorCost(id: '30012', count: 1, type: 'MATERIAL')],
          ),
        ],
        stats: const [
          OperatorStatProgression(
            level: 1,
            min: OperatorStatPoint(
              hp: 100,
              attack: 30,
              defense: 20,
              resistance: 10,
              redeployTime: 70,
              dpCost: 18,
              block: 1,
              attackInterval: 1.6,
              hpRecoveryPerSec: 0,
            ),
            max: OperatorStatPoint(
              hp: 800,
              attack: 300,
              defense: 80,
              resistance: 10,
              redeployTime: 70,
              dpCost: 18,
              block: 1,
              attackInterval: 1.6,
              hpRecoveryPerSec: 0,
            ),
            range: OperatorRange(
              id: 'range_1',
              grids: [OperatorRangeGrid(row: 0, col: 1)],
            ),
          ),
        ],
        skills: const [
          OperatorSkill(
            id: 'skchr_amiya_1',
            iconId: 'skill_icon',
            name: 'Tactical Chant',
            recoveryType: 'AUTO',
            activationType: 'MANUAL',
            description: 'ATK up',
            unlockElite: 0,
            unlockLevel: 1,
            upgradeCosts: [
              OperatorUpgradeCostStage(
                level: 2,
                costs: [OperatorCost(id: '30012', count: 1, type: 'MATERIAL')],
              ),
            ],
            levels: [
              OperatorSkillLevel(
                level: 1,
                spCost: 20,
                initialSp: 0,
                duration: 20,
                description: 'ATK +10%',
                blackboard: [
                  OperatorBlackboardEntry(
                    key: 'atk',
                    value: 0.1,
                    valueStr: '10%',
                  ),
                ],
              ),
            ],
          ),
        ],
      );

      final decoded = OperatorDetail.fromJson(detail.toJson());

      expect(decoded.id, 'char_002_amiya');
      expect(decoded.releaseOrder, 12);
      expect(
        decoded.skills.single.levels.single.blackboard.single.valueStr,
        '10%',
      );
      expect(
        decoded.modules.single.battlePhases.single.parts.single.traitCandidates
            .single.description,
        'Improved trait',
      );

      // With other modules it is otherwise the same.
      Object? wire(Object? json) => jsonDecode(jsonEncode(json));
      expect(wire(detail.copyWith().toJson()), wire(detail.toJson()));
      expect(
        wire(detail.copyWith(modules: const []).toJson()),
        {...wire(detail.toJson())! as Map, 'modules': <Object?>[]},
      );
    });

    test('round trips snapshots, statuses, and sync results', () {
      final snapshot = RegionSnapshot(
        schemaVersionValue: RegionSnapshot.schemaVersion,
        region: RegionCode.kr,
        sourceRevision: 'etag',
        sourceVersion: const DataVersion(versionControl: '68.2.0'),
        fetchedAt: DateTime.utc(2026, 5, 17),
        stageCodeMap: const {'main_01-07': '1-7'},
        terms: const {'atk': 'Attack'},
        items: const [],
        buildingFormulas: const BuildingFormulaBundle(),
        operators: const [],
      );
      final summary = RegionSummarySnapshot(
        schemaVersionValue: RegionSnapshot.schemaVersion,
        region: RegionCode.kr,
        sourceRevision: 'etag',
        sourceVersion: const DataVersion(versionControl: '68.2.0'),
        fetchedAt: DateTime.utc(2026, 5, 17),
        operators: const [
          OperatorSummary(
            id: 'char_002_amiya',
            name: 'Amiya',
            rarity: 5,
            profession: 'CASTER',
            branch: 'Core Caster',
            teams: ['Rhodes Island'],
            nations: ['Rhodes Island'],
            groups: ['Rhodes Island'],
            baTags: ['DPS'],
            thumbnailHue: 210,
            releaseOrder: 7,
          ),
        ],
      );
      const status = RegionSyncStatus(
        region: RegionCode.kr,
        sourceRevision: 'etag',
        sourceVersion: '68.2.0',
        fetchedAt: null,
        operatorCount: 1,
        isReady: true,
      );
      const result = SyncResult(
        region: RegionCode.kr,
        sourceRevision: 'etag',
        sourceVersion: '68.2.0',
        updatedAt: '2026-05-17T00:00:00.000Z',
        operatorCount: 1,
        status: 'success',
      );

      final snapshotJson =
          jsonDecode(jsonEncode(snapshot.toJson())) as Map<String, Object?>;
      final summaryJson =
          jsonDecode(jsonEncode(summary.toJson())) as Map<String, Object?>;

      expect(
        RegionSnapshot.fromJson(snapshotJson).stageCodeMap['main_01-07'],
        '1-7',
      );
      expect(
        RegionSummarySnapshot.fromJson(summaryJson).operators.single.name,
        'Amiya',
      );
      expect(
        RegionSummarySnapshot.fromJson(summaryJson)
            .operators
            .single
            .releaseOrder,
        7,
      );
      expect(RegionSyncStatus.fromJson(status.toJson()).isReady, isTrue);
      expect(SyncResult.fromJson(result.toJson()).status, 'success');
    });

    test('reads a missing release order as 0 (not in the handbook)', () {
      final json = const OperatorSummary(
        id: 'char_002_amiya',
        name: 'Amiya',
        rarity: 5,
        profession: 'CASTER',
        branch: 'Core Caster',
        thumbnailHue: 210,
        releaseOrder: 3,
      ).toJson()
        ..remove('releaseOrder');
      expect(OperatorSummary.fromJson(json).releaseOrder, 0);
    });

    test('round trips the unreleased source and defaults it to null', () {
      const summary = OperatorSummary(
        id: 'char_900_new',
        name: 'New',
        rarity: 6,
        profession: 'CASTER',
        branch: 'Core Caster',
        thumbnailHue: 210,
        unreleasedSource: 'cn',
      );
      expect(OperatorSummary.fromJson(summary.toJson()).unreleasedSource, 'cn');
      expect(OperatorSummary.fromJson(summary.toJson()).isUnreleased, isTrue);
      final native = summary.toJson()..remove('unreleasedSource');
      expect(OperatorSummary.fromJson(native).unreleasedSource, isNull);

      const detail = OperatorDetail(
        id: 'char_900_new',
        name: 'New',
        codename: 'New',
        rarity: 6,
        profession: 'CASTER',
        branch: 'Core Caster',
        thumbnailHue: 210,
        releaseOrder: 5,
        quote: '',
        archetypeDescription: '',
      );
      expect(detail.toJson().containsKey('unreleasedSource'), isFalse);
      final borrowed = detail.asUnreleased('en');
      expect(borrowed.releaseOrder, 5);
      expect(OperatorDetail.fromJson(borrowed.toJson()).unreleasedSource, 'en');

      const item = ItemEntry(
        itemId: '39001',
        name: 'Stone',
        description: '',
        rarity: 'TIER_3',
        iconId: 'stone',
        sortId: 1,
        usage: '',
        obtainApproach: '',
        classifyType: 'MATERIAL',
        itemType: 'MATERIAL',
        stageDropList: [ItemStageDrop(stageId: 's', occPer: 'ALWAYS')],
      );
      expect(ItemEntry.fromJson(item.toJson()).unreleasedSource, isNull);
      final borrowedItem = ItemEntry.fromJson(item.asUnreleased('cn').toJson());
      expect(borrowedItem.unreleasedSource, 'cn');
      expect(borrowedItem.stageDropList, isEmpty);
      expect(borrowedItem.copyWith(ownedCount: 3).unreleasedSource, 'cn');
    });

    test('reads a snapshot without unreleased source versions as empty', () {
      final json = RegionSnapshot(
        schemaVersionValue: RegionSnapshot.schemaVersion,
        region: RegionCode.kr,
        sourceRevision: 'etag',
        sourceVersion: const DataVersion(versionControl: '68.2.0'),
        fetchedAt: DateTime.utc(2026, 5, 17),
        unreleasedSourceVersions: const {'en': '1', 'cn': '2'},
      ).toJson();
      expect(
        RegionSnapshot.fromJson(
          jsonDecode(jsonEncode(json)) as Map<String, Object?>,
        ).unreleasedSourceVersions,
        {'en': '1', 'cn': '2'},
      );
      json.remove('unreleasedSourceVersions');
      expect(RegionSnapshot.fromJson(json).unreleasedSourceVersions, isEmpty);
    });

    test('round trips operator summons in a snapshot of schema 5', () {
      const token = OperatorToken(
        skillIds: ['skchr_ling_2'],
        detail: OperatorDetail(
          id: 'token_10020_ling_soul2',
          name: 'Soul',
          codename: 'Soul',
          rarity: 1,
          profession: 'Token',
          branch: 'Notchar1',
          thumbnailHue: 12,
          quote: '',
          archetypeDescription: 'Blocks 2 enemies',
          eliteCaps: [50, 80, 90],
        ),
      );
      final snapshot = RegionSnapshot(
        schemaVersionValue: RegionSnapshot.schemaVersion,
        region: RegionCode.kr,
        sourceRevision: 'etag',
        sourceVersion: const DataVersion(versionControl: '68.2.0'),
        fetchedAt: DateTime.utc(2026, 5, 17),
        operators: const [
          OperatorDetail(
            id: 'char_2023_ling',
            name: 'Ling',
            codename: 'Ling',
            rarity: 6,
            profession: 'Caster',
            branch: 'Summoner',
            thumbnailHue: 1,
            quote: '',
            archetypeDescription: '',
            tokens: [token],
          ),
        ],
      );
      expect(RegionSnapshot.schemaVersion, 11);
      final json =
          jsonDecode(jsonEncode(snapshot.toJson())) as Map<String, Object?>;
      final decoded = RegionSnapshot.fromJson(json).operators.single.tokens;
      expect(decoded.single.skillIds, ['skchr_ling_2']);
      expect(decoded.single.forAllSkills, isFalse);
      expect(decoded.single.detail.toJson(), token.detail.toJson());

      // A cached schema 4 snapshot has no summons: it is not read, so the
      // region syncs again.
      expect(
        () => RegionSnapshot.fromJson({...json, 'schemaVersion': 4}),
        throwsA(isA<CacheFailure>()),
      );
    });
  });

  // Every field below is set to something other than its default, so a
  // field `toJson` or `fromJson` forgets shows as a difference.
  group('schema 10 and 11 additions', () {
    Object? wire(Object? json) => jsonDecode(jsonEncode(json));
    Map<String, Object?> wireMap(Map<String, Object?> json) =>
        wire(json)! as Map<String, Object?>;

    const facets = OperatorFacets(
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

    test('operator facets round trip, and default when absent', () {
      final json = facets.toJson();
      expect(json, hasLength(18));
      expect(OperatorFacets.fromJson(wire(json)).toJson(), json);

      expect(const OperatorFacets().toJson(), isEmpty);
      for (final broken in [null, 3, 'x', const <Object?>[]]) {
        expect(OperatorFacets.fromJson(broken).toJson(), isEmpty);
      }
      // A value of the wrong type is its default, not an error.
      expect(
        OperatorFacets.fromJson(const {
          'position': 3,
          'moduleTypes': 'X',
          'maxHp': '12',
          'recruitable': 'yes',
          'nationId': 4,
        }).toJson(),
        isEmpty,
      );
      expect(
        facets.withRecruitable(false).toJson(),
        {
          ...json,
        }..remove('recruitable'),
      );
      expect(facets.withRecruitable(true).toJson(), json);
    });

    test('operator summaries carry codename, tags and facets', () {
      const summary = OperatorSummary(
        id: 'char_002_amiya',
        name: 'Amiya',
        rarity: 5,
        profession: 'Caster',
        branch: 'Core Caster',
        thumbnailHue: 210,
        codename: 'Amiya-RI',
        tags: ['DPS'],
        facets: facets,
      );
      final json = wireMap(summary.toJson());
      expect(json['codename'], 'Amiya-RI');
      expect(json['tags'], ['DPS']);
      expect(json['facets'], facets.toJson());
      expect(OperatorSummary.fromJson(json).toJson(), summary.toJson());

      // A schema 9 summary has none of the keys.
      final old = wireMap(summary.toJson())
        ..remove('codename')
        ..remove('tags')
        ..remove('facets');
      final decoded = OperatorSummary.fromJson(old);
      expect(decoded.codename, '');
      expect(decoded.tags, isEmpty);
      expect(decoded.facets.toJson(), isEmpty);
      expect(decoded.toJson(), old);
    });

    test('operator details carry facets, base skills and the trust bonus', () {
      const baseSkill = OperatorBaseSkill(
        buffId: 'control_tra_spd[010]',
        name: 'Cooperation',
        description: 'Order efficiency <@cc.vup>+7%</>',
        roomType: 'CONTROL',
        unlockElite: 2,
        unlockLevel: 30,
        color: '#005752',
      );
      const trust = OperatorTrustBonus(maxHp: 120, atk: 25, def: 15);
      const detail = OperatorDetail(
        id: 'char_002_amiya',
        name: 'Amiya',
        codename: 'Amiya',
        rarity: 5,
        profession: 'Caster',
        branch: 'Core Caster',
        thumbnailHue: 210,
        quote: '',
        archetypeDescription: '',
        facets: facets,
        baseSkills: [baseSkill],
        trustBonus: trust,
      );
      expect(baseSkill.toJson(), hasLength(7));
      expect(
        OperatorBaseSkill.fromJson(wire(baseSkill.toJson())).toJson(),
        baseSkill.toJson(),
      );
      expect(trust.toJson(), {'maxHp': 120, 'atk': 25, 'def': 15});
      expect(
        OperatorTrustBonus.fromJson(wire(trust.toJson())).toJson(),
        trust.toJson(),
      );

      final json = wireMap(detail.toJson());
      expect(json['facets'], facets.toJson());
      expect(json['baseSkills'], [baseSkill.toJson()]);
      expect(json['trustBonus'], trust.toJson());
      expect(OperatorDetail.fromJson(json).toJson(), detail.toJson());

      final old = wireMap(detail.toJson())
        ..remove('facets')
        ..remove('baseSkills')
        ..remove('trustBonus');
      final decoded = OperatorDetail.fromJson(old);
      expect(decoded.facets.toJson(), isEmpty);
      expect(decoded.baseSkills, isEmpty);
      expect(decoded.trustBonus, isNull);
      expect(decoded.toJson(), old);

      // The defaults of a base skill that only has its required keys.
      final bare =
          OperatorBaseSkill.fromJson(const {'buffId': 'b', 'name': 'n'});
      expect(bare.unlockElite, 0);
      expect(bare.unlockLevel, 1);
      expect(bare.toJson(), {'buffId': 'b', 'name': 'n'});
    });

    test('skill levels carry the raw duration and the charges', () {
      const level = OperatorSkillLevel(
        level: 10,
        spCost: 30,
        initialSp: 15,
        duration: 0,
        description: 'Fires 8 shells',
        durationType: 'AMMO',
        rawDuration: -1,
        maxCharges: 3,
      );
      final json = wireMap(level.toJson());
      expect(json['durationType'], 'AMMO');
      expect(json['rawDuration'], -1);
      expect(json['maxCharges'], 3);
      expect(OperatorSkillLevel.fromJson(json).toJson(), level.toJson());

      final old = wireMap(level.toJson())
        ..remove('durationType')
        ..remove('rawDuration')
        ..remove('maxCharges');
      final decoded = OperatorSkillLevel.fromJson(old);
      expect(decoded.durationType, '');
      expect(decoded.rawDuration, 0);
      expect(decoded.maxCharges, 1);
      expect(decoded.toJson(), old);
    });

    test('potentials carry their modifiers', () {
      const potential = OperatorPotential(
        rank: 2,
        description: 'Deployment cost -1',
        modifiers: [OperatorAttributeModifier(attribute: 'COST', value: -1)],
      );
      final json = wireMap(potential.toJson());
      expect(json['modifiers'], [
        {'attribute': 'COST', 'value': -1.0},
      ]);
      expect(OperatorPotential.fromJson(json).toJson(), potential.toJson());

      final old = wireMap(potential.toJson())..remove('modifiers');
      expect(OperatorPotential.fromJson(old).modifiers, isEmpty);
      expect(OperatorPotential.fromJson(old).toJson(), old);
    });

    test('modules carry their type and missions, never the story', () {
      const mission = OperatorModuleMission(
        id: 'uniequip_002_amiya_1',
        description: 'Use the skill 5 times',
        template: 'EquipmentSkillCast',
        params: ['char_002_amiya', '5'],
        jumpStageId: 'main_01-07',
      );
      const module = OperatorModule(
        uniEquipId: 'uniequip_002_amiya',
        uniEquipName: 'Module',
        uniEquipIcon: 'icon',
        typeIcon: 'ccr-x',
        unlockEvolvePhase: 'PHASE_2',
        charId: 'char_002_amiya',
        unlockLevel: 40,
        missionList: ['uniequip_002_amiya_1'],
        isSpecialEquip: false,
        typeName2: 'X',
        missions: [mission],
      );
      expect(mission.toJson(), hasLength(5));
      expect(
        OperatorModuleMission.fromJson(wire(mission.toJson())).toJson(),
        mission.toJson(),
      );
      expect(
        OperatorModuleMission.fromJson(const {'id': 'm'}).toJson(),
        {'id': 'm'},
      );

      final json = wireMap(module.toJson());
      expect(json['typeName2'], 'X');
      expect(json['missions'], [mission.toJson()]);
      expect(json['missionList'], ['uniequip_002_amiya_1']);
      final decoded = OperatorModule.fromJson(json);
      expect(decoded.toJson(), module.toJson());

      // A schema 9 module: a story, which is ignored, and neither new key.
      final old = wireMap(module.toJson())
        ..remove('typeName2')
        ..remove('missions')
        ..['uniEquipDesc'] = 'A long story';
      final oldDecoded = OperatorModule.fromJson(old);
      expect(oldDecoded.typeName2, '');
      expect(oldDecoded.missions, isEmpty);
      expect(oldDecoded.toJson(), old..remove('uniEquipDesc'));
    });

    test('modules carry their form, release time and attack range', () {
      const module = OperatorModule(
        uniEquipId: 'uniequip_002_amiya2',
        uniEquipName: 'Module',
        uniEquipIcon: 'icon',
        typeIcon: 'swo-x',
        unlockEvolvePhase: 'PHASE_2',
        charId: 'char_002_amiya',
        unlockLevel: 60,
        isSpecialEquip: false,
        tmplId: 'char_1001_amiya2',
        releaseTime: 1667980800,
        attackRange: OperatorRange(
          id: '3-18',
          grids: [OperatorRangeGrid(row: 0, col: 1)],
        ),
      );
      final json = wireMap(module.toJson());
      expect(json['tmplId'], 'char_1001_amiya2');
      expect(json['releaseTime'], 1667980800);
      expect(json['attackRange'], {
        'id': '3-18',
        'grids': [
          {'row': 0, 'col': 1},
        ],
      });
      expect(OperatorModule.fromJson(json).toJson(), module.toJson());

      // None of the three is written when it says nothing.
      final bare = wireMap(module.toJson())
        ..remove('tmplId')
        ..remove('releaseTime')
        ..remove('attackRange');
      final decoded = OperatorModule.fromJson(bare);
      expect(decoded.tmplId, '');
      expect(decoded.releaseTime, isNull);
      expect(decoded.attackRange, isNull);
      expect(decoded.toJson(), bare);
    });

    test('modules and operators say what comes from a region ahead', () {
      const module = OperatorModule(
        uniEquipId: 'uniequip_002_chen',
        uniEquipName: 'Module',
        uniEquipIcon: 'icon',
        typeIcon: 'type',
        unlockEvolvePhase: 'PHASE_2',
        charId: 'char_010_chen',
        unlockLevel: 60,
        missionList: ['uniequip_002_chen_1'],
        isSpecialEquip: false,
        typeName2: 'X',
        tmplId: 'char_010_chen',
        releaseTime: 1700000000,
        attackRange: OperatorRange(id: 'x-1', grids: []),
      );
      final json = module.toJson();
      expect(json.containsKey('unreleasedSource'), isFalse);
      expect(OperatorModule.fromJson(json).unreleasedSource, isNull);

      // Marked, and otherwise the same module.
      final ahead = module.asUnreleased('cn');
      expect(
        wire(ahead.toJson()),
        {...wireMap(json), 'unreleasedSource': 'cn'},
      );
      expect(
        OperatorModule.fromJson(wireMap(ahead.toJson())).unreleasedSource,
        'cn',
      );
    });

    test('items carry what a battle record gives', () {
      const item = ItemEntry(
        itemId: '2004',
        name: 'Strategic Battle Record',
        description: '',
        rarity: 'TIER_5',
        iconId: 'sprite_exp_card_t4',
        sortId: 1,
        usage: '',
        obtainApproach: '',
        classifyType: 'NORMAL',
        itemType: 'CARD_EXP',
        expValue: 2000,
      );
      final json = wireMap(item.toJson());
      expect(json['expValue'], 2000);
      expect(ItemEntry.fromJson(json).toJson(), item.toJson());

      final old = wireMap(item.toJson())..remove('expValue');
      expect(ItemEntry.fromJson(old).expValue, 0);
      expect(ItemEntry.fromJson(old).toJson(), old);
    });

    test('stage summaries carry rewards and their other difficulties', () {
      const stage = StageSummary(
        stageId: 'main_15-02',
        code: '15-2',
        name: 'Stage',
        zoneId: 'main_15',
        stageType: 'MAIN',
        difficulty: 'NORMAL',
        diffGroup: 'NORMAL',
        apCost: 21,
        expGain: 210,
        goldGain: 210,
        hardStageId: 'main_15-02#f#',
        sixStarStageId: 'main_15-02#s',
        sixStarRules: ['Enemies move faster', 'Costs rise'],
      );
      final json = wireMap(stage.toJson());
      expect(json['expGain'], 210);
      expect(json['goldGain'], 210);
      expect(json['hardStageId'], 'main_15-02#f#');
      expect(json['sixStarStageId'], 'main_15-02#s');
      expect(json['sixStarRules'], ['Enemies move faster', 'Costs rise']);
      expect(StageSummary.fromJson(json).toJson(), stage.toJson());

      final old = wireMap(stage.toJson())
        ..remove('expGain')
        ..remove('goldGain')
        ..remove('hardStageId')
        ..remove('sixStarStageId')
        ..remove('sixStarRules');
      final decoded = StageSummary.fromJson(old);
      expect(decoded.expGain, 0);
      expect(decoded.goldGain, 0);
      expect(decoded.hardStageId, isNull);
      expect(decoded.sixStarStageId, isNull);
      expect(decoded.sixStarRules, isEmpty);
      expect(decoded.toJson(), old);
    });

    test('enemies carry the archive fields, tags and skill points', () {
      const sp = EnemySp(type: 'INCREASE_WITH_TIME', max: 20, initial: 5);
      const stats = EnemyStats(
        maxHp: 1000,
        atk: 100,
        def: 50,
        magicResistance: 10,
        moveSpeed: 1,
        attackSpeed: 100,
        baseAttackTime: 2,
        blockCnt: 1,
        massLevel: 1,
        rangeRadius: 0,
        lifePointReduce: 1,
        hpRecoveryPerSec: 0,
        applyWay: 'MELEE',
        motion: 'WALK',
        enemyTags: ['drone', 'machine'],
        sp: sp,
        definedAttributes: ['maxHp', 'atk', 'applyWay'],
      );
      const line = EnemyAbilityLine(text: 'First form', format: 'TITLE');
      const enemy = EnemyEntry(
        enemyId: 'enemy_1007_slime_2',
        name: 'Slug',
        levelType: 'NORMAL',
        levels: {0: stats},
        sortId: 2,
        hideInHandbook: true,
        invisibleDetail: true,
        abilityLines: [line],
        linkEnemies: ['enemy_1007_slime'],
        notCounted: true,
      );
      expect(sp.toJson(), {
        'type': 'INCREASE_WITH_TIME',
        'max': 20,
        'initial': 5,
      });
      expect(EnemySp.fromJson(wire(sp.toJson())).toJson(), sp.toJson());
      expect(line.toJson(), {'text': 'First form', 'format': 'TITLE'});
      expect(
        EnemyAbilityLine.fromJson(wire(line.toJson())).toJson(),
        line.toJson(),
      );
      // The usual format is not written.
      expect(
        const EnemyAbilityLine(text: 'Explodes').toJson(),
        {'text': 'Explodes'},
      );
      expect(
        EnemyAbilityLine.fromJson(const {'text': 'Explodes'}).format,
        'NORMAL',
      );

      final statsJson = wireMap(stats.toJson());
      expect(statsJson['enemyTags'], ['drone', 'machine']);
      expect(statsJson['sp'], sp.toJson());
      expect(statsJson['definedAttributes'], ['maxHp', 'atk', 'applyWay']);
      expect(EnemyStats.fromJson(statsJson).toJson(), stats.toJson());
      final oldStats = wireMap(stats.toJson())
        ..remove('enemyTags')
        ..remove('sp')
        ..remove('definedAttributes');
      final decodedStats = EnemyStats.fromJson(oldStats);
      expect(decodedStats.enemyTags, isEmpty);
      expect(decodedStats.sp, isNull);
      expect(decodedStats.definedAttributes, isEmpty);
      expect(decodedStats.toJson(), oldStats);

      final json = wireMap(enemy.toJson());
      expect(json['sortId'], 2);
      expect(json['hideInHandbook'], isTrue);
      expect(json['invisibleDetail'], isTrue);
      expect(json['abilityLines'], [line.toJson()]);
      expect(json['linkEnemies'], ['enemy_1007_slime']);
      expect(EnemyEntry.fromJson(json).toJson(), enemy.toJson());
      final old = wireMap(enemy.toJson())
        ..remove('sortId')
        ..remove('hideInHandbook')
        ..remove('invisibleDetail')
        ..remove('abilityLines')
        ..remove('linkEnemies')
        ..remove('notCounted');
      final decoded = EnemyEntry.fromJson(old);
      expect(decoded.sortId, 0);
      expect(decoded.hideInHandbook, isFalse);
      expect(decoded.invisibleDetail, isFalse);
      expect(decoded.abilityLines, isEmpty);
      expect(decoded.linkEnemies, isEmpty);
      expect(decoded.notCounted, isFalse);
      expect(decoded.toJson(), old);
    });

    const recruit = RecruitData(
      tags: [RecruitTag(id: 11, name: 'Top Operator', group: 2)],
      pool: [
        RecruitPoolEntry(
          operatorId: 'char_103_angel',
          rarity: 6,
          tagIds: [2, 10, 11],
        ),
      ],
      bands: [
        RecruitBand(
          minMinutes: 460,
          maxMinutes: 540,
          minRarity: 3,
          maxRarity: 5,
        ),
      ],
      specialTagRarities: {
        11: [6],
        14: [5],
      },
      problem: '1 pool name matches no operator: Nobody',
    );
    const reference = RegionReference(
      powers: {'rhodes': PowerInfo(name: 'Rhodes Island', level: 1, order: 3)},
      subProfessions: {
        'corecaster':
            SubProfessionInfo(name: 'Core Caster', damageKind: 'MAGICAL'),
      },
      rooms: {'CONTROL': 'Control Center'},
      races: {'drone': 'Drone'},
      enemyGrades: [
        EnemyGradeRow(
          grade: 'S+',
          ranges: {'maxHP': EnemyGradeRange(min: 50000, max: -1)},
        ),
      ],
      tiles: {
        'tile_bigforce': TileInfo(
          name: 'Specialist Tactical Point',
          description: 'Increases the force of shifts',
          isFunctional: true,
        ),
      },
      traps: {'trap_001_crate': 'Roadblock'},
      trapDescriptions: {'trap_001_crate': 'Blocks ground units'},
      zoneOpenDays: {
        'weekly_1': [1, 4, 5, 7],
      },
      forcedOpen: [
        ForcedOpenPeriod(
          id: '1',
          startTime: 1577818800,
          endTime: 1579287599,
          zoneIds: ['weekly_1'],
        ),
      ],
    );

    test('the recruitment block round trips', () {
      final json = recruit.toJson();
      expect(json.keys, [
        'tags',
        'pool',
        'bands',
        'specialTagRarities',
        'problem',
      ]);
      // JSON object keys are strings.
      expect(json['specialTagRarities'], {
        '11': [6],
        '14': [5],
      });
      final decoded = RecruitData.fromJson(wire(json));
      expect(decoded.toJson(), json);
      expect(decoded.specialTagRarities[11], [6]);
      expect(decoded.pool.single.tagIds, [2, 10, 11]);
      expect(decoded.tags.single.group, 2);
      expect(decoded.bands.single.maxMinutes, 540);
      expect(decoded.isUsable, isTrue);

      expect(const RecruitData().toJson(), isEmpty);
      expect(const RecruitData().isUsable, isFalse);
      for (final broken in [null, 3, 'x', const <Object?>[]]) {
        expect(RecruitData.fromJson(broken).toJson(), isEmpty);
      }
      expect(
        RecruitData.fromJson(const {
          'tags': 'x',
          'pool': 3,
          'bands': <String, Object?>{},
          'specialTagRarities': <Object?>[],
          'problem': 4,
        }).toJson(),
        isEmpty,
      );
    });

    test('operators can be added to the recruitment pool', () {
      final entry = recruit.pool.first;
      final added = recruit.withAdded([
        // The pool has it already: it stays as it is.
        RecruitPoolEntry(
          operatorId: entry.operatorId,
          rarity: 1,
        ),
        const RecruitPoolEntry(operatorId: 'new', rarity: 4),
        const RecruitPoolEntry(operatorId: 'new', rarity: 5),
      ]);
      expect(
        [
          for (final entry in added.pool) (entry.operatorId, entry.rarity),
        ],
        [
          for (final entry in recruit.pool) (entry.operatorId, entry.rarity),
          ('new', 4),
        ],
      );
      expect(
        {...wireMap(added.toJson())}..remove('pool'),
        {...wireMap(recruit.toJson())}..remove('pool'),
      );
      expect(recruit.withAdded(const []).toJson(), recruit.toJson());
    });

    test('the reference block round trips', () {
      final json = reference.toJson();
      expect(json.keys, [
        'powers',
        'subProfessions',
        'rooms',
        'races',
        'enemyGrades',
        'tiles',
        'traps',
        'trapDescriptions',
        'zoneOpenDays',
        'forcedOpen',
      ]);
      final decoded = RegionReference.fromJson(wire(json));
      expect(decoded.toJson(), json);
      expect(decoded.powers['rhodes']!.level, 1);
      expect(decoded.powers['rhodes']!.order, 3);
      expect(decoded.subProfessions['corecaster']!.damageKind, 'MAGICAL');
      expect(decoded.enemyGrades.single.ranges['maxHP']!.max, -1);
      expect(decoded.tiles['tile_bigforce']!.isFunctional, isTrue);
      expect(decoded.zoneOpenDays['weekly_1'], [1, 4, 5, 7]);
      expect(decoded.forcedOpen.single.zoneIds, ['weekly_1']);

      expect(const RegionReference().toJson(), isEmpty);
      for (final broken in [null, 3, 'x', const <Object?>[]]) {
        expect(RegionReference.fromJson(broken).toJson(), isEmpty);
      }
      expect(
        RegionReference.fromJson(const {
          'powers': <Object?>[],
          'rooms': 'x',
          'enemyGrades': <String, Object?>{},
          'zoneOpenDays': 3,
          'forcedOpen': 'x',
        }).toJson(),
        isEmpty,
      );
    });

    test('snapshots carry both blocks, and read without them', () {
      final snapshot = RegionSnapshot(
        schemaVersionValue: RegionSnapshot.schemaVersion,
        region: RegionCode.kr,
        sourceRevision: 'etag',
        sourceVersion: const DataVersion(versionControl: '68.2.0'),
        fetchedAt: DateTime.utc(2026, 5, 17),
        recruit: recruit,
        reference: reference,
      );
      final json = wireMap(snapshot.toJson());
      expect(json['recruit'], wire(recruit.toJson()));
      expect(json['reference'], wire(reference.toJson()));
      final decoded = RegionSnapshot.fromJson(json);
      expect(decoded.recruit.toJson(), recruit.toJson());
      expect(decoded.reference.toJson(), reference.toJson());

      // Empty blocks are not written, and a snapshot without the keys reads
      // as empty blocks.
      final bare = wireMap(
        RegionSnapshot(
          schemaVersionValue: RegionSnapshot.schemaVersion,
          region: RegionCode.kr,
          sourceRevision: 'etag',
          sourceVersion: const DataVersion(versionControl: '68.2.0'),
          fetchedAt: DateTime.utc(2026, 5, 17),
        ).toJson(),
      );
      expect(bare.containsKey('recruit'), isFalse);
      expect(bare.containsKey('reference'), isFalse);
      expect(RegionSnapshot.fromJson(bare).recruit.toJson(), isEmpty);
      expect(RegionSnapshot.fromJson(bare).reference.toJson(), isEmpty);

      // A schema 9 cache is rejected, so the region syncs again.
      expect(
        () => RegionSnapshot.fromJson({...json, 'schemaVersion': 9}),
        throwsA(isA<CacheFailure>()),
      );
    });
  });
}
