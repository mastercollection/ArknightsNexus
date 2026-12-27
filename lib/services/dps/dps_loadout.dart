import 'dart:math' as math;

import '../../domain/account_profile.dart';
import '../../domain/operator.dart';
import '../../domain/user_data.dart';
import '../operator_stats.dart';

/// What stands against the operators.
class DpsEnemy {
  const DpsEnemy({
    this.defense = 0,
    this.resistance = 0,
    this.hp = defaultHp,
    this.count = 1,
    this.enemyId,
    this.enemyLevel = 0,
  });

  static const maxDefense = 99999;
  static const maxResistance = 100;
  static const maxHp = 99999999;
  static const maxCount = 20;

  /// A round number to start with; it only matters for the hits to kill.
  static const defaultHp = 10000;

  final int defense;
  final int resistance;
  final int hp;

  /// How many of them stand together.
  final int count;

  /// The enemy the values were taken from; null once one was changed.
  final String? enemyId;

  /// Its level variant.
  final int enemyLevel;

  /// A value set by hand: it is no longer the picked enemy's.
  DpsEnemy withValues({int? defense, int? resistance, int? hp}) => DpsEnemy(
        defense: (defense ?? this.defense).clamp(0, maxDefense),
        resistance: (resistance ?? this.resistance).clamp(0, maxResistance),
        hp: (hp ?? this.hp).clamp(1, maxHp),
        count: count,
      );

  DpsEnemy withCount(int count) => DpsEnemy(
        defense: defense,
        resistance: resistance,
        hp: hp,
        count: count.clamp(1, maxCount),
        enemyId: enemyId,
        enemyLevel: enemyLevel,
      );

  factory DpsEnemy.fromJson(Object? json) {
    if (json is! Map) {
      return const DpsEnemy();
    }
    final id = json['enemy'];
    return DpsEnemy(
      defense: _int(json['def'], 0, 0, maxDefense),
      resistance: _int(json['res'], 0, 0, maxResistance),
      hp: _int(json['hp'], defaultHp, 1, maxHp),
      count: _int(json['count'], 1, 1, maxCount),
      enemyId: id is String && id.isNotEmpty ? id : null,
      enemyLevel: _int(json['enemyLevel'], 0, 0, 99),
    );
  }

  Map<String, Object?> toJson() => {
        'def': defense,
        'res': resistance,
        'hp': hp,
        'count': count,
        if (enemyId != null) 'enemy': enemyId,
        if (enemyLevel != 0) 'enemyLevel': enemyLevel,
      };

  @override
  bool operator ==(Object other) =>
      other is DpsEnemy &&
      other.defense == defense &&
      other.resistance == resistance &&
      other.hp == hp &&
      other.count == count &&
      other.enemyId == enemyId &&
      other.enemyLevel == enemyLevel;

  @override
  int get hashCode =>
      Object.hash(defense, resistance, hp, count, enemyId, enemyLevel);
}

/// The skill level before mastery; the levels above are masteries 1 to 3.
const dpsMaxSkillLevel = 7;
const dpsMaxMastery = 3;

/// An operator as the user has (or imagines) it. The same operator can be
/// in the list several times.
class DpsLoadout {
  const DpsLoadout({
    required this.id,
    required this.operatorId,
    required this.elite,
    required this.level,
    this.trust = operatorFullTrust,
    this.potential = 1,
    this.skillLevels = const [],
    this.moduleId,
    this.moduleStage = 1,
    this.traitBonus = true,
    this.summons = const {},
    this.lines = const {},
  });

  /// Unique in the list.
  final int id;
  final String operatorId;
  final int elite;
  final int level;

  /// In percent; the stat bonus is full at 100.
  final int trust;

  /// 1 (none) to 6.
  final int potential;

  /// 1 to 7, then 8 to 10 for masteries, by the operator's skill order.
  final List<int> skillLevels;
  final String? moduleId;
  final int moduleStage;

  /// Whether the condition of the branch's trait holds (an instructor's
  /// target is not blocked, a lord attacks in melee).
  final bool traitBonus;

  /// How many of a summon stand on the field, by its id; 1 of one that is
  /// not in the map.
  final Map<String, int> summons;

  /// The skills with a line in the chart, each with the number of its colour
  /// ([dpsChartLines] of them). The colour stays with the skill when other
  /// lines come and go. An operator without a skill has its line at 0.
  final Map<int, int> lines;

  int summonCount(String tokenId) => summons[tokenId] ?? 1;

  int skillLevelOf(int skill) =>
      skill < skillLevels.length ? skillLevels[skill] : 1;

  /// The equipped module, when it can be equipped at this level.
  OperatorModule? moduleIn(OperatorDetail detail) {
    for (final module in operatorStatModules(detail)) {
      if (module.uniEquipId == moduleId &&
          operatorModuleUsableAt(module, elite, level)) {
        return module;
      }
    }
    return null;
  }

