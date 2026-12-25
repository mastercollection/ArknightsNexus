import 'dart:math' as math;

import '../domain/building_formula.dart';
import '../domain/item.dart';
import '../domain/operator.dart';
import '../domain/user_data.dart';

const _ls6ExpPerRun = 10000;
const _ce6LmdPerRun = 10000;
const _supplyStageSanity = 36;
const _maxElite = 2;
const _maxModuleStage = 3;
const _maxSkillLevel = 10;

/// The level all skills of an operator share ends at 7; a stored skill level
/// above it is a mastery rank of that one skill (8-10 = M1-M3).
const _maxSharedSkillLevel = 7;
const _maxMasteryRank = _maxSkillLevel - _maxSharedSkillLevel;

abstract interface class PlanCostService {
  int getEliteLevelCap(OperatorDetail detail, int elite);

  /// The highest level the operator's skills share: 7, or 1 for an operator
  /// without skills.
  int getMaxSkillLevel(OperatorDetail detail);

  /// The mastery ranks skill [skillIndex] has costs for: 3, or 0 for the
  /// skills of operators that never reach Elite 2.
  int getMaxMastery(OperatorDetail detail, int skillIndex);

  /// The skill levels of [state] as the game counts them; see
  /// [PlanSkillState].
  PlanSkillState readSkillState(
    OperatorDetail detail,
    UserPlanOperatorState state,
  );

  /// [state] with the level all skills share set to [level] (1-7). Below 7
  /// no skill can keep a mastery, so the masteries of [state] are dropped.
  UserPlanOperatorState withSkillLevel(
    OperatorDetail detail,
    UserPlanOperatorState state,
    int level,
  );

  /// [state] with the mastery of skill [skillIndex] set to [rank] (0-3). A
  /// mastery needs skill level 7, so a rank above 0 raises the shared level.
  UserPlanOperatorState withSkillMastery(
    OperatorDetail detail,
    UserPlanOperatorState state,
    int skillIndex,
    int rank,
  );

  UserPlanOperator createDefaultPlanOperator(OperatorDetail detail);

  UserPlanOperator resolvePlanOperator(
    OperatorDetail detail,
    UserPlanOperator? plan,
  );

  /// [plan] with everything in its target at the operator's maximum: last
  /// elite phase and level, skill level 7, every mastery and every module
  /// stage. No part of the target ends below the current state.
  UserPlanOperator maximizePlanTarget(
    OperatorDetail detail,
    UserPlanOperator plan,
  );

  /// [plan] with the target's elite phase and level set to [elite] and
  /// [level], or to the nearest the operator reaches (a 3-star operator has
  /// no Elite 2). A current state that is already further stays the target.
  /// Skill and module targets are left alone.
  UserPlanOperator raisePlanTarget(
    OperatorDetail detail,
    UserPlanOperator plan, {
    required int elite,
    required int level,
  });

  UserPlanOperator? getPlanByOperatorId(UserPlan plan, String operatorId);

  PlanCostBreakdown calculatePlanCostsWithItems(
    OperatorDetail detail,
    UserPlanOperator plan,
    Map<String, ItemEntry> itemsById,
  );

  PlanAggregateBreakdown aggregatePlanCostsWithItems(
    List<PlanCostEntry> entries,
    Map<String, ItemEntry> itemsById,
  );

  PlanFarmingEstimate estimatePlanFarming(PlanCostBreakdown breakdown);

  List<PlanMaterialTotal> expandPlanMaterials(
    List<PlanMaterialTotal> materials,
    BuildingFormulaBundle formulas,
    Map<String, ItemEntry> itemsById,
  );
}

class DartPlanCostService implements PlanCostService {
  const DartPlanCostService();

  @override
  int getEliteLevelCap(OperatorDetail detail, int elite) {
    final safeElite = _clamp(elite, 0, detail.eliteCaps.length - 1);
    return detail.eliteCaps.elementAtOrNull(safeElite) ?? 1;
  }

  @override
  int getMaxSkillLevel(OperatorDetail detail) =>
      detail.skills.isEmpty ? 1 : _maxSharedSkillLevel;

