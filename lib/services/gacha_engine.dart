import 'dart:collection';
import 'dart:math' as math;

import '../domain/packs/gacha.dart';

/// Chance of each rarity in one pull. The game prints these numbers in the
/// rules of its beginner banner (`newbeeGachaPoolClient.gachaPoolDetail`).
const gachaBaseRates = {6: 0.02, 5: 0.08, 4: 0.5, 3: 0.4};

/// After this many pulls without a six-star the next one gets likelier with
/// every pull, by [gachaPityStep]. The tables only say that the chance
/// changes with the number of pulls (`dicRecruit6StarHint`); the two numbers
/// are our own constants.
const gachaPityStart = 50;
const gachaPityStep = 0.02;

/// The part of a rarity its rate-ups take, for banners the tables give no
/// number for: our own constants. The kernel banners with a choice print the
/// same 50% (`star6ChooseRuleConst`).
const gachaFeaturedShare = 0.5;
const gachaLimitedShare6 = 0.7;

/// The same of a SPECIAL banner without a preset: the numbers of
/// `specialGachaPercentDict`.
const gachaOrienteeringShare6 = 1.0;
const gachaOrienteeringShare5 = 0.6;

/// How many six-star rate-ups a banner of the data has, for the types where
/// that is known; null for the others. DOUBLE says it in its name (the
/// kernel ones of that name list two). LIMITED is our own reading: its
/// limited operator and the debuts of the day are two on about half of these
/// banners and never more.
int? gachaRateUps6(GachaPool pool) => switch (pool.ruleType) {
      'LIMITED' || 'DOUBLE' => 2,
      _ => null,
    };

/// The chance of a six-star in the pull after [pullsSinceSix] pulls without
/// one: 2% up to the 50th, 4% in the 51st, 100% in the 99th.
double gachaSixChance(int pullsSinceSix) => math.min(
      1,
      gachaBaseRates[6]! +
          gachaPityStep * math.max(0, pullsSinceSix - gachaPityStart + 1),
    );

/// The banners the simulator can set up by hand.
enum GachaBannerType {
  standard(slots6: 2, slots5: 3),
  limited(slots6: 2, slots5: 3, share6: gachaLimitedShare6),
  collaboration(slots6: 1, slots5: 4),
  kernel(slots6: 2, slots5: 3),
  orienteering(
    slots6: 3,
    slots5: 3,
    share6: gachaOrienteeringShare6,
    share5: gachaOrienteeringShare5,
  );

  const GachaBannerType({
    required this.slots6,
    required this.slots5,
    this.share6 = gachaFeaturedShare,
    this.share5 = gachaFeaturedShare,
  });

  /// How many rate-ups of six and five stars it can have.
  final int slots6;
  final int slots5;
  final double share6;
  final double share5;

  /// The type a banner of [kind] is simulated as.
  static GachaBannerType of(GachaBannerKind kind) => switch (kind) {
        GachaBannerKind.limited => limited,
        GachaBannerKind.collaboration => collaboration,
        GachaBannerKind.kernel ||
        GachaBannerKind.kernelLocating ||
        GachaBannerKind.kernelCelebration =>
          kernel,
        GachaBannerKind.orienteering ||
        GachaBannerKind.returning =>
          orienteering,
        GachaBannerKind.standard ||
        GachaBannerKind.celebration ||
        GachaBannerKind.other =>
          standard,
      };
}

/// What the user set the simulator to.
final class GachaSetup {
  const GachaSetup({
    this.type = GachaBannerType.standard,
    this.featured6 = const [],
    this.featured5 = const [],
    this.poolId,
  });

  /// [pool] with the rate-ups the data has for it.
  GachaSetup.ofPool(GachaPool pool)
      : type = GachaBannerType.of(pool.kind),
        featured6 = pool.featured6,
        featured5 = pool.featured5,
        poolId = pool.id;

  final GachaBannerType type;
  final List<String> featured6;
  final List<String> featured5;

  /// The banner of the data it stands for; null for one made by hand.
  final String? poolId;

  GachaSetup withFeatured(int rarity, List<String> ids) => GachaSetup(
        type: type,
        featured6: rarity == 6 ? List.unmodifiable(ids) : featured6,
        featured5: rarity == 5 ? List.unmodifiable(ids) : featured5,
        poolId: poolId,
      );

