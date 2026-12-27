import '../data_sources/region_code.dart';
import '../domain/packs/skins.dart';
import 'skin_service.dart';

/// What is known about the next chance to buy an outfit.
enum OutfitTiming {
  /// In the store now.
  onSale,

  /// The region's tables have the date.
  announced,

  /// Only the region ahead has had it; the month is an estimate.
  estimated,

  /// Not out in the region, and nothing to estimate a date from.
  undated,

  /// Sold before, and no rerun is in sight.
  past,
}

/// An outfit of the store with its next sale.
final class PlannerOutfit {
  const PlannerOutfit({
    required this.outfit,
    required this.timing,
    this.sale,
    this.estimatedAt,
    this.isRerun = false,
  });

  final Outfit outfit;
  final OutfitTiming timing;

  /// The running or announced sale, or for [OutfitTiming.past] the last one.
  /// Null for the others, and for an outfit the store never sold.
  final OutfitSale? sale;

  /// Seconds since 1970; only for [OutfitTiming.estimated]. Good for a month,
  /// never for a day.
  final int? estimatedAt;

  /// Whether the region has sold it before the sale this is about.
  final bool isRerun;

  String get id => outfit.id;

  /// The first day of the month the sale starts in; null without a date and
  /// for one that is running.
  DateTime? get month => switch (timing) {
        OutfitTiming.announced => _monthOf(skinTimeOf(sale!.start)),
        OutfitTiming.estimated => _monthOf(skinTimeOf(estimatedAt!)),
        _ => null,
      };

  /// Until when income is counted for it: now for what is on sale, the start
  /// of an announced sale, and the first day of an estimated month, which is
  /// the earliest the estimate allows. Null without a date.
  DateTime? fundsUntil(DateTime now) => switch (timing) {
        OutfitTiming.onSale => now,
        OutfitTiming.announced => skinTimeOf(sale!.start),
        OutfitTiming.estimated => month!.isBefore(now) ? now : month,
        _ => null,
      };
}

/// A headed part of the planner's catalogue: one [timing], and for the
/// announced and estimated sales together one [month].
final class PlannerSection {
  const PlannerSection({
    required this.timing,
    this.month,
    required this.outfits,
  });

  /// [OutfitTiming.announced] for every month, whatever is in it.
  final OutfitTiming timing;
  final DateTime? month;
  final List<PlannerOutfit> outfits;
}

/// The store's outfits of a region with what is known about their next sale.
///
/// The region's tables have the sales of about a month ahead. What comes
/// after is an estimate: the sales the region ahead has had, moved by the
/// median delay between the two regions' releases. The tables bear that out
/// for reruns too: of 65 reruns CN had from April 2024 to November 2025, KR
/// repeated every one, 134 to 213 days later.
final class SkinPlannerCalendar {
  SkinPlannerCalendar({
    required this.data,
    this.ahead = const {},
    required this.now,
  });

  final SkinsData data;

  /// The outfits of the regions ahead, by region code. One that is missing
  /// (its pack did not load) gives no estimates.
  final Map<String, SkinsData> ahead;
  final DateTime now;

  /// Our own choice of what the median is taken over: the releases of half a
  /// year, and at least three of them.
  static const _delayWindow = 180 * _day;
  static const _delaySamples = 3;

  /// Our own reading, as in [Outfit.hasRerun]: a sale that starts more than
  /// a month after the release is not the first one.
  static const _firstSaleDelay = 30 * _day;

  /// A sale all regions hold at once starts within the same half day.
  static const _worldwide = _day ~/ 2;

  late final int _nowSeconds = skinSecondsOf(now);
  late final DateTime _thisMonth = _monthOf(now);
  final _delays = <String, int?>{};
  final _entries = <String, PlannerOutfit?>{};

  /// The median of how much later than [source] this region got the outfits
  /// it released in the half year before the newest one, in seconds; null
  /// with fewer than three to go by.
  int? delayAfter(String source) => _delays.putIfAbsent(source, () {
        final other = ahead[source];
        if (other == null) {
          return null;
        }
        final shared = [
          for (final outfit in data.outfits)
            if (!outfit.isUnreleased && outfit.releasedAt <= _nowSeconds)
              if (other.outfit(outfit.id) case final original?
                  when !original.isUnreleased)
                (
                  at: outfit.releasedAt,
                  delay: outfit.releasedAt - original.releasedAt,
                ),
        ];
        final newest = shared.fold(0, (at, e) => e.at > at ? e.at : at);
        final delays = [
          for (final entry in shared)
            if (entry.at > newest - _delayWindow) entry.delay,
        ]..sort();
        if (delays.length < _delaySamples) {
          return null;
        }
        final middle = delays.length ~/ 2;
        final median = delays.length.isOdd
            ? delays[middle]
            : (delays[middle - 1] + delays[middle]) ~/ 2;
        return median < 0 ? null : median;
      });

