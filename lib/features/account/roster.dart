import '../../domain/account_profile.dart';
import '../../domain/operator.dart';

/// Amiya's other classes: templates of one operator in the account
/// (`char_patch_table`), which the operator data lists once, with the modules
/// of every class.
final _amiyaForm = RegExp(r'^char_\d+_amiya\d+$');
const _amiyaId = 'char_002_amiya';

/// How many operators [entries] are, Amiya's classes counting once.
int countOperators(Iterable<AccountOperator> entries) => {
      for (final entry in entries)
        _amiyaForm.hasMatch(entry.operatorId) ? _amiyaId : entry.operatorId,
    }.length;

/// One operator of the region's data and how far an account trained it.
class RosterOperator {
  RosterOperator(this.detail, this.training);

  final OperatorDetail detail;

  /// Null when the account does not own the operator. For Amiya the skills
  /// and modules of all her classes.
  final AccountOperator? training;

  bool get isOwned => training != null;

  /// The modules that can be raised; the data also lists the basic branch
  /// badge (`uniequip_001_*`) every operator starts with.
  late final List<OperatorModule> modules = [
    for (final module in detail.modules)
      if (module.battlePhases.isNotEmpty) module,
  ];

  /// The stages of the unlocked modules, in the order of [modules]. A module
  /// the region's data does not have is left out.
  late final Map<OperatorModule, int> unlocked = {
    for (final module in modules)
      if (training?.modules[module.uniEquipId] case final stage?) module: stage,
  };

  int get lastElite =>
      detail.eliteCaps.isEmpty ? 0 : detail.eliteCaps.length - 1;

  bool get isFinalElite => (training?.elite ?? -1) >= lastElite;

  /// The last level of the last elite phase.
  bool get isMaxLevel =>
      isFinalElite &&
      detail.eliteCaps.isNotEmpty &&
      training!.level >= detail.eliteCaps.last;

  /// Three operators have no potential to raise and never count.
  bool get isFullPotential =>
      detail.potentials.isNotEmpty &&
      (training?.potential ?? 0) >= detail.potentials.length;

  /// Mastery (0 to 3) of each skill.
  late final List<int> masteries = [
    for (final level in training?.skillLevels ?? const <int>[])
      level > 7 ? level - 7 : 0,
  ];

  bool get canMaster => detail.skills.any((skill) => skill.levels.length > 7);

  int get highestMastery => training?.maxMastery ?? 0;

  /// The stage of the best unlocked module; 0 without one.
  int get highestModuleStage =>
      unlocked.values.fold(0, (best, stage) => stage > best ? stage : best);
}

/// The operators of a region next to an account's.
class Roster {
  Roster._(this.operators, this.unknown);

  /// [operators] are the region's, unreleased ones included; those count only
  /// when the account owns them (its server is ahead of the region shown).
  /// Without [includeUnreleased], the user's preference, they are left out
  /// like operators the data does not have.
  factory Roster.of(
    Iterable<OperatorDetail> operators,
    Iterable<AccountOperator> owned, {
    bool includeUnreleased = true,
  }) {
    final known = {
      for (final operator in operators)
        if (includeUnreleased || !operator.isUnreleased) operator.id,
    };
    final training = <String, AccountOperator>{};
    final unknown = <String>{};
    for (final entry in owned) {
      var id = entry.operatorId;
      if (!known.contains(id) && _amiyaForm.hasMatch(id)) {
        id = _amiyaId;
      }
      if (!known.contains(id)) {
        unknown.add(id);
        continue;
      }
      final before = training[id];
      training[id] = before == null ? entry : _joined(id, before, entry);
    }
    return Roster._(
      List.unmodifiable([
        for (final operator in operators)
          if (!operator.isUnreleased || training.containsKey(operator.id))
            RosterOperator(operator, training[operator.id]),
      ]),
      unknown.length,
    );
  }

  /// In the order of the region's data, newest first.
  final List<RosterOperator> operators;

  /// Operators of the account that are not among [operators]: the region's
  /// data does not have them, or they are unreleased and hidden.
  final int unknown;

