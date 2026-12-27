import 'dart:math';

import '../domain/operator.dart';
import '../domain/packs/level_index.dart';

/// Reads the unlock missions of operator modules and packs the ones bound
/// to a stage into runs one squad can do together.
///
/// The game's tables give a mission as a template name with untyped
/// parameters and a sentence. What each parameter means is our own reading:
/// every template was compared with the sentences of all its missions. A
/// template or a value this file does not know makes the mission
/// [ModuleMissionRule.isUnknown], and such a mission never shares a run.
///
/// Nothing here judges whether a run can be cleared.

/// Members of a squad: twelve of the player's own and one support unit. Our
/// own constant; the tables write "no limit" as 13 or 999 others.
const moduleSquadSize = 13;

/// Of a run's members, how many can be operators with a mission: each has to
/// be the player's own.
const moduleSquadOwnSize = 12;

/// From this share of the stage's fixed spawns on, the kills a run asks for
/// are called tight. Our own threshold: the waves of a stage are never split
/// among the operators as planned.
const moduleKillsTightShare = 0.75;

/// What a mission counts or restricts, for its icon and its label.
enum ModuleMissionKind { squad, deploy, kill, event, skill, damage, element }

/// What the squad around a mission's operator is told apart by.
enum ModuleSquadTrait { profession, position, rarity }

/// The squad rule of a mission. "Others" are the squad without the
/// mission's operator, a support unit included.
final class ModuleSquadRule {
  const ModuleSquadRule({
    this.maxOthers,
    this.trait,
    this.allowed = const {},
    this.bannedProfessions = const {},
    this.maxOthersDeployed,
    this.nobodyFalls = false,
    this.deployOrder,
  });

  static const none = ModuleSquadRule();

  /// How many others the squad may have; null without a limit.
  final int? maxOthers;

  /// The others may only have the values [allowed] of this trait.
  final ModuleSquadTrait? trait;

  /// Value of [trait] to how many of the others may have it (null: any
  /// number). Professions are named as `OperatorDetail.profession` names
  /// them, positions `MELEE` and `RANGED`, rarities `1` to `6`.
  final Map<String, int?> allowed;

  /// Professions none of the others may have; the operator itself may.
  final Set<String> bannedProfessions;

  /// How many others may be deployed during the whole battle.
  final int? maxOthersDeployed;

  /// No operator may be defeated.
  final bool nobodyFalls;

  /// Which deployment of the battle has to be the operator's (1 is the
  /// first); it then may not leave the field.
  final int? deployOrder;
}

/// The enemies a mission's operator has to defeat.
final class ModuleKillTarget {
  const ModuleKillTarget({
    required this.total,
    this.enemyIds = const {},
    this.named = 0,
  });

  /// Kills in all, the [named] ones included.
  final int total;

  /// The enemies [named] kills have to be of, any of them.
  final Set<String> enemyIds;
  final int named;
}

/// What a mission's template and parameters say.
final class ModuleMissionRule {
  const ModuleMissionRule({
    required this.kind,
    this.stars,
    this.battles,
    this.formId,
    this.squad = ModuleSquadRule.none,
    this.kills,
    this.skillIds = const {},
  });

  /// Reads [mission]; never throws.
  factory ModuleMissionRule.of(OperatorModuleMission mission) =>
      _parse(mission);

  /// Null for a mission this app cannot read ([isUnknown]).
  final ModuleMissionKind? kind;

  /// The rating the stage has to be cleared with; null for a mission that
  /// is not bound to a stage.
  final int? stars;

  /// In how many battles a mission without a stage has to be done; null for
  /// one that adds up over any number of battles.
  final int? battles;

  /// The operator the parameters name: the module's own, or one of its
  /// forms (`char_1001_amiya2`).
  final String? formId;
  final ModuleSquadRule squad;

  /// Set for a mission bound to a stage that counts kills.
  final ModuleKillTarget? kills;

  /// The skills a mission bound to a stage counts, any of them.
  final Set<String> skillIds;

  bool get isUnknown => kind == null;
}