  @override
  int getMaxMastery(OperatorDetail detail, int skillIndex) {
    final skill = detail.skills.elementAtOrNull(skillIndex);
    var rank = 0;
    for (final stage in skill?.upgradeCosts ?? const []) {
      rank = math.max(rank, stage.level - _maxSharedSkillLevel);
    }
    return _clamp(rank, 0, _maxMasteryRank);
  }

  @override
  PlanSkillState readSkillState(
    OperatorDetail detail,
    UserPlanOperatorState state,
  ) {
    var level = 1;
    final masteries = <int>[];
    for (var index = 0; index < detail.skills.length; index++) {
      final stored = _clamp(
        state.skillLevels.elementAtOrNull(index) ?? 1,
        1,
        _maxSkillLevel,
      );
      level = math.max(level, math.min(stored, _maxSharedSkillLevel));
      masteries.add(
        _clamp(
          stored - _maxSharedSkillLevel,
          0,
          getMaxMastery(detail, index),
        ),
      );
    }
    return PlanSkillState(level: level, masteries: masteries);
  }

  @override
  UserPlanOperatorState withSkillLevel(
    OperatorDetail detail,
    UserPlanOperatorState state,
    int level,
  ) {
    final next = _clamp(level, 1, getMaxSkillLevel(detail));
    final skills = readSkillState(detail, state);
    return state.copyWith(
      skillLevels: _storedSkillLevels(
        detail,
        PlanSkillState(
          level: next,
          masteries: next < _maxSharedSkillLevel
              ? List.filled(skills.masteries.length, 0)
              : skills.masteries,
        ),
      ),
    );
  }

  @override
  UserPlanOperatorState withSkillMastery(
    OperatorDetail detail,
    UserPlanOperatorState state,
    int skillIndex,
    int rank,
  ) {
    final skills = readSkillState(detail, state);
    if (skillIndex < 0 || skillIndex >= skills.masteries.length) {
      return state;
    }
    final masteries = List<int>.of(skills.masteries);
    masteries[skillIndex] = _clamp(rank, 0, getMaxMastery(detail, skillIndex));
    return state.copyWith(
      skillLevels: _storedSkillLevels(
        detail,
        PlanSkillState(
          level:
              masteries[skillIndex] > 0 ? _maxSharedSkillLevel : skills.level,
          masteries: masteries,
        ),
      ),
    );
  }

  @override
  UserPlanOperator createDefaultPlanOperator(OperatorDetail detail) {
    final targetElite = detail.eliteCaps.length > 2
        ? 2
        : (detail.eliteCaps.length - 1).clamp(0, _maxElite);
    return UserPlanOperator(
      operatorId: detail.id,
      current: UserPlanOperatorState(
        elite: 0,
        level: 1,
        skillLevels: _buildDefaultSkillLevels(detail.skills.length),
        modules: [
          for (final module in detail.modules)
            UserPlanModule(
              moduleId: module.uniEquipId,
              currentStage: 0,
              targetStage: 0,
            ),
        ],
      ),
      target: UserPlanOperatorState(
        elite: targetElite,
        level: getEliteLevelCap(detail, targetElite),
        skillLevels: _buildDefaultSkillLevels(detail.skills.length),
        modules: [
          for (final module in detail.modules)
            UserPlanModule(
              moduleId: module.uniEquipId,
              currentStage: 0,
              targetStage: _getMaxModuleStage(module),
            ),
        ],
      ),
    );
  }

  @override
  UserPlanOperator resolvePlanOperator(
    OperatorDetail detail,
    UserPlanOperator? plan,
  ) {
    final fallback = createDefaultPlanOperator(detail);
    if (plan == null) {
      return fallback;
    }
    return UserPlanOperator(
      operatorId: detail.id,
      current: _normalizePlanState(detail, plan.current, fallback.current),
      target: _normalizePlanState(detail, plan.target, fallback.target),
    );
  }

