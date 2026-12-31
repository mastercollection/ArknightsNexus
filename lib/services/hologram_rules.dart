/// The contract calculator of the Holographic Combat Matrix. Everything
/// about which contracts may be on together comes from the tables; how their
/// effects combine does not (see [HologramEnemyChange]).
library;

import 'dart:math' as math;

import '../domain/packs/crisis.dart';
import '../domain/packs/level_index.dart';
import '../domain/stage.dart';
import '../raw_models/level_data.dart';
import 'normalizers/stage_rune_applier.dart';

/// How the contracts of a [HologramContractGroup] are picked.
enum HologramGroupKind {
  /// Always on.
  fixed,

  /// Exactly one is on.
  chooseOne,

  /// Each is a switch of its own.
  free,

  /// At most one is on.
  exclusive,
}

final class HologramContractGroup {
  const HologramContractGroup(this.kind, this.contracts);

  final HologramGroupKind kind;
  final List<HologramContract> contracts;
}

/// The contracts of [stage] as they are picked: the mandatory ones first,
/// then the free ones together, then every group with a choice. A group of
/// one contract is a free one.
List<HologramContractGroup> hologramGroups(HologramStage stage) {
  final fixed = <HologramContract>[];
  final free = <HologramContract>[];
  final groups = <String, List<HologramContract>>{};
  for (final contract in stage.contracts) {
    if (contract.group case final group?) {
      (groups[group] ??= []).add(contract);
    } else {
      (contract.essential ? fixed : free).add(contract);
    }
  }
  final choices = <HologramContractGroup>[];
  final exclusives = <HologramContractGroup>[];
  for (final contracts in groups.values) {
    if (contracts.any((contract) => contract.essential)) {
      if (contracts.length == 1) {
        fixed.addAll(contracts);
      } else {
        choices.add(
          HologramContractGroup(HologramGroupKind.chooseOne, contracts),
        );
      }
    } else if (contracts.length == 1) {
      free.addAll(contracts);
    } else {
      exclusives.add(
        HologramContractGroup(HologramGroupKind.exclusive, contracts),
      );
    }
  }
  // Those of the groups of one go to their place among the others.
  final order = {
    for (final (index, contract) in stage.contracts.indexed) contract: index,
  };
  free.sort((a, b) => order[a]!.compareTo(order[b]!));
  return [
    if (fixed.isNotEmpty) HologramContractGroup(HologramGroupKind.fixed, fixed),
    ...choices,
    if (free.isNotEmpty) HologramContractGroup(HologramGroupKind.free, free),
    ...exclusives,
  ];
}

/// The contracts of [stage] that are on when [chosen] were picked, in the
/// stage's order: with the mandatory ones, the first of a mandatory group
/// nothing was picked of, and only the first pick of every group. Unknown
/// ids are dropped, so a stored choice may be of an older table.
List<HologramContract> activeContracts(
  HologramStage stage,
  Iterable<String> chosen,
) {
  final wanted = chosen.toSet();
  final active = <HologramContract>{};
  for (final group in hologramGroups(stage)) {
    final picked = group.contracts.where((c) => wanted.contains(c.id));
    switch (group.kind) {
      case HologramGroupKind.fixed:
        active.addAll(group.contracts);
      case HologramGroupKind.free:
        active.addAll(picked);
      case HologramGroupKind.chooseOne:
        active.add(picked.firstOrNull ?? group.contracts.first);
      case HologramGroupKind.exclusive:
        active.addAll(picked.take(1));
    }
  }
  return [
    for (final contract in stage.contracts)
      if (active.contains(contract)) contract,
  ];
}

/// The ids that are on after a tap on the contract [id] while [active] are:
/// a mandatory contract stays, another one of the same group makes place.
List<String> toggleContract(
  HologramStage stage,
  List<HologramContract> active,
  String id,
) {
  final ids = [for (final contract in active) contract.id];
  final contract = stage.contract(id);
  if (contract == null) {
    return ids;
  }
  if (ids.contains(id)) {
    return contract.essential ? ids : (ids..remove(id));
  }
  final group = contract.group;
  return [
    for (final other in active)
      if (group == null || other.group != group) other.id,
    id,
  ];
}

int hologramScore(Iterable<HologramContract> active) =>
    active.fold(0, (sum, contract) => sum + contract.score);

