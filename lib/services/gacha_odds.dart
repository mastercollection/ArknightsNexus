import '../domain/packs/gacha.dart';
import 'gacha_engine.dart';

/// On a SINGLE banner the rate-up is the next six-star once this many pulls
/// brought none.
///
/// Our own constant: the tables give the rule a name (`guaranteeName`) and no
/// number. The planner says so and lets the user turn the rule off.
const gachaSelectionPulls = 150;

/// The most pulls a six-star can take: the chance is 100% in this one
/// ([gachaSixChance]).
final int gachaSixCertainAt = () {
  var pulls = 0;
  while (gachaSixChance(pulls) < 1) {
    pulls++;
  }
  return pulls + 1;
}();

/// The highest number of pulls without a six-star there can be.
final int gachaMaxPity = gachaSixCertainAt - 1;

/// The pulls a six-star takes on average, from a fresh start.
double gachaMeanPullsPerSix() {
  var mean = 0.0;
  var none = 1.0;
  for (var since = 0; since < gachaSixCertainAt; since++) {
    mean += none;
    none *= 1 - gachaSixChance(since);
  }
  return mean;
}

/// How likely every number of pulls since the last six-star is.
///
/// After pulls that are only planned nobody knows the number, but the rules
/// give the chance of each: that is what the next banner of the same count
/// starts from.
final class GachaPity {
  /// Exactly [pulls] pulls since the last six-star; a number that cannot be
  /// is the nearest one that can.
  factory GachaPity.at(int pulls) {
    final known = pulls.clamp(0, gachaMaxPity);
    return GachaPity._(
      List.unmodifiable([
        for (var since = 0; since < gachaSixCertainAt; since++)
          since == known ? 1.0 : 0.0,
      ]),
      known,
    );
  }

  const GachaPity._(this.chances, [this.known]);

  /// By the number of pulls, 0 to [gachaMaxPity]; together 1.
  final List<double> chances;

  /// The number when it is certain; null when it is only expected.
  final int? known;

  /// The number to expect.
  double get mean {
    var mean = 0.0;
    for (final (since, chance) in chances.indexed) {
      mean += since * chance;
    }
    return mean;
  }

  /// What it is after [pulls] more on a banner, where [odds] say when one
  /// operator is certain: that pull is a six-star as well.
  GachaPity after(int pulls, {GachaOdds odds = const GachaOdds(share: 0)}) =>
      pulls <= 0 ? this : odds.run(pulls, start: this).pity;

  /// What it is after [pulls] more when at least one of them was a six-star,
  /// nobody knows which.
  GachaPity afterSix(int pulls) {
    final none = [...chances];
    final some = List<double>.filled(gachaSixCertainAt, 0);
    for (var pull = 0; pull < pulls; pull++) {
      final six = GachaOdds._pull(none).six;
      some[0] = GachaOdds._pull(some).six + six;
    }
    final sum = some.fold(0.0, (sum, chance) => sum + chance);
    return sum == 0
        ? this
        : GachaPity._(
            List.unmodifiable([for (final chance in some) chance / sum]),
          );
  }
}

/// How one operator can come on a banner.
final class GachaOdds {
  const GachaOdds({
    required this.share,
    this.certainAt,
    this.selectionAfter,
  });

  /// Any six-star, whichever it is.
  static const anySix = GachaOdds(share: 1);

  /// The operator's part of the six-star pulls, 0 to 1.
  final double share;

  /// The pull that gives the operator if none before it did; null without
  /// such a rule. Whether the count starts over after that does not matter
  /// for the first copy.
  final int? certainAt;

  /// After this many pulls without the operator the next six-star is it.
  final int? selectionAfter;

  /// The odds of the next pulls once [pulls] on the banner did not bring the
  /// operator.
  GachaOdds afterMiss(int pulls) {
    int? left(int? rule) =>
        rule == null ? null : (rule > pulls ? rule - pulls : 0);
    final certain = left(certainAt);
    return GachaOdds(
      share: share,
      // Past its pull the rule has said the operator came: it says nothing
      // about the pulls after that.
      certainAt: certain == 0 ? null : certain,
      selectionAfter: left(selectionAfter),
    );
  }