  /// [outfitId] with its next sale; null for one the region does not know.
  /// Also for outfits the store never sold, which are not in [sections].
  PlannerOutfit? entry(String outfitId) => _entries.putIfAbsent(outfitId, () {
        final outfit = data.outfit(outfitId);
        return outfit == null ? null : _entryOf(outfit);
      });

  PlannerOutfit _entryOf(Outfit outfit) {
    final source = outfit.unreleasedSource;
    if (source != null) {
      // Its sales are those of the region it comes from.
      final delay = delayAfter(source);
      final first = outfit.sales.firstOrNull;
      final estimate =
          first == null || delay == null ? null : first.start + delay;
      return estimate == null || !_isAhead(estimate)
          ? PlannerOutfit(outfit: outfit, timing: OutfitTiming.undated)
          : PlannerOutfit(
              outfit: outfit,
              timing: OutfitTiming.estimated,
              estimatedAt: estimate,
            );
    }
    final running = outfit.saleAt(_nowSeconds);
    final sale = running ?? outfit.nextSaleAfter(_nowSeconds);
    if (sale != null) {
      return PlannerOutfit(
        outfit: outfit,
        timing: running == null ? OutfitTiming.announced : OutfitTiming.onSale,
        sale: sale,
        isRerun: _isRerun(outfit, sale),
      );
    }
    final rerun = _estimatedRerun(outfit);
    return rerun == null
        ? PlannerOutfit(
            outfit: outfit,
            timing: OutfitTiming.past,
            sale: outfit.sales.lastOrNull,
            isRerun: outfit.sales.isNotEmpty,
          )
        : PlannerOutfit(
            outfit: outfit,
            timing: OutfitTiming.estimated,
            estimatedAt: rerun,
            isRerun: true,
          );
  }

  /// When the next rerun CN had of [outfit], and this region not yet, should
  /// come here.
  int? _estimatedRerun(Outfit outfit) {
    final source = RegionCode.cn.value;
    final original = ahead[source]?.outfit(outfit.id);
    final delay = delayAfter(source);
    if (original == null || delay == null || outfit.sales.isEmpty) {
      return null;
    }
    // This region's part of a sale comes about the delay later, so one
    // within the first half of it belongs to an earlier sale of CN: both
    // often hold a rerun in the same weeks, each of other sales.
    bool hadHere(OutfitSale theirs) => outfit.sales.any((own) {
          final later = own.start - theirs.start;
          return later.abs() < _worldwide || later > delay ~/ 2;
        });
    for (final sale in original.sales) {
      if (_isRerun(original, sale) &&
          _isAhead(sale.start + delay) &&
          !hadHere(sale)) {
        return sale.start + delay;
      }
    }
    return null;
  }

  static bool _isRerun(Outfit outfit, OutfitSale sale) =>
      sale != outfit.sales.first ||
      sale.start - outfit.releasedAt > _firstSaleDelay;

  /// An estimate is a month: this one is not over yet.
  bool _isAhead(int estimate) =>
      !_monthOf(skinTimeOf(estimate)).isBefore(_thisMonth);

  /// The outfits the store sells or has sold that [shows] lets through: what
  /// is on sale, then month by month what comes, then what has no date.
  /// Without [reruns] only outfits the region has never sold before.
  List<PlannerSection> sections({
    bool Function(Outfit outfit)? shows,
    bool reruns = true,
  }) {
    final running = <PlannerOutfit>[];
    final months = <DateTime, List<PlannerOutfit>>{};
    final undated = <PlannerOutfit>[];
    final past = <PlannerOutfit>[];
    for (final outfit in data.outfits) {
      if (outfit.sales.isEmpty || !(shows?.call(outfit) ?? true)) {
        continue;
      }
      final entry = this.entry(outfit.id)!;
      if (entry.isRerun && !reruns) {
        continue;
      }
      switch (entry.timing) {
        case OutfitTiming.onSale:
          running.add(entry);
        case OutfitTiming.announced || OutfitTiming.estimated:
          (months[entry.month!] ??= []).add(entry);
        case OutfitTiming.undated:
          undated.add(entry);
        case OutfitTiming.past:
          past.add(entry);
      }
    }
    return [
      if (running.isNotEmpty)
        PlannerSection(
          timing: OutfitTiming.onSale,
          outfits: _sorted(running, (e) => e.sale!.end),
        ),
      for (final month in months.keys.toList()..sort())
        PlannerSection(
          timing: OutfitTiming.announced,
          month: month,
          outfits: _sorted(
            months[month]!,
            (e) => e.sale?.start ?? e.estimatedAt!,
          ),
        ),
      if (undated.isNotEmpty)
        PlannerSection(timing: OutfitTiming.undated, outfits: undated),
      if (past.isNotEmpty)
        PlannerSection(
          timing: OutfitTiming.past,
          outfits: _sorted(past, (e) => -e.sale!.start),
        ),
    ];
  }
}

/// One purchase of a plan and what is left after it.
final class PlannerStep {
  const PlannerStep({
    required this.entry,
    required this.price,
    required this.income,
    required this.left,
    this.isEstimate = false,
    this.isDateEstimate = false,
  });