const _professions = {
  'PIONEER': 'Vanguard',
  'WARRIOR': 'Guard',
  'TANK': 'Defender',
  'SNIPER': 'Sniper',
  'CASTER': 'Caster',
  'MEDIC': 'Medic',
  'SUPPORT': 'Supporter',
  'SPECIAL': 'Specialist',
};

const _positions = {'MELEE': 'MELEE', 'RANGED': 'RANGED'};

const _rarities = {'1': '1', '2': '2', '3': '3', '4': '4', '5': '5', '6': '6'};

/// Every template starts with this.
const _templatePrefix = 'Equipment';

ModuleMissionRule _parse(OperatorModuleMission mission) {
  final params = mission.params;
  final unknown = ModuleMissionRule(kind: null, formId: _formOf(params));
  final template = mission.template;
  if (!template.startsWith(_templatePrefix)) {
    return unknown;
  }
  // A mission with a stage names it as its second parameter, after the
  // rating; the first parameter of the others is something else.
  final stageId = mission.jumpStageId;
  if (stageId != null && (params.length < 3 || params[1] != stageId)) {
    return unknown;
  }
  try {
    final name = template.substring(_templatePrefix.length);
    return (stageId == null
            ? _parseAnywhere(name, params)
            : _parseOnStage(name, params)) ??
        unknown;
  } on _Unreadable {
    return unknown;
  }
}

ModuleMissionRule? _parseOnStage(String name, List<String> params) {
  final stars = _number(params, 0);
  final formId = _formOf(params);
  ModuleMissionRule rule(
    ModuleMissionKind kind, {
    ModuleSquadRule squad = ModuleSquadRule.none,
    ModuleKillTarget? kills,
    Set<String> skillIds = const {},
  }) =>
      ModuleMissionRule(
        kind: kind,
        stars: stars,
        formId: formId,
        squad: squad,
        kills: kills,
        skillIds: skillIds,
      );

  switch (name) {
    // [stars, stage, operator, others]
    case 'SquadNum':
      return rule(
        ModuleMissionKind.squad,
        squad: ModuleSquadRule(maxOthers: _limit(_number(params, 3))),
      );
    // [stars, stage, operator, 'N,CLASS;N,CLASS']
    case 'SquadPro':
      return rule(
        ModuleMissionKind.squad,
        squad: _onlyRule(ModuleSquadTrait.profession, _text(params, 3)),
      );
    // [stars, stage, operator, 'N,MELEE']
    case 'SquadPos':
      return rule(
        ModuleMissionKind.squad,
        squad: _onlyRule(ModuleSquadTrait.position, _text(params, 3)),
      );
    // [stars, stage, operator, 'N,stars']
    case 'SquadStar':
      return rule(
        ModuleMissionKind.squad,
        squad: _onlyRule(ModuleSquadTrait.rarity, _text(params, 3)),
      );
    // [stars, stage, operator, 'CLASS;CLASS']
    case 'SquadProEx':
      return rule(
        ModuleMissionKind.squad,
        squad: ModuleSquadRule(
          bannedProfessions: {
            for (final code in _text(params, 3).split(';'))
              _known(_professions, code),
          },
        ),
      );
    // [stars, stage, operator]
    case 'SquadNoAnyDead':
      return rule(
        ModuleMissionKind.squad,
        squad: const ModuleSquadRule(nobodyFalls: true),
      );
    // [stars, stage, operator, order]
    case 'DeployOneNoEvac':
      return rule(
        ModuleMissionKind.deploy,
        squad: ModuleSquadRule(deployOrder: _number(params, 3)),
      );
    // [stars, stage, operator, others deployed]
    case 'StageDeployCntAndSpec':
      return rule(
        ModuleMissionKind.deploy,
        squad: ModuleSquadRule(maxOthersDeployed: _number(params, 3)),
      );
    // [stars, stage, killers, kills, operator]
    case 'CharKilledStage':
      return rule(
        ModuleMissionKind.kill,
        kills: ModuleKillTarget(total: _number(params, 3)),
      );
    // [stars, stage, operator, event, count]
    case 'EventStageMore':
      final event = _Event.parse(_text(params, 3));
      return rule(
        event.isKill ? ModuleMissionKind.kill : ModuleMissionKind.event,
        kills: event.isKill ? event.target(_number(params, 4)) : null,
        skillIds: event.skillIds,
      );
    // [stars, stage, operator, kills, event, count]: of the kills, `count`
    // are the event's.
    case 'EventStageKill':
      final event = _Event.parse(_text(params, 4));
      if (!event.isKill || event.enemyIds.isEmpty) {
        return null;
      }
      final total = _number(params, 3);
      final named = _number(params, 5);
      return rule(
        ModuleMissionKind.kill,
        kills: ModuleKillTarget(
          total: max(total, named),
          enemyIds: event.enemyIds,
          named: named,
        ),
        skillIds: event.skillIds,
      );
    // [stars, stage, skills, times, operator]
    case 'SkillCastStage':
      _number(params, 3);
      return rule(
        ModuleMissionKind.skill,
        skillIds: _text(params, 2).split(';').toSet(),
      );
    // [stars, stage, operator, damage, damage type]
    case 'DamageStage' || 'DamageTypeStage':
      return rule(ModuleMissionKind.damage);
    // [stars, stage, operator, bursts, element]
    case 'ElementBurstStage':
      return rule(ModuleMissionKind.element);
  }
  return null;
}