  GachaSetup withoutPool() =>
      GachaSetup(type: type, featured6: featured6, featured5: featured5);

  List<String> featured(int rarity) => rarity == 6 ? featured6 : featured5;

  /// How many six-star rate-ups [pool], the banner of this setup, has
  /// beyond the ones that are set; 0 when none is or the number is unknown.
  int missing6(GachaPool? pool) {
    final all = pool == null ? null : gachaRateUps6(pool);
    return all == null || featured6.isEmpty
        ? 0
        : math.max(0, all - featured6.length);
  }

  /// The part of [rarity] the rate-ups that are set take together. Where
  /// some of [pool] are missing, the set ones do not get that part as well.
  double shareOf(int rarity, GachaPool? pool) {
    if (rarity != 6) {
      return pool?.share5 ?? type.share5;
    }
    final share = pool?.share6 ?? type.share6;
    final missing = missing6(pool);
    return missing == 0
        ? share
        : share * featured6.length / (featured6.length + missing);
  }

  /// Null when [json] is no setup.
  static GachaSetup? tryParse(Map<String, Object?>? json) {
    final type = GachaBannerType.values.asNameMap()[json?['type']];
    if (json == null || type == null) {
      return null;
    }
    List<String> ids(Object? value, int max) => [
          if (value is List)
            for (final id in value.whereType<String>().toSet().take(max))
              if (id.isNotEmpty) id,
        ];
    final poolId = json['pool'];
    return GachaSetup(
      type: type,
      featured6: ids(json['six'], type.slots6),
      featured5: ids(json['five'], type.slots5),
      poolId: poolId is String && poolId.isNotEmpty ? poolId : null,
    );
  }

  Map<String, Object?> toJson() => {
        'type': type.name,
        if (featured6.isNotEmpty) 'six': featured6,
        if (featured5.isNotEmpty) 'five': featured5,
        if (poolId != null) 'pool': poolId,
      };
}

/// Everything a pull depends on.
final class GachaBanner {
  const GachaBanner({
    required this.pool,
    this.featured = const {},
    this.featuredShare = const {},
    this.fiveStarWithin = 10,
    this.guaranteePulls,
    this.guaranteeId,
    this.guaranteeRepeats = false,
  });

  /// The banner [setup] describes, on the operators of [data].
  factory GachaBanner.of(GachaData data, GachaSetup setup) {
    final type = setup.type;
    final preset = setup.poolId == null ? null : data.pool(setup.poolId!);
    final kernel = type == GachaBannerType.kernel;
    final guarantee = preset?.guarantee;
    final guaranteeId = guarantee?.operatorId ?? setup.featured6.firstOrNull;
    return GachaBanner(
      pool: {
        for (final rarity in gachaBaseRates.keys)
          rarity: rarity == 6 && (preset?.only6.isNotEmpty ?? false)
              ? preset!.only6
              : data.poolOf(rarity, kernel: kernel),
      },
      featured: {6: setup.featured6, 5: setup.featured5},
      featuredShare: {
        6: setup.shareOf(6, preset),
        5: setup.shareOf(5, preset),
      },
      fiveStarWithin: preset?.fiveStarWithin ?? 10,
      guaranteePulls: guaranteeId == null ? null : guarantee?.pulls,
      guaranteeId: guarantee == null ? null : guaranteeId,
      guaranteeRepeats: guarantee?.repeats ?? false,
    );
  }

  /// Rarity to the operators of the banner. The rate-ups need not be among
  /// them.
  final Map<int, List<String>> pool;
  final Map<int, List<String>> featured;

  /// The part of a rarity its rate-ups take together. It does not count for
  /// a rarity without rate-ups.
  final Map<int, double> featuredShare;

  /// A five-star or better comes within this many first pulls; 0 for never.
  final int fiveStarWithin;

  /// [guaranteeId] comes with this pull if it has not come before.
  final int? guaranteePulls;
  final String? guaranteeId;

  /// Counts again after every time [guaranteeId] came.
  final bool guaranteeRepeats;

  /// Whether every rarity has someone to draw.
  bool get isUsable => gachaBaseRates.keys.every(
        (rarity) =>
            (pool[rarity]?.isNotEmpty ?? false) ||
            (featured[rarity]?.isNotEmpty ?? false),
      );
}