/// The most [stage] can give.
int maxHologramScore(HologramStage stage) {
  var score = 0;
  for (final group in hologramGroups(stage)) {
    final scores = [for (final contract in group.contracts) contract.score];
    score += switch (group.kind) {
      HologramGroupKind.fixed ||
      HologramGroupKind.free =>
        scores.fold(0, (sum, score) => sum + score),
      HologramGroupKind.chooseOne ||
      HologramGroupKind.exclusive =>
        scores.fold(0, math.max),
    };
  }
  return score;
}

/// One number the active contracts change on the player's side.
final class HologramNumber {
  const HologramNumber({
    required this.kind,
    this.value = 0,
    this.professions = const [],
    this.position,
    this.tiles = const [],
  });

  final HologramEffectKind kind;
  final double value;

  /// Empty for every class.
  final List<String> professions;

  /// `MELEE` or `RANGED`; null for both.
  final String? position;
  final List<String> tiles;
}

const _numberKinds = [
  HologramEffectKind.lifePoints,
  HologramEffectKind.squadLimit,
  HologramEffectKind.deployLimit,
  HologramEffectKind.costInterval,
  HologramEffectKind.costAdd,
  HologramEffectKind.costFactor,
  HologramEffectKind.redeployAdd,
  HologramEffectKind.redeployFactor,
  HologramEffectKind.exclude,
  HologramEffectKind.forbidTiles,
];

/// What [active] change for the player, one entry per kind and per classes
/// it is for. Two of the same join: a sum, a product, or for a limit the
/// tighter one. No stage has two of a limit so far.
List<HologramNumber> hologramNumbers(Iterable<HologramContract> active) {
  final numbers = <String, HologramNumber>{};
  for (final contract in active) {
    for (final effect in contract.effects) {
      if (!_numberKinds.contains(effect.kind)) {
        continue;
      }
      final key = '${effect.kind.name}|${effect.professions.join(',')}'
          '|${effect.position}';
      final before = numbers[key];
      final value = effect.value ?? 0;
      numbers[key] = HologramNumber(
        kind: effect.kind,
        value: before == null
            ? value
            : switch (effect.kind) {
                HologramEffectKind.lifePoints ||
                HologramEffectKind.squadLimit =>
                  math.min(before.value, value),
                HologramEffectKind.costInterval ||
                HologramEffectKind.costFactor ||
                HologramEffectKind.redeployFactor =>
                  before.value * value,
                _ => before.value + value,
              },
        professions: effect.professions,
        position: effect.position,
        tiles: {...?before?.tiles, ...effect.tiles}.toList(),
      );
    }
  }
  return numbers.values.toList()
    ..sort(
      (a, b) =>
          _numberKinds.indexOf(a.kind).compareTo(_numberKinds.indexOf(b.kind)),
    );
}

/// The contracts of [active] with an effect that no number of the page
/// shows, so that their text has to be read. A group switch belongs here
/// when no spawn of the level [entry] is in the group: it places a device
/// or opens a branch then. Without [entry] every group switch does, since
/// the enemies are then listed whatever the groups.
List<HologramContract> textOnlyContracts(
  Iterable<HologramContract> active, {
  LevelIndexEntry? entry,
}) {
  final spawnGroups = _spawnGroups(entry);
  bool isText(HologramEffect effect) => switch (effect.kind) {
        HologramEffectKind.other => true,
        HologramEffectKind.groupsOn ||
        HologramEffectKind.groupsOff =>
          !effect.groups.every(spawnGroups.contains),
        _ => false,
      };
  return [
    for (final contract in active)
      if (contract.effects.isEmpty || contract.effects.any(isText)) contract,
  ];
}

/// The hidden groups that spawns of the level [entry] are in.
Set<String> _spawnGroups(LevelIndexEntry? entry) => {
      for (final enemy in entry?.enemies ?? const <LevelIndexEnemy>[])
        ...enemy.hiddenCounts.keys,
    };

/// An enemy as the active contracts leave it.
final class HologramEnemy {
  const HologramEnemy({
    required this.enemy,
    required this.stats,
    this.count,
    this.isConditional = false,
    this.changed = const {},
    this.hasMoreEffects = false,
  });

  /// As the level has it, before any contract.
  final StageEnemy enemy;

  /// With the contracts.
  final EnemyStats stats;

  /// How many spawn; null when the level index is missing, and for one
  /// that is only [isConditional].
  final int? count;