/// The missions that can be done on any stage: the player reads the
/// sentence, so only what the list shows of them is taken from the
/// parameters.
///
/// `DeployStage`, `SquadProStage` and `SquadStarStage` are named like the
/// ones above but have no stage, and their first parameter is a number of
/// battles.
ModuleMissionRule? _parseAnywhere(String name, List<String> params) {
  ModuleMissionRule rule(
    ModuleMissionKind kind, {
    bool perBattle = false,
    ModuleSquadRule squad = ModuleSquadRule.none,
  }) =>
      ModuleMissionRule(
        kind: kind,
        battles: perBattle ? _number(params, 0) : null,
        formId: _formOf(params),
        squad: squad,
      );

  return switch (name) {
    'SkillCast' => rule(ModuleMissionKind.skill),
    'SkillCastBattle' => rule(ModuleMissionKind.skill, perBattle: true),
    'CharKilled' => rule(ModuleMissionKind.kill),
    'BattleCharKilled' => rule(ModuleMissionKind.kill, perBattle: true),
    'DamageTotal' ||
    'DamageTotalWithToken' ||
    'DamageTypeTotal' =>
      rule(ModuleMissionKind.damage),
    'BattleCharDamage' => rule(ModuleMissionKind.damage, perBattle: true),
    'ElementBurst' => rule(ModuleMissionKind.element),
    'EventTotal' => rule(ModuleMissionKind.event),
    'EventBattleMore' => rule(ModuleMissionKind.event, perBattle: true),
    'DeployTotal' => rule(ModuleMissionKind.deploy),
    'DeployStage' ||
    'DeployCharOrder' ||
    'DeployCharAndKillCnt' =>
      rule(ModuleMissionKind.deploy, perBattle: true),
    // [battles, operator, 'N,CLASS']
    'SquadProStage' => rule(
        ModuleMissionKind.squad,
        perBattle: true,
        squad: _onlyRule(ModuleSquadTrait.profession, _text(params, 2)),
      ),
    // [battles, operator, 'N,stars']
    'SquadStarStage' => rule(
        ModuleMissionKind.squad,
        perBattle: true,
        squad: _onlyRule(ModuleSquadTrait.rarity, _text(params, 2)),
      ),
    _ => null,
  };
}

/// `N,VALUE;N,VALUE`: only these values, each at most N times.
ModuleSquadRule _onlyRule(ModuleSquadTrait trait, String text) {
  final names = switch (trait) {
    ModuleSquadTrait.profession => _professions,
    ModuleSquadTrait.position => _positions,
    ModuleSquadTrait.rarity => _rarities,
  };
  final allowed = <String, int?>{};
  var total = 0;
  var limited = true;
  for (final part in text.split(';')) {
    final fields = part.split(',');
    final count = fields.length == 2 ? int.tryParse(fields[0]) : null;
    if (count == null) {
      throw const _Unreadable();
    }
    final limit = _limit(count);
    allowed[_known(names, fields[1])] = limit;
    limited = limited && limit != null;
    total += limit ?? 0;
  }
  return ModuleSquadRule(
    maxOthers: limited ? _limit(total) : null,
    trait: trait,
    allowed: allowed,
  );
}