  @override
  UserPlanOperator maximizePlanTarget(
    OperatorDetail detail,
    UserPlanOperator plan,
  ) {
    final resolved = resolvePlanOperator(detail, plan);
    final current = resolved.current;
    final elite = math.max(_maxEliteOf(detail), current.elite);
    final currentSkills = readSkillState(detail, current);
    final target = UserPlanOperatorState(
      elite: elite,
      level: getEliteLevelCap(detail, elite),
      skillLevels: _storedSkillLevels(
        detail,
        PlanSkillState(
          level: getMaxSkillLevel(detail),
          masteries: [
            for (var index = 0; index < detail.skills.length; index++)
              math.max(
                getMaxMastery(detail, index),
                currentSkills.masteries[index],
              ),
          ],
        ),
      ),
      modules: [
        for (final module in detail.modules)
          UserPlanModule(
            moduleId: module.uniEquipId,
            currentStage:
                resolved.target.module(module.uniEquipId)?.currentStage ?? 0,
            targetStage: math.max(
              _getMaxModuleStage(module),
              current.module(module.uniEquipId)?.currentStage ?? 0,
            ),
          ),
      ],
    );
    return resolved.copyWith(target: target);
  }

  @override
  UserPlanOperator raisePlanTarget(
    OperatorDetail detail,
    UserPlanOperator plan, {
    required int elite,
    required int level,
  }) {
    final resolved = resolvePlanOperator(detail, plan);
    final current = resolved.current;
    final reachedElite = _clamp(elite, 0, _maxEliteOf(detail));
    var wanted = resolved.target.copyWith(
      elite: reachedElite,
      // A lower phase than asked for stands in at its own cap.
      level: reachedElite < elite
          ? getEliteLevelCap(detail, reachedElite)
          : _clamp(level, 1, getEliteLevelCap(detail, reachedElite)),
    );
    if (_compareState(current, wanted) > 0) {
      wanted = wanted.copyWith(elite: current.elite, level: current.level);
    }
    return resolved.copyWith(target: wanted);
  }

  @override
  UserPlanOperator? getPlanByOperatorId(UserPlan plan, String operatorId) {
    final normalized = operatorId.trim();
    for (final entry in plan.operators) {
      if (entry.operatorId == normalized) {
        return entry;
      }
    }
    return null;
  }

  @override
  PlanCostBreakdown calculatePlanCostsWithItems(
    OperatorDetail detail,
    UserPlanOperator plan,
    Map<String, ItemEntry> itemsById,
  ) {
    final resolved = resolvePlanOperator(detail, plan);
    final issues = _validatePlanRange(detail, resolved);
    final errors = [for (final issue in issues) issue.legacyMessage];
    final materialMap = <String, PlanMaterialTotal>{};
    var exp = 0.0;

    if (issues.isNotEmpty) {
      return PlanCostBreakdown(
        valid: false,
        exp: exp,
        materials: const [],
        errors: errors,
        issues: issues,
      );
    }

    for (final segment in _collectLevelSegments(
      detail,
      resolved.current,
      resolved.target,
    )) {
      final expTable =
          detail.eliteExpCosts.elementAtOrNull(segment.elite) ?? const [];
      final goldTable =
          detail.eliteUpgradeGoldCosts.elementAtOrNull(segment.elite) ??
              const [];
      for (var level = segment.fromLevel; level < segment.toLevel; level++) {
        exp += expTable.elementAtOrNull(level - 1) ?? 0;
        _appendVirtualItemMaterial(
          materialMap,
          itemsById,
          lmdItemId,
          (goldTable.elementAtOrNull(level - 1) ?? 0).toDouble(),
        );
      }
    }

    for (var elite = resolved.current.elite;
        elite < resolved.target.elite;
        elite++) {
      _appendVirtualItemMaterial(
        materialMap,
        itemsById,
        lmdItemId,
        (detail.eliteEvolveGoldCosts.elementAtOrNull(elite) ?? 0).toDouble(),
      );
      for (final cost in detail.eliteEvolveCosts.elementAtOrNull(elite) ??
          const <OperatorCost>[]) {
        _appendCost(materialMap, cost);
      }
    }

    // Levels 2-7 raise every skill at once and are paid once; a mastery
    // belongs to one skill.
    final currentSkills = readSkillState(detail, resolved.current);
    final targetSkills = readSkillState(detail, resolved.target);
    for (var level = currentSkills.level + 1;
        level <= targetSkills.level;
        level++) {
      final stage = _findCostStage(detail.allSkillLevelUpCosts, level);
      for (final cost in stage?.costs ?? const <OperatorCost>[]) {
        _appendCost(materialMap, cost);
      }
    }
    for (var index = 0; index < detail.skills.length; index++) {
      for (var rank = currentSkills.masteries[index] + 1;
          rank <= targetSkills.masteries[index];
          rank++) {
        final stage = _findCostStage(
          detail.skills[index].upgradeCosts,
          _maxSharedSkillLevel + rank,
        );
        for (final cost in stage?.costs ?? const <OperatorCost>[]) {
          _appendCost(materialMap, cost);
        }
      }
    }

    for (final module in _mergeModuleRanges(
      detail,
      resolved.current.modules,
      resolved.target.modules,
    )) {
      if (module.currentStage > module.targetStage) {
        continue;
      }
      final detailModule = detail.modules
          .where((entry) => entry.uniEquipId == module.moduleId)
          .firstOrNull;
      if (detailModule == null) {
        continue;
      }

      for (var stage = module.currentStage + 1;
          stage <= module.targetStage;
          stage++) {
        for (final cost in detailModule.itemCost?[stage.toString()] ??
            const <OperatorCost>[]) {
          _appendCost(materialMap, cost);
        }
      }
    }

    return PlanCostBreakdown(
      valid: true,
      exp: exp,
      materials: _sortedMaterials(materialMap),
      errors: errors,
    );
  }

