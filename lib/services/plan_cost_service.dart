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

/// An operator as a plan sees it: an [OperatorDetail] and what its plan has
/// to know besides. The [PlanCostService] and everything built on it take
/// this wherever they take a detail; a plain detail is an operator that needs
/// none of it.
class PlanOperatorDetail extends OperatorDetail {
  /// [detail] with its own modules only. A form ([baseId]) is trained with
  /// its base operator: it loses the tables of what the two share, so that
  /// nothing can charge the level, the promotions or the skill level twice.
  PlanOperatorDetail.of(
    OperatorDetail detail, {
    this.baseId,
    this.formModuleIds = const {},
    this.extrasFailed = false,
  }) : super(
          id: detail.id,
          name: detail.name,
          codename: detail.codename,
          rarity: detail.rarity,
          profession: detail.profession,
          branch: detail.branch,
          teams: detail.teams,
          nations: detail.nations,
          groups: detail.groups,
          baTags: detail.baTags,
          baApplied: detail.baApplied,
          thumbnailHue: detail.thumbnailHue,
          releaseOrder: detail.releaseOrder,
          unreleasedSource: detail.unreleasedSource,
          quote: detail.quote,
          tags: detail.tags,
          traits: detail.traits,
          talents: detail.talents,
          potentials: detail.potentials,
          modules: detail.modules,
          archetypeDescription: detail.archetypeDescription,
          eliteCaps: baseId == null ? detail.eliteCaps : const [],
          eliteExpCosts: baseId == null ? detail.eliteExpCosts : const [],
          eliteUpgradeGoldCosts:
              baseId == null ? detail.eliteUpgradeGoldCosts : const [],
          eliteEvolveGoldCosts:
              baseId == null ? detail.eliteEvolveGoldCosts : const [],
          eliteEvolveCosts: baseId == null ? detail.eliteEvolveCosts : const [],
          allSkillLevelUpCosts:
              baseId == null ? detail.allSkillLevelUpCosts : const [],
          stats: detail.stats,
          skills: detail.skills,
          tokens: detail.tokens,
          facets: detail.facets,
          baseSkills: detail.baseSkills,
          trustBonus: detail.trustBonus,
        );

  /// The operator this one is another class of (Amiya's forms); null for an
  /// operator of its own.
  final String? baseId;

  /// Modules the game lists under this operator although they belong to its
  /// forms. A plan of the operator drops them; the forms have their own.
  final Set<String> formModuleIds;

  /// Whether the modules of a region ahead may be missing in [modules],
  /// because their data could not be loaded.
  final bool extrasFailed;

  bool get isForm => baseId != null;
}

/// Whether [detail] is another class of an operator, whose plan has only
/// masteries and modules.
bool isPlanForm(OperatorDetail detail) =>
    detail is PlanOperatorDetail && detail.isForm;