  /// Something in the battle decides whether it comes: a branch, a random
  /// draw, another enemy.
  final bool isConditional;

  /// The fields of [EnemyStats] the contracts changed, with the value
  /// before.
  final Map<String, double> changed;

  /// A contract changes it in a way only the text says.
  final bool hasMoreEffects;
}

/// What the contracts do to the numbers of one enemy.
///
/// The tables give three kinds of numbers and not how they combine. This is
/// our own assumption, and the page calls every result an estimate:
///
///     value = (base + adds) * product of factors * (1 + sum of parts)
///
/// That a part is added to 1 and a factor is not is certain: the text of
/// `enemy_attribute_additive_mul` 0.5 says +50 %, that of
/// `enemy_attribute_mul` 1.4 says "raised to 140 %".
final class HologramEnemyChange {
  final _adds = <String, double>{};
  final _factors = <String, double>{};
  final _parts = <String, double>{};

  void add(HologramEffect effect) {
    for (final MapEntry(key: field, :value) in effect.stats.entries) {
      switch (effect.kind) {
        case HologramEffectKind.enemyAdd:
          _adds[field] = (_adds[field] ?? 0) + value;
        case HologramEffectKind.enemyFactor:
          _factors[field] = (_factors[field] ?? 1) * value;
        case HologramEffectKind.enemyPart:
          _parts[field] = (_parts[field] ?? 0) + value;
        default:
      }
    }
  }

  // Only for its [StageRuneApplier.applyRules], so that a contract counts
  // the way a rule of the level does.
  static final _applier = StageRuneApplier(RawLevelData.fromJson(const {}));

  EnemyStats applyTo(EnemyStats stats) {
    final factors = {
      for (final field in {..._factors.keys, ..._parts.keys})
        // An enemy without a range of its own has 0 or -1 here.
        if (field != 'rangeRadius' || stats.rangeRadius > 0)
          field: math.max(
            0.0,
            (_factors[field] ?? 1) * (1 + (_parts[field] ?? 0)),
          ),
    };
    final adds = {..._adds};
    if (stats.attackSpeed == 0 &&
        (adds.containsKey('attackSpeed') ||
            factors.containsKey('attackSpeed'))) {
      adds['attackSpeed'] = (adds['attackSpeed'] ?? 0) + _usualAttackSpeed;
    }
    return _applier.applyRules(stats, adds: adds, factors: factors);
  }
}

/// The attack speed of nearly every enemy. The tables have 0 for the few
/// whose speed they leave unset; those attack like the others.
const _usualAttackSpeed = 100.0;

/// The number the [EnemyStats] field [field] holds.
double enemyStatOf(EnemyStats stats, String field) => switch (field) {
      'maxHp' => stats.maxHp.toDouble(),
      'atk' => stats.atk.toDouble(),
      'def' => stats.def.toDouble(),
      'magicResistance' => stats.magicResistance,
      'moveSpeed' => stats.moveSpeed,
      'attackSpeed' => stats.attackSpeed,
      'massLevel' => stats.massLevel.toDouble(),
      'rangeRadius' => stats.rangeRadius,
      _ => throw ArgumentError.value(field, 'field'),
    };

/// The fields [enemyStatOf] knows, in the order the page lists them.
const hologramStatFields = [
  'maxHp',
  'atk',
  'def',
  'magicResistance',
  'moveSpeed',
  'attackSpeed',
  'massLevel',
  'rangeRadius',
];

