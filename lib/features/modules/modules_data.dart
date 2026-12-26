import '../../domain/account_profile.dart';
import '../../domain/operator.dart';
import '../../domain/region_snapshot.dart';
import '../../domain/stage.dart';
import '../../services/module_mission_rules.dart';
import '../../services/operator_stats.dart';
import '../shared/operator_search.dart';

/// Where the imported account stands with a module.
enum ModuleAccess {
  /// No account is imported.
  unknown,
  notOwned,

  /// Owned, below the module's promotion or level.
  training,

  /// High enough and not unlocked yet.
  ready,
  unlocked,
}

/// A module behind missions, with its operator.
class ModuleEntry {
  ModuleEntry(this.operator, this.module)
      : missions = [
          for (final mission in module.missions)
            ModuleStageMission(
              operator: operator,
              module: module,
              mission: mission,
            ),
        ];

  final OperatorDetail operator;
  final OperatorModule module;

  /// In the game's order, with and without a stage.
  final List<ModuleStageMission> missions;

  ModuleAccess accessIn(AccountProfile? account) =>
      moduleAccess(missions.first, account);
}

/// Where [account] stands with the module of [mission].
ModuleAccess moduleAccess(
  ModuleStageMission mission,
  AccountProfile? account,
) {
  if (account == null) {
    return ModuleAccess.unknown;
  }
  // Amiya's modules are filed under one operator in the snapshot, and under
  // one per form in the account.
  final owned =
      account.operator(mission.formId) ?? account.operator(mission.operator.id);
  if (owned == null) {
    return ModuleAccess.notOwned;
  }
  final module = mission.module;
  if ((owned.modules[module.uniEquipId] ?? 0) > 0) {
    return ModuleAccess.unlocked;
  }
  return operatorModuleUsableAt(module, owned.elite, owned.level)
      ? ModuleAccess.ready
      : ModuleAccess.training;
}

/// The missions bound to one stage.
class ModuleStageGroup {
  const ModuleStageGroup({
    required this.stageId,
    required this.stage,
    required this.missions,
  });

  final String stageId;

  /// Null when the region does not have the stage (a mission of an operator
  /// it has not released either).
  final StageSummary? stage;
  final List<(ModuleEntry, ModuleStageMission)> missions;

  /// [missions] that [keep] takes, in runs.
  ModuleStagePlan plan([bool Function(ModuleEntry entry)? keep]) {
    final released = <ModuleStageMission>[];
    final unreleased = <ModuleStageMission>[];
    for (final (entry, mission) in missions) {
      if (keep == null || keep(entry)) {
        (entry.operator.isUnreleased ? unreleased : released).add(mission);
      }
    }
    return ModuleStagePlan(
      stageId: stageId,
      stage: stage,
      missions: released,
      runs: packModuleRuns(released),
      unreleased: unreleased,
    );
  }
}

/// A stage with its missions put into runs.
class ModuleStagePlan {
  const ModuleStagePlan({
    required this.stageId,
    required this.stage,
    required this.missions,
    required this.runs,
    required this.unreleased,
  });

  final String stageId;
  final StageSummary? stage;

  /// The missions of [runs], in the operators' order.
  final List<ModuleStageMission> missions;
  final List<ModuleRun> runs;

  /// Missions of operators the region has not released. Nobody can do them
  /// here yet, so they are in no run and in no kill count.
  final List<ModuleStageMission> unreleased;

  bool get isEmpty => missions.isEmpty && unreleased.isEmpty;

  /// What the list is ordered by.
  int get missionCount => missions.length;
}

/// The modules of one operator.
class ModuleOperatorGroup {
  const ModuleOperatorGroup(this.operator, this.modules);

  final OperatorDetail operator;
  final List<ModuleEntry> modules;
}

/// Everything the planner shows of a region.
class ModulesData {
  ModulesData._({
    required this.operators,
    required this.stages,
    required this.types,
    required this.enemyNames,
  });

  factory ModulesData.of(RegionSnapshot snapshot) {
    final operators = <ModuleOperatorGroup>[];
    final byStage = <String, List<(ModuleEntry, ModuleStageMission)>>{};
    final types = <String>{};
    for (final operator in snapshot.operators) {
      final modules = [
        for (final module in operator.modules)
          if (module.missions.isNotEmpty) ModuleEntry(operator, module),
      ];
      if (modules.isEmpty) {
        continue;
      }
      operators.add(ModuleOperatorGroup(operator, modules));
      for (final entry in modules) {
        types.add(entry.module.typeName2);
        for (final mission in entry.missions) {
          if (mission.mission.jumpStageId case final stageId?) {
            (byStage[stageId] ??= []).add((entry, mission));
          }
        }
      }
    }
    return ModulesData._(
      operators: operators,
      // In the order of the stage table; a stage the region lacks at the end.
      stages: [
        for (final stage in snapshot.stages)
          if (byStage.remove(stage.stageId) case final missions?)
            ModuleStageGroup(
              stageId: stage.stageId,
              stage: stage,
              missions: missions,
            ),
        for (final MapEntry(:key, :value) in byStage.entries)
          ModuleStageGroup(stageId: key, stage: null, missions: value),
      ],
      types: types.where((type) => type.isNotEmpty).toList()..sort(_byType),
      enemyNames: {
        for (final enemy in snapshot.enemies) enemy.enemyId: enemy.name,
      },
    );
  }

  /// The game counts its module types X, Y, then the letters from A.
  static int _byType(String a, String b) {
    int rank(String type) => switch (type) { 'X' => 0, 'Y' => 1, _ => 2 };
    final byRank = rank(a).compareTo(rank(b));
    return byRank != 0 ? byRank : a.compareTo(b);
  }

  /// In the snapshot's order, newest first.
  final List<ModuleOperatorGroup> operators;
  final List<ModuleStageGroup> stages;

  /// The module types (`X`, `Y`, `A`, ...) that have missions.
  final List<String> types;
  final Map<String, String> enemyNames;

  late final _stagesById = {for (final group in stages) group.stageId: group};
  late final _operatorsById = {
    for (final group in operators) group.operator.id: group,
  };

  ModuleStageGroup? stage(String stageId) => _stagesById[stageId];

  ModuleOperatorGroup? operator(String operatorId) =>
      _operatorsById[operatorId];

  String? stageCode(String? stageId) => _stagesById[stageId]?.stage?.code;
}

/// Whether [needle] (`operatorSearchNeedle`) names the operator of [mission]
/// or the module.
bool moduleMatchesQuery(ModuleStageMission mission, String needle) => [
      mission.operator.name,
      mission.operator.codename,
      mission.module.uniEquipName,
    ].any((text) => operatorSearchNeedle(text).contains(needle));

/// Whether [needle] names [stage]: the start of its code (`3-1` also finds
/// `3-10`), or a part of its name or of [zoneTitle].
bool moduleStageMatchesQuery(
  StageSummary stage,
  String needle, {
  String? zoneTitle,
}) =>
    operatorSearchNeedle(stage.code).startsWith(needle) ||
    [stage.name, if (zoneTitle != null) zoneTitle]
        .any((text) => operatorSearchNeedle(text).contains(needle));