  @override
  PlanAggregateBreakdown aggregatePlanCostsWithItems(
    List<PlanCostEntry> entries,
    Map<String, ItemEntry> itemsById,
  ) {
    final aggregateMap = <String, PlanMaterialTotal>{};
    final errors = <String>{};
    final issues = <PlanIssue>[];
    var exp = 0.0;
    var operatorCount = 0;

    for (final entry in entries) {
      final result = calculatePlanCostsWithItems(
        entry.detail,
        entry.plan,
        itemsById,
      );
      errors.addAll(result.errors);
      issues.addAll(result.issues);
      if (!result.valid) {
        continue;
      }

      operatorCount += 1;
      exp += result.exp;

      for (final material in result.materials) {
        _appendMaterial(aggregateMap, material);
      }
    }

    return PlanAggregateBreakdown(
      valid: errors.isEmpty,
      exp: exp,
      materials: _sortedMaterials(aggregateMap),
      errors: errors.toList(),
      issues: issues,
      operatorCount: operatorCount,
    );
  }

  @override
  PlanFarmingEstimate estimatePlanFarming(PlanCostBreakdown breakdown) {
    final lmdItem = breakdown.materials
        .where((material) => material.id == lmdItemId)
        .firstOrNull;
    final lmd = lmdItem?.count ?? 0;
    final expRuns = (breakdown.exp / _ls6ExpPerRun).ceil();
    final lmdRuns = (lmd / _ce6LmdPerRun).ceil();

    return PlanFarmingEstimate(
      exp: breakdown.exp,
      lmd: lmd,
      lmdItem: lmdItem,
      expStage: PlanStageEstimate(
        code: 'LS-6',
        runs: expRuns,
        sanity: expRuns * _supplyStageSanity,
      ),
      lmdStage: PlanStageEstimate(
        code: 'CE-6',
        runs: lmdRuns,
        sanity: lmdRuns * _supplyStageSanity,
      ),
      totalSanity: (expRuns + lmdRuns) * _supplyStageSanity,
    );
  }

  @override
  List<PlanMaterialTotal> expandPlanMaterials(
    List<PlanMaterialTotal> materials,
    BuildingFormulaBundle formulas,
    Map<String, ItemEntry> itemsById,
  ) {
    final workshopFormulaByItemId = {
      for (final formula in formulas.workshopFormulas)
        if (formula.formulaType != 'F_ASC') formula.itemId: formula,
    };
    final manufactFormulaByItemId = {
      for (final formula in formulas.manufactFormulas)
        if (formula.formulaType == 'F_ASC') formula.itemId: formula,
    };
    final expanded = <String, PlanMaterialTotal>{};

    for (final material in materials) {
      _appendExpandedMaterial(
        expanded,
        material,
        workshopFormulaByItemId,
        manufactFormulaByItemId,
        itemsById,
        <String>{},
      );
    }

    return expanded.values.toList();
  }