/// 13 and 999 stand for "no limit": a squad has no room for more others.
int? _limit(int others) => others >= moduleSquadSize - 1 ? null : others;

/// What happened in a battle, as an `Event...` mission names it:
/// `DEATHDETAIL,<killer>,<filters>` for a kill by the operator, its summon
/// or one of its skills, `SIMPLE,<enemy>,fall_down` for an enemy that fell
/// into a pit, `SIMPLE,*,output_unmovable` for a bind. Several joined by `;`
/// count together.
class _Event {
  const _Event({
    required this.isKill,
    this.enemyIds = const {},
    this.skillIds = const {},
  });

  factory _Event.parse(String text) {
    final enemies = <String>{};
    final skills = <String>{};
    var anyEnemy = false;
    var kills = 0;
    final parts = text.split(';');
    for (final part in parts) {
      final fields = part.split(',');
      final isKill = switch (fields.first) {
        'DEATHDETAIL' => true,
        'SIMPLE' => fields.last == 'fall_down',
        _ => throw const _Unreadable(),
      };
      kills += isKill ? 1 : 0;
      final named = fields.where((field) => field.startsWith('enemy_'));
      anyEnemy = anyEnemy || named.isEmpty;
      enemies.addAll(named);
      skills.addAll(fields.where((field) => field.startsWith('skchr_')));
    }
    if (kills != 0 && kills != parts.length) {
      throw const _Unreadable();
    }
    return _Event(
      isKill: kills > 0,
      enemyIds: anyEnemy ? const {} : enemies,
      skillIds: skills,
    );
  }

  final bool isKill;
  final Set<String> enemyIds;
  final Set<String> skillIds;

  ModuleKillTarget target(int count) => ModuleKillTarget(
        total: count,
        enemyIds: enemyIds,
        named: enemyIds.isEmpty ? 0 : count,
      );
}

/// A parameter this file has no reading for.
class _Unreadable implements Exception {
  const _Unreadable();
}

String _text(List<String> params, int index) =>
    index < params.length ? params[index] : throw const _Unreadable();

int _number(List<String> params, int index) {
  final value = int.tryParse(_text(params, index));
  if (value == null || value < 0) {
    throw const _Unreadable();
  }
  return value;
}

String _known(Map<String, String> names, String code) =>
    names[code] ?? (throw const _Unreadable());

final _separator = RegExp('[;,]');

String? _formOf(List<String> params) {
  for (final param in params) {
    for (final token in param.split(_separator)) {
      if (token.startsWith('char_')) {
        return token;
      }
    }
  }
  return null;
}

/// Profession and position of the forms the operator list does not have: the
/// snapshot files the modules of all of Amiya's forms under the Caster's id.
/// Values of `char_patch_table.json` (`patchChars`).
const _forms = {
  'char_1001_amiya2': (profession: 'Guard', position: 'MELEE'),
  'char_1037_amiya3': (profession: 'Medic', position: 'RANGED'),
};

/// A mission on a stage with the operator that has to do it.
final class ModuleStageMission {
  ModuleStageMission({
    required this.operator,
    required this.module,
    required this.mission,
    ModuleMissionRule? rule,
  }) : rule = rule ?? ModuleMissionRule.of(mission);

  final OperatorDetail operator;
  final OperatorModule module;
  final OperatorModuleMission mission;
  final ModuleMissionRule rule;

  /// The form that fights: [operator]'s id except for Amiya's other classes.
  String get formId => rule.formId ?? operator.id;

  String get profession => _forms[formId]?.profession ?? operator.profession;

  String get position => _forms[formId]?.position ?? operator.facets.position;

  String _trait(ModuleSquadTrait trait) => switch (trait) {
        ModuleSquadTrait.profession => profession,
        ModuleSquadTrait.position => position,
        ModuleSquadTrait.rarity => '${operator.rarity}',
      };
}