  final PlannerOutfit entry;

  /// Null while the user has given none; [left] is then without it.
  final int? price;

  /// Income counted up to this purchase, all together.
  final int income;

  /// May be negative: what is missing at that time.
  final int left;

  /// Whether [income], and with it [left], depends on when in or around an
  /// estimated month a sale really starts. Also when nothing has come in by
  /// the month's first day: a later start would bring more.
  final bool isEstimate;

  /// Whether the time of this purchase, or its place among the others, rests
  /// on an estimated month.
  final bool isDateEstimate;
}

/// The buy list in the order of its sales, with the prime left after each.
final class PlannerBudget {
  PlannerBudget._(this.owned, this.steps);

  /// [entries] bought one after the other from [owned] prime and [income] a
  /// month. An outfit on sale comes first, the sale ending first first; one
  /// without a date comes last and gets no further income.
  factory PlannerBudget.of({
    required Iterable<PlannerOutfit> entries,
    required int owned,
    required int income,
    required int? Function(PlannerOutfit entry) priceOf,
    required DateTime now,
  }) {
    int rank(PlannerOutfit entry) => switch (entry.timing) {
          OutfitTiming.onSale => 0,
          OutfitTiming.announced || OutfitTiming.estimated => 1,
          _ => 2,
        };
    final order = entries.toList()
      ..sort((a, b) {
        final byRank = rank(a).compareTo(rank(b));
        if (byRank != 0) {
          return byRank;
        }
        final byDate = switch (rank(a)) {
          0 => a.sale!.end.compareTo(b.sale!.end),
          1 => a.fundsUntil(now)!.compareTo(b.fundsUntil(now)!),
          _ => 0,
        };
        return byDate != 0 ? byDate : a.id.compareTo(b.id);
      });
    var spent = 0;
    var credited = 0;
    // How far the exact dates reach, and how far the estimated months.
    DateTime? known;
    DateTime? guessed;
    final steps = <PlannerStep>[];
    for (final entry in order) {
      final until = entry.fundsUntil(now);
      if (until != null) {
        final sum = income * wholeMonthsBetween(now, until);
        credited = sum > credited ? sum : credited;
        if (entry.timing == OutfitTiming.estimated) {
          final month = entry.month!;
          guessed = DateTime(month.year, month.month + 1);
        } else {
          known = until;
        }
      }
      final rests =
          guessed != null && (known == null || guessed.isAfter(known));
      final price = priceOf(entry);
      spent += price ?? 0;
      steps.add(
        PlannerStep(
          entry: entry,
          price: price,
          income: credited,
          left: owned + credited - spent,
          isEstimate: rests && income > 0,
          isDateEstimate: rests && until != null,
        ),
      );
    }
    return PlannerBudget._(owned, steps);
  }

  final int owned;
  final List<PlannerStep> steps;

  /// The prices of all outfits that have one.
  late final int needed = steps.fold(0, (sum, step) => sum + (step.price ?? 0));

  /// How many outfits have no price, and so are missing in every sum.
  late final int unpriced = steps.where((step) => step.price == null).length;

  /// Income counted up to the last sale with a date.
  int get income => steps.lastOrNull?.income ?? 0;

  /// Whether [income], and with it [left], rests on an estimated month.
  bool get isEstimate => steps.lastOrNull?.isEstimate ?? false;

  /// What the last purchase leaves.
  int get left => steps.lastOrNull?.left ?? owned;

  /// The first purchase the prime does not reach for.
  PlannerStep? get firstShort =>
      steps.where((step) => step.price != null && step.left < 0).firstOrNull;
}

/// How often a monthly income has come in between [from] and [to]: the full
/// months only, and none when [to] is not after [from]. Our own way to
/// count, on the careful side.
int wholeMonthsBetween(DateTime from, DateTime to) {
  if (!to.isAfter(from)) {
    return 0;
  }
  final months = (to.year - from.year) * 12 + to.month - from.month;
  // The 31st plus a month is the last day of a shorter one.
  final lastDay = DateTime(to.year, to.month + 1, 0).day;
  final anniversary = DateTime(
    to.year,
    to.month,
    from.day > lastDay ? lastDay : from.day,
    from.hour,
    from.minute,
    from.second,
    from.millisecond,
    from.microsecond,
  );
  return anniversary.isAfter(to) ? months - 1 : months;
}

const _day = 24 * 60 * 60;

DateTime _monthOf(DateTime time) => DateTime(time.year, time.month);

/// By [keyOf], keeping the given order of equal ones ([List.sort] does not).
List<PlannerOutfit> _sorted(
  List<PlannerOutfit> outfits,
  int Function(PlannerOutfit entry) keyOf,
) {
  final order = outfits.indexed.toList()
    ..sort((a, b) {
      final byKey = keyOf(a.$2).compareTo(keyOf(b.$2));
      return byKey != 0 ? byKey : a.$1.compareTo(b.$1);
    });
  return [for (final (_, entry) in order) entry];
}