  UserPlanOperatorState _normalizePlanState(
    OperatorDetail detail,
    UserPlanOperatorState state,
    UserPlanOperatorState fallback,
  ) {
    final maxElite = detail.eliteCaps.isEmpty
        ? 0
        : (_maxElite).clamp(0, detail.eliteCaps.length - 1);
    final elite = _clamp(state.elite, 0, maxElite);
    final level = _clamp(state.level, 1, getEliteLevelCap(detail, elite));
    // Plans saved before the skill level was shared hold one level per
    // skill. They collapse to the furthest level any skill had reached, and
    // a level above 7 stays that skill's mastery.
    final skillLevels = _storedSkillLevels(
      detail,
      readSkillState(
        detail,
        state.copyWith(
          skillLevels: [
            for (var index = 0; index < detail.skills.length; index++)
              state.skillLevels.elementAtOrNull(index) ??
                  fallback.skillLevels.elementAtOrNull(index) ??
                  1,
          ],
        ),
      ),
    );
    final modules = [
      for (final module in _mergeModuleFallbacks(
        detail,
        state.modules,
        fallback.modules,
      ))
        UserPlanModule(
          moduleId: module.moduleId,
          currentStage: _clamp(module.currentStage, 0, _maxModuleStage),
          targetStage: _clamp(module.targetStage, 0, _maxModuleStage),
        ),
    ];

    return UserPlanOperatorState(
      elite: elite,
      level: level,
      skillLevels: skillLevels,
      modules: modules,
    );
  }

  /// The stored form of [skills]: one entry per skill (three at least, as
  /// the file always had), the shared level for a skill without mastery and
  /// 7 + rank for one with.
  List<int> _storedSkillLevels(OperatorDetail detail, PlanSkillState skills) {
    final count = math.max(3, detail.skills.length);
    return [
      for (var index = 0; index < count; index++)
        switch (skills.masteries.elementAtOrNull(index) ?? 0) {
          0 => skills.level,
          final rank => _maxSharedSkillLevel + rank,
        },
    ];
  }

  int _maxEliteOf(OperatorDetail detail) =>
      _clamp(detail.eliteCaps.length - 1, 0, _maxElite);

  List<PlanIssue> _validatePlanRange(
    OperatorDetail detail,
    UserPlanOperator plan,
  ) {
    final issues = <PlanIssue>[];
    PlanIssue issue(PlanIssueKind kind, {int? skillIndex, String? moduleName}) {
      return PlanIssue(
        kind: kind,
        operatorId: detail.id,
        operatorName: detail.name,
        skillIndex: skillIndex,
        moduleName: moduleName,
      );
    }

    if (_compareState(plan.current, plan.target) > 0) {
      issues.add(issue(PlanIssueKind.level));
    }

    final current = readSkillState(detail, plan.current);
    final target = readSkillState(detail, plan.target);
    if (current.level > target.level) {
      issues.add(issue(PlanIssueKind.skillLevel));
    }
    for (var index = 0; index < current.masteries.length; index++) {
      if (current.masteries[index] > target.masteries[index]) {
        issues.add(issue(PlanIssueKind.mastery, skillIndex: index));
      }
    }

    for (final module in _mergeModuleRanges(
      detail,
      plan.current.modules,
      plan.target.modules,
    )) {
      if (module.currentStage > module.targetStage) {
        issues.add(
          issue(
            PlanIssueKind.module,
            moduleName: detail.modules
                .where((entry) => entry.uniEquipId == module.moduleId)
                .firstOrNull
                ?.uniEquipName,
          ),
        );
      }
    }

    return issues;
  }

  List<_LevelSegment> _collectLevelSegments(
    OperatorDetail detail,
    UserPlanOperatorState current,
    UserPlanOperatorState target,
  ) {
    final segments = <_LevelSegment>[];

    if (current.elite == target.elite) {
      segments.add(
        _LevelSegment(
          elite: current.elite,
          fromLevel: current.level,
          toLevel: target.level,
        ),
      );
      return segments;
    }

    segments.add(
      _LevelSegment(
        elite: current.elite,
        fromLevel: current.level,
        toLevel: getEliteLevelCap(detail, current.elite),
      ),
    );
    for (var elite = current.elite + 1; elite < target.elite; elite++) {
      segments.add(
        _LevelSegment(
          elite: elite,
          fromLevel: 1,
          toLevel: getEliteLevelCap(detail, elite),
        ),
      );
    }
    segments.add(
      _LevelSegment(
        elite: target.elite,
        fromLevel: 1,
        toLevel: target.level,
      ),
    );

    return segments;
  }

