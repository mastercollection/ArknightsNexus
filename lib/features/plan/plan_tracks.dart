import 'dart:math' as math;

import '../../domain/operator.dart';
import '../../domain/user_data.dart';
import '../../services/plan_cost_service.dart';

/// The Elite phase in which skill levels 5-7 open: `unlockCond.phase` of
/// `allSkillLvlup[3..5]` in `character_table.json`, the same for every
/// operator with skills. The app's data does not carry the field.
const _skillLevelsElite1 = 5;

/// The Elite phase of every mastery: `skills[].levelUpCostCond[].unlockCond`
/// in `character_table.json`, always PHASE_2 at level 1.
const _masteryElite = 2;

/// What a row of steps raises.
enum PlanTrackKind { level, skill, mastery, module }

/// One step of an operator's training, the unit the plan page edits.
class PlanStep {
  const PlanStep._(this.kind, this.value, {this.elite = 0, this.index = 0});

  /// The state at [level] of phase [elite].
  const PlanStep.level(int elite, int level)
      : this._(PlanTrackKind.level, level, elite: elite);
  const PlanStep.skill(int level) : this._(PlanTrackKind.skill, level);
  const PlanStep.mastery(int skillIndex, int rank)
      : this._(PlanTrackKind.mastery, rank, index: skillIndex);
  const PlanStep.module(int moduleIndex, int stage)
      : this._(PlanTrackKind.module, stage, index: moduleIndex);

  final PlanTrackKind kind;

  /// Level, skill level, mastery rank or module stage.
  final int value;

  /// Phase of a [PlanTrackKind.level] step.
  final int elite;

  /// Skill or module (in `OperatorDetail.modules`), from 0.
  final int index;

  /// A promotion rather than a level cap: level 1 of a phase above 0.
  bool get isPromotion =>
      kind == PlanTrackKind.level && elite > 0 && value == 1;

  @override
  bool operator ==(Object other) =>
      other is PlanStep &&
      other.kind == kind &&
      other.value == value &&
      other.elite == elite &&
      other.index == index;

  @override
  int get hashCode => Object.hash(kind, value, elite, index);
}

/// A row of steps in game order; reaching one includes those before it.
class PlanTrack {
  const PlanTrack({required this.kind, required this.steps, this.index = 0});

  final PlanTrackKind kind;

  /// Skill or module the steps belong to, from 0.
  final int index;
  final List<PlanStep> steps;
}

/// Where a step stands in a plan.
enum PlanStepState {
  /// The current state is there already.
  done,

  /// Between the current state and the target.
  planned,

  /// Beyond the target.
  open,
}

/// The rows of [detail]: level caps and promotions, the shared skill level,
/// a mastery row per skill and a row per module. Rows the operator has
/// nothing for are left out; a form ([isPlanForm]) has no level and skill
/// level of its own.
List<PlanTrack> planTracksOf(
  PlanCostService costService,
  OperatorDetail detail,
) {
  final maxSkill = costService.getMaxSkillLevel(detail);
  return [
    if (!isPlanForm(detail))
      PlanTrack(
        kind: PlanTrackKind.level,
        steps: [
          for (var elite = 0;
              elite < math.min(3, detail.eliteCaps.length);
              elite++) ...[
            if (elite > 0) PlanStep.level(elite, 1),
            PlanStep.level(elite, costService.getEliteLevelCap(detail, elite)),
          ],
        ],
      ),
    if (maxSkill > 1 && !isPlanForm(detail))
      PlanTrack(
        kind: PlanTrackKind.skill,
        steps: [
          for (var level = 2; level <= maxSkill; level++) PlanStep.skill(level),
        ],
      ),
    for (var index = 0; index < detail.skills.length; index++)
      if (costService.getMaxMastery(detail, index) case final max when max > 0)
        PlanTrack(
          kind: PlanTrackKind.mastery,
          index: index,
          steps: [
            for (var rank = 1; rank <= max; rank++)
              PlanStep.mastery(index, rank),
          ],
        ),
    for (final (index, module) in detail.modules.indexed)
      if (module.maxStage > 0)
        PlanTrack(
          kind: PlanTrackKind.module,
          index: index,
          steps: [
            for (var stage = 1; stage <= module.maxStage; stage++)
              PlanStep.module(index, stage),
          ],
        ),
  ];
}

/// Edits [plan] of [detail] step by step. The plan must be resolved
/// (`PlanCostService.resolvePlanOperator`); every edit gives a new one whose
/// target is nowhere below its current state.
class PlanStepEditor {
  const PlanStepEditor(this.costService, this.detail, this.plan);

  final PlanCostService costService;
  final OperatorDetail detail;
  final UserPlanOperator plan;

  PlanStepState stateOf(PlanStep step) {
    if (_reached(plan.current, step, current: true)) {
      return PlanStepState.done;
    }
    return _reached(plan.target, step, current: false)
        ? PlanStepState.planned
        : PlanStepState.open;
  }

