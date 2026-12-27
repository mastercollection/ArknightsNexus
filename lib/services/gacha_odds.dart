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

/// How one operator can come on a banner.
final class GachaOdds {
  const GachaOdds({
    required this.share,
    this.certainAt,
    this.selectionAfter,
  });

  /// The operator's part of the six-star pulls, 0 to 1.
  final double share;

  /// The pull that gives the operator if none before it did; null without
  /// such a rule. Whether the count starts over after that does not matter
  /// for the first copy.
  final int? certainAt;

  /// After this many pulls without the operator the next six-star is it.
  final int? selectionAfter;

  /// The chance of at least one copy within 0, 1, ... [pulls] pulls. [pity]
  /// is the number of pulls since the last six-star when the first one is
  /// made.
  ///
  /// Exact: what is followed is the probability of every number of pulls
  /// since the last six-star, for as long as the operator has not come.
  List<double> chances(int pulls, {int pity = 0}) {
    final states = List<double>.filled(gachaSixCertainAt, 0);
    states[pity.clamp(0, gachaMaxPity)] = 1;
    var got = 0.0;
    final result = [0.0];
    for (var pull = 1; pull <= pulls; pull++) {
      final after = selectionAfter;
      final part = after != null && pull > after ? 1.0 : share;
      var missed = 0.0;
      for (var since = gachaMaxPity; since >= 0; since--) {
        final state = states[since];
        if (state == 0) {
          continue;
        }
        final six = state * gachaSixChance(since);
        got += six * part;
        missed += six * (1 - part);
        if (since < gachaMaxPity) {
          states[since + 1] = state - six;
        }
        states[since] = 0;
      }
      states[0] = missed;
      if (pull == certainAt) {
        got = 1;
        states.fillRange(0, states.length, 0);
      }
      // Certain is certain, whatever the sums of the parts lost.
      result.add(got > 1 - 1e-10 ? 1 : got);
    }
    return result;
  }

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