  /// The best build: everything at its limit, the first module at its last
  /// stage.
  factory DpsLoadout.full(OperatorDetail detail, {required int id}) {
    final elite = math.max(0, detail.stats.length - 1);
    final loadout = DpsLoadout(
      id: id,
      operatorId: detail.id,
      elite: elite,
      level: _levelCap(detail, elite),
      skillLevels: [
        for (final skill in detail.skills) math.max(1, skill.levels.length),
      ],
    );
    final module = operatorStatModules(detail).firstOrNull;
    return (module == null
            ? loadout
            : loadout.copyWith(
                moduleId: module.uniEquipId,
                moduleStage: module.maxStage,
              ))
        .fitted(detail);
  }

  /// The operator as the account has it. The account data has no trust, so
  /// full trust is taken.
  factory DpsLoadout.fromAccount(
    OperatorDetail detail,
    AccountOperator owned, {
    required int id,
  }) {
    final module = owned.modules.entries
        .where((entry) => entry.value > 0)
        .fold<MapEntry<String, int>?>(
          null,
          (best, entry) =>
              best == null || entry.value > best.value ? entry : best,
        );
    return DpsLoadout(
      id: id,
      operatorId: detail.id,
      elite: owned.elite,
      level: owned.level,
      potential: owned.potential + 1,
      skillLevels: owned.skillLevels,
      moduleId: module?.key,
      moduleStage: module?.value ?? 1,
    ).fitted(detail);
  }

  /// The operator as the plan wants it: the target, which is what a
  /// comparison before the investment asks about.
  factory DpsLoadout.fromPlan(
    OperatorDetail detail,
    UserPlanOperator plan, {
    required int id,
  }) {
    final target = plan.target;
    final modules = [
      for (final module in target.modules)
        if (module.targetStage > 0) module,
    ];
    return DpsLoadout(
      id: id,
      operatorId: detail.id,
      elite: target.elite,
      level: target.level,
      skillLevels: target.skillLevels,
      moduleId: modules.firstOrNull?.moduleId,
      moduleStage: modules.firstOrNull?.targetStage ?? 1,
    ).fitted(detail);
  }

  DpsLoadout copyWith({
    int? id,
    int? elite,
    int? level,
    int? trust,
    int? potential,
    List<int>? skillLevels,
    String? moduleId,
    bool clearModule = false,
    int? moduleStage,
    bool? traitBonus,
    Map<String, int>? summons,
    Map<int, int>? lines,
  }) =>
      DpsLoadout(
        id: id ?? this.id,
        operatorId: operatorId,
        elite: elite ?? this.elite,
        level: level ?? this.level,
        trust: trust ?? this.trust,
        potential: potential ?? this.potential,
        skillLevels: skillLevels ?? this.skillLevels,
        moduleId: clearModule ? null : moduleId ?? this.moduleId,
        moduleStage: moduleStage ?? this.moduleStage,
        traitBonus: traitBonus ?? this.traitBonus,
        summons: summons ?? this.summons,
        lines: lines ?? this.lines,
      );

  /// This loadout within what [detail] allows: its promotions, levels,
  /// potential ranks, skill levels (4 at most before Elite 1, masteries
  /// from Elite 2 on) and modules.
  DpsLoadout fitted(OperatorDetail detail) {
    final elite =
        this.elite.clamp(0, math.max(0, detail.stats.length - 1)).toInt();
    final level =
        this.level.clamp(1, math.max(1, _levelCap(detail, elite))).toInt();
    final module = operatorStatModules(detail)
        .where((module) => module.uniEquipId == moduleId)
        .firstOrNull;
    return DpsLoadout(
      id: id,
      operatorId: operatorId,
      elite: elite,
      level: level,
      trust: trust.clamp(0, operatorFullTrust),
      potential: potential.clamp(1, operatorMaxPotentialRank),
      skillLevels: [
        for (final (index, skill) in detail.skills.indexed)
          skillLevelOf(index)
              .clamp(
                1,
                math.max(
                  1,
                  math.min(skill.levels.length, dpsSkillLevelCap(elite)),
                ),
              )
              .toInt(),
      ],
      moduleId: module?.uniEquipId,
      moduleStage: moduleStage.clamp(1, math.max(1, module?.maxStage ?? 1)),
      traitBonus: traitBonus,
      summons: {
        // Only what differs from one of each is kept.
        for (final token in detail.tokens)
          if (summonCount(token.id).clamp(1, dpsMaxSummons).toInt()
              case final count when count > 1)
            token.id: count,
      },
      lines: lines,
    );
  }