  /// The last step of [track] the target reaches, if it reaches one.
  PlanStep? lastPlanned(PlanTrack track) => track.steps
      .where((step) => stateOf(step) == PlanStepState.planned)
      .lastOrNull;

  /// The plan after a tap on [step] of [track]: the target ends there, with
  /// what the step needs. A tap on the step the target ends at takes that
  /// step back, one on a finished step takes the whole row back to the
  /// current state. A level target that comes down this way takes the skill
  /// levels, masteries and modules along that it no longer allows: a new
  /// plan starts with every module at its last stage, and a tap on "Elite 1"
  /// must not leave their cost in the totals.
  UserPlanOperator tapTarget(PlanTrack track, PlanStep step) {
    final next = _tapTarget(track, step);
    return step.kind == PlanTrackKind.level
        ? _settle(_cutToLevel(next.target, current: false))
        : next;
  }

  UserPlanOperator _tapTarget(PlanTrack track, PlanStep step) {
    switch (stateOf(step)) {
      case PlanStepState.done:
        return _settle(_set(plan.target, _currentStep(step), current: false));
      case PlanStepState.planned when _endsAt(plan.target, step):
        final before = track.steps.indexOf(step) - 1;
        final previous = before < 0 ? null : track.steps[before];
        final back =
            previous != null && stateOf(previous) == PlanStepState.planned
                ? previous
                : _currentStep(step);
        return _settle(_set(plan.target, back, current: false));
      case PlanStepState.planned:
      case PlanStepState.open:
        return _settle(
          _withNeeds(_set(plan.target, step, current: false), step),
        );
    }
  }

  /// The plan with [step] as what is reached now: tapping the last reached
  /// step takes it back. A level that comes down takes the skill levels,
  /// masteries and modules along that the game does not allow there. The
  /// target follows where it would fall behind.
  UserPlanOperator tapCurrent(PlanTrack track, PlanStep step) {
    final UserPlanOperatorState current;
    if (_endsAt(plan.current, step, current: true)) {
      final before = track.steps.indexOf(step) - 1;
      current = _set(
        plan.current,
        before < 0 ? _firstStep(step) : track.steps[before],
        current: true,
      );
    } else {
      current = _withNeeds(_set(plan.current, step, current: true), step);
    }
    return _settle(
      plan.target,
      current: step.kind == PlanTrackKind.level
          ? _cutToLevel(current, current: true)
          : current,
    );
  }

  /// The lowest level the target can have in its phase: that of the current
  /// state while both are in the same one.
  int get minTargetLevel {
    final target = plan.target;
    final current = plan.current;
    return target.elite == current.elite
        ? math.min(target.level, current.level)
        : 1;
  }

  /// The plan with the target at [level] of its phase.
  UserPlanOperator setTargetLevel(int level) =>
      _settle(plan.target.copyWith(level: level));

  /// The plan with the current state at [level] of its phase.
  UserPlanOperator setCurrentLevel(int level) => _settle(
        plan.target,
        current: plan.current.copyWith(level: level),
      );

  /// The phase and level the skills and modules of the target need, when the
  /// target's own level is short of it: the level can be typed freely.
  ({int elite, int level})? get missingLevel =>
      _missingLevel(plan.target, current: false);

  /// The same for the current state and what it has reached.
  ({int elite, int level})? get missingCurrentLevel =>
      _missingLevel(plan.current, current: true);

  ({int elite, int level})? _missingLevel(
    UserPlanOperatorState state, {
    required bool current,
  }) {
    if (isPlanForm(detail)) {
      // The base operator's plan has the level.
      return null;
    }
    var elite = state.elite;
    var level = state.level;
    for (final track in planTracksOf(costService, detail)) {
      for (final step in track.steps) {
        if (step.kind == PlanTrackKind.level ||
            !_reached(state, step, current: current) ||
            // What is trained already asks nothing of the target.
            (!current && _reached(plan.current, step, current: true))) {
          continue;
        }
        final (neededElite, neededLevel) = _needsOf(step);
        if (neededElite > elite ||
            (neededElite == elite && neededLevel > level)) {
          elite = neededElite;
          level = neededLevel;
        }
      }
    }
    return elite == state.elite && level == state.level
        ? null
        : (elite: elite, level: level);
  }

  /// [state] without the steps its level does not allow.
  UserPlanOperatorState _cutToLevel(
    UserPlanOperatorState state, {
    required bool current,
  }) {
    var next = state;
    for (final track in planTracksOf(costService, detail)) {
      if (track.kind == PlanTrackKind.level) {
        continue;
      }
      for (final (index, step) in track.steps.indexed) {
        final (elite, level) = _needsOf(step);
        final allowed = state.elite > elite ||
            (state.elite == elite && state.level >= level);
        if (!allowed && _reached(next, step, current: current)) {
          next = _set(
            next,
            index == 0 ? _firstStep(step) : track.steps[index - 1],
            current: current,
          );
          break;
        }
      }
    }
    return next;
  }