/// The modules of [state] that [detail] knows nothing of. The region may lack
/// them, or the data of a region ahead may not be loaded: a plan keeps them
/// as they are and never charges them.
List<UserPlanModule> unknownPlanModules(
  OperatorDetail detail,
  UserPlanOperatorState state,
) {
  final known = {
    for (final module in detail.modules) module.uniEquipId,
    if (detail is PlanOperatorDetail) ...detail.formModuleIds,
  };
  return [
    for (final module in state.modules)
      if (known.add(module.moduleId)) module,
  ];
}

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
  /// stage. No part of the target ends below the current state. Modules the
  /// region does not have yet ([OperatorModule.unreleasedSource]) stay at
  /// their target: only the user puts one into a plan.
  UserPlanOperator maximizePlanTarget(
    OperatorDetail detail,
    UserPlanOperator plan,
  );

  /// [plan] with the target's elite phase and level set to [elite] and
  /// [level], or to the nearest the operator reaches (a 3-star operator has
  /// no Elite 2). This sets the target, so one that was further comes down
  /// to it; a current state that is already further becomes the target
  /// instead, which ends that operator's level plan. Skill and module
  /// targets are left alone.
  UserPlanOperator setPlanTargetLevel(
    OperatorDetail detail,
    UserPlanOperator plan, {
    required int elite,
    required int level,
  });

  /// [plan] with every part of its target raised to at least the current
  /// state: level, skill level, masteries and module stages.
  UserPlanOperator raiseTargetToCurrent(
    OperatorDetail detail,
    UserPlanOperator plan,
  );

  /// [plan] with its target raised to [other] wherever that is higher, each
  /// part on its own; the elite phase and its level are one part.
  UserPlanOperator mergeTarget(
    OperatorDetail detail,
    UserPlanOperator plan,
    UserPlanOperatorState other,
  );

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

  /// Runs of the supply stages for what the inventory in [itemsById] does
  /// not cover: EXP beyond the owned battle records, LMD beyond the owned
  /// LMD. Without [itemsById] nothing counts as owned.
  PlanFarmingEstimate estimatePlanFarming(
    PlanCostBreakdown breakdown, {
    Map<String, ItemEntry> itemsById = const {},
  });

  /// Runs of the two supply stages for [exp] EXP and [lmd] LMD: the estimate
  /// that needs no drop statistics.
  PlanSupplyRuns estimateSupplyRuns({required double exp, required double lmd});

  /// [exp] against the battle records in [itemsById] (the items with an
  /// `expValue`).
  PlanExpRecords estimateExpRecords(
    double exp,
    Map<String, ItemEntry> itemsById,
  );

  List<PlanMaterialTotal> expandPlanMaterials(
    List<PlanMaterialTotal> materials,
    BuildingFormulaBundle formulas,
    Map<String, ItemEntry> itemsById,
  );

  /// What [breakdown] needs against what [itemsById] says is owned, per
  /// item. With [formulas], the missing part of a craftable item is passed
  /// down to its ingredients (and the LMD of the recipe), owned ingredients
  /// first: see [PlanShortageEntry.crafted].
  PlanShortage computeShortage(
    PlanCostBreakdown breakdown,
    Map<String, ItemEntry> itemsById, {
    BuildingFormulaBundle? formulas,
  });

  /// EXP and LMD of every elite phase of [detail], from level 1 to the
  /// phase's cap. The numbers depend on the rarity alone.
  PlanLevelCostReference levelCostReference(OperatorDetail detail);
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
    // A form's skills are at the level of its base operator, whose plan has
    // it. Masteries are the form's own, and need level 7.
    var level = isPlanForm(detail) ? getMaxSkillLevel(detail) : 1;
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
    if (isPlanForm(detail)) {
      return state;
    }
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
    final skillLevels = _buildDefaultSkillLevels(
      detail.skills.length,
      isPlanForm(detail) ? _maxSharedSkillLevel : 1,
    );
    return UserPlanOperator(
      operatorId: detail.id,
      current: UserPlanOperatorState(
        elite: 0,
        level: 1,
        skillLevels: skillLevels,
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
        skillLevels: skillLevels,
        modules: [
          for (final module in detail.modules)
            UserPlanModule(
              moduleId: module.uniEquipId,
              currentStage: 0,
              targetStage: _defaultModuleTarget(module),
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
              module.unreleasedSource == null
                  ? _getMaxModuleStage(module)
                  : resolved.target.module(module.uniEquipId)?.targetStage ?? 0,
              current.module(module.uniEquipId)?.currentStage ?? 0,
            ),
          ),
        ...unknownPlanModules(detail, resolved.target),
      ],
    );
    return resolved.copyWith(target: target);
  }

  @override
  UserPlanOperator setPlanTargetLevel(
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
  UserPlanOperator raiseTargetToCurrent(
    OperatorDetail detail,
    UserPlanOperator plan,
  ) {
    final resolved = resolvePlanOperator(detail, plan);
    return resolved.copyWith(
      target: _higherState(
        detail,
        resolved.target,
        resolved.current,
        moduleStage: (module) => module.currentStage,
      ),
    );
  }

  @override
  UserPlanOperator mergeTarget(
    OperatorDetail detail,
    UserPlanOperator plan,
    UserPlanOperatorState other,
  ) {
    final resolved = resolvePlanOperator(detail, plan);
    final merged = _higherState(
      detail,
      resolved.target,
      other,
      moduleStage: (module) => module.targetStage,
    );
    return resolved.copyWith(
      target: merged.copyWith(
        modules: [
          ...merged.modules,
          for (final module in unknownPlanModules(detail, other))
            if (merged.module(module.moduleId) == null) module,
        ],
      ),
    );
  }

  /// [target] with each part replaced by that of [other] where it is
  /// further; [moduleStage] reads the stage of a module of [other]. A module
  /// [other] does not list has stage 0 there.
  UserPlanOperatorState _higherState(
    OperatorDetail detail,
    UserPlanOperatorState target,
    UserPlanOperatorState other, {
    required int Function(UserPlanModule module) moduleStage,
  }) {
    final level = _compareState(other, target) > 0 ? other : target;
    final left = readSkillState(detail, target);
    final right = readSkillState(detail, other);
    return UserPlanOperatorState(
      elite: level.elite,
      level: level.level,
      skillLevels: _storedSkillLevels(
        detail,
        PlanSkillState(
          level: math.max(left.level, right.level),
          masteries: [
            for (var index = 0; index < left.masteries.length; index++)
              math.max(left.masteries[index], right.masteries[index]),
          ],
        ),
      ),
      modules: [
        for (final module in target.modules)
          UserPlanModule(
            moduleId: module.moduleId,
            currentStage: module.currentStage,
            targetStage: math.max(
              module.targetStage,
              switch (other.module(module.moduleId)) {
                final entry? => moduleStage(entry),
                null => 0,
              },
            ),
          ),
      ],
    );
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
    final aheadMap = <String, PlanMaterialTotal>{};
    var aheadModules = 0;
    final aheadMissing = detail is PlanOperatorDetail && detail.extrasFailed
        ? unknownPlanModules(detail, resolved.target)
            .where(
              (module) =>
                  module.targetStage >
                  (resolved.current.module(module.moduleId)?.currentStage ?? 0),
            )
            .length
        : 0;
    var exp = 0.0;

    if (issues.isNotEmpty) {
      return PlanCostBreakdown(
        valid: false,
        exp: exp,
        materials: const [],
        errors: errors,
        issues: issues,
        ahead: PlanAheadCosts(missing: aheadMissing),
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

      final isAhead = detailModule.unreleasedSource != null;
      if (isAhead && module.currentStage < module.targetStage) {
        aheadModules++;
      }
      for (var stage = module.currentStage + 1;
          stage <= module.targetStage;
          stage++) {
        for (final cost in detailModule.itemCost?[stage.toString()] ??
            const <OperatorCost>[]) {
          _appendCost(materialMap, cost);
          if (isAhead) {
            _appendCost(aheadMap, cost);
          }
        }
      }
    }

    return PlanCostBreakdown(
      valid: true,
      exp: exp,
      materials: _sortedMaterials(materialMap),
      errors: errors,
      ahead: PlanAheadCosts(
        modules: aheadModules,
        materials: _sortedMaterials(aheadMap),
        missing: aheadMissing,
      ),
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
    final aheadMap = <String, PlanMaterialTotal>{};
    var aheadModules = 0;
    var aheadMissing = 0;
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
      aheadMissing += result.ahead.missing;
      if (!result.valid) {
        continue;
      }

      operatorCount += 1;
      exp += result.exp;

      for (final material in result.materials) {
        _appendMaterial(aggregateMap, material);
      }
      aheadModules += result.ahead.modules;
      for (final material in result.ahead.materials) {
        _appendMaterial(aheadMap, material);
      }
    }

    return PlanAggregateBreakdown(
      valid: errors.isEmpty,
      exp: exp,
      materials: _sortedMaterials(aggregateMap),
      errors: errors.toList(),
      issues: issues,
      operatorCount: operatorCount,
      ahead: PlanAheadCosts(
        modules: aheadModules,
        materials: _sortedMaterials(aheadMap),
        missing: aheadMissing,
      ),
    );
  }

  @override
  PlanFarmingEstimate estimatePlanFarming(
    PlanCostBreakdown breakdown, {
    Map<String, ItemEntry> itemsById = const {},
  }) {
    final lmdItem = breakdown.materials
        .where((material) => material.id == lmdItemId)
        .firstOrNull;
    final lmd = lmdItem?.count ?? 0;
    final lmdShortage = math.max<double>(
      0,
      lmd - (itemsById[lmdItem?.id ?? lmdItemId]?.ownedCount ?? 0),
    );
    final expRecords = estimateExpRecords(breakdown.exp, itemsById);
    final supply = estimateSupplyRuns(
      exp: expRecords.shortage,
      lmd: lmdShortage,
    );

    return PlanFarmingEstimate(
      exp: breakdown.exp,
      lmd: lmd,
      lmdItem: lmdItem,
      expStage: supply.exp,
      lmdStage: supply.lmd,
      totalSanity: supply.sanity,
      expRecords: expRecords,
      lmdShortage: lmdShortage,
    );
  }

  @override
  PlanSupplyRuns estimateSupplyRuns({
    required double exp,
    required double lmd,
  }) {
    final expRuns = (exp / _ls6ExpPerRun).ceil();
    final lmdRuns = (lmd / _ce6LmdPerRun).ceil();
    return PlanSupplyRuns(
      exp: PlanStageEstimate(
        code: 'LS-6',
        runs: expRuns,
        sanity: expRuns * _supplyStageSanity,
      ),
      lmd: PlanStageEstimate(
        code: 'CE-6',
        runs: lmdRuns,
        sanity: lmdRuns * _supplyStageSanity,
      ),
    );
  }

  @override
  PlanExpRecords estimateExpRecords(
    double exp,
    Map<String, ItemEntry> itemsById,
  ) {
    final items = [
      for (final item in itemsById.values)
        if (item.expValue > 0) item,
    ]..sort((left, right) {
        final byValue = right.expValue.compareTo(left.expValue);
        return byValue != 0 ? byValue : left.itemId.compareTo(right.itemId);
      });
    var ownedExp = 0.0;
    for (final item in items) {
      ownedExp += item.expValue * item.ownedCount;
    }
    final counts = _recordCounts(
      math.max<double>(0, exp - ownedExp),
      [for (final item in items) item.expValue],
    );
    return PlanExpRecords(
      need: exp,
      ownedExp: ownedExp,
      records: [
        for (var index = 0; index < items.length; index++)
          PlanExpRecord(item: items[index], short: counts[index]),
      ],
    );
  }

  /// The fewest records worth [exp] or a little more, per value of [values]
  /// (largest first). The game's values are all multiples of the smallest
  /// (2000, 1000, 400, 200), which makes the mix exact to one small record.
  List<int> _recordCounts(double exp, List<int> values) {
    if (values.isEmpty) {
      return const [];
    }
    final smallest = values.last;
    if (values.every((value) => value % smallest == 0)) {
      var units = (exp / smallest).ceil();
      return [
        for (final value in values)
          () {
            final count = units ~/ (value ~/ smallest);
            units -= count * (value ~/ smallest);
            return count;
          }(),
      ];
    }
    var rest = exp;
    return [
      for (var index = 0; index < values.length; index++)
        () {
          final count = index == values.length - 1
              ? (rest / values[index]).ceil()
              : rest ~/ values[index];
          rest = math.max(0, rest - count * values[index]);
          return count;
        }(),
    ];
  }

  @override
  PlanLevelCostReference levelCostReference(OperatorDetail detail) {
    return PlanLevelCostReference(
      rarity: detail.rarity,
      phases: [
        for (var elite = 0; elite < detail.eliteCaps.length; elite++)
          PlanLevelCostPhase(
            elite: elite,
            levelCap: detail.eliteCaps[elite],
            exp: _sumLevels(
              detail.eliteExpCosts.elementAtOrNull(elite),
              detail.eliteCaps[elite],
            ),
            lmd: _sumLevels(
              detail.eliteUpgradeGoldCosts.elementAtOrNull(elite),
              detail.eliteCaps[elite],
            ),
            promotionLmd: elite == 0
                ? 0
                : detail.eliteEvolveGoldCosts.elementAtOrNull(elite - 1) ?? 0,
          ),
      ],
    );
  }

  /// The cost of level 1 to [cap]: entry `n - 1` of [table] is the step from
  /// level `n` to `n + 1`.
  int _sumLevels(List<int>? table, int cap) {
    var sum = 0;
    for (var level = 1; level < cap; level++) {
      sum += table?.elementAtOrNull(level - 1) ?? 0;
    }
    return sum;
  }

  @override
  PlanShortage computeShortage(
    PlanCostBreakdown breakdown,
    Map<String, ItemEntry> itemsById, {
    BuildingFormulaBundle? formulas,
  }) {
    final recipes = formulas == null
        ? const <String, _Recipe>{}
        : _recipesByItemId(formulas);
    final need = <String, double>{
      for (final material in breakdown.materials) material.id: material.count,
    };

    // A recipe only adds to the needs of its ingredients, which sit deeper
    // in the crafting tree: going through the items from the top down, each
    // one's need is complete when its turn comes.
    final depths = <String, int>{};
    int depthOf(String itemId, Set<String> path) {
      final known = depths[itemId];
      if (known != null) {
        return known;
      }
      final recipe = recipes[itemId];
      if (recipe == null || path.contains(itemId)) {
        return 0;
      }
      var depth = 0;
      for (final cost in recipe.costs) {
        depth = math.max(depth, depthOf(cost.id, {...path, itemId}) + 1);
      }
      return depths[itemId] = depth;
    }

    final entries = <String, PlanShortageEntry>{};
    while (true) {
      String? next;
      var nextDepth = -1;
      for (final itemId in need.keys) {
        if (entries.containsKey(itemId)) {
          continue;
        }
        final depth = depthOf(itemId, const {});
        if (depth > nextDepth) {
          next = itemId;
          nextDepth = depth;
        }
      }
      if (next == null) {
        break;
      }

      final owned = itemsById[next]?.ownedCount ?? 0;
      final short = math.max<double>(0, need[next]! - owned);
      final recipe = recipes[next];
      var crafted = 0.0;
      if (recipe != null && short > 0) {
        final crafts = (short / recipe.outputCount).ceil();
        crafted = short;
        for (final cost in recipe.costs) {
          // An ingredient that was settled already is part of a recipe
          // loop; its entry stays as it is.
          if (!entries.containsKey(cost.id)) {
            need[cost.id] = (need[cost.id] ?? 0) + cost.count * crafts;
          }
        }
        if (recipe.goldCost > 0 && !entries.containsKey(lmdItemId)) {
          need[lmdItemId] = (need[lmdItemId] ?? 0) + recipe.goldCost * crafts;
        }
      }
      entries[next] = PlanShortageEntry(
        itemId: next,
        need: need[next]!,
        owned: owned,
        crafted: crafted,
      );
    }

    return PlanShortage(
      entries: entries,
      exp: estimateExpRecords(breakdown.exp, itemsById),
      expanded: formulas != null,
      complete: breakdown.valid,
    );
  }

  /// The recipe of an item, chosen as [expandPlanMaterials] does: its
  /// workshop formula (chip conversions go both ways and are left out),
  /// else the factory formula of a dual chip.
  Map<String, _Recipe> _recipesByItemId(BuildingFormulaBundle formulas) {
    final recipes = <String, _Recipe>{};
    for (final formula in formulas.manufactFormulas) {
      if (formula.formulaType == 'F_ASC' && formula.costs.isNotEmpty) {
        recipes[formula.itemId] = _Recipe(
          costs: formula.costs,
          outputCount: math.max(1, formula.count),
          goldCost: 0,
        );
      }
    }
    for (final formula in formulas.workshopFormulas) {
      if (formula.formulaType != 'F_ASC' &&
          (formula.costs.isNotEmpty || formula.goldCost > 0)) {
        recipes[formula.itemId] = _Recipe(
          costs: formula.costs,
          outputCount: math.max(1, formula.count),
          goldCost: formula.goldCost,
        );
      }
    }
    return recipes;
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
      ...unknownPlanModules(detail, state),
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
              _defaultModuleTarget(module),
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
              _defaultModuleTarget(module),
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
    this.ahead = const PlanAheadCosts(),
  });

  final bool valid;
  final double exp;
  final List<PlanMaterialTotal> materials;

  /// [issues] as Korean sentences, without repeats.
  final List<String> errors;

  /// Why the plan (or, in an aggregate, some of its operators) could not be
  /// counted; empty when [valid].
  final List<PlanIssue> issues;

  /// What of [materials] is for modules the region does not have yet.
  final PlanAheadCosts ahead;
}