/// Whether one squad can do all of [missions] in one run, going by their
/// squad rules: every mission's rule has to allow the operators of the
/// others. A part of a set that fits also fits.
bool moduleMissionsShareRun(List<ModuleStageMission> missions) {
  if (missions.length < 2) {
    return true;
  }
  final members = <String, ModuleStageMission>{};
  final skills = <String, Set<String>>{};
  final deployOrders = <int, String>{};
  for (final mission in missions) {
    if (mission.rule.isUnknown) {
      return false;
    }
    final id = mission.operator.id;
    final member = members[id] ??= mission;
    if (member.formId != mission.formId) {
      return false;
    }
    // An operator takes one skill into a battle.
    if (mission.rule.skillIds.isNotEmpty) {
      final common = skills[id]?.intersection(mission.rule.skillIds) ??
          mission.rule.skillIds;
      if (common.isEmpty) {
        return false;
      }
      skills[id] = common;
    }
    if (mission.rule.squad.deployOrder case final order?) {
      if ((deployOrders[order] ??= id) != id) {
        return false;
      }
    }
  }
  if (members.length > moduleSquadOwnSize) {
    return false;
  }
  final others = members.length - 1;
  for (final mission in missions) {
    final rule = mission.rule.squad;
    // Everyone here has to be deployed for a mission, so the cap on
    // deployed operators counts them all too.
    if (others > (rule.maxOthers ?? others) ||
        others > (rule.maxOthersDeployed ?? others)) {
      return false;
    }
    final counts = <String, int>{};
    for (final MapEntry(key: id, value: other) in members.entries) {
      if (id == mission.operator.id) {
        continue;
      }
      if (rule.bannedProfessions.contains(other.profession)) {
        return false;
      }
      final trait = rule.trait;
      if (trait == null) {
        continue;
      }
      final value = other._trait(trait);
      if (!rule.allowed.containsKey(value)) {
        return false;
      }
      final count = counts[value] = (counts[value] ?? 0) + 1;
      if (count > (rule.allowed[value] ?? count)) {
        return false;
      }
    }
  }
  return true;
}

/// Steps [packModuleRuns] takes before it settles for the best packing it
/// has. The stage with the most missions (12) needs a few hundred.
const _packingSteps = 20000;

/// [missions] of one stage in as few runs as their squad rules allow
/// ([moduleMissionsShareRun]).
///
/// The runs with more missions come first, and the missions of a run keep
/// their order.
List<ModuleRun> packModuleRuns(List<ModuleStageMission> missions) {
  if (missions.isEmpty) {
    return const [];
  }
  final runs = <List<int>>[];
  List<List<int>>? best;
  var steps = 0;

  bool fits(List<int> run, int next) => moduleMissionsShareRun([
        for (final index in run) missions[index],
        missions[next],
      ]);

  // The first way down is "each into the first run that takes it"; the
  // search then only follows what can still need fewer runs.
  void place(int next) {
    if (runs.length >= (best?.length ?? missions.length + 1)) {
      return;
    }
    if (next == missions.length) {
      best = [
        for (final run in runs) [...run],
      ];
      return;
    }
    if (best != null && ++steps > _packingSteps) {
      return;
    }
    for (final run in runs) {
      if (fits(run, next)) {
        run.add(next);
        place(next + 1);
        run.removeLast();
      }
    }
    runs.add([next]);
    place(next + 1);
    runs.removeLast();
  }

  place(0);
  final packed = best!
    ..sort((a, b) {
      final bySize = b.length.compareTo(a.length);
      return bySize != 0 ? bySize : a.first.compareTo(b.first);
    });
  return [
    for (final run in packed)
      ModuleRun([for (final index in run) missions[index]]),
  ];
}

/// Missions one squad can do together.
final class ModuleRun {
  const ModuleRun(this.missions);

  final List<ModuleStageMission> missions;

