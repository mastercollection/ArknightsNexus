import 'package:arknight_nexus/domain/building_formula.dart';
import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/services/plan_cost_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/plan/plan_fixture.dart';

void main() {
  group('DartPlanCostService', () {
    const service = DartPlanCostService();

    test('creates a default plan from operator skill and module data', () {
      final detail = _operatorDetail();

      final plan = service.createDefaultPlanOperator(detail);

      expect(plan.operatorId, 'char_001_test');
      expect(plan.current.elite, 0);
      expect(plan.current.level, 1);
      expect(plan.current.skillLevels, [1, 1, 1]);
      expect(plan.target.elite, 2);
      expect(plan.target.level, 90);
      expect(plan.target.skillLevels, [1, 1, 1]);
      expect(plan.target.modules.single.targetStage, 3);
    });

    test('calculates level, promotion, skill, module, exp, and lmd costs', () {
      final detail = _operatorDetail();
      const plan = UserPlanOperator(
        operatorId: 'char_001_test',
        current: UserPlanOperatorState(
          elite: 0,
          level: 1,
          skillLevels: [1],
          modules: [
            UserPlanModule(
              moduleId: 'uniequip_001_test',
              currentStage: 0,
              targetStage: 0,
            ),
          ],
        ),
        target: UserPlanOperatorState(
          elite: 1,
          level: 2,
          skillLevels: [8],
          modules: [
            UserPlanModule(
              moduleId: 'uniequip_001_test',
              currentStage: 0,
              targetStage: 2,
            ),
          ],
        ),
      );

      final result = service.calculatePlanCostsWithItems(
        detail,
        plan,
        _itemsById,
      );
      final materials = {
        for (final material in result.materials) material.id: material,
      };

      expect(result.valid, isTrue);
      expect(result.exp, 600);
      expect(result.errors, isEmpty);
      expect(materials['4001']?.name, 'LMD');
      expect(materials['4001']?.count, 560);
      expect(materials['mat_evolve']?.count, 2);
      expect(materials['mat_skill']?.count, 8);
      expect(materials['mat_mastery']?.count, 8);
      expect(materials['mat_module']?.count, 3);
    });

    test('returns validation errors for reversed ranges', () {
      final result = service.calculatePlanCostsWithItems(
        _operatorDetail(),
        const UserPlanOperator(
          operatorId: 'char_001_test',
          current: UserPlanOperatorState(
            elite: 1,
            level: 20,
            skillLevels: [9],
            modules: [
              UserPlanModule(
                moduleId: 'uniequip_001_test',
                currentStage: 2,
                targetStage: 0,
              ),
            ],
          ),
          target: UserPlanOperatorState(
            elite: 0,
            level: 10,
            skillLevels: [7],
            modules: [
              UserPlanModule(
                moduleId: 'uniequip_001_test',
                currentStage: 2,
                targetStage: 1,
              ),
            ],
          ),
        ),
        const {},
      );

      expect(result.valid, isFalse);
      expect(result.materials, isEmpty);
      expect(result.errors, contains('Test Operator: 초기 육성 단계가 목표보다 높습니다.'));
      expect(result.errors, contains('Test Operator: 스킬 1의 초기 레벨이 목표보다 높습니다.'));
      expect(result.errors, contains('Test Operator: 모듈 단계 설정이 올바르지 않습니다.'));
    });

    test('aggregates operator costs and estimates farming runs', () {
      final detail = _operatorDetail();
      final plan = service.resolvePlanOperator(
        detail,
        const UserPlanOperator(
          operatorId: 'char_001_test',
          current: UserPlanOperatorState(elite: 0, level: 1),
          target: UserPlanOperatorState(elite: 0, level: 3),
        ),
      );

      final aggregate = service.aggregatePlanCostsWithItems(
        [
          PlanCostEntry(detail: detail, plan: plan),
          PlanCostEntry(detail: detail, plan: plan),
        ],
        _itemsById,
      );
      final farming = service.estimatePlanFarming(aggregate);

      expect(aggregate.valid, isTrue);
      expect(aggregate.operatorCount, 2);
      expect(aggregate.exp, 600);
      expect(
        aggregate.materials.singleWhere((entry) => entry.id == '4001').count,
        60,
      );
      expect(farming.expStage.code, 'LS-6');
      expect(farming.expStage.runs, 1);
      expect(farming.lmdStage.code, 'CE-6');
      expect(farming.lmdStage.runs, 1);
      expect(farming.totalSanity, 72);
    });

    test('expands crafting recipes into lower-tier materials and lmd', () {
      final expanded = service.expandPlanMaterials(
        const [
          PlanMaterialTotal(
            id: 'mat_t4',
            name: 'T4 Material',
            rarity: '4',
            count: 3,
          ),
        ],
        const BuildingFormulaBundle(
          workshopFormulas: [
            WorkshopFormula(
              sortId: 1,
              formulaId: 'workshop_t4',
              rarity: 4,
              itemId: 'mat_t4',
              count: 2,
              goldCost: 100,
              apCost: 0,
              formulaType: 'F_EVOLVE',
              buffType: 'NONE',
              extraOutcomeRate: 0,
              costs: [
                FormulaCost(id: 'mat_t3', count: 2, type: 'MATERIAL'),
              ],
            ),
          ],
          manufactFormulas: [
            ManufacturingFormula(
              formulaId: 'manufact_t3',
              itemId: 'mat_t3',
              count: 1,
              weight: 1,
              costPoint: 0,
              formulaType: 'F_ASC',
              buffType: 'NONE',
              costs: [
                FormulaCost(id: 'mat_t2', count: 3, type: 'MATERIAL'),
              ],
            ),
          ],
        ),
        _itemsById,
      );
      final materials = {
        for (final material in expanded) material.id: material,
      };

      expect(materials['mat_t2']?.count, 12);
      expect(materials['4001']?.count, 200);
      expect(materials.containsKey('mat_t4'), isFalse);
      expect(materials.containsKey('mat_t3'), isFalse);
    });
  });

  group('skill levels (KR costs)', () {
    const service = DartPlanCostService();
    final fixture = PlanKrFixture.load();
    final exusiai = fixture.operator(PlanKrFixture.exusiai);
    final windscoot = fixture.operator(PlanKrFixture.windscoot);
    final popukar = fixture.operator(PlanKrFixture.popukar);
    final twelveF = fixture.operator(PlanKrFixture.twelveF);

    Map<String, double> costs(
      OperatorDetail detail, {
      required List<int> from,
      required List<int> to,
    }) {
      // Modules stay where they are: only the skills cost something.
      final modules = [
        for (final module in detail.modules)
          UserPlanModule(
            moduleId: module.uniEquipId,
            currentStage: 0,
            targetStage: 0,
          ),
      ];
      final result = service.calculatePlanCostsWithItems(
        detail,
        UserPlanOperator(
          operatorId: detail.id,
          current: UserPlanOperatorState(
            elite: 0,
            level: 1,
            skillLevels: from,
            modules: modules,
          ),
          target: UserPlanOperatorState(
            elite: 0,
            level: 1,
            skillLevels: to,
            modules: modules,
          ),
        ),
        fixture.itemsById,
      );
      expect(result.errors, isEmpty);
      return {
        for (final material in result.materials) material.id: material.count,
      };
    }

    test('levels 2-7 are paid once, however many skills the operator has', () {
      // allSkillLvlup of Exusiai: 10 + 24 + 8 skill summaries over six levels.
      final shared = costs(exusiai, from: [1, 1, 1], to: [7, 7, 7]);
      expect(shared['3301'], 10);
      expect(shared['3302'], 24);
      expect(shared['3303'], 8);
      expect(shared['30011'], 6);
      expect(shared.length, 11);

      // One skill raised alone costs the same: the level is shared.
      expect(costs(exusiai, from: [1, 1, 1], to: [7, 1, 1]), shared);
      expect(costs(windscoot, from: [1, 1], to: [7, 7])['3302'], 9);
    });

    test('a mastery is paid per skill', () {
      final one = costs(exusiai, from: [7, 7, 7], to: [10, 7, 7]);
      final all = costs(exusiai, from: [7, 7, 7], to: [10, 10, 10]);
      // levelUpCostCond asks for 99 of the third summary over the nine ranks.
      expect(all['3303'], 99);
      expect(one['3303'], 33);
      expect(one.containsKey('3301'), isFalse);
    });

    test('the whole way of a 6-star matches the tables', () {
      final plan = service.maximizePlanTarget(
        exusiai,
        service.createDefaultPlanOperator(exusiai),
      );
      final result = service.calculatePlanCostsWithItems(
        exusiai,
        plan,
        fixture.itemsById,
      );
      final materials = {
        for (final material in result.materials) material.id: material.count,
      };

      expect(result.valid, isTrue);
      expect(result.exp, 1111400);
      // 1,334,796 for levels and promotions, the rest for the modules.
      expect(materials['4001'], 1934796);
      expect(materials['3301'], 10);
      expect(materials['3302'], 24);
      expect(materials['3303'], 107);
      expect(materials['30011'], 6);
      expect(materials['mod_unlock_token'], 24);
      expect(materials['mod_update_token_1'], 120);
      expect(materials['mod_update_token_2'], 40);
      expect(materials.length, 32);
    });

    test('the whole way of a 4-star and of a 3-star', () {
      Map<String, double> full(OperatorDetail detail) {
        final result = service.calculatePlanCostsWithItems(
          detail,
          service.maximizePlanTarget(
            detail,
            service.createDefaultPlanOperator(detail),
          ),
          fixture.itemsById,
        );
        return {
          'exp': result.exp,
          for (final material in result.materials) material.id: material.count,
        };
      }

      final four = full(windscoot);
      expect(four['exp'], 484000);
      expect(four['4001'], 557003);
      expect(four['3301'], 4);
      expect(four['3302'], 9);
      expect(four['3303'], 28);

      // No Elite 2, so no mastery: skill level 7 is the end.
      final three = full(popukar);
      expect(three['exp'], 115400);
      expect(three['4001'], 104040);
      expect(three['3303'], 2);
      expect(three.length, 9 + 1);
    });

    test('plans saved with one level per skill collapse the same way', () {
      List<int> collapsed(OperatorDetail detail, List<int> stored) {
        return service
            .resolvePlanOperator(
              detail,
              UserPlanOperator(
                operatorId: detail.id,
                current: UserPlanOperatorState(
                  elite: 0,
                  level: 1,
                  skillLevels: stored,
                ),
                target: const UserPlanOperatorState(elite: 0, level: 1),
              ),
            )
            .current
            .skillLevels;
      }

      // The furthest level wins; a mastery stays with its skill.
      expect(collapsed(exusiai, [4, 1, 2]), [4, 4, 4]);
      expect(collapsed(exusiai, [10, 1, 1]), [10, 7, 7]);
      expect(collapsed(exusiai, [8, 9, 3]), [8, 9, 7]);
      expect(collapsed(exusiai, []), [1, 1, 1]);
      // Two skills: the third slot of the file follows the shared level.
      expect(collapsed(windscoot, [1, 5]), [5, 5, 5]);
      expect(collapsed(windscoot, [1, 9, 10]), [7, 9, 7]);
      // No mastery to keep on a 3-star, no skill at all on a 2-star.
      expect(collapsed(popukar, [10]), [7, 7, 7]);
      expect(collapsed(twelveF, [6, 6, 6]), [1, 1, 1]);
      // Already collapsed: unchanged.
      expect(collapsed(exusiai, [8, 9, 7]), [8, 9, 7]);
    });

    test('reads and writes the shared level and the masteries', () {
      const state = UserPlanOperatorState(
        elite: 2,
        level: 1,
        skillLevels: [7, 9, 7],
      );
      final skills = service.readSkillState(exusiai, state);
      expect(skills.level, 7);
      expect(skills.masteries, [0, 2, 0]);
      expect(skills.hasMastery, isTrue);

      expect(service.getMaxSkillLevel(exusiai), 7);
      expect(service.getMaxSkillLevel(twelveF), 1);
      expect(service.getMaxMastery(exusiai, 2), 3);
      expect(service.getMaxMastery(popukar, 0), 0);
      expect(service.getMaxMastery(windscoot, 2), 0);

      expect(
        service.withSkillMastery(exusiai, state, 0, 3).skillLevels,
        [10, 9, 7],
      );
      // A mastery brings skill level 7 with it.
      const low = UserPlanOperatorState(
        elite: 0,
        level: 1,
        skillLevels: [3, 3, 3],
      );
      expect(
        service.withSkillMastery(exusiai, low, 1, 1).skillLevels,
        [7, 8, 7],
      );
      expect(
          service.withSkillMastery(exusiai, low, 1, 0).skillLevels, [3, 3, 3]);
      expect(
          service.withSkillMastery(popukar, low, 0, 3).skillLevels, [3, 3, 3]);
      // Below 7 nothing is mastered.
      expect(service.withSkillLevel(exusiai, state, 5).skillLevels, [5, 5, 5]);
      expect(service.withSkillLevel(exusiai, state, 7).skillLevels, [7, 9, 7]);
      expect(service.withSkillLevel(exusiai, low, 9).skillLevels, [7, 7, 7]);
      expect(service.withSkillLevel(twelveF, low, 5).skillLevels, [1, 1, 1]);
    });

    test('reports a current skill level or mastery above its target', () {
      final result = service.calculatePlanCostsWithItems(
        exusiai,
        const UserPlanOperator(
          operatorId: PlanKrFixture.exusiai,
          current: UserPlanOperatorState(
            elite: 2,
            level: 1,
            skillLevels: [7, 9, 7],
          ),
          target: UserPlanOperatorState(
            elite: 2,
            level: 1,
            skillLevels: [5, 5, 5],
          ),
        ),
        fixture.itemsById,
      );

      expect(result.valid, isFalse);
      expect(
        [for (final issue in result.issues) (issue.kind, issue.skillIndex)],
        [(PlanIssueKind.skillLevel, null), (PlanIssueKind.mastery, 1)],
      );
      expect(result.issues.first.operatorName, '엑시아');
    });
  });

  group('bulk targets (KR costs)', () {
    const service = DartPlanCostService();
    final fixture = PlanKrFixture.load();

    UserPlanOperator planOf(String id, {UserPlanOperatorState? current}) {
      final detail = fixture.operator(id);
      final plan = service.createDefaultPlanOperator(detail);
      return current == null ? plan : plan.copyWith(current: current);
    }

    test('everything at its maximum, per rarity', () {
      UserPlanOperatorState maxed(String id) {
        return service
            .maximizePlanTarget(fixture.operator(id), planOf(id))
            .target;
      }

      final six = maxed(PlanKrFixture.exusiai);
      expect((six.elite, six.level), (2, 90));
      expect(six.skillLevels, [10, 10, 10]);
      expect([for (final module in six.modules) module.targetStage], [0, 3, 3]);

      final four = maxed(PlanKrFixture.windscoot);
      expect((four.elite, four.level), (2, 70));
      expect(four.skillLevels, [10, 10, 7]);

      final three = maxed(PlanKrFixture.popukar);
      expect((three.elite, three.level), (1, 55));
      expect(three.skillLevels, [7, 7, 7]);

      final two = maxed(PlanKrFixture.twelveF);
      expect((two.elite, two.level), (0, 30));
      expect(two.skillLevels, [1, 1, 1]);
      expect(two.modules, isEmpty);
    });

    test('Elite 2 Lv.60, or the nearest the operator reaches', () {
      (int, int) raised(String id, {UserPlanOperatorState? current}) {
        final target = service
            .raisePlanTarget(
              fixture.operator(id),
              planOf(id, current: current),
              elite: 2,
              level: 60,
            )
            .target;
        return (target.elite, target.level);
      }

      expect(raised(PlanKrFixture.exusiai), (2, 60));
      expect(raised(PlanKrFixture.windscoot), (2, 60));
      expect(raised(PlanKrFixture.popukar), (1, 55));
      expect(raised(PlanKrFixture.lancet2), (0, 30));
      // Never below what the operator already is.
      expect(
        raised(
          PlanKrFixture.exusiai,
          current: const UserPlanOperatorState(elite: 2, level: 75),
        ),
        (2, 75),
      );
      expect(
        raised(
          PlanKrFixture.exusiai,
          current: const UserPlanOperatorState(elite: 1, level: 80),
        ),
        (2, 60),
      );
    });

    test('a bulk target keeps the skill and module targets', () {
      final detail = fixture.operator(PlanKrFixture.exusiai);
      final plan = planOf(PlanKrFixture.exusiai);
      final edited = plan.copyWith(
        target: service.withSkillMastery(detail, plan.target, 2, 3),
      );
      final raised = service.raisePlanTarget(
        detail,
        edited,
        elite: 2,
        level: 60,
      );
      expect(raised.target.skillLevels, [7, 7, 10]);
      expect(
        [for (final module in raised.target.modules) module.targetStage],
        [for (final module in edited.target.modules) module.targetStage],
      );
    });

    test('the maximum never undercuts a current state past the data', () {
      final detail = fixture.operator(PlanKrFixture.exusiai);
      final moduleId = detail.modules[1].uniEquipId;
      final plan = planOf(
        PlanKrFixture.exusiai,
        current: UserPlanOperatorState(
          elite: 2,
          level: 90,
          skillLevels: const [10, 10, 10],
          modules: [
            for (final module in detail.modules)
              UserPlanModule(
                moduleId: module.uniEquipId,
                currentStage: module.uniEquipId == moduleId ? 3 : 0,
                targetStage: 0,
              ),
          ],
        ),
      );
      final maxed = service.maximizePlanTarget(detail, plan);
      final result = service.calculatePlanCostsWithItems(
        detail,
        maxed,
        fixture.itemsById,
      );
      expect(result.valid, isTrue);
      expect(result.exp, 0);
      // Only the other module is left to raise.
      expect(
        {for (final m in result.materials) m.id: m.count}['mod_unlock_token'],
        12,
      );
    });
  });
}