  /// The chance of at least one copy within 0, 1, ... [pulls] pulls, and the
  /// pulls since the last six-star after all of them, whether the operator
  /// came or not. The first pull is made at [start].
  ///
  /// Exact: what is followed is the probability of every number of pulls
  /// since the last six-star, with the operator and without.
  ({List<double> chances, GachaPity pity}) run(
    int pulls, {
    required GachaPity start,
  }) {
    final missing = [...start.chances];
    final there = List<double>.filled(gachaSixCertainAt, 0);
    var got = 0.0;
    final result = [0.0];
    for (var pull = 1; pull <= pulls; pull++) {
      final after = selectionAfter;
      final part = after != null && pull > after ? 1.0 : share;
      final (six: missedSix, :sum) = _pull(missing);
      final (six: laterSix, sum: _) = _pull(there);
      got += missedSix * part;
      missing[0] = missedSix * (1 - part);
      there[0] = laterSix + missedSix * part;
      if (pull == certainAt) {
        got = 1;
        // Whoever had to wait for this pull has the operator now.
        there[0] += sum - missedSix * part;
        missing.fillRange(0, missing.length, 0);
      }
      // Certain is certain, whatever the sums of the parts lost.
      result.add(got > 1 - 1e-10 ? 1 : got);
    }
    return (
      chances: result,
      pity: pulls <= 0
          ? start
          : GachaPity._(
              List.unmodifiable([
                for (var since = 0; since < gachaSixCertainAt; since++)
                  missing[since] + there[since],
              ]),
            ),
    );
  }

  /// One pull of everybody in [states]: those without a six-star move one
  /// on, the place of the others is left empty. [sum] is how many there were.
  static ({double six, double sum}) _pull(List<double> states) {
    var sixes = 0.0;
    var sum = 0.0;
    for (var since = gachaMaxPity; since >= 0; since--) {
      final state = states[since];
      if (state == 0) {
        continue;
      }
      final six = state * gachaSixChance(since);
      sixes += six;
      sum += state;
      if (since < gachaMaxPity) {
        states[since + 1] = state - six;
      }
      states[since] = 0;
    }
    return (six: sixes, sum: sum);
  }

  /// The chances of [run] with [pity] pulls since the last six-star when the
  /// first one is made.
  List<double> chances(int pulls, {int pity = 0}) =>
      run(pulls, start: GachaPity.at(pity)).chances;

  /// The chance of at least one copy within [pulls] pulls.
  double chance(int pulls, {int pity = 0}) => chances(pulls, pity: pity).last;
}

/// Why a banner has no odds.
enum GachaOddsGap {
  /// A type this app does not know.
  unknownType,

  /// The table does not say how many six-star rate-ups there are.
  rateUpsUnknown,
}

/// How many six-star rate-ups share [pool]'s rate-up part; null when the
/// data does not say and the user has to.
int? gachaRateUpCount(GachaPool pool) {
  final fixed = gachaRateUps6(pool);
  if (fixed != null) {
    return fixed;
  }
  switch (pool.kind) {
    case GachaBannerKind.orienteering || GachaBannerKind.returning:
      return GachaBannerType.orienteering.slots6;
    case GachaBannerKind.kernelLocating:
      // The kernel banners with a choice take two (`star6ChooseRuleConst`).
      return 2;
    default:
  }
  if (pool.ruleType == 'SINGLE') {
    // By its name; the table does not say it: our reading.
    return 1;
  }
  return pool.featured6.isEmpty ? null : pool.featured6.length;
}

/// The odds of [target] on [pool], or why there are none. Without a target
/// they are those of one particular rate-up, whichever it is, and on a
/// banner with a list of its own (`GachaPool.only6`) those of one particular
/// operator of it; never the odds of getting any of them.
///
/// [rateUps] is the user's number for a banner whose own number is not known
/// ([gachaRateUpCount]); [selectionRule] false leaves [gachaSelectionPulls]
/// out.
({GachaOdds? odds, GachaOddsGap? gap}) gachaOddsOf(
  GachaPool pool, {
  String? target,
  int? rateUps,
  bool selectionRule = true,
}) {
  if (pool.only6.isNotEmpty) {
    return (odds: GachaOdds(share: 1 / pool.only6.length), gap: null);
  }
  if (pool.kind == GachaBannerKind.other) {
    return (odds: null, gap: GachaOddsGap.unknownType);
  }
  final count = gachaRateUpCount(pool) ?? rateUps;
  if (count == null || count <= 0) {
    return (odds: null, gap: GachaOddsGap.rateUpsUnknown);
  }
  final guarantee = pool.guarantee;
  final sure = guarantee != null &&
      (target == null ||
          guarantee.operatorId == null ||
          guarantee.operatorId == target);
  return (
    odds: GachaOdds(
      share: (pool.share6 ?? GachaBannerType.of(pool.kind).share6) / count,
      certainAt: sure ? guarantee.pulls : null,
      selectionAfter: selectionRule && gachaHasSelectionRule(pool)
          ? gachaSelectionPulls
          : null,
    ),
    gap: null,
  );
}

/// Whether [gachaSelectionPulls] is about [pool].
bool gachaHasSelectionRule(GachaPool pool) =>
    pool.ruleType == 'SINGLE' && pool.selectionName != null;

/// Whether the table names a rule for [pool] that no number is known for, so
/// that the odds leave it out.
bool gachaHasUncountedRule(GachaPool pool) =>
    pool.selectionName != null && !gachaHasSelectionRule(pool);