  /// What the missions leave for the rest of the squad.
  ModuleRunRoom get room {
    final members = {for (final mission in missions) mission.operator.id};
    var slots = moduleSquadSize - members.length;
    int? deployable;
    Set<String>? professions;
    Set<String>? positions;
    Set<String>? rarities;
    final banned = <String>{};
    ModuleStageMission? first;
    var nobodyFalls = false;

    Set<String> narrow(Set<String>? current, Iterable<String> allowed) =>
        current == null
            ? allowed.toSet()
            : current.intersection(allowed.toSet());

    for (final mission in missions) {
      final rule = mission.rule.squad;
      final others = members.length - 1;
      if (rule.maxOthers case final limit?) {
        slots = min(slots, max(0, limit - others));
      }
      if (rule.maxOthersDeployed case final limit?) {
        final left = max(0, limit - others);
        deployable = deployable == null ? left : min(deployable, left);
      }
      switch (rule.trait) {
        case ModuleSquadTrait.profession:
          professions = narrow(professions, rule.allowed.keys);
        case ModuleSquadTrait.position:
          positions = narrow(positions, rule.allowed.keys);
        case ModuleSquadTrait.rarity:
          rarities = narrow(rarities, rule.allowed.keys);
        case null:
      }
      banned.addAll(rule.bannedProfessions);
      nobodyFalls = nobodyFalls || rule.nobodyFalls;
      if (rule.deployOrder == 1) {
        first = mission;
      }
    }
    professions = professions?.difference(banned);
    final closed = [professions, positions, rarities]
        .any((allowed) => allowed != null && allowed.isEmpty);
    return ModuleRunRoom(
      slots: closed ? 0 : slots,
      deployable: deployable,
      professions: professions,
      bannedProfessions: professions == null ? banned : const {},
      positions: positions,
      rarities: rarities,
      nobodyFalls: nobodyFalls,
      firstDeployed: first,
    );
  }

  /// The kills the missions ask for against what [level] spawns on
  /// [difficulty] (`stageRuneDifficulty` of the stage).
  ModuleKillCheck killCheck(LevelIndexEntry level, String difficulty) =>
      ModuleKillCheck._of(missions, level, difficulty);
}

/// Who may fill the squad of a run beside the operators with a mission.
final class ModuleRunRoom {
  const ModuleRunRoom({
    required this.slots,
    this.deployable,
    this.professions,
    this.bannedProfessions = const {},
    this.positions,
    this.rarities,
    this.nobodyFalls = false,
    this.firstDeployed,
  });

  /// Free places, one of them for a support unit.
  final int slots;

  /// How many of them may be deployed; null without a limit.
  final int? deployable;

  /// The professions they may have; null for any but [bannedProfessions].
  final Set<String>? professions;
  final Set<String> bannedProfessions;
  final Set<String>? positions;
  final Set<String>? rarities;

  /// No operator of the squad may be defeated.
  final bool nobodyFalls;

  /// The mission whose operator has to be deployed first and stay.
  final ModuleStageMission? firstDeployed;
}

/// How [ModuleKillCount.asked] compares with [ModuleKillCount.fixed].
enum ModuleKillLevel {
  /// Enough, or only one operator needs them: the game set that number.
  fine,

  /// From [moduleKillsTightShare] on: the operators get in each other's way.
  tight,

  /// More than the fixed waves have.
  short,
}

/// Kills asked for and enemies there.
final class ModuleKillCount {
  const ModuleKillCount({
    required this.asked,
    required this.fixed,
    required this.level,
    required this.clears,
    this.enemyIds = const {},
  });

  /// The kills all operators of the run need together.
  final int asked;

  /// What the fixed waves have of them: a lower bound, because random spawns
  /// and groups something outside the level file turns on are not in it.
  final int fixed;
  final ModuleKillLevel level;

  /// An estimate of how often the run has to be repeated so that every
  /// operator once finds its share in the fixed waves.
  final int clears;

  /// The enemies this count is about; empty for all of the stage.
  final Set<String> enemyIds;
}

/// The kill missions of a run against the waves of its stage.
final class ModuleKillCheck {
  const ModuleKillCheck({
    this.total,
    this.named = const [],
    this.uncounted = 0,
  });

