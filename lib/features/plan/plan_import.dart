import '../../domain/operator.dart';
import '../../domain/user_data.dart';
import '../../services/plan_cost_service.dart';
import '../../services/plan_share_code.dart';

/// How a shared plan enters the user's own.
enum PlanImportMode {
  /// The plan becomes the shared one.
  replace,

  /// Operators are added; one that is planned already keeps the higher
  /// target of each part.
  merge,
}

/// One operator of a shared plan the region has.
class PlanImportRow {
  const PlanImportRow({
    required this.detail,
    required this.target,
    required this.planned,
  });

  final OperatorDetail detail;
  final UserPlanOperatorState target;

  /// Whether the user's plan has the operator already.
  final bool planned;
}

/// A shared plan read against the region's operators and the user's plan.
class PlanImport {
  const PlanImport({
    required this.rows,
    this.unknownOperators = 0,
    this.unknownModules = 0,
    this.failedOperators = 0,
  });

  factory PlanImport.of(
    PlanCostService costService, {
    required List<PlanShareEntry> entries,
    required Map<String, OperatorDetail> details,
    required Iterable<String> plannedIds,
    int failedOperators = 0,
  }) {
    final planned = plannedIds.toSet();
    final rows = <PlanImportRow>[];
    var unknownModules = 0;
    for (final entry in entries) {
      final detail = details[entry.operatorId];
      if (detail == null) {
        continue;
      }
      unknownModules += entry.unknownModulesOf(detail);
      rows.add(
        PlanImportRow(
          detail: detail,
          target: entry.targetFor(costService, detail),
          planned: planned.contains(detail.id),
        ),
      );
    }
    return PlanImport(
      rows: rows,
      unknownOperators: entries.length - rows.length - failedOperators,
      unknownModules: unknownModules,
      failedOperators: failedOperators,
    );
  }

  final List<PlanImportRow> rows;

  /// Operators and modules of the code the region does not have. They are
  /// left out.
  final int unknownOperators;
  final int unknownModules;

  /// Operators left out because the data that may have them could not be
  /// loaded.
  final int failedOperators;

  int get plannedCount => rows.where((row) => row.planned).length;

  /// The user's plan after the import; [stored] is the plan as saved now.
  ///
  /// The current state of an operator is never the code's: it is what the
  /// plan has saved, untrained when it has the operator without a record
  /// (what the plan page shows), and what [startOf] knows (the game account)
  /// for an operator that is new to it. A target below it comes up to it.
  UserPlan apply(
    PlanCostService costService,
    UserPlan stored,
    PlanImportMode mode, {
    required UserPlanOperator Function(OperatorDetail detail) startOf,
  }) {
    final merging = mode == PlanImportMode.merge;
    final plans = <String, UserPlanOperator>{
      if (merging)
        for (final plan in stored.operators) plan.operatorId: plan,
    };
    final selected = stored.selectedOperatorIds.toSet();
    for (final row in rows) {
      final detail = row.detail;
      final saved = costService.getPlanByOperatorId(stored, detail.id);
      final planned = selected.contains(detail.id);
      final start = costService.resolvePlanOperator(
        detail,
        saved ?? (planned ? null : startOf(detail)),
      );
      plans[detail.id] = merging && planned
          ? costService.mergeTarget(detail, start, row.target)
          : costService.raiseTargetToCurrent(
              detail,
              start.copyWith(
                target: row.target.copyWith(
                  // What the plan has and nothing here knows stays, as in
                  // every other change of a plan.
                  modules: [
                    ...row.target.modules,
                    for (final module
                        in unknownPlanModules(detail, start.target))
                      if (row.target.module(module.moduleId) == null) module,
                  ],
                ),
              ),
            );
    }
    return UserPlan(
      selectedOperatorIds: {
        if (merging) ...stored.selectedOperatorIds,
        for (final row in rows) row.detail.id,
      }.toList(),
      operators: plans.values.toList(),
    );
  }
}
