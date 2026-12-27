import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/plan/plan_tracks.dart';
import 'package:arknight_nexus/services/plan_cost_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'plan_fixture.dart';
import 'plan_forms_fixture.dart';

const _service = DartPlanCostService();

void main() {
  final fixture = PlanKrFixture.load();
  final angel = fixture.operator(PlanKrFixture.exusiai);
  final tracks = planTracksOf(_service, angel);
  final levels = tracks.first;
  final skill = tracks[1];
  PlanTrack mastery(int index) => tracks.singleWhere(
        (t) => t.kind == PlanTrackKind.mastery && t.index == index,
      );
  PlanTrack module(int index) => tracks.singleWhere(
        (t) => t.kind == PlanTrackKind.module && t.index == index,
      );

  /// Exusiai with nothing planned: both states untrained.
  UserPlanOperator blank([OperatorDetail? detail]) {
    final base = _service.createDefaultPlanOperator(detail ?? angel);
    return base.copyWith(target: base.current);
  }

  PlanStepEditor edit(UserPlanOperator plan) =>
      PlanStepEditor(_service, angel, plan);

  PlanSkillState skills(UserPlanOperatorState state) =>
      _service.readSkillState(angel, state);

  List<PlanStepState> states(UserPlanOperator plan, PlanTrack track) =>
      [for (final step in track.steps) edit(plan).stateOf(step)];

  const done = PlanStepState.done;
  const planned = PlanStepState.planned;
  const open = PlanStepState.open;

  test('the rows follow the game: per rarity, in order', () {
    expect(levels.steps, const [
      PlanStep.level(0, 50),
      PlanStep.level(1, 1),
      PlanStep.level(1, 80),
      PlanStep.level(2, 1),
      PlanStep.level(2, 90),
    ]);
    expect([for (final step in skill.steps) step.value], [2, 3, 4, 5, 6, 7]);
    expect(
      tracks.where((t) => t.kind == PlanTrackKind.mastery),
      hasLength(3),
    );
    // The badge (no stages) has no row; the indexes stay those of the data.
    expect(
      [
        for (final track in tracks)
          if (track.kind == PlanTrackKind.module) track.index,
      ],
      [1, 2],
    );

    List<PlanTrackKind> kinds(String id) => [
          for (final track in planTracksOf(_service, fixture.operator(id)))
            track.kind,
        ];
    expect(kinds(PlanKrFixture.popukar), [
      PlanTrackKind.level,
      PlanTrackKind.skill,
    ]);
    expect(kinds(PlanKrFixture.twelveF), [PlanTrackKind.level]);
    expect(
      planTracksOf(_service, fixture.operator(PlanKrFixture.lancet2))
          .single
          .steps,
      const [PlanStep.level(0, 30)],
    );
  });

  test('a step plans the ones before it, a second tap takes it back', () {
    var plan = edit(blank()).tapTarget(levels, const PlanStep.level(2, 1));
    expect((plan.target.elite, plan.target.level), (2, 1));
    expect(states(plan, levels), [planned, planned, planned, planned, open]);

    plan = edit(plan).tapTarget(levels, const PlanStep.level(2, 1));
    expect((plan.target.elite, plan.target.level), (1, 80));

    // An earlier planned step becomes the end of the target.
    plan = edit(plan).tapTarget(levels, const PlanStep.level(0, 50));
    expect((plan.target.elite, plan.target.level), (0, 50));
    plan = edit(plan).tapTarget(levels, const PlanStep.level(0, 50));
    expect((plan.target.elite, plan.target.level), (0, 1));
  });

  test('skills and modules bring the level the game asks for', () {
    var plan = edit(blank()).tapTarget(skill, const PlanStep.skill(4));
    expect((plan.target.elite, plan.target.level), (0, 1));
    plan = edit(plan).tapTarget(skill, const PlanStep.skill(5));
    expect((plan.target.elite, plan.target.level), (1, 1));

    plan = edit(plan).tapTarget(mastery(2), const PlanStep.mastery(2, 3));
    expect((plan.target.elite, plan.target.level), (2, 1));
    expect(skills(plan.target).level, 7);
    expect(skills(plan.target).masteries, [0, 0, 3]);

    plan = edit(plan).tapTarget(module(1), const PlanStep.module(1, 2));
    expect((plan.target.elite, plan.target.level), (2, 60));
    expect(states(plan, module(1)), [planned, planned, open]);
    expect(states(plan, module(2)), [open, open, open]);
  });

  test('finished steps are checked, and a tap ends the row there', () {
    final plan = _service.createDefaultPlanOperator(angel).copyWith(
          current: const UserPlanOperatorState(
            elite: 1,
            level: 35,
            skillLevels: [4, 4, 4],
          ),
        );
    final resolved = _service.resolvePlanOperator(
      angel,
      _service.raiseTargetToCurrent(angel, plan),
    );
    expect(states(resolved, levels), [done, done, planned, planned, planned]);
    expect(
      states(resolved, skill),
      [done, done, done, open, open, open],
    );

    final after = edit(resolved).tapTarget(levels, const PlanStep.level(0, 50));
    expect((after.target.elite, after.target.level), (1, 35));
  });

  test('a lower level target takes along what it no longer allows', () {
    var plan = _service.maximizePlanTarget(angel, blank());
    plan = edit(plan).tapTarget(levels, const PlanStep.level(1, 80));
    expect(skills(plan.target).level, 7);
    expect(skills(plan.target).masteries, [0, 0, 0]);
    expect(states(plan, module(1)), [open, open, open]);

    plan = edit(plan).tapTarget(levels, const PlanStep.level(0, 50));
    expect(skills(plan.target).level, 4);
  });

  test('a typed level leaves the rest and names what is missing', () {
    final max = _service.maximizePlanTarget(angel, blank());
    expect(edit(max).missingLevel, isNull);
    final plan = edit(max).setTargetLevel(59);
    expect(states(plan, module(1)), [planned, planned, planned]);
    expect(edit(plan).missingLevel, (elite: 2, level: 60));
  });

  test('the current state is edited the same way and pushes the target', () {
    var plan =
        edit(blank()).tapCurrent(mastery(0), const PlanStep.mastery(0, 1));
    expect((plan.current.elite, plan.current.level), (2, 1));
    expect((plan.target.elite, plan.target.level), (2, 1));
    expect(skills(plan.current).masteries, [1, 0, 0]);
    expect(skills(plan.target).masteries, [1, 0, 0]);
    expect(states(plan, mastery(0)), [done, open, open]);

    plan = edit(plan).tapCurrent(mastery(0), const PlanStep.mastery(0, 1));
    expect(skills(plan.current).masteries, [0, 0, 0]);

    plan = edit(plan).tapCurrent(module(2), const PlanStep.module(2, 3));
    expect((plan.current.elite, plan.current.level), (2, 60));
    expect(states(plan, module(2)), [done, done, done]);
    plan = edit(plan).tapCurrent(module(2), const PlanStep.module(2, 1));
    expect(states(plan, module(2)), [done, planned, planned]);
    plan = edit(plan).setCurrentLevel(70);
    expect((plan.target.elite, plan.target.level), (2, 70));
  });

  test('a lower current level takes along what it does not allow', () {
    var plan =
        edit(blank()).tapCurrent(mastery(0), const PlanStep.mastery(0, 3));
    plan = edit(plan).tapCurrent(module(1), const PlanStep.module(1, 1));
    expect((plan.current.elite, plan.current.level), (2, 60));
    expect(skills(plan.current).masteries, [3, 0, 0]);

    // One level step back: Lv.1 of Elite 2 has masteries but no module.
    final promoted = edit(plan).tapCurrent(levels, const PlanStep.level(2, 1));
    expect(skills(promoted.current).masteries, [3, 0, 0]);
    expect(states(promoted, module(1)).first, isNot(done));

    final low = edit(plan).tapCurrent(levels, const PlanStep.level(0, 50));
    expect((low.current.elite, low.current.level), (0, 50));
    expect(skills(low.current).level, 4);
    expect(skills(low.current).masteries, [0, 0, 0]);
    expect(states(low, module(1)).first, isNot(done));
    // The target keeps them, so their cost is back in the totals.
    expect(skills(low.target).masteries, [3, 0, 0]);

    // A second tap on the reached step takes it back, with the same rule.
    final back = edit(promoted).tapCurrent(levels, const PlanStep.level(2, 1));
    expect((back.current.elite, back.current.level), (1, 80));
    expect(skills(back.current).level, 7);
    expect(skills(back.current).masteries, [0, 0, 0]);
  });

  test('a typed current level keeps the rest and names what is missing', () {
    final reached =
        edit(blank()).tapCurrent(module(1), const PlanStep.module(1, 1));
    expect(edit(reached).missingCurrentLevel, isNull);
    // On the way to 70.
    final typing = edit(reached).setCurrentLevel(7);
    expect(states(typing, module(1)).first, done);
    expect(edit(typing).missingCurrentLevel, (elite: 2, level: 60));
    expect(edit(edit(typing).setCurrentLevel(70)).missingCurrentLevel, isNull);
  });

  test('the target level starts at the current one in the same phase', () {
    final plan = edit(_service.maximizePlanTarget(angel, blank()));
    expect(plan.minTargetLevel, 1);
    final trained = _service.maximizePlanTarget(angel, blank()).copyWith(
          current: const UserPlanOperatorState(elite: 2, level: 40),
        );
    expect(edit(trained).minTargetLevel, 40);
  });

  test('a form has rows for its masteries and modules only', () {
    final form = PlanFormsFixture.load().detail(PlanFormsFixture.guard);
    final rows = planTracksOf(_service, form);
    expect(
      [for (final track in rows) (track.kind, track.index)],
      [
        (PlanTrackKind.mastery, 0),
        (PlanTrackKind.mastery, 1),
        (PlanTrackKind.module, 1),
      ],
    );
    final editor = PlanStepEditor(_service, form, blank(form));
    final after = editor.tapTarget(rows[1], const PlanStep.mastery(1, 3));
    expect(_service.readSkillState(form, after.target).masteries, [0, 3]);
    // The levels are the base operator's: nothing is raised, or missing.
    expect((after.target.elite, after.target.level), (0, 1));
    expect(PlanStepEditor(_service, form, after).missingLevel, isNull);
  });
}
