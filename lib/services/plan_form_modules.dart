import '../domain/packs/operator_forms.dart';
import '../domain/user_data.dart';
import 'plan_cost_service.dart';
import 'plan_share_code.dart';

// The game lists the modules of an operator's forms under the operator
// (Amiya: six, four of them her forms'), and her plan held all of them until
// each form got a plan of its own. What is left of that in a stored plan or a
// share code goes to the forms here.

Set<String> _modulesOf(OperatorForm form) =>
    {for (final module in form.operator.modules) module.uniEquipId};

/// The plans that change when the modules of [forms] move from the plan of
/// their base operator to one of their own: the base's without them and, for
/// a form that has no plan stored and gets a stage above 0, one with their
/// stages. A plan the form has stays as it is. Empty when there is nothing to
/// move.
List<UserPlanOperator> moveFormModules(
  PlanCostService costService,
  UserPlan plan,
  Iterable<OperatorForm> forms,
) {
  final changed = <String, UserPlanOperator>{};
  for (final form in forms) {
    final base = changed[form.baseId] ??
        costService.getPlanByOperatorId(plan, form.baseId);
    if (base == null) {
      continue;
    }
    final ids = _modulesOf(form);
    final moving = [
      for (final state in [base.current, base.target])
        for (final module in state.modules)
          if (ids.contains(module.moduleId)) module,
    ];
    if (moving.isEmpty) {
      continue;
    }
    UserPlanOperatorState without(UserPlanOperatorState state) =>
        state.copyWith(
          modules: [
            for (final module in state.modules)
              if (!ids.contains(module.moduleId)) module,
          ],
        );
    changed[form.baseId] = base.copyWith(
      current: without(base.current),
      target: without(base.target),
    );
    final formId = form.operator.id;
    if (costService.getPlanByOperatorId(plan, formId) != null ||
        !moving.any((module) => module.currentStage + module.targetStage > 0)) {
      continue;
    }
    final start = costService.createDefaultPlanOperator(
      PlanOperatorDetail.of(form.operator, baseId: form.baseId),
    );
    // A module the old plan did not have is none the user chose.
    UserPlanOperatorState withStages(
      UserPlanOperatorState state,
      UserPlanOperatorState from,
    ) =>
        state.copyWith(
          modules: [
            for (final module in state.modules)
              from.module(module.moduleId) ??
                  UserPlanModule(
                    moduleId: module.moduleId,
                    currentStage: 0,
                    targetStage: 0,
                  ),
          ],
        );
    changed[formId] = start.copyWith(
      current: withStages(start.current, base.current),
      target: withStages(start.target, base.target),
    );
  }
  return changed.values.toList();
}

/// [entries] of a share code with the modules of [forms] in an entry of the
/// form, right after that of its base operator. An entry the code has for the
/// form stays as it is.
List<PlanShareEntry> splitFormModules(
  List<PlanShareEntry> entries,
  Iterable<OperatorForm> forms,
) {
  final shared = {for (final entry in entries) entry.operatorId};
  final result = <PlanShareEntry>[];
  for (final entry in entries) {
    var modules = entry.modules;
    final added = <PlanShareEntry>[];
    for (final form in forms) {
      if (form.baseId != entry.operatorId) {
        continue;
      }
      final ids = _modulesOf(form);
      final own = {
        for (final MapEntry(:key, :value) in modules.entries)
          if (ids.contains(key) && value > 0) key: value,
      };
      modules = {
        for (final MapEntry(:key, :value) in modules.entries)
          if (!ids.contains(key)) key: value,
      };
      if (own.isNotEmpty && !shared.contains(form.operator.id)) {
        added.add(
          PlanShareEntry(
            operatorId: form.operator.id,
            // Its level is the base operator's.
            elite: 0,
            level: 1,
            skillLevel: 7,
            modules: own,
          ),
        );
      }
    }
    result
      ..add(
        PlanShareEntry(
          operatorId: entry.operatorId,
          elite: entry.elite,
          level: entry.level,
          skillLevel: entry.skillLevel,
          masteries: entry.masteries,
          modules: modules,
        ),
      )
      ..addAll(added);
  }
  return result;
}
