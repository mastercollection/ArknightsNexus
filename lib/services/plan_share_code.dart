import 'dart:convert';

import '../domain/operator.dart';
import '../domain/user_data.dart';
import 'plan_cost_service.dart';
import 'share_code.dart';

/// The query parameter of a plan link: `/plan?p=<code>`.
const planShareParameter = 'p';

const _kind = 'p';
const _version = 1;

/// More operators than any region has; a code with more is not ours.
const _maxEntries = 2000;
const _maxIdLength = 64;
const _maxLevel = 90;
const _maxSkills = 5;
const _maxModules = 20;

/// What one operator of a shared plan is to reach.
///
/// Targets only: the current state, which may come from a game account,
/// never enters a code.
class PlanShareEntry {
  const PlanShareEntry({
    required this.operatorId,
    required this.elite,
    required this.level,
    this.skillLevel = 1,
    this.masteries = const [],
    this.modules = const {},
  });

  /// The target of [plan], which `PlanCostService.resolvePlanOperator` made
  /// for [detail].
  factory PlanShareEntry.of(
    PlanCostService costService,
    OperatorDetail detail,
    UserPlanOperator plan,
  ) {
    final target = plan.target;
    final skills = costService.readSkillState(detail, target);
    return PlanShareEntry(
      operatorId: detail.id,
      elite: target.elite,
      level: target.level,
      skillLevel: skills.level,
      masteries: skills.masteries,
      modules: {
        for (final module in detail.modules)
          if (_stageOf(module, target.module(module.uniEquipId)?.targetStage)
              case final stage when stage > 0)
            module.uniEquipId: stage,
        // Kept by the plan although nothing is known of them here.
        for (final module in unknownPlanModules(detail, target))
          if (module.targetStage > 0)
            module.moduleId: module.targetStage.clamp(0, 3),
      },
    );
  }

  final String operatorId;
  final int elite;
  final int level;

  /// The level all skills share, 1-7.
  final int skillLevel;

  /// The mastery (0-3) of each skill, in skill order.
  final List<int> masteries;

  /// Module stages by module id; only stages above 0.
  final Map<String, int> modules;

  /// This target as a plan state of [detail], cut to what the operator has
  /// in the region: phases, level caps, masteries and module stages. A
  /// module the entry does not name has stage 0.
  UserPlanOperatorState targetFor(
    PlanCostService costService,
    OperatorDetail detail,
  ) {
    final fallback = costService.createDefaultPlanOperator(detail).target;
    final reached = elite.clamp(0, fallback.elite);
    final cap = costService.getEliteLevelCap(detail, reached);
    var state = UserPlanOperatorState(
      elite: reached,
      // A phase the operator does not have: the end of its last one.
      level: reached < elite ? cap : level.clamp(1, cap),
      skillLevels: fallback.skillLevels,
      modules: [
        for (final module in detail.modules)
          UserPlanModule(
            moduleId: module.uniEquipId,
            currentStage: 0,
            targetStage: _stageOf(module, modules[module.uniEquipId]),
          ),
        // They may be modules of a region ahead, whose data is missing now.
        if (_keepsUnknown(detail))
          for (final id in _unknownIds(detail))
            UserPlanModule(
              moduleId: id,
              currentStage: 0,
              targetStage: modules[id]!,
            ),
      ],
    );
    state = costService.withSkillLevel(detail, state, skillLevel);
    for (final (index, rank) in masteries.indexed) {
      if (rank > 0) {
        state = costService.withSkillMastery(detail, state, index, rank);
      }
    }
    return state;
  }

  /// The modules named here that [detail] does not have and [targetFor]
  /// leaves out.
  int unknownModulesOf(OperatorDetail detail) =>
      _keepsUnknown(detail) ? 0 : _unknownIds(detail).length;

  static bool _keepsUnknown(OperatorDetail detail) =>
      detail is PlanOperatorDetail && detail.extrasFailed;

  /// Without those of the operator's forms, which have a plan of their own.
  Iterable<String> _unknownIds(OperatorDetail detail) {
    final known = {
      for (final module in detail.modules) module.uniEquipId,
      if (detail is PlanOperatorDetail) ...detail.formModuleIds,
    };
    return modules.keys.where((id) => !known.contains(id));
  }

  static int _stageOf(OperatorModule module, int? stage) =>
      (stage ?? 0).clamp(0, module.maxStage);

  List<Object?> _toJson() {
    return [
      operatorId,
      elite,
      level,
      skillLevel,
      masteries,
      if (modules.isNotEmpty) modules,
    ];
  }

  static PlanShareEntry _fromJson(Object? json) {
    if (json is! List || json.length < 5) {
      throw const FormatException('entry');
    }
    final masteries = json[4];
    final modules = json.length > 5 ? json[5] : const <String, Object?>{};
    if (masteries is! List ||
        masteries.length > _maxSkills ||
        modules is! Map ||
        modules.length > _maxModules) {
      throw const FormatException('entry');
    }
    return PlanShareEntry(
      operatorId: _id(json[0]),
      elite: _number(json[1], 0, 2),
      level: _number(json[2], 1, _maxLevel),
      skillLevel: _number(json[3], 1, 7),
      masteries: [for (final rank in masteries) _number(rank, 0, 3)],
      modules: {
        for (final MapEntry(:key, :value) in modules.entries)
          _id(key): _number(value, 0, 3),
      },
    );
  }

  static String _id(Object? value) {
    if (value is! String || value.isEmpty || value.length > _maxIdLength) {
      throw const FormatException('id');
    }
    return value;
  }

  static int _number(Object? value, int min, int max) {
    if (value is! int || value < min || value > max) {
      throw const FormatException('number');
    }
    return value;
  }
}

/// The code of a plan. Version 1 holds a JSON list with one list per
/// operator: id, elite, level, skill level, masteries and, when it has any,
/// the module stages by id.
///
/// Throws [ShareCodeException] ([ShareCodeError.tooLarge]) for a plan no
/// code can hold.
String encodePlanShareCode(List<PlanShareEntry> entries) {
  return encodeShareCode(
    kind: _kind,
    version: _version,
    payload: utf8.encode(
      jsonEncode([for (final entry in entries) entry._toJson()]),
    ),
  );
}

/// The operators of [code], each once. Throws [ShareCodeException] and
/// nothing else, whatever [code] is.
List<PlanShareEntry> decodePlanShareCode(String code) {
  final share = decodeShareCode(code, kind: _kind, maxVersion: _version);
  try {
    final json = jsonDecode(utf8.decode(share.payload));
    if (json is! List || json.isEmpty || json.length > _maxEntries) {
      throw const FormatException('plan');
    }
    final entries = <String, PlanShareEntry>{};
    for (final value in json) {
      final entry = PlanShareEntry._fromJson(value);
      entries.putIfAbsent(entry.operatorId, () => entry);
    }
    return entries.values.toList();
  } on FormatException {
    throw const ShareCodeException(ShareCodeError.malformed);
  }
}

/// The link that opens the plan of [code] in the web app.
Uri planShareLink(String code) =>
    shareCodeLink('/plan', planShareParameter, code);

/// The plan code in what a user pasted: a link or the code alone.
String? findPlanShareCode(String input) =>
    findShareCode(input, parameter: planShareParameter);