  /// Null when [json] is not a loadout; numbers out of range are fitted
  /// when the operator is known.
  static DpsLoadout? fromJson(Object? json, {required int id}) {
    if (json is! Map) {
      return null;
    }
    final operatorId = json['op'];
    if (operatorId is! String || operatorId.isEmpty) {
      return null;
    }
    final module = json['module'];
    return DpsLoadout(
      id: id,
      operatorId: operatorId,
      elite: _int(json['elite'], 0, 0, 2),
      level: _int(json['level'], 1, 1, 90),
      trust: _int(json['trust'], operatorFullTrust, 0, operatorFullTrust),
      potential: _int(json['pot'], 1, 1, operatorMaxPotentialRank),
      skillLevels: [
        if (json['skills'] case final List<Object?> levels)
          for (final level in levels.take(8)) _int(level, 1, 1, 10),
      ],
      moduleId: module is String && module.isNotEmpty ? module : null,
      moduleStage: _int(json['stage'], 1, 1, 3),
      traitBonus: json['trait'] != false,
      summons: {
        if (json['summons'] case final Map<Object?, Object?> summons)
          for (final MapEntry(:key, :value) in summons.entries.take(8))
            if ((key, value) case (final String id, final num count)
                when id.isNotEmpty && count.isFinite)
              id: _int(count, 1, 1, dpsMaxSummons),
      },
      lines: {
        if (json['lines'] case final Map<Object?, Object?> lines)
          for (final MapEntry(:key, :value) in lines.entries.take(8))
            if ((int.tryParse('$key'), value)
                case (final int skill, final int colour)
                when skill >= 0 && colour >= 0 && colour < dpsChartLines)
              skill: colour,
      },
    );
  }

  Map<String, Object?> toJson() => {
        'op': operatorId,
        'elite': elite,
        'level': level,
        if (trust != operatorFullTrust) 'trust': trust,
        if (potential != 1) 'pot': potential,
        'skills': skillLevels,
        if (moduleId != null) 'module': moduleId,
        if (moduleId != null) 'stage': moduleStage,
        if (!traitBonus) 'trait': false,
        if (summons.isNotEmpty) 'summons': summons,
        if (lines.isNotEmpty)
          'lines': {
            for (final MapEntry(:key, :value) in lines.entries) '$key': value,
          },
      };
}

/// The most of one summon the page counts. Our constant: the tables do not
/// say how many can stand at once.
const dpsMaxSummons = 10;

/// The number of a summon's line in the chart: this and its place in the
/// operator's list. The numbers below are the skills'.
const dpsSummonLine = 100;

/// The most lines the chart draws: one for each colour that can be told from
/// the others.
const dpsChartLines = 8;

/// The highest skill level at [elite]: 4 before Elite 1, 7 before Elite 2.
int dpsSkillLevelCap(int elite) => switch (elite) {
      0 => 4,
      1 => dpsMaxSkillLevel,
      _ => dpsMaxSkillLevel + dpsMaxMastery,
    };

int _levelCap(OperatorDetail detail, int elite) =>
    elite < detail.eliteCaps.length
        ? detail.eliteCaps[elite]
        : (detail.eliteCaps.lastOrNull ?? 1);

/// What the page works out.
enum DpsMode { damage, healing }

/// The most allies in range the healing mode counts. Our constant, about
/// what a stage lets deploy.
const dpsMaxAllies = 12;

/// What the page keeps in `toolState['dps']`.
class DpsPageState {
  const DpsPageState({
    this.mode = DpsMode.damage,
    this.enemy = const DpsEnemy(),
    this.allies = 1,
    this.loadouts = const [],
  });

  /// How many loadouts the page takes.
  static const maxLoadouts = 24;

  final DpsMode mode;
  final DpsEnemy enemy;

  /// How many wounded allies are in range of the healers.
  final int allies;
  final List<DpsLoadout> loadouts;

  factory DpsPageState.fromJson(Map<String, Object?>? json) {
    final loadouts = <DpsLoadout>[];
    if (json?['loadouts'] case final List<Object?> entries) {
      final colours = <int>{};
      for (final entry in entries.take(maxLoadouts)) {
        if (DpsLoadout.fromJson(entry, id: loadouts.length + 1)
            case final loadout?) {
          loadouts.add(
            loadout.copyWith(
              lines: {
                // Two lines of one colour could not be told apart.
                for (final MapEntry(:key, :value) in loadout.lines.entries)
                  if (colours.add(value)) key: value,
              },
            ),
          );
        }
      }
    }
    return DpsPageState(
      mode: json?['mode'] == DpsMode.healing.name
          ? DpsMode.healing
          : DpsMode.damage,
      enemy: DpsEnemy.fromJson(json?['enemy']),
      allies: _int(json?['allies'], 1, 1, dpsMaxAllies),
      loadouts: loadouts,
    );
  }

  Map<String, Object?> toJson() => {
        if (mode != DpsMode.damage) 'mode': mode.name,
        'enemy': enemy.toJson(),
        if (allies != 1) 'allies': allies,
        'loadouts': [for (final loadout in loadouts) loadout.toJson()],
      };
}

int _int(Object? value, int fallback, int min, int max) =>
    value is num && value.isFinite
        ? value.toInt().clamp(min, max).toInt()
        : fallback;