/// The enemies of [stage] while [active] are on, in the level's order.
///
/// Values come from [detail]. The counts and who appears at all come from
/// [entry]: [detail] adds up the spawns of every hidden group, on or off, and
/// does not say which group a spawn is in. Without [entry] every enemy of the
/// level is listed, without counts.
List<HologramEnemy> hologramEnemies(
  HologramStage stage,
  List<HologramContract> active,
  StageDetail detail, {
  LevelIndexEntry? entry,
}) {
  final effects = [for (final contract in active) ...contract.effects];
  final replaced = {
    for (final effect in effects)
      if (effect.kind == HologramEffectKind.enemyReplace)
        effect.from!: effect.to!,
  };
  final spawns = entry == null
      ? null
      : _spawns(entry, stage: stage, effects: effects, replaced: replaced);

  final seen = <String>{};
  final enemies = <HologramEnemy>[];
  for (final enemy in detail.enemies) {
    final id = enemy.enemyId;
    if (replaced.containsKey(id) ||
        (spawns != null && !spawns.containsKey(id)) ||
        !seen.add(id)) {
      continue;
    }
    final change = HologramEnemyChange();
    var hasMoreEffects = false;
    for (final effect in effects) {
      if (!effect.isFor(id, enemy.levelType)) {
        continue;
      }
      if (effect.kind.changesEnemyStats) {
        change.add(effect);
      } else if (effect.kind == HologramEffectKind.other && effect.onEnemies) {
        hasMoreEffects |= effect.talents.isEmpty ||
            _hasTalent(enemy.stats.talents, effect.talents);
      }
    }
    final stats = change.applyTo(enemy.stats);
    final count = spawns?[id];
    enemies.add(
      HologramEnemy(
        enemy: enemy,
        stats: stats,
        count: count == 0 ? null : count,
        isConditional: count == 0,
        changed: {
          for (final field in hologramStatFields)
            if (enemyStatOf(enemy.stats, field) != enemyStatOf(stats, field))
              field: field == 'attackSpeed' && enemy.stats.attackSpeed == 0
                  ? _usualAttackSpeed
                  : enemyStatOf(enemy.stats, field),
        },
        hasMoreEffects: hasMoreEffects,
      ),
    );
  }
  return enemies;
}

/// The enemies that appear, with how many the waves spawn; 0 for one that
/// may only appear.
Map<String, int> _spawns(
  LevelIndexEntry entry, {
  required HologramStage stage,
  required List<HologramEffect> effects,
  required Map<String, String> replaced,
}) {
  Set<String> groups(HologramEffectKind kind) => {
        for (final effect in effects)
          if (effect.kind == kind) ...effect.groups,
      };
  // A group that one contract turns on and another off is off: the mode's
  // groups are switched that way (`sotiab` for `sotiab1`), and none is in
  // both lists of one choice so far.
  final on = {
    ...entry.hiddenGroupsOn('NORMAL'),
    ...groups(HologramEffectKind.groupsOn),
  }..removeAll(groups(HologramEffectKind.groupsOff));
  final targets = {
    for (final contract in stage.contracts)
      for (final effect in contract.effects)
        if (effect.to case final to?) to,
  };

  final openers = _branchOpeners(entry, stage);

  final spawns = <String, int>{};
  for (final enemy in entry.enemies) {
    final id = replaced[enemy.enemyId] ?? enemy.enemyId;
    final count = enemy.countWith(on);
    final mayAppear = enemy.randomCount > 0 ||
        (enemy.branchCount > 0 &&
            (openers[enemy.enemyId]?.any(on.contains) ?? true)) ||
        (enemy.isOnlyNamed && !targets.contains(enemy.enemyId));
    if (count > 0 || mayAppear) {
      spawns[id] = (spawns[id] ?? 0) + count;
    }
  }
  return spawns;
}

/// By enemy, the hidden groups that open the branches it comes from, for the
/// enemies the contracts tell this of. One that is missing may come whatever
/// is on.
///
/// The level index does not say what starts a branch, so this is read from
/// the contracts of [stage], and is our own inference: a contract that turns
/// on a group without spawns and also names an enemy brings that enemy by
/// the group, and so does every other contract that turns the group on. It
/// holds for `02-04`, the only level so far whose branches spawn enemies:
/// `enemy_skyland_3_b` turns on `route` and raises the HP of
/// `enemy_1266_nhapos`, and in the level file the devices of `route` start
/// the branches with that enemy.
Map<String, Set<String>> _branchOpeners(
  LevelIndexEntry entry,
  HologramStage stage,
) {
  final spawnGroups = _spawnGroups(entry);
  final openers = <String, Set<String>>{};
  for (final HologramContract(:effects) in stage.contracts) {
    final groups = {
      for (final effect in effects)
        if (effect.kind == HologramEffectKind.groupsOn) ...effect.groups,
    }.difference(spawnGroups);
    if (groups.isEmpty) {
      continue;
    }
    for (final effect in effects) {
      for (final enemy in effect.enemies) {
        (openers[enemy] ??= {}).addAll(groups);
      }
    }
  }
  return openers;
}

bool _hasTalent(List<EnemyValue> talents, List<String> keys) {
  final wanted = {for (final key in keys) key.toLowerCase()};
  return talents.any((talent) => wanted.contains(talent.key.toLowerCase()));
}