  List<UserPlanModule> _mergeModuleFallbacks(
    OperatorDetail detail,
    List<UserPlanModule> primary,
    List<UserPlanModule> fallback,
  ) {
    return [
      for (final module in detail.modules)
        UserPlanModule(
          moduleId: module.uniEquipId,
          currentStage: primary
                  .where((entry) => entry.moduleId == module.uniEquipId)
                  .firstOrNull
                  ?.currentStage ??
              fallback
                  .where((entry) => entry.moduleId == module.uniEquipId)
                  .firstOrNull
                  ?.currentStage ??
              0,
          targetStage: primary
                  .where((entry) => entry.moduleId == module.uniEquipId)
                  .firstOrNull
                  ?.targetStage ??
              fallback
                  .where((entry) => entry.moduleId == module.uniEquipId)
                  .firstOrNull
                  ?.targetStage ??
              _getMaxModuleStage(module),
        ),
    ];
  }

  /// Deliberate fix over `usePlanCosts.ts`: the Vue `mergeModules` reads
  /// module target stages from the *current* state (always 0), so the Tauri
  /// app never counts module costs. Here current stages come from current and
  /// target stages from target, so module targets affect the totals.
  List<UserPlanModule> _mergeModuleRanges(
    OperatorDetail detail,
    List<UserPlanModule> current,
    List<UserPlanModule> target,
  ) {
    return [
      for (final module in detail.modules)
        UserPlanModule(
          moduleId: module.uniEquipId,
          currentStage: current
                  .where((entry) => entry.moduleId == module.uniEquipId)
                  .firstOrNull
                  ?.currentStage ??
              0,
          targetStage: target
                  .where((entry) => entry.moduleId == module.uniEquipId)
                  .firstOrNull
                  ?.targetStage ??
              _getMaxModuleStage(module),
        ),
    ];
  }

  void _appendExpandedMaterial(
    Map<String, PlanMaterialTotal> expanded,
    PlanMaterialTotal material,
    Map<String, WorkshopFormula> workshopFormulaByItemId,
    Map<String, ManufacturingFormula> manufactFormulaByItemId,
    Map<String, ItemEntry> itemsById,
    Set<String> visiting,
  ) {
    if (visiting.contains(material.id)) {
      _appendMaterial(expanded, material);
      return;
    }

    final workshopFormula = workshopFormulaByItemId[material.id];
    final manufactFormula = manufactFormulaByItemId[material.id];

    if (workshopFormula != null) {
      _appendExpandedByFormula(
        expanded,
        material,
        workshopFormula.costs,
        workshopFormula.count,
        workshopFormula.goldCost,
        workshopFormulaByItemId,
        manufactFormulaByItemId,
        itemsById,
        visiting,
      );
      return;
    }

    if (manufactFormula != null) {
      _appendExpandedByFormula(
        expanded,
        material,
        manufactFormula.costs,
        manufactFormula.count,
        0,
        workshopFormulaByItemId,
        manufactFormulaByItemId,
        itemsById,
        visiting,
      );
      return;
    }

    _appendMaterial(expanded, material);
  }

  void _appendExpandedByFormula(
    Map<String, PlanMaterialTotal> expanded,
    PlanMaterialTotal material,
    List<FormulaCost> costs,
    int outputCount,
    int goldCost,
    Map<String, WorkshopFormula> workshopFormulaByItemId,
    Map<String, ManufacturingFormula> manufactFormulaByItemId,
    Map<String, ItemEntry> itemsById,
    Set<String> visiting,
  ) {
    if (costs.isEmpty && goldCost <= 0) {
      _appendMaterial(expanded, material);
      return;
    }

    final requiredCrafts =
        (material.count / (outputCount < 1 ? 1 : outputCount)).ceil();
    final nextVisiting = {...visiting, material.id};
    for (final cost in costs) {
      _appendExpandedCost(
        expanded,
        cost,
        requiredCrafts,
        workshopFormulaByItemId,
        manufactFormulaByItemId,
        itemsById,
        nextVisiting,
      );
    }
    if (goldCost > 0) {
      _appendExpandedCost(
        expanded,
        const FormulaCost(id: lmdItemId, count: 0, type: 'MATERIAL'),
        requiredCrafts,
        workshopFormulaByItemId,
        manufactFormulaByItemId,
        itemsById,
        nextVisiting,
        countOverride: goldCost.toDouble(),
      );
    }
  }