/// The part of a plan's cost that is for modules of a region ahead.
class PlanAheadCosts {
  const PlanAheadCosts({
    this.modules = 0,
    this.materials = const [],
    this.missing = 0,
  });

  /// The modules the plan still raises.
  final int modules;

  /// Counted in the plan's materials too.
  final List<PlanMaterialTotal> materials;

  /// Modules of the plan whose data could not be loaded. Their cost is not
  /// in the plan's.
  final int missing;
}

class PlanAggregateBreakdown extends PlanCostBreakdown {
  const PlanAggregateBreakdown({
    required super.valid,
    required super.exp,
    required super.materials,
    required super.errors,
    super.issues,
    super.ahead,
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
    PlanExpRecords? expRecords,
    double? lmdShortage,
  })  : expRecords = expRecords ?? const PlanExpRecords(),
        lmdShortage = lmdShortage ?? lmd;

  /// EXP and LMD the plan needs, whatever is owned.
  final double exp;
  final double lmd;
  final PlanMaterialTotal? lmdItem;

  /// Runs for the part the inventory does not cover.
  final PlanStageEstimate expStage;
  final PlanStageEstimate lmdStage;
  final int totalSanity;

  /// [exp] against the owned battle records.
  final PlanExpRecords expRecords;

  /// `max(0, lmd - owned LMD)`.
  final double lmdShortage;
}