/// One pull and who came.
final class GachaPull {
  const GachaPull({
    required this.number,
    required this.operatorId,
    required this.rarity,
    this.featured = false,
    this.guaranteed = false,
  });

  /// Counted from 1 since the session began.
  final int number;
  final String operatorId;
  final int rarity;

  /// One of the banner's rate-ups.
  final bool featured;

  /// The banner's guarantee gave it, not chance.
  final bool guaranteed;
}

/// Pulls on one banner from its first one on. With a seeded [math.Random] the
/// same pulls come again.
final class GachaSession {
  GachaSession(this.banner, {math.Random? random})
      : _random = random ?? math.Random() {
    if (!banner.isUsable) {
      throw ArgumentError.value(banner, 'banner', 'has an empty rarity');
    }
  }

  final GachaBanner banner;
  final math.Random _random;

  final _pulls = <GachaPull>[];
  int _sinceSix = 0;
  int _sinceTarget = 0;
  bool _fiveSeen = false;
  bool _targetSeen = false;

  /// Every pull so far, first one first.
  late final List<GachaPull> pulls = UnmodifiableListView(_pulls);

  /// Pulls since the last six-star, or since the first pull.
  int get pullsSinceSix => _sinceSix;

  double get nextSixChance => gachaSixChance(_sinceSix);

  /// In how many pulls a five-star or better is certain; null once it came
  /// or when the banner has no such rule.
  int? get pullsToFiveStar => _fiveSeen || banner.fiveStarWithin <= 0
      ? null
      : banner.fiveStarWithin - _pulls.length;

  /// In how many pulls the banner's guarantee is due; null when it has none
  /// or it is over.
  int? get pullsToGuarantee {
    final pulls = banner.guaranteePulls;
    if (pulls == null || (_targetSeen && !banner.guaranteeRepeats)) {
      return null;
    }
    return pulls - _sinceTarget;
  }

  List<GachaPull> pull(int count) => [
        for (var index = 0; index < count; index++) _pullOne(),
      ];

  GachaPull _pullOne() {
    final guaranteeDue = pullsToGuarantee == 1;
    var rarity = _rollRarity();
    var id = _rollOperator(rarity);
    var guaranteed = false;
    if (guaranteeDue && id != banner.guaranteeId) {
      rarity = 6;
      id = banner.guaranteeId!;
      guaranteed = true;
    }

    _sinceSix = rarity == 6 ? 0 : _sinceSix + 1;
    _fiveSeen = _fiveSeen || rarity >= 5;
    if (id == banner.guaranteeId) {
      _targetSeen = true;
      _sinceTarget = 0;
    } else {
      _sinceTarget++;
    }
    final pull = GachaPull(
      number: _pulls.length + 1,
      operatorId: id,
      rarity: rarity,
      featured: banner.featured[rarity]?.contains(id) ?? false,
      guaranteed: guaranteed,
    );
    _pulls.add(pull);
    return pull;
  }

  /// What a likelier six-star takes comes from the other rarities by their
  /// share. In the pull that has to bring five stars or better, everything
  /// below five stars counts as five; the tables do not say how the game
  /// splits it, so this is our reading.
  int _rollRarity() {
    final six = nextSixChance;
    final roll = _random.nextDouble();
    if (roll < six) {
      return 6;
    }
    if (pullsToFiveStar == 1) {
      return 5;
    }
    final rest = (roll - six) / (1 - six) * (1 - gachaBaseRates[6]!);
    if (rest < gachaBaseRates[5]!) {
      return 5;
    }
    return rest < gachaBaseRates[5]! + gachaBaseRates[4]! ? 4 : 3;
  }

  String _rollOperator(int rarity) {
    final featured = banner.featured[rarity] ?? const <String>[];
    final others = [
      for (final id in banner.pool[rarity] ?? const <String>[])
        if (!featured.contains(id)) id,
    ];
    final share = banner.featuredShare[rarity] ?? gachaFeaturedShare;
    final fromFeatured =
        featured.isNotEmpty && (others.isEmpty || _random.nextDouble() < share);
    final list = fromFeatured ? featured : others;
    return list[_random.nextInt(list.length)];
  }
}
