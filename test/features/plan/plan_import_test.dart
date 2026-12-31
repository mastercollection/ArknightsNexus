import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/plan/plan_import.dart';
import 'package:arknight_nexus/services/plan_cost_service.dart';
import 'package:arknight_nexus/services/plan_share_code.dart';
import 'package:flutter_test/flutter_test.dart';

import 'plan_fixture.dart';
import 'plan_forms_fixture.dart';

const _service = DartPlanCostService();
const _angel = PlanKrFixture.exusiai;
const _wind = PlanKrFixture.windscoot;
const _popukar = PlanKrFixture.popukar;

UserPlanModule _module(String id, int current, int target) =>
    UserPlanModule(moduleId: id, currentStage: current, targetStage: target);

void main() {
  final fixture = PlanKrFixture.load();
  final details = {for (final detail in fixture.operators) detail.id: detail};

  // Exusiai is planned to E2 60 with a mastery on skill 3 and is E1 30 now;
  // Popukar is planned and not in the code.
  final stored = UserPlan(
    selectedOperatorIds: const [_angel, _popukar],
    operators: [
      UserPlanOperator(
        operatorId: _angel,
        current: const UserPlanOperatorState(
          elite: 1,
          level: 30,
          skillLevels: [4, 4, 4],
        ),
        target: UserPlanOperatorState(
          elite: 2,
          level: 60,
          skillLevels: const [7, 7, 9],
          modules: [
            _module('uniequip_002_angel', 0, 1),
            _module('uniequip_003_angel', 0, 2),
          ],
        ),
      ),
      _service.createDefaultPlanOperator(details[_popukar]!),
    ],
  );

  const entries = [
    PlanShareEntry(
      operatorId: _angel,
      elite: 2,
      level: 40,
      skillLevel: 7,
      masteries: [3, 0, 1],
      modules: {'uniequip_002_angel': 3, 'uniequip_009_new': 1},
    ),
    PlanShareEntry(operatorId: _wind, elite: 1, level: 60, skillLevel: 4),
    PlanShareEntry(operatorId: 'char_9999_future', elite: 2, level: 1),
  ];

  PlanImport read() => PlanImport.of(
        _service,
        entries: entries,
        details: details,
        plannedIds: stored.selectedOperatorIds,
      );

  UserPlanOperator untrained(OperatorDetail detail) =>
      _service.createDefaultPlanOperator(detail);

  PlanSkillState skillsOf(UserPlanOperator plan) =>
      _service.readSkillState(details[plan.operatorId]!, plan.target);

  test('ids the region lacks are counted and left out', () {
    final import = read();
    expect(import.rows.map((row) => row.detail.id), [_angel, _wind]);
    expect(import.unknownOperators, 1);
    expect(import.unknownModules, 1);
    expect(import.plannedCount, 1);
    expect(import.rows.first.planned, isTrue);
  });

  test('replace takes the targets and keeps the current states', () {
    final plan = read()
        .apply(_service, stored, PlanImportMode.replace, startOf: untrained);

    expect(plan.selectedOperatorIds, [_angel, _wind]);
    final angel = plan.operators.firstWhere((p) => p.operatorId == _angel);
    expect((angel.current.elite, angel.current.level), (1, 30));
    expect((angel.target.elite, angel.target.level), (2, 40));
    expect(skillsOf(angel).masteries, [3, 0, 1]);
    expect(angel.target.module('uniequip_002_angel')!.targetStage, 3);
    expect(angel.target.module('uniequip_003_angel')!.targetStage, 0);

    final wind = plan.operators.firstWhere((p) => p.operatorId == _wind);
    expect((wind.current.elite, wind.current.level), (0, 1));
    expect((wind.target.elite, wind.target.level), (1, 60));
  });

  test('merge keeps the higher target of each part', () {
    final plan = read()
        .apply(_service, stored, PlanImportMode.merge, startOf: untrained);

    expect(plan.selectedOperatorIds, [_angel, _popukar, _wind]);
    final angel = plan.operators.firstWhere((p) => p.operatorId == _angel);
    expect((angel.target.elite, angel.target.level), (2, 60));
    expect(skillsOf(angel).masteries, [3, 0, 2]);
    expect(angel.target.module('uniequip_002_angel')!.targetStage, 3);
    expect(angel.target.module('uniequip_003_angel')!.targetStage, 2);
    // A new operator gets the code's target, not the default maximum.
    final wind = plan.operators.firstWhere((p) => p.operatorId == _wind);
    expect((wind.target.elite, wind.target.level), (1, 60));
  });

  test('a module nothing is known of stays in the plan', () {
    final shu =
        PlanFormsFixture.load().detail(PlanFormsFixture.shu, failed: true);
    final plan = UserPlan(
      selectedOperatorIds: [shu.id],
      operators: [
        UserPlanOperator(
          operatorId: shu.id,
          current: const UserPlanOperatorState(elite: 0, level: 1),
          target: UserPlanOperatorState(
            elite: 2,
            level: 60,
            modules: [_module(PlanFormsFixture.aheadModule, 0, 2)],
          ),
        ),
      ],
    );
    for (final (stage, expected) in [(null, 2), (3, 3)]) {
      final import = PlanImport.of(
        _service,
        entries: [
          PlanShareEntry(
            operatorId: shu.id,
            elite: 1,
            level: 1,
            modules: {
              if (stage != null) PlanFormsFixture.aheadModule: stage,
            },
          ),
        ],
        details: {shu.id: shu},
        plannedIds: plan.selectedOperatorIds,
      );
      for (final mode in PlanImportMode.values) {
        final after = import.apply(_service, plan, mode, startOf: untrained);
        expect(
          after.operators.single.target
              .module(PlanFormsFixture.aheadModule)!
              .targetStage,
          expected,
          reason: '$mode',
        );
      }
    }
  });

  test('a planned operator without a record stays untrained', () {
    // The page shows it at E0 Lv.1; the account must not step in unasked.
    const bare = UserPlan(selectedOperatorIds: [_wind]);
    for (final mode in PlanImportMode.values) {
      final plan = read().apply(
        _service,
        bare,
        mode,
        startOf: (detail) => untrained(detail).copyWith(
          current: const UserPlanOperatorState(
            elite: 2,
            level: 20,
            skillLevels: [8, 7],
          ),
        ),
      );
      final wind = plan.operators.firstWhere((p) => p.operatorId == _wind);
      expect((wind.current.elite, wind.current.level), (0, 1), reason: '$mode');
      final angel = plan.operators.firstWhere((p) => p.operatorId == _angel);
      expect((angel.current.elite, angel.current.level), (2, 20));
    }
  });

  test('an account state above the code raises the target to it', () {
    final plan = read().apply(
      _service,
      stored,
      PlanImportMode.replace,
      startOf: (detail) => untrained(detail).copyWith(
        current: const UserPlanOperatorState(
          elite: 2,
          level: 20,
          skillLevels: [8, 7],
        ),
      ),
    );
    final wind = plan.operators.firstWhere((p) => p.operatorId == _wind);
    expect((wind.current.elite, wind.current.level), (2, 20));
    expect((wind.target.elite, wind.target.level), (2, 20));
    expect(skillsOf(wind).masteries, [1, 0]);
    expect(
      _service
          .calculatePlanCostsWithItems(
            details[_wind]!,
            wind,
            fixture.itemsById,
          )
          .valid,
      isTrue,
    );
  });
}