/// The EXP a plan needs, set against the battle records the user owns.
class PlanExpRecords {
  const PlanExpRecords({
    this.need = 0,
    this.ownedExp = 0,
    this.records = const [],
  });

  final double need;

  /// What the owned records are worth together.
  final double ownedExp;

  /// The region's battle records, largest first; empty when its data names
  /// none (then nothing counts as owned).
  final List<PlanExpRecord> records;

  double get shortage => math.max(0, need - ownedExp);

  /// The largest record, in which [needInLargest] and [shortageInLargest]
  /// count.
  ItemEntry? get largest => records.firstOrNull?.item;

  /// [need] in records of the largest kind, rounded up.
  int get needInLargest => _inLargest(need);

  /// [shortage] in records of the largest kind, rounded up.
  int get shortageInLargest => _inLargest(shortage);

  int _inLargest(double exp) {
    final value = largest?.expValue ?? 0;
    return value <= 0 ? 0 : (exp / value).ceil();
  }
}

/// One kind of battle record in a [PlanExpRecords].
class PlanExpRecord {
  const PlanExpRecord({required this.item, required this.short});

  /// The record, with its `expValue` and `ownedCount`.
  final ItemEntry item;

  /// How many of this kind the shortage comes to when it is made up of as
  /// few records as possible.
  final int short;
}

