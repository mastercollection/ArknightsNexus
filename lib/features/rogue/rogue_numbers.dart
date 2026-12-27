import '../../domain/packs/rogue_guide.dart';
import '../../domain/stage.dart';
import 'rogue_enemies.dart';

/// The four numbers of an enemy a level can set, before any rule of the level
/// (an emergency operation's, or one a boss operation always has).
typedef RogueNumbers = ({num hp, num atk, num def, num res});

/// The numbers of [stats].
RogueNumbers rogueNumbersOfStats(EnemyStats stats) => (
      hp: stats.maxHp,
      atk: stats.atk,
      def: stats.def,
      res: stats.magicResistance,
    );

/// The numbers [enemy] has in the level of [spot]: the enemy table's, with
/// those the level sets in their place. Null where some of them are only in
/// the level file: the index does not have what the level sets, or the level
/// defines the enemy and the index lacks a part of it.
RogueNumbers? rogueNumbersIn(RogueEnemy enemy, RogueEnemySpot spot) {
  final table = enemy.stats;
  if (!spot.changesStats) {
    return table == null ? null : rogueNumbersOfStats(table);
  }
  final own = spot.enemy.stats;
  if (own == null) {
    return null;
  }
  // An enemy the level defines whole takes nothing from the table.
  final base = spot.enemy.ownData ? null : table;
  final hp = own.hp ?? base?.maxHp;
  final atk = own.atk ?? base?.atk;
  final def = own.def ?? base?.def;
  final res = own.res ?? base?.magicResistance;
  return hp == null || atk == null || def == null || res == null
      ? null
      : (hp: hp, atk: atk, def: def, res: res);
}

/// One number over several operations.
final class RogueStatRange {
  const RogueStatRange({
    required this.low,
    required this.high,
    this.lowIn = const [],
    this.highIn = const [],
  });

  const RogueStatRange.single(num value) : this(low: value, high: value);

  final num low;
  final num high;

  /// The operations that have the lowest and the highest, in the guide's
  /// order; empty when the range is one value.
  final List<RogueOperation> lowIn;
  final List<RogueOperation> highIn;

  bool get isSingle => low == high;
}

/// The numbers of an enemy over the operations a list asks for.
final class RogueNumbersView {
  const RogueNumbersView({
    required this.hp,
    required this.atk,
    required this.def,
    required this.res,
    this.someUnknown = false,
  });

  /// One level's numbers.
  RogueNumbersView.single(RogueNumbers numbers)
      : this(
          hp: RogueStatRange.single(numbers.hp),
          atk: RogueStatRange.single(numbers.atk),
          def: RogueStatRange.single(numbers.def),
          res: RogueStatRange.single(numbers.res),
        );

  final RogueStatRange hp;
  final RogueStatRange atk;
  final RogueStatRange def;
  final RogueStatRange res;

  /// Whether some operation sets numbers that are not known here, so that
  /// the ranges may not hold them.
  final bool someUnknown;

  /// Whether every operation has the same numbers.
  bool get isSingle =>
      hp.isSingle && atk.isSingle && def.isSingle && res.isSingle;
}

/// The numbers of [enemy] over [appearances] at the difficulty; null when
/// they are known for none of them.
RogueNumbersView? rogueNumbersOf(
  RogueEnemy enemy,
  Iterable<RogueEnemyAppearance> appearances, {
  required bool emergency,
}) {
  final known = <(RogueOperation, RogueNumbers)>[];
  var someUnknown = false;
  for (final appearance in appearances) {
    for (final spot in appearance.spotsAt(emergency: emergency)) {
      if (rogueNumbersIn(enemy, spot) case final numbers?) {
        known.add((appearance.operation, numbers));
      } else {
        someUnknown = true;
      }
    }
  }
  if (known.isEmpty) {
    return null;
  }

  RogueStatRange rangeOf(num Function(RogueNumbers numbers) stat) {
    var low = stat(known.first.$2);
    var high = low;
    for (final (_, numbers) in known) {
      final value = stat(numbers);
      low = value < low ? value : low;
      high = value > high ? value : high;
    }
    if (low == high) {
      return RogueStatRange.single(low);
    }
    List<RogueOperation> operationsWith(num value) => {
          for (final (operation, numbers) in known)
            if (stat(numbers) == value) operation,
        }.toList();
    return RogueStatRange(
      low: low,
      high: high,
      lowIn: operationsWith(low),
      highIn: operationsWith(high),
    );
  }

  return RogueNumbersView(
    hp: rangeOf((numbers) => numbers.hp),
    atk: rangeOf((numbers) => numbers.atk),
    def: rangeOf((numbers) => numbers.def),
    res: rangeOf((numbers) => numbers.res),
    someUnknown: someUnknown,
  );
}