  /// Whether [step] is behind [state].
  bool _reached(
    UserPlanOperatorState state,
    PlanStep step, {
    required bool current,
  }) {
    if (step.kind == PlanTrackKind.level) {
      return state.elite > step.elite ||
          (state.elite == step.elite && state.level >= step.value);
    }
    return _valueOf(state, step, current: current) >= step.value;
  }

  bool _endsAt(
    UserPlanOperatorState state,
    PlanStep step, {
    bool current = false,
  }) {
    if (step.kind == PlanTrackKind.level) {
      return state.elite == step.elite && state.level == step.value;
    }
    return _valueOf(state, step, current: current) == step.value;
  }

  int _valueOf(
    UserPlanOperatorState state,
    PlanStep step, {
    required bool current,
  }) {
    switch (step.kind) {
      case PlanTrackKind.level:
        return state.level;
      case PlanTrackKind.skill:
        return costService.readSkillState(detail, state).level;
      case PlanTrackKind.mastery:
        return costService
                .readSkillState(detail, state)
                .masteries
                .elementAtOrNull(step.index) ??
            0;
      case PlanTrackKind.module:
        final module = state.module(detail.modules[step.index].uniEquipId);
        return (current ? module?.currentStage : module?.targetStage) ?? 0;
    }
  }

  /// The row of [step] as untrained.
  PlanStep _firstStep(PlanStep step) => switch (step.kind) {
        PlanTrackKind.level => const PlanStep.level(0, 1),
        PlanTrackKind.skill => const PlanStep.skill(1),
        PlanTrackKind.mastery => PlanStep.mastery(step.index, 0),
        PlanTrackKind.module => PlanStep.module(step.index, 0),
      };

  /// The row of [step] at the current state.
  PlanStep _currentStep(PlanStep step) {
    final value = _valueOf(plan.current, step, current: true);
    return switch (step.kind) {
      PlanTrackKind.level => PlanStep.level(plan.current.elite, value),
      PlanTrackKind.skill => PlanStep.skill(value),
      PlanTrackKind.mastery => PlanStep.mastery(step.index, value),
      PlanTrackKind.module => PlanStep.module(step.index, value),
    };
  }

  UserPlanOperatorState _set(
    UserPlanOperatorState state,
    PlanStep step, {
    required bool current,
  }) {
    switch (step.kind) {
      case PlanTrackKind.level:
        return state.copyWith(elite: step.elite, level: step.value);
      case PlanTrackKind.skill:
        return costService.withSkillLevel(detail, state, step.value);
      case PlanTrackKind.mastery:
        return costService.withSkillMastery(
          detail,
          state,
          step.index,
          step.value,
        );
      case PlanTrackKind.module:
        final id = detail.modules[step.index].uniEquipId;
        return state.copyWith(
          modules: [
            for (final module in state.modules)
              if (module.moduleId != id)
                module
              else
                UserPlanModule(
                  moduleId: id,
                  currentStage: current ? step.value : module.currentStage,
                  targetStage: current ? module.targetStage : step.value,
                ),
          ],
        );
    }
  }

  /// [state] raised to the phase and level the game asks for before
  /// [step].
  UserPlanOperatorState _withNeeds(UserPlanOperatorState state, PlanStep step) {
    final (elite, level) = _needsOf(step);
    if (state.elite > elite || (state.elite == elite && state.level >= level)) {
      return state;
    }
    final reached = math.min(
      elite,
      math.max(0, detail.eliteCaps.length - 1),
    );
    return state.copyWith(
      elite: reached,
      level: level.clamp(1, costService.getEliteLevelCap(detail, reached)),
    );
  }

  /// The phase and level the game asks for before [step].
  (int, int) _needsOf(PlanStep step) => switch (step.kind) {
        PlanTrackKind.level => (0, 1),
        PlanTrackKind.skill => (step.value >= _skillLevelsElite1 ? 1 : 0, 1),
        PlanTrackKind.mastery => (_masteryElite, 1),
        PlanTrackKind.module => _moduleNeeds(detail.modules[step.index]),
      };

  static (int, int) _moduleNeeds(OperatorModule module) {
    final phase = RegExp(r'\d+').firstMatch(module.unlockEvolvePhase);
    return (
      phase == null ? 0 : int.parse(phase.group(0)!),
      math.max(1, module.unlockLevel),
    );
  }

  UserPlanOperator _settle(
    UserPlanOperatorState target, {
    UserPlanOperatorState? current,
  }) =>
      costService.raiseTargetToCurrent(
        detail,
        plan.copyWith(current: current, target: target),
      );
}