/// EXP and LMD of raising an operator of one rarity through its elite
/// phases.
class PlanLevelCostReference {
  const PlanLevelCostReference({required this.rarity, required this.phases});

  final int rarity;
  final List<PlanLevelCostPhase> phases;

  int get exp => phases.fold(0, (sum, phase) => sum + phase.exp);

  /// Level-ups and promotions together.
  int get lmd =>
      phases.fold(0, (sum, phase) => sum + phase.lmd + phase.promotionLmd);
}

class PlanLevelCostPhase {
  const PlanLevelCostPhase({
    required this.elite,
    required this.levelCap,
    required this.exp,
    required this.lmd,
    required this.promotionLmd,
  });

  final int elite;
  final int levelCap;

  /// EXP and LMD of level 1 to [levelCap] in this phase.
  final int exp;
  final int lmd;

  /// LMD of the promotion into this phase; 0 for Elite 0. The promotion's
  /// materials differ per operator and are not part of the reference.
  final int promotionLmd;
}

/// What a plan needs against what is owned, per item.
class PlanShortage {
  const PlanShortage({
    this.entries = const {},
    this.exp = const PlanExpRecords(),
    this.expanded = false,
    this.complete = true,
  });

  /// By item id, LMD included. EXP is in [exp]: no single battle record is
  /// what the plan needs.
  final Map<String, PlanShortageEntry> entries;
  final PlanExpRecords exp;