final _itemsById = {
  '4001': _item('4001', 'LMD', rarity: '4', ownedCount: 100),
  'mat_evolve': _item('mat_evolve', 'Evolve Material', rarity: '4'),
  'mat_skill': _item('mat_skill', 'Skill Material', rarity: '3'),
  'mat_mastery': _item('mat_mastery', 'Mastery Material', rarity: '4'),
  'mat_module': _item('mat_module', 'Module Material', rarity: '5'),
  'mat_t2': _item('mat_t2', 'T2 Material', rarity: '2'),
  'mat_t3': _item('mat_t3', 'T3 Material', rarity: '3'),
  'mat_t4': _item('mat_t4', 'T4 Material', rarity: '4'),
};

ItemEntry _item(
  String itemId,
  String name, {
  String rarity = '1',
  int ownedCount = 0,
}) {
  return ItemEntry(
    itemId: itemId,
    name: name,
    description: '',
    rarity: rarity,
    iconId: '${itemId}_icon',
    sortId: 0,
    usage: '',
    obtainApproach: '',
    classifyType: 'MATERIAL',
    itemType: 'MATERIAL',
    ownedCount: ownedCount,
  );
}

OperatorDetail _operatorDetail() {
  return const OperatorDetail(
    id: 'char_001_test',
    name: 'Test Operator',
    codename: 'test',
    rarity: 6,
    profession: 'CASTER',
    branch: 'CORE_CASTER',
    thumbnailHue: 120,
    quote: '',
    archetypeDescription: '',
    eliteCaps: [50, 80, 90],
    eliteExpCosts: [
      [100, 200, 0],
      [300],
      [],
    ],
    eliteUpgradeGoldCosts: [
      [10, 20, 0],
      [30],
      [],
    ],
    eliteEvolveGoldCosts: [500, 0],
    eliteEvolveCosts: [
      [
        OperatorCost(
          id: 'mat_evolve',
          count: 2,
          type: 'MATERIAL',
          itemName: 'Evolve Material',
          itemRarity: '4',
          itemIconId: 'mat_evolve_icon',
          itemType: 'MATERIAL',
        ),
      ],
    ],
    allSkillLevelUpCosts: [
      OperatorUpgradeCostStage(
        level: 2,
        costs: [
          OperatorCost(
            id: 'mat_skill',
            count: 1,
            type: 'MATERIAL',
            itemName: 'Skill Material',
            itemRarity: '3',
            itemIconId: 'mat_skill_icon',
            itemType: 'MATERIAL',
          ),
        ],
      ),
      OperatorUpgradeCostStage(
        level: 7,
        costs: [
          OperatorCost(
            id: 'mat_skill',
            count: 7,
            type: 'MATERIAL',
            itemName: 'Skill Material',
            itemRarity: '3',
            itemIconId: 'mat_skill_icon',
            itemType: 'MATERIAL',
          ),
        ],
      ),
    ],
    skills: [
      OperatorSkill(
        id: 'skill_001_test',
        name: 'Test Skill',
        recoveryType: 'AUTO',
        activationType: 'MANUAL',
        description: '',
        upgradeCosts: [
          OperatorUpgradeCostStage(
            level: 8,
            costs: [
              OperatorCost(
                id: 'mat_mastery',
                count: 8,
                type: 'MATERIAL',
                itemName: 'Mastery Material',
                itemRarity: '4',
                itemIconId: 'mat_mastery_icon',
                itemType: 'MATERIAL',
              ),
            ],
          ),
        ],
      ),
    ],
    modules: [
      OperatorModule(
        uniEquipId: 'uniequip_001_test',
        uniEquipName: 'Test Module',
        uniEquipIcon: '',
        uniEquipDesc: '',
        typeIcon: '',
        unlockEvolvePhase: 'PHASE_2',
        charId: 'char_001_test',
        unlockLevel: 60,
        itemCost: {
          '1': [
            OperatorCost(
              id: 'mat_module',
              count: 1,
              type: 'MATERIAL',
              itemName: 'Module Material',
              itemRarity: '5',
              itemIconId: 'mat_module_icon',
              itemType: 'MATERIAL',
            ),
          ],
          '2': [
            OperatorCost(
              id: 'mat_module',
              count: 2,
              type: 'MATERIAL',
              itemName: 'Module Material',
              itemRarity: '5',
              itemIconId: 'mat_module_icon',
              itemType: 'MATERIAL',
            ),
          ],
        },
        isSpecialEquip: false,
        battlePhases: [
          OperatorModuleBattlePhase(equipLevel: 1),
          OperatorModuleBattlePhase(equipLevel: 2),
          OperatorModuleBattlePhase(equipLevel: 3),
        ],
      ),
    ],
  );
}