  late final List<RosterOperator> owned = List.unmodifiable(
    operators.where((operator) => operator.isOwned),
  );

  RosterOperator? operator(String id) => _byId[id];

  late final Map<String, RosterOperator> _byId = {
    for (final operator in operators) operator.detail.id: operator,
  };

  /// Counts of the operators of one [rarity] and one [profession]; all of
  /// them where null.
  RosterCounts counts({int? rarity, String? profession}) => RosterCounts.of(
        operators.where(
          (operator) =>
              (rarity == null || operator.detail.rarity == rarity) &&
              (profession == null || operator.detail.profession == profession),
        ),
      );
}

/// Two templates of one operator: elite, level and potential are shared, the
/// skills and modules are each template's own.
AccountOperator _joined(
  String id,
  AccountOperator left,
  AccountOperator right,
) {
  // The operator's own entry gives the shared values and its skills first.
  final (first, second) =
      right.operatorId == id ? (right, left) : (left, right);
  return AccountOperator(
    operatorId: id,
    elite: first.elite,
    level: first.level,
    potential: first.potential,
    skillLevels: [...first.skillLevels, ...second.skillLevels],
    modules: {...first.modules, ...second.modules},
  );
}

/// What a group of operators comes to.
class RosterCounts {
  const RosterCounts._({
    required this.total,
    required this.owned,
    required this.elites,
    required this.lastElite,
    required this.maxLevel,
    required this.fullPotential,
    required this.canMaster,
    required this.masteredOperators,
    required this.masteries,
    required this.modules,
    required this.unlockedModules,
    required this.lastStageModules,
  });

  factory RosterCounts.of(Iterable<RosterOperator> operators) {
    var total = 0;
    var owned = 0;
    var lastElite = 0;
    var maxLevel = 0;
    var fullPotential = 0;
    var canMaster = false;
    var masteredOperators = 0;
    var modules = 0;
    var unlocked = 0;
    var lastStage = 0;
    final elites = [0, 0, 0];
    final masteries = [0, 0, 0];
    for (final operator in operators) {
      total++;
      if (operator.lastElite > lastElite) {
        lastElite = operator.lastElite;
      }
      canMaster = canMaster || operator.canMaster;
      final training = operator.training;
      if (training == null) {
        continue;
      }
      owned++;
      elites[training.elite.clamp(0, 2)]++;
      if (operator.isMaxLevel) {
        maxLevel++;
      }
      if (operator.isFullPotential) {
        fullPotential++;
      }
      if (operator.highestMastery >= 3) {
        masteredOperators++;
      }
      for (final mastery in operator.masteries) {
        if (mastery > 0) {
          masteries[mastery.clamp(1, 3) - 1]++;
        }
      }
      modules += operator.modules.length;
      unlocked += operator.unlocked.length;
      for (final stage in operator.unlocked.values) {
        if (stage >= moduleLastStage) {
          lastStage++;
        }
      }
    }
    return RosterCounts._(
      total: total,
      owned: owned,
      elites: elites,
      lastElite: lastElite,
      maxLevel: maxLevel,
      fullPotential: fullPotential,
      canMaster: canMaster,
      masteredOperators: masteredOperators,
      masteries: masteries,
      modules: modules,
      unlockedModules: unlocked,
      lastStageModules: lastStage,
    );
  }

  /// Every module of the game has three stages.
  static const moduleLastStage = 3;

  final int total;
  final int owned;

  /// Owned operators at elite 0, 1 and 2.
  final List<int> elites;

  /// The highest elite phase any of the operators has.
  final int lastElite;
  final int maxLevel;
  final int fullPotential;

  /// Whether any of the operators has a skill with masteries.
  final bool canMaster;

  /// Owned operators with at least one skill at mastery 3.
  final int masteredOperators;

  /// Skills at mastery 1, 2 and 3.
  final List<int> masteries;

  /// Modules the owned operators have in the game data.
  final int modules;
  final int unlockedModules;
  final int lastStageModules;
}