  /// Whether craftable items were passed down to their ingredients.
  final bool expanded;

  /// False when an operator of the plan could not be counted (its current
  /// state is past its target) and is missing from the numbers.
  final bool complete;

  bool get isEmpty => entries.isEmpty && exp.need <= 0;

  /// How many of [itemId] are still to be obtained; 0 for an item the plan
  /// does not use.
  double shortOf(String itemId) => entries[itemId]?.toObtain ?? 0;
}

class PlanShortageEntry {
  const PlanShortageEntry({
    required this.itemId,
    required this.need,
    required this.owned,
    this.crafted = 0,
  });

  final String itemId;

  /// What the plan uses of the item; in an expanded shortage also what the
  /// recipes of the items above it use.
  final double need;
  final int owned;

  /// Of [short], how many a recipe covers: their ingredients carry the need
  /// instead. 0 unless the shortage is expanded and the item is craftable.
  final double crafted;

  /// `max(0, need - owned)`.
  double get short => math.max(0, need - owned);

  /// What is left to obtain as this very item.
  double get toObtain => short - crafted;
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

/// Runs of the EXP and the LMD supply stage.
class PlanSupplyRuns {
  const PlanSupplyRuns({required this.exp, required this.lmd});

  final PlanStageEstimate exp;
  final PlanStageEstimate lmd;

  int get sanity => exp.sanity + lmd.sanity;
}

class PlanCostEntry {
  const PlanCostEntry({
    required this.detail,
    required this.plan,
  });

  final OperatorDetail detail;
  final UserPlanOperator plan;
}

class _Recipe {
  const _Recipe({
    required this.costs,
    required this.outputCount,
    required this.goldCost,
  });

  final List<FormulaCost> costs;
  final int outputCount;
  final int goldCost;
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

/// The target of a module a plan does not name: its last stage, or none for
/// one the region does not have yet, which would otherwise raise the cost of
/// every plan of its operator.
int _defaultModuleTarget(OperatorModule module) =>
    module.unreleasedSource == null ? _getMaxModuleStage(module) : 0;

List<int> _buildDefaultSkillLevels(int skillCount, int level) {
  return List.filled(skillCount > 3 ? skillCount : 3, level);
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