  factory ModuleKillCheck._of(
    List<ModuleStageMission> missions,
    LevelIndexEntry level,
    String difficulty,
  ) {
    final targets = <(String operatorId, ModuleKillTarget target)>[
      for (final mission in missions)
        if (mission.rule.kills case final target?)
          (mission.operator.id, target),
    ];
    if (targets.isEmpty) {
      return const ModuleKillCheck();
    }

    // Enemies that some mission takes either of are counted together.
    final groups = <Set<String>>[];
    for (final (_, target) in targets) {
      if (target.enemyIds.isEmpty) {
        continue;
      }
      final joined = {...target.enemyIds};
      groups.removeWhere((group) {
        final overlaps = group.any(joined.contains);
        if (overlaps) {
          joined.addAll(group);
        }
        return overlaps;
      });
      groups.add(joined);
    }

    // A kill belongs to one operator but counts for all its missions, so an
    // operator needs the highest of its targets, not their sum.
    final hidden = level.hiddenGroupsOn(difficulty);
    final totals = <String, int>{};
    final named = <ModuleKillCount>[];
    for (final group in groups) {
      final asked = <String, int>{};
      for (final (id, target) in targets) {
        if (target.enemyIds.any(group.contains)) {
          asked[id] = max(asked[id] ?? 0, target.named);
        }
      }
      for (final MapEntry(key: id, value: count) in asked.entries) {
        totals[id] = (totals[id] ?? 0) + count;
      }
      final fixed = group.fold(
        0,
        (sum, id) => sum + (level.enemy(id)?.countWith(hidden) ?? 0),
      );
      // An enemy the fixed waves do not have comes from somewhere else (a
      // boss an event of the battle brings): nothing to compare with.
      if (fixed > 0) {
        named.add(_count(asked.values, fixed, enemyIds: group));
      }
    }
    for (final (id, target) in targets) {
      totals[id] = max(totals[id] ?? 0, target.total);
    }
    // The game leaves some out of the number of enemies of a stage (drones a
    // boss sends, parts of a machine). A mission that names one of them still
    // counts it, so [named] has them.
    final uncounted = level.enemies.fold(
      0,
      (sum, enemy) => enemy.notCounted ? sum + enemy.countWith(hidden) : sum,
    );
    final spawns = level.spawnsOn(difficulty) - uncounted;
    return ModuleKillCheck(
      total: spawns > 0 ? _count(totals.values, spawns) : null,
      named: named,
      uncounted: uncounted,
    );
  }

  static ModuleKillCount _count(
    Iterable<int> shares,
    int fixed, {
    Set<String> enemyIds = const {},
  }) {
    final asked = shares.fold(0, (sum, share) => sum + share);
    final shared = shares.length > 1;
    return ModuleKillCount(
      asked: asked,
      fixed: fixed,
      level: !shared
          ? ModuleKillLevel.fine
          : asked > fixed
              ? ModuleKillLevel.short
              : asked >= fixed * moduleKillsTightShare
                  ? ModuleKillLevel.tight
                  : ModuleKillLevel.fine,
      clears: _clears(shares, fixed),
      enemyIds: enemyIds,
    );
  }

  /// Largest share first, each into the first clear with enough enemies
  /// left; a share no clear has enough for takes one alone.
  static int _clears(Iterable<int> shares, int fixed) {
    final left = <int>[];
    for (final share in shares.toList()..sort((a, b) => b.compareTo(a))) {
      final index = left.indexWhere((enemies) => enemies >= share);
      if (index < 0) {
        left.add(fixed - share);
      } else {
        left[index] -= share;
      }
    }
    return max(1, left.length);
  }

  /// All kills of the run; null without a kill mission or a count of the
  /// stage's enemies.
  final ModuleKillCount? total;

  /// Per enemy (or enemies counted together) some mission names, without
  /// those the fixed waves do not have.
  final List<ModuleKillCount> named;

  /// The enemies of the fixed waves [total] leaves out, because the game does
  /// not count them ([LevelIndexEnemy.notCounted]).
  final int uncounted;

  /// How often the run has to be repeated, by the count that needs most.
  int get clears => [
        1,
        if (total case final total?) total.clears,
        for (final count in named) count.clears,
      ].reduce(max);
}
