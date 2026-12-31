import 'package:arknight_nexus/domain/building_formula.dart';
import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/services/plan_cost_service.dart';
import 'package:arknight_nexus/services/plan_form_modules.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/plan/plan_fixture.dart';
import '../features/plan/plan_forms_fixture.dart';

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
        service.withSkillMastery(exusiai, low, 1, 0).skillLevels,
        [3, 3, 3],
      );
      expect(
        service.withSkillMastery(popukar, low, 0, 3).skillLevels,
        [3, 3, 3],
      );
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
      (int, int) preset(String id, {UserPlanOperatorState? current}) {
        final target = service
            .setPlanTargetLevel(
              fixture.operator(id),
              planOf(id, current: current),
              elite: 2,
              level: 60,
            )
            .target;
        return (target.elite, target.level);
      }

      // The default target (the last phase at its cap) comes down to it.
      expect(preset(PlanKrFixture.exusiai), (2, 60));
      expect(preset(PlanKrFixture.windscoot), (2, 60));
      expect(preset(PlanKrFixture.popukar), (1, 55));
      expect(preset(PlanKrFixture.lancet2), (0, 30));
      // Never below what the operator already is: past Lv.60 the current
      // state becomes the target, and the levels planned beyond it go.
      expect(
        preset(
          PlanKrFixture.exusiai,
          current: const UserPlanOperatorState(elite: 2, level: 75),
        ),
        (2, 75),
      );
      expect(
        preset(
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
      final preset = service.setPlanTargetLevel(
        detail,
        edited,
        elite: 2,
        level: 60,
      );
      expect(preset.target.skillLevels, [7, 7, 10]);
      expect(
        [for (final module in preset.target.modules) module.targetStage],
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

  group('forms and modules of a region ahead (KR and CN tables)', () {
    const service = DartPlanCostService();
    final fixture = PlanFormsFixture.load();

    Map<String, double> costOf(OperatorDetail detail, UserPlanOperator plan) =>
        {
          for (final material in service
              .calculatePlanCostsWithItems(detail, plan, fixture.itemsById)
              .materials)
            material.id: material.count,
        };

    /// What the tables say the modules and masteries of [detail] cost.
    Map<String, double> tableCost(
      OperatorDetail detail, {
      bool masteries = true,
      Iterable<OperatorModule>? modules,
    }) {
      final sum = <String, double>{};
      void add(Iterable<OperatorCost> costs) {
        for (final cost in costs) {
          sum[cost.id] = (sum[cost.id] ?? 0) + cost.count;
        }
      }

      for (final module in modules ?? detail.modules) {
        (module.itemCost ?? const {}).values.forEach(add);
      }
      if (masteries) {
        for (final skill in detail.skills) {
          for (final stage in skill.upgradeCosts) {
            add(stage.costs);
          }
        }
      }
      return sum;
    }

    Map<String, double> plus(Iterable<Map<String, double>> parts) {
      final sum = <String, double>{};
      for (final part in parts) {
        for (final MapEntry(:key, :value) in part.entries) {
          sum[key] = (sum[key] ?? 0) + value;
        }
      }
      return sum;
    }

    UserPlanOperator withModule(UserPlanOperator plan, String id, int target) =>
        plan.copyWith(
          target: plan.target.copyWith(
            modules: [
              for (final module in plan.target.modules)
                if (module.moduleId != id) module,
              UserPlanModule(
                moduleId: id,
                currentStage: 0,
                targetStage: target,
              ),
            ],
          ),
        );

    test('an operator of its own loses nothing as a plan operator', () {
      for (final operator in [
        ...fixture.operators,
        ...fixture.base.operators,
      ]) {
        expect(PlanOperatorDetail.of(operator).toJson(), operator.toJson());
      }
    });

    test('a form costs its masteries and modules, whatever the plan says', () {
      for (final id in [PlanFormsFixture.guard, PlanFormsFixture.medic]) {
        final form = fixture.detail(id);
        expect(form.isForm, isTrue);
        final start = service.createDefaultPlanOperator(form);
        expect((start.target.elite, start.target.level), (0, 1));
        expect(costOf(form, start), tableCost(form, masteries: false));

        final max = service.maximizePlanTarget(form, start);
        final cost = service.calculatePlanCostsWithItems(
          form,
          max,
          fixture.itemsById,
        );
        expect(cost.exp, 0);
        expect(costOf(form, max), tableCost(form));

        // Also with a plan that has a level and a skill level, as one of the
        // base operator or of another app version may.
        final foreign = UserPlanOperator(
          operatorId: id,
          current: const UserPlanOperatorState(elite: 1, level: 30),
          target: const UserPlanOperatorState(
            elite: 2,
            level: 80,
            skillLevels: [4, 4],
          ),
        );
        expect(costOf(form, foreign), tableCost(form, masteries: false));
        expect(
          service.setPlanTargetLevel(form, max, elite: 2, level: 60).target,
          isA<UserPlanOperatorState>()
              .having((state) => state.elite, 'elite', 0)
              .having((state) => state.level, 'level', 1),
        );
      }
    });

    test('a form is ranged by its masteries and modules only', () {
      final form = fixture.detail(PlanFormsFixture.guard);
      final below = service.calculatePlanCostsWithItems(
        form,
        const UserPlanOperator(
          operatorId: PlanFormsFixture.guard,
          current: UserPlanOperatorState(
            elite: 2,
            level: 80,
            skillLevels: [7, 7],
          ),
          target:
              UserPlanOperatorState(elite: 0, level: 1, skillLevels: [1, 1]),
        ),
        fixture.itemsById,
      );
      expect(below.valid, isTrue);

      final mastery = service.calculatePlanCostsWithItems(
        form,
        const UserPlanOperator(
          operatorId: PlanFormsFixture.guard,
          current:
              UserPlanOperatorState(elite: 0, level: 1, skillLevels: [9, 7]),
          target:
              UserPlanOperatorState(elite: 0, level: 1, skillLevels: [8, 7]),
        ),
        fixture.itemsById,
      );
      expect(
        [for (final issue in mastery.issues) issue.kind],
        [PlanIssueKind.mastery],
      );
    });

    test('base and forms together pay the shared levels once', () {
      final details = [
        fixture.detail(PlanFormsFixture.amiya),
        fixture.detail(PlanFormsFixture.guard),
        fixture.detail(PlanFormsFixture.medic),
      ];
      final entries = [
        for (final detail in details)
          PlanCostEntry(
            detail: detail,
            plan: service.maximizePlanTarget(
              detail,
              service.createDefaultPlanOperator(detail),
            ),
          ),
      ];
      final base = service.calculatePlanCostsWithItems(
        entries.first.detail,
        entries.first.plan,
        fixture.itemsById,
      );
      final all =
          service.aggregatePlanCostsWithItems(entries, fixture.itemsById);
      expect(all.exp, base.exp);
      expect(
        {for (final material in all.materials) material.id: material.count},
        plus([
          for (final material in base.materials) {material.id: material.count},
          tableCost(details[1]),
          tableCost(details[2]),
        ]),
      );
    });

    group('the modules of the forms in an old plan', () {
      /// Amiya as plans knew her before the forms had their own.
      OperatorDetail before() => fixture.operators
          .firstWhere((operator) => operator.id == PlanFormsFixture.amiya);

      UserPlan stored(List<UserPlanOperator> plans) => UserPlan(
            selectedOperatorIds: [for (final plan in plans) plan.operatorId],
            operators: plans,
          );

      List<String> modulesOf(UserPlanOperator plan) =>
          [for (final module in plan.target.modules) module.moduleId];

      test('move to plans of the forms at the same cost', () {
        final old = service.createDefaultPlanOperator(before());
        final moved =
            moveFormModules(service, stored([old]), fixture.forms.forms);
        expect(
          [for (final plan in moved) plan.operatorId],
          [
            PlanFormsFixture.amiya,
            PlanFormsFixture.guard,
            PlanFormsFixture.medic,
          ],
        );
        expect(
            modulesOf(moved[0]), ['uniequip_001_amiya', 'uniequip_002_amiya']);
        expect(modulesOf(moved[1]), PlanFormsFixture.formModules.sublist(0, 2));
        expect(modulesOf(moved[2]), PlanFormsFixture.formModules.sublist(2));

        final cost = service.aggregatePlanCostsWithItems(
          [
            for (final plan in moved)
              PlanCostEntry(
                detail: fixture.detail(plan.operatorId),
                plan: plan,
              ),
          ],
          fixture.itemsById,
        );
        Map<String, double> amounts(List<PlanMaterialTotal> materials) => {
              for (final material in materials) material.id: material.count,
            };
        final whole = service.calculatePlanCostsWithItems(
          before(),
          old,
          fixture.itemsById,
        );
        expect(amounts(cost.materials), amounts(whole.materials));
        expect(cost.exp, whole.exp);
        // Nothing is left to move.
        expect(
          moveFormModules(service, stored(moved), fixture.forms.forms),
          isEmpty,
        );
      });

      test('keep their stages, and leave a plan the form has', () {
        final start = service.createDefaultPlanOperator(before());
        final old = start.copyWith(
          current: start.current
              .withModuleStage('uniequip_002_amiya2', currentStage: 1),
          target: start.target
              .withModuleStage('uniequip_002_amiya2', targetStage: 2),
        );
        final medic = service.maximizePlanTarget(
          fixture.detail(PlanFormsFixture.medic),
          service.createDefaultPlanOperator(
            fixture.detail(PlanFormsFixture.medic),
          ),
        );
        final moved = moveFormModules(
          service,
          stored([old, medic]),
          fixture.forms.forms,
        );
        expect(
          [for (final plan in moved) plan.operatorId],
          [PlanFormsFixture.amiya, PlanFormsFixture.guard],
        );
        expect(modulesOf(moved[0]), isNot(contains('uniequip_002_amiya3')));
        final guard = moved[1];
        expect(guard.current.module('uniequip_002_amiya2')!.currentStage, 1);
        expect(guard.target.module('uniequip_002_amiya2')!.targetStage, 2);
      });

      test('give no plan to a form when none is planned', () {
        var old = service.createDefaultPlanOperator(before());
        for (final id in PlanFormsFixture.formModules) {
          old = old.copyWith(
            target: old.target.withModuleStage(id, targetStage: 0),
          );
        }
        final moved =
            moveFormModules(service, stored([old]), fixture.forms.forms);
        expect(moved.single.operatorId, PlanFormsFixture.amiya);
        expect(modulesOf(moved.single), hasLength(2));
      });

      test('stay in it, not charged, until then', () {
        final amiya = fixture.detail(PlanFormsFixture.amiya, failed: true);
        final old = service.createDefaultPlanOperator(before());
        final resolved = service.resolvePlanOperator(amiya, old);
        expect(
          modulesOf(resolved),
          containsAll(PlanFormsFixture.formModules),
        );
        final cost = service.calculatePlanCostsWithItems(
          amiya,
          old,
          fixture.itemsById,
        );
        expect(cost.ahead.missing, 2);
        expect(
          costOf(amiya, old),
          costOf(amiya, service.createDefaultPlanOperator(amiya)),
        );
      });
    });

    test('a module of a region ahead costs nothing until the user plans it',
        () {
      final before = fixture.operators
          .firstWhere((operator) => operator.id == PlanFormsFixture.shu);
      final after = fixture.detail(PlanFormsFixture.shu);
      expect(
        after.modules.last,
        isA<OperatorModule>()
            .having((m) => m.uniEquipId, 'id', PlanFormsFixture.aheadModule)
            .having((m) => m.unreleasedSource, 'source', 'cn'),
      );
      const saved = UserPlanOperator(
        operatorId: PlanFormsFixture.shu,
        current: UserPlanOperatorState(elite: 1, level: 20),
        target: UserPlanOperatorState(elite: 2, level: 60),
      );
      for (final plan in [
        saved,
        service.createDefaultPlanOperator(before),
        service.maximizePlanTarget(before, saved),
      ]) {
        expect(costOf(after, plan), costOf(before, plan));
      }
      expect(
        costOf(after, service.maximizePlanTarget(after, saved)),
        costOf(before, service.maximizePlanTarget(before, saved)),
      );
      expect(
        service
            .createDefaultPlanOperator(after)
            .target
            .module(PlanFormsFixture.aheadModule)!
            .targetStage,
        0,
      );
    });

    test('one the user planned is counted, and said to be ahead', () {
      final shu = fixture.detail(PlanFormsFixture.shu);
      final start = service.createDefaultPlanOperator(shu);
      final planned = withModule(start, PlanFormsFixture.aheadModule, 2);
      final module = shu.modules.last;
      final parts = tableCost(
        shu,
        masteries: false,
        modules: [module],
      );
      final last = <String, double>{
        for (final cost in module.itemCost!['3']!) cost.id: cost.count,
      };
      final expected = {
        for (final MapEntry(:key, :value) in parts.entries)
          if (value - (last[key] ?? 0) case final rest when rest > 0) key: rest,
      };

      final cost = service.calculatePlanCostsWithItems(
        shu,
        planned,
        fixture.itemsById,
      );
      expect(cost.ahead.modules, 1);
      expect(
        {for (final m in cost.ahead.materials) m.id: m.count},
        expected,
      );
      expect(costOf(shu, planned), plus([costOf(shu, start), expected]));

      // "Everything to its maximum" leaves it where it is.
      expect(
        service
            .maximizePlanTarget(shu, planned)
            .target
            .module(PlanFormsFixture.aheadModule)!
            .targetStage,
        2,
      );
      final all = service.aggregatePlanCostsWithItems(
        [
          PlanCostEntry(detail: shu, plan: planned),
          PlanCostEntry(
            detail: fixture.detail(PlanFormsFixture.amiya),
            plan: service.createDefaultPlanOperator(
              fixture.detail(PlanFormsFixture.amiya),
            ),
          ),
        ],
        fixture.itemsById,
      );
      expect(all.ahead.modules, 1);
      expect({for (final m in all.ahead.materials) m.id: m.count}, expected);
    });

    test('a module nothing is known of stays in the plan, uncharged', () {
      final loaded = fixture.detail(PlanFormsFixture.shu);
      final failed = fixture.detail(PlanFormsFixture.shu, failed: true);
      final planned = withModule(
        service.createDefaultPlanOperator(loaded),
        PlanFormsFixture.aheadModule,
        3,
      );
      UserPlanModule kept(UserPlanOperator plan) =>
          plan.target.module(PlanFormsFixture.aheadModule)!;

      final changes = <UserPlanOperator Function(OperatorDetail)>[
        (detail) => service.resolvePlanOperator(detail, planned),
        (detail) => service.maximizePlanTarget(detail, planned),
        (detail) =>
            service.setPlanTargetLevel(detail, planned, elite: 2, level: 60),
        (detail) => service.raiseTargetToCurrent(detail, planned),
        (detail) => service.mergeTarget(
              detail,
              planned,
              const UserPlanOperatorState(elite: 2, level: 90),
            ),
      ];
      for (final change in changes) {
        final plan = change(failed);
        expect(kept(plan).targetStage, 3);
        // Once, and after the modules that are known.
        expect(plan.target.modules, hasLength(failed.modules.length + 1));
        final cost = service.calculatePlanCostsWithItems(
          failed,
          plan,
          fixture.itemsById,
        );
        expect(cost.valid, isTrue);
        expect(cost.ahead.modules, 0);
        expect(cost.ahead.missing, 1);
        // The pack is back: so is the cost.
        expect(costOf(loaded, plan), costOf(loaded, change(loaded)));
        expect(
          service
              .calculatePlanCostsWithItems(loaded, plan, fixture.itemsById)
              .ahead
              .modules,
          1,
        );
      }
    });

    test('a module that came out keeps its target and is ahead no more', () {
      final ahead = fixture.detail(PlanFormsFixture.shu);
      final planned = withModule(
        service.createDefaultPlanOperator(ahead),
        PlanFormsFixture.aheadModule,
        3,
      );
      final released = PlanOperatorDetail.of(
        ahead.copyWith(
          modules: [
            for (final module in ahead.modules)
              OperatorModule.fromJson(
                module.toJson()..remove('unreleasedSource'),
              ),
          ],
        ),
      );
      final resolved = service.resolvePlanOperator(released, planned);
      expect(
        resolved.target.module(PlanFormsFixture.aheadModule)!.targetStage,
        3,
      );
      expect(costOf(released, resolved), costOf(ahead, planned));
      expect(
        service
            .calculatePlanCostsWithItems(released, resolved, fixture.itemsById)
            .ahead
            .modules,
        0,
      );
    });
  });

  group('inventory (KR costs)', () {
    const service = DartPlanCostService();

    PlanCostBreakdown exusiaiCosts(PlanKrFixture fixture) {
      final detail = fixture.operator(PlanKrFixture.exusiai);
      return service.calculatePlanCostsWithItems(
        detail,
        service.maximizePlanTarget(
          detail,
          service.createDefaultPlanOperator(detail),
        ),
        fixture.itemsById,
      );
    }

    test('EXP is set against the owned battle records', () {
      final fixture = PlanKrFixture.load(
        owned: {'2004': 100, '2003': 10, '2001': 3},
      );
      final records = service.estimateExpRecords(1111400, fixture.itemsById);

      expect(
        [for (final record in records.records) record.item.itemId],
        ['2004', '2003', '2002', '2001'],
      );
      expect(records.largest?.name, '고급작전기록');
      // 100 x 2000 + 10 x 1000 + 3 x 200.
      expect(records.ownedExp, 210600);
      expect(records.shortage, 900800);
      expect(records.needInLargest, 556);
      expect(records.shortageInLargest, 451);
      // 450 x 2000 + 2 x 400 = 900,800 exactly.
      expect(
        [for (final record in records.records) record.short],
        [450, 0, 2, 0],
      );
    });

    test('the record mix rounds up to one small record at most', () {
      final fixture = PlanKrFixture.load();
      List<int> mix(double exp) => [
            for (final record
                in service.estimateExpRecords(exp, fixture.itemsById).records)
              record.short,
          ];

      expect(mix(0), [0, 0, 0, 0]);
      expect(mix(1), [0, 0, 0, 1]);
      expect(mix(300), [0, 0, 1, 0]);
      expect(mix(1900), [1, 0, 0, 0]);
      expect(mix(3700), [1, 1, 2, 0]);
    });

    test('no battle records in the data: nothing is owned', () {
      final records = service.estimateExpRecords(5000, const {});
      expect(records.records, isEmpty);
      expect(records.largest, isNull);
      expect(records.shortage, 5000);
      expect(records.needInLargest, 0);
    });

    test('supply runs cover the shortage, not the whole need', () {
      final none = PlanKrFixture.load();
      final all = service.estimatePlanFarming(exusiaiCosts(none));
      // 1,111,400 EXP and 1,934,796 LMD at 10,000 a run.
      expect(all.expStage.runs, 112);
      expect(all.lmdStage.runs, 194);
      expect(all.lmdShortage, 1934796);
      expect(all.totalSanity, (112 + 194) * 36);

      final some = PlanKrFixture.load(
        owned: {'2004': 100, '2003': 10, '2001': 3, '4001': 1000000},
      );
      final farming = service.estimatePlanFarming(
        exusiaiCosts(some),
        itemsById: some.itemsById,
      );
      expect(farming.exp, 1111400);
      expect(farming.lmd, 1934796);
      expect(farming.expRecords.shortage, 900800);
      expect(farming.lmdShortage, 934796);
      expect(farming.expStage.runs, 91);
      expect(farming.lmdStage.runs, 94);
      expect(farming.totalSanity, (91 + 94) * 36);

      final plenty = PlanKrFixture.load(owned: {'2004': 600, '4001': 2000000});
      final nothing = service.estimatePlanFarming(
        exusiaiCosts(plenty),
        itemsById: plenty.itemsById,
      );
      expect(nothing.expStage.runs, 0);
      expect(nothing.lmdStage.runs, 0);
      expect(nothing.totalSanity, 0);
      expect(nothing.lmdShortage, 0);
    });

    test('the shortage per item is the need minus what is owned', () {
      final fixture = PlanKrFixture.load(
        owned: {'30014': 1, '3303': 7, '4001': 1000000, '2004': 100},
      );
      final shortage = service.computeShortage(
        exusiaiCosts(fixture),
        fixture.itemsById,
      );

      expect(shortage.expanded, isFalse);
      expect(shortage.complete, isTrue);
      expect(shortage.entries.length, 32);
      final rock = shortage.entries['30014']!;
      expect((rock.need, rock.owned, rock.short, rock.crafted), (4, 1, 3, 0));
      expect(shortage.shortOf('30014'), 3);
      expect(shortage.shortOf('3303'), 100);
      expect(shortage.shortOf('4001'), 934796);
      // Not something the plan uses directly.
      expect(shortage.shortOf('30013'), 0);
      expect(shortage.exp.shortage, 911400);
    });

    test('an expanded shortage passes craftable items down, owned first', () {
      final fixture = PlanKrFixture.load(
        owned: {
          '30014': 1,
          '30013': 5,
          '30012': 100,
          '3303': 7,
          '3302': 30,
          '4001': 1000000,
        },
      );
      final shortage = service.computeShortage(
        exusiaiCosts(fixture),
        fixture.itemsById,
        formulas: fixture.formulas,
      );
      (double, int, double, double) row(String itemId) {
        final entry = shortage.entries[itemId]!;
        return (entry.need, entry.owned, entry.short, entry.crafted);
      }

      expect(shortage.expanded, isTrue);
      expect(shortage.entries.length, 59);
      // Four of the fourth tier directly, the rest for the fifth tier above.
      expect(row('30014'), (28, 1, 27, 27));
      // 27 x 4, plus what the plan and other recipes use; five are owned.
      expect(row('30013'), (138, 5, 133, 133));
      expect(row('30012'), (677, 100, 577, 577));
      expect(row('30011'), (1737, 0, 1737, 0));
      expect(shortage.shortOf('30014'), 0);
      expect(shortage.shortOf('30011'), 1737);
      // Skill summaries: three of a volume make one of the next.
      expect(row('3303'), (107, 7, 100, 100));
      expect(row('3302'), (324, 30, 294, 294));
      expect(row('3301'), (892, 0, 892, 0));
      // The recipes' LMD comes on top of the plan's.
      expect(row('4001'), (2312496, 1000000, 1312496, 0));
    });

    test('an owned stock that covers an item stops the expansion there', () {
      final fixture = PlanKrFixture.load(owned: {'30014': 28, '3303': 107});
      final shortage = service.computeShortage(
        exusiaiCosts(fixture),
        fixture.itemsById,
        formulas: fixture.formulas,
      );

      expect(shortage.entries['30014']!.short, 0);
      expect(shortage.entries['3303']!.short, 0);
      // Only the plan's own 24 of the second volume and 10 of the first.
      expect(shortage.entries['3302']!.need, 24);
      expect(shortage.entries['3301']!.need, 24 * 3 + 10);
    });

    test('operators that cannot be counted leave the shortage incomplete', () {
      final fixture = PlanKrFixture.load();
      final detail = fixture.operator(PlanKrFixture.popukar);
      final breakdown = service.aggregatePlanCostsWithItems(
        [
          PlanCostEntry(
            detail: detail,
            plan: const UserPlanOperator(
              operatorId: PlanKrFixture.popukar,
              current: UserPlanOperatorState(elite: 1, level: 10),
              target: UserPlanOperatorState(elite: 0, level: 1),
            ),
          ),
        ],
        fixture.itemsById,
      );
      final shortage = service.computeShortage(breakdown, fixture.itemsById);

      expect(shortage.complete, isFalse);
      expect(shortage.isEmpty, isTrue);
      expect(breakdown.issues.single.kind, PlanIssueKind.level);
    });
  });

  group('level cost reference (KR costs)', () {
    const service = DartPlanCostService();
    final fixture = PlanKrFixture.load();

    List<(int, int, int, int, int)> phases(String id) => [
          for (final phase
              in service.levelCostReference(fixture.operator(id)).phases)
            (
              phase.elite,
              phase.levelCap,
              phase.exp,
              phase.lmd,
              phase.promotionLmd,
            ),
        ];

    test('EXP and LMD per phase follow the caps of the rarity', () {
      expect(phases(PlanKrFixture.exusiai), [
        (0, 50, 24400, 26719, 0),
        (1, 80, 337000, 353122, 30000),
        (2, 90, 750000, 744955, 180000),
      ]);
      expect(phases(PlanKrFixture.windscoot), [
        (0, 45, 20200, 19613, 0),
        (1, 60, 130000, 111628, 15000),
        (2, 70, 333800, 275762, 60000),
      ]);
      expect(phases(PlanKrFixture.popukar), [
        (0, 40, 16400, 13947, 0),
        (1, 55, 99000, 80093, 10000),
      ]);
      expect(phases(PlanKrFixture.twelveF), [(0, 30, 9800, 6043, 0)]);
      expect(phases(PlanKrFixture.lancet2), [(0, 30, 9800, 6043, 0)]);
    });

    test('totals per rarity', () {
      final six = service.levelCostReference(
        fixture.operator(PlanKrFixture.exusiai),
      );
      expect(six.rarity, 6);
      expect(six.exp, 1111400);
      expect(six.lmd, 1334796);
      final three = service.levelCostReference(
        fixture.operator(PlanKrFixture.popukar),
      );
      expect((three.rarity, three.exp, three.lmd), (3, 115400, 104040));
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