  void _appendExpandedCost(
    Map<String, PlanMaterialTotal> expanded,
    FormulaCost cost,
    int multiplier,
    Map<String, WorkshopFormula> workshopFormulaByItemId,
    Map<String, ManufacturingFormula> manufactFormulaByItemId,
    Map<String, ItemEntry> itemsById,
    Set<String> visiting, {
    double? countOverride,
  }) {
    final item = itemsById[cost.id];
    final nextMaterial = PlanMaterialTotal(
      id: cost.id,
      name: item?.name.trim().isNotEmpty == true ? item!.name : cost.id,
      iconId: item?.iconId,
      rarity: item?.rarity,
      type: item?.itemType,
      count: (countOverride ?? cost.count) * multiplier,
    );
    _appendExpandedMaterial(
      expanded,
      nextMaterial,
      workshopFormulaByItemId,
      manufactFormulaByItemId,
      itemsById,
      visiting,
    );
  }
}

class PlanMaterialTotal {
  const PlanMaterialTotal({
    required this.id,
    required this.name,
    this.iconId,
    this.rarity,
    this.type,
    required this.count,
  });

  final String id;
  final String name;
  final String? iconId;
  final String? rarity;
  final String? type;
  final double count;

  PlanMaterialTotal copyWithCount(double count) {
    return PlanMaterialTotal(
      id: id,
      name: name,
      iconId: iconId,
      rarity: rarity,
      type: type,
      count: count,
    );
  }
}

/// An operator's skill levels as the game counts them: one level (1-7)
/// shared by all its skills, and a mastery rank (0-3) per skill. The plan
/// file keeps one number per skill instead (1-10, where 8-10 are the
/// ranks); `PlanCostService.readSkillState` reads it into this form.
class PlanSkillState {
  const PlanSkillState({required this.level, required this.masteries});

  /// 1-7; 7 as soon as one skill has a mastery.
  final int level;

  /// One rank per skill of the operator, in skill order.
  final List<int> masteries;

  bool get hasMastery => masteries.any((rank) => rank > 0);
}

/// What makes a plan uncountable: a part of the current state that is
/// further than its target.
enum PlanIssueKind { level, skillLevel, mastery, module }

class PlanIssue {
  const PlanIssue({
    required this.kind,
    required this.operatorId,
    required this.operatorName,
    this.skillIndex,
    this.moduleName,
  });

  final PlanIssueKind kind;
  final String operatorId;
  final String operatorName;

  /// The skill of a [PlanIssueKind.mastery] issue, from 0.
  final int? skillIndex;

  /// The module of a [PlanIssueKind.module] issue.
  final String? moduleName;

  /// The Korean sentence [PlanCostBreakdown.errors] has always carried;
  /// screens word the issue in their own locale.
  String get legacyMessage => switch (kind) {
        PlanIssueKind.level => '$operatorName: 초기 육성 단계가 목표보다 높습니다.',
        PlanIssueKind.skillLevel => '$operatorName: 초기 스킬 레벨이 목표보다 높습니다.',
        PlanIssueKind.mastery =>
          '$operatorName: 스킬 ${(skillIndex ?? 0) + 1}의 초기 레벨이 목표보다 높습니다.',
        PlanIssueKind.module => '$operatorName: 모듈 단계 설정이 올바르지 않습니다.',
      };
}

class PlanCostBreakdown {
  const PlanCostBreakdown({
    required this.valid,
    required this.exp,
    required this.materials,
    required this.errors,
    this.issues = const [],
  });

  final bool valid;
  final double exp;
  final List<PlanMaterialTotal> materials;

  /// [issues] as Korean sentences, without repeats.
  final List<String> errors;

  /// Why the plan (or, in an aggregate, some of its operators) could not be
  /// counted; empty when [valid].
  final List<PlanIssue> issues;
}

class PlanAggregateBreakdown extends PlanCostBreakdown {
  const PlanAggregateBreakdown({
    required super.valid,
    required super.exp,
    required super.materials,
    required super.errors,
    super.issues,
    required this.operatorCount,
  });

  final int operatorCount;
}

class PlanFarmingEstimate {
  const PlanFarmingEstimate({
    required this.exp,
    required this.lmd,
    required this.lmdItem,
    required this.expStage,
    required this.lmdStage,
    required this.totalSanity,
  });

  final double exp;
  final double lmd;
  final PlanMaterialTotal? lmdItem;
  final PlanStageEstimate expStage;
  final PlanStageEstimate lmdStage;
  final int totalSanity;
}

class PlanStageEstimate {
  const PlanStageEstimate({
    required this.code,
    required this.runs,
    required this.sanity,
  });

  final String code;
  final int runs;
  final int sanity;
}

class PlanCostEntry {
  const PlanCostEntry({
    required this.detail,
    required this.plan,
  });

  final OperatorDetail detail;
  final UserPlanOperator plan;
}

class _LevelSegment {
  const _LevelSegment({
    required this.elite,
    required this.fromLevel,
    required this.toLevel,
  });

  final int elite;
  final int fromLevel;
  final int toLevel;
}

OperatorUpgradeCostStage? _findCostStage(
  List<OperatorUpgradeCostStage> stages,
  int level,
) {
  for (final stage in stages) {
    if (stage.level == level) {
      return stage;
    }
  }
  return null;
}

void _appendCost(
  Map<String, PlanMaterialTotal> materialMap,
  OperatorCost cost,
) {
  _appendNamedMaterial(
    materialMap,
    cost.id,
    cost.itemName?.trim().isNotEmpty == true ? cost.itemName! : cost.id,
    cost.count,
    cost.itemIconId,
    cost.itemRarity,
    cost.itemType,
  );
}

void _appendNamedMaterial(
  Map<String, PlanMaterialTotal> materialMap,
  String id,
  String name,
  double count, [
  String? iconId,
  String? rarity,
  String? type,
]) {
  if (count <= 0) {
    return;
  }
  final existing = materialMap[id];
  if (existing != null) {
    materialMap[id] = existing.copyWithCount(existing.count + count);
    return;
  }
  materialMap[id] = PlanMaterialTotal(
    id: id,
    name: name,
    iconId: iconId,
    rarity: rarity,
    type: type,
    count: count,
  );
}

void _appendVirtualItemMaterial(
  Map<String, PlanMaterialTotal> materialMap,
  Map<String, ItemEntry> itemsById,
  String itemId,
  double count,
) {
  final item = itemsById[itemId];
  _appendNamedMaterial(
    materialMap,
    itemId,
    item?.name.trim().isNotEmpty == true ? item!.name : itemId,
    count,
    item?.iconId,
    item?.rarity,
    item?.itemType,
  );
}

void _appendMaterial(
  Map<String, PlanMaterialTotal> materialMap,
  PlanMaterialTotal material,
) {
  final existing = materialMap[material.id];
  if (existing != null) {
    materialMap[material.id] = existing.copyWithCount(
      existing.count + material.count,
    );
    return;
  }
  materialMap[material.id] = material;
}

List<PlanMaterialTotal> _sortedMaterials(
  Map<String, PlanMaterialTotal> materialMap,
) {
  return materialMap.values.toList()..sort(_comparePlanMaterials);
}

int _comparePlanMaterials(PlanMaterialTotal left, PlanMaterialTotal right) {
  final tierCompare = _getMaterialTier(right) - _getMaterialTier(left);
  if (tierCompare != 0) {
    return tierCompare;
  }
  final countCompare = right.count.compareTo(left.count);
  if (countCompare != 0) {
    return countCompare;
  }
  return left.name.compareTo(right.name);
}

int _getMaterialTier(PlanMaterialTotal material) {
  final matched = RegExp(r'\d+').firstMatch(material.rarity ?? '');
  return matched == null ? 0 : int.parse(matched.group(0)!);
}

int _compareState(UserPlanOperatorState left, UserPlanOperatorState right) {
  if (left.elite != right.elite) {
    return left.elite - right.elite;
  }
  return left.level - right.level;
}

int _getMaxModuleStage(OperatorModule module) =>
    _clamp(module.maxStage, 0, _maxModuleStage);

List<int> _buildDefaultSkillLevels(int skillCount) {
  return List.filled(skillCount > 3 ? skillCount : 3, 1);
}

int _clamp(int value, int min, int max) {
  if (max < min) {
    return min;
  }
  if (value < min) {
    return min;
  }
  if (value > max) {
    return max;
  }
  return value;
}
