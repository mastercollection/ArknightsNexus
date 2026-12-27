import 'dart:math' as math;

import '../domain/packs/events.dart';
import '../domain/packs/gacha.dart';
import 'gacha_odds.dart';

/// The most pulls the planner takes for one banner.
const gachaPlanMaxPulls = 3000;

/// The most of one currency it takes.
const gachaPlanMaxAmount = 9999999;
const gachaPlanMaxCustom = 20;
const gachaPlanMaxTargets = 4;
const gachaPlanMaxName = 40;

/// The most operators it keeps as having come with a banner's pulls.
const gachaPlanMaxCame = gachaPlanMaxTargets + 1;

/// The most records of pulls really made in one region. Our own limit; that
/// the plans of all regions fit the tool's document is checked with every
/// change of them.
const gachaPlanMaxRecords = 60;

/// What a pull and an Originite Prime are worth in orundum when a pack
/// written before `GachaIncome` is read: the values of `gamedata_const`.
const gachaFallbackIncome = GachaIncome(pullOrundum: 600, primeOrundum: 180);

/// A calendar day as a number, so that days can be counted without the hour
/// daylight saving time adds or takes.
int gachaDayOf(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/
    Duration.millisecondsPerDay;

/// The first moment of [day]; only its date is meant.
DateTime gachaDateOf(int day) => DateTime.utc(1970, 1, 1 + day);

/// The day of [epochSeconds] in the device's time zone.
int gachaDayOfSeconds(int epochSeconds) => gachaDayOf(
      DateTime.fromMillisecondsSinceEpoch(
        epochSeconds * Duration.millisecondsPerSecond,
      ),
    );

int _firstOfMonth(int epochSeconds) {
  final date = gachaDateOf(gachaDayOfSeconds(epochSeconds));
  return gachaDayOf(DateTime.utc(date.year, date.month));
}

/// How many first days of a month lie after [from] and up to [to].
int gachaMonthStarts(int from, int to) {
  if (to <= from) {
    return 0;
  }
  final a = gachaDateOf(from);
  final b = gachaDateOf(to);
  return (b.year - a.year) * 12 + b.month - a.month;
}

/// The regular income the game's tables have an amount for.
enum GachaIncomeSource {
  /// Orundum of the daily missions, a day.
  daily,

  /// Orundum of the weekly missions, a week.
  weekly,

  /// Orundum of Annihilation, a week.
  annihilation,

  /// Orundum of the monthly card, a day.
  monthlyCard(onByDefault: false),

  /// Headhunting Permits of the monthly sign-in, a month.
  monthlyPermits;

  const GachaIncomeSource({this.onByDefault = true});

  /// The monthly card is bought, so it is off until the user has one.
  final bool onByDefault;

  int tableAmount(GachaIncome? income) =>
      switch (this) {
        daily => income?.dailyMissions,
        weekly => income?.weeklyMissions,
        annihilation => income?.annihilation,
        monthlyCard => income?.monthlyCard,
        monthlyPermits => income?.monthlyPermits,
      } ??
      0;
}

/// The events the user can set an estimate of their own for.
enum GachaEventGroup {
  /// Side stories, intermezzi and chapters of the main story.
  story,

  /// Vignettes and special modes.
  mini,

  /// A story event that opens with a collaboration banner.
  collaboration,
}

int _amount(Object? value, {int max = gachaPlanMaxAmount}) =>
    value is num ? value.toInt().clamp(0, max) : 0;

int? _amountOrNull(Object? value, {int max = gachaPlanMaxAmount}) =>
    value is num ? _amount(value, max: max) : null;

/// What the player holds and can enter.
enum GachaCurrency { orundum, permits, kernel, prime }

/// An amount the user entered, and on which day.
typedef GachaEntry = ({int count, int day});

/// What the player has on [day].
final class GachaHoldings {
  const GachaHoldings({
    required this.day,
    this.orundum = 0,
    this.permits = 0,
    this.prime = 0,
    this.kernelPermits = 0,
    this.days = const {},
  });

  final int day;

  /// The day of an amount that is of another day than [day]. What comes in
  /// is counted from the day of its own currency, so that a number entered
  /// today does not take the income of the others since theirs away.
  final Map<GachaCurrency, int> days;
  final int orundum;

  /// Headhunting Permits, in pulls.
  final int permits;

  /// Originite Prime.
  final int prime;

  /// Permits for kernel banners, in pulls.
  final int kernelPermits;

  int dayOf(GachaCurrency currency) => days[currency] ?? day;

  /// Whether every number that could pay for a pull made on [day] is of a
  /// later day.
  bool isAfter(int day, {required bool kernel}) =>
      day < dayOf(GachaCurrency.orundum) &&
      (permits == 0 || day < dayOf(GachaCurrency.permits)) &&
      (!kernel || kernelPermits == 0 || day < dayOf(GachaCurrency.kernel));

  int amountOf(GachaCurrency currency) => switch (currency) {
        GachaCurrency.orundum => orundum,
        GachaCurrency.permits => permits,
        GachaCurrency.kernel => kernelPermits,
        GachaCurrency.prime => prime,
      };

  /// With the amounts of [entries] in the place of these.
  GachaHoldings withEntries(Map<GachaCurrency, GachaEntry> entries) {
    int amount(GachaCurrency currency) =>
        entries[currency]?.count ?? amountOf(currency);
    return GachaHoldings(
      day: day,
      orundum: amount(GachaCurrency.orundum),
      permits: amount(GachaCurrency.permits),
      prime: amount(GachaCurrency.prime),
      kernelPermits: amount(GachaCurrency.kernel),
      days: {
        ...days,
        for (final MapEntry(:key, :value) in entries.entries) key: value.day,
      },
    );
  }
}

/// Which income counts, and the user's own numbers for it.
final class GachaIncomeSettings {
  const GachaIncomeSettings({
    this.switches = const {},
    this.amounts = const {},
    this.otherPulls = 0,
    this.allowances = const {},
  });

  /// Only what differs from [GachaIncomeSource.onByDefault].
  final Map<GachaIncomeSource, bool> switches;

  /// Only what the user changed; the tables' numbers else.
  final Map<GachaIncomeSource, int> amounts;

  /// Pulls a month from what no table says (shops, event stock).
  final int otherPulls;

  /// The user's estimate of the pulls an event of a group gives.
  final Map<GachaEventGroup, int> allowances;

  bool isOn(GachaIncomeSource source) => switches[source] ?? source.onByDefault;

  int amountOf(GachaIncomeSource source, GachaIncome? income) =>
      amounts[source] ?? source.tableAmount(income);

  int allowanceOf(GachaEventGroup group) => allowances[group] ?? 0;

  GachaIncomeSettings withSwitch(GachaIncomeSource source, {required bool on}) {
    return _copy(
      switches: {...switches}
        ..remove(source)
        ..addAll({if (on != source.onByDefault) source: on}),
    );
  }

  /// Null goes back to the table's number.
  GachaIncomeSettings withAmount(GachaIncomeSource source, int? amount) =>
      _copy(
        amounts: {...amounts}
          ..remove(source)
          ..addAll({if (amount != null) source: amount}),
      );

  GachaIncomeSettings withOtherPulls(int pulls) => _copy(otherPulls: pulls);

  GachaIncomeSettings withAllowance(GachaEventGroup group, int pulls) => _copy(
        allowances: {...allowances}
          ..remove(group)
          ..addAll({if (pulls > 0) group: pulls}),
      );

  GachaIncomeSettings _copy({
    Map<GachaIncomeSource, bool>? switches,
    Map<GachaIncomeSource, int>? amounts,
    int? otherPulls,
    Map<GachaEventGroup, int>? allowances,
  }) =>
      GachaIncomeSettings(
        switches: switches ?? this.switches,
        amounts: amounts ?? this.amounts,
        otherPulls: otherPulls ?? this.otherPulls,
        allowances: allowances ?? this.allowances,
      );

  factory GachaIncomeSettings.fromJson(Object? json) {
    if (json is! Map) {
      return const GachaIncomeSettings();
    }
    Map<K, V> read<K extends Enum, V>(
      Object? value,
      List<K> keys,
      V? Function(Object? entry) convert,
    ) =>
        {
          if (value is Map)
            for (final key in keys)
              if (convert(value[key.name]) case final entry?) key: entry,
        };
    return GachaIncomeSettings(
      switches: read(
        json['on'],
        GachaIncomeSource.values,
        (entry) => entry is bool ? entry : null,
      ),
      amounts: read(json['amounts'], GachaIncomeSource.values, _amountOrNull),
      otherPulls: _amount(json['other'], max: gachaPlanMaxPulls),
      allowances: read(
        json['events'],
        GachaEventGroup.values,
        (entry) => _amountOrNull(entry, max: gachaPlanMaxPulls),
      ),
    );
  }

  Map<String, Object?> toJson() {
    Map<String, V> write<K extends Enum, V>(Map<K, V> map) =>
        {for (final MapEntry(:key, :value) in map.entries) key.name: value};
    return {
      if (switches.isNotEmpty) 'on': write(switches),
      if (amounts.isNotEmpty) 'amounts': write(amounts),
      if (otherPulls != 0) 'other': otherPulls,
      if (allowances.isNotEmpty) 'events': write(allowances),
    };
  }
}

/// Pulls really made on a banner on one day.
final class GachaRecord {
  const GachaRecord({
    required this.day,
    required this.pulls,
    this.paid,
    this.settled = const {},
  });

  final int day;
  final int pulls;

  /// What the user said: whether the holdings no longer have what these
  /// pulls cost. Null for the default, which goes by currency
  /// ([isCountedIn]).
  final bool? paid;

  /// The currencies whose number the user entered after these pulls were
  /// recorded, with the pulls each had paid for until then: its number has
  /// them in it. What Originite Prime paid as orundum is orundum's.
  final Map<GachaCurrency, int> settled;

  int get settledPulls => settled.values.fold(0, (sum, pulls) => sum + pulls);

  /// The currencies of [settled] as a number.
  int get _settledBits =>
      settled.keys.fold(0, (bits, currency) => bits | 1 << currency.index);

  /// Whether it is the one a banner has for the day of [other].
  bool isSameAs(GachaRecord other) =>
      day == other.day &&
      paid == other.paid &&
      _settledBits == other._settledBits;

  /// Whether the number of [currency] is without these pulls already: it is
  /// of a later day, or was entered after them. An account's number of the
  /// day itself is taken for an earlier one.
  bool isCountedIn(GachaCurrency currency, GachaHoldings holdings) =>
      paid ?? (settled.containsKey(currency) || day < holdings.dayOf(currency));

  /// Reads [toText]; null for anything else.
  static GachaRecord? tryParse(String text) {
    if ([for (final part in text.split(':')) int.tryParse(part) ?? -1]
        case [final day, final pulls, ...final rest]
        when day >= 0 && pulls > 0) {
      final paid = switch (rest.firstOrNull) {
        1 => true,
        0 => false,
        _ => null,
      };
      return GachaRecord(
        day: _amount(day),
        pulls: _amount(pulls, max: gachaPlanMaxPulls),
        paid: paid,
        settled: {
          if (paid == null)
            for (var at = 1; at + 1 < rest.length; at += 2)
              if (GachaCurrency.values.elementAtOrNull(math.max(0, rest[at]))
                  case final currency? when rest[at] >= 0 && rest[at + 1] >= 0)
                currency: _amount(rest[at + 1], max: gachaPlanMaxPulls),
        },
      );
    }
    return null;
  }

  /// `day:pulls`, then `1` or `0` for [paid], or `2` and the index of every
  /// currency in [settled] with its pulls. A text: the tool's document is
  /// measured with a line for every number of a list.
  String toText() => [
        day,
        pulls,
        if (paid case final paid?)
          paid ? 1 : 0
        else if (settled.isNotEmpty) ...[
          2,
          for (final MapEntry(:key, :value) in settled.entries) ...[
            key.index,
            value,
          ],
        ],
      ].join(':');
}

/// What the holdings still have to pay of a record, and what does.
final class GachaCharge {
  const GachaCharge({
    required this.id,
    required this.record,
    required this.pulls,
    required this.paidBy,
  });

  /// The banner's.
  final String id;
  final GachaRecord record;

  /// The pulls that come out of the holdings, whether they can pay or not.
  final int pulls;

  /// The pulls every currency pays for. What Originite Prime pays as orundum
  /// is Originite Prime's here.
  final Map<GachaCurrency, int> paidBy;
}

/// The pulls since the last six-star as the user gave them: [count], plus
/// what was recorded from the day [from] on.
final class GachaPityEntry {
  const GachaPityEntry({
    required this.count,
    required this.from,
    this.isSixDay = false,
    this.sixWithin,
  });

  /// The last six-star came on [day]. What was recorded on that day counts
  /// as made before it: nobody knows the order.
  const GachaPityEntry.sixOn(int day)
      : this(count: 0, from: day + 1, isSixDay: true);

  /// Below 0 when the user gave a number that has pulls recorded on the same
  /// day in it.
  final int count;
  final int from;

  /// Whether the user gave the day of the six-star, the one before [from].
  final bool isSixDay;

  /// The number cannot be true: a target came with a banner that is no longer
  /// in the plan, and nobody entered when. It came within the last
  /// [sixWithin] pulls of [count] or later.
  final int? sixWithin;

  int? get sixDay => isSixDay ? from - 1 : null;

  /// With [more] pulls that are no longer recorded.
  GachaPityEntry plus(int more, {int? sixWithin}) => GachaPityEntry(
        count: count + more,
        from: from,
        isSixDay: isSixDay,
        sixWithin: sixWithin,
      );

  static GachaPityEntry? tryParse(Object? json) => switch (json) {
        // As it was stored before there were records.
        final num count when count > 0 =>
          GachaPityEntry(count: _amount(count, max: gachaMaxPity), from: 0),
        [final num count, final num from, ...final rest] => GachaPityEntry(
            count: count.toInt().clamp(-gachaPlanMaxPulls, gachaPlanMaxPulls),
            from: _amount(from),
            isSixDay: rest.firstOrNull == 1,
            sixWithin:
                _amountOrNull(rest.elementAtOrNull(1), max: gachaPlanMaxPulls),
          ),
        _ => null,
      };

  List<int> toJson() => [
        count,
        from,
        if (sixWithin case final within?) ...[
          isSixDay ? 1 : 0,
          within,
        ] else if (isSixDay)
          1,
      ];
}

/// The pulls recorded in [records] from the day [from] on.
int gachaRecordedSince(Iterable<GachaRecord> records, int from) => records.fold(
      0,
      (sum, record) => record.day >= from ? sum + record.pulls : sum,
    );

/// The pulls since the last six-star today: what the user said of a group
/// and what was recorded in it since. More than `gachaMaxPity` when a
/// six-star came that nobody entered.
int gachaPityToday(GachaPityEntry? entry, Iterable<GachaRecord> records) =>
    math.max(
      0,
      (entry?.count ?? 0) + gachaRecordedSince(records, entry?.from ?? 0),
    );

/// The pulls since the last six-star of one group today, and what the
/// planner starts from.
final class GachaPityCount {
  const GachaPityCount._({
    required this.today,
    required this.sixWithin,
    required this.pity,
  });

  /// From what the user said of the group ([entry]) and set for the banners
  /// of it ([rows]), those that are over as well.
  factory GachaPityCount.of(
    GachaPityEntry? entry,
    Iterable<GachaRowPlan> rows,
  ) {
    final records = [for (final row in rows) ...row.records];
    final today = gachaPityToday(entry, records);
    final within = _sixWithin(entry, records, rows);
    final before = within == null ? today : math.max(0, today - within);
    final start = before <= gachaMaxPity
        ? GachaPity.at(before)
        : GachaPity.at(0).after(before);
    return GachaPityCount._(
      today: today,
      sixWithin: within,
      pity: within == null ? start : start.afterSix(within),
    );
  }

  /// The number as entered and recorded.
  final int today;

  /// Not null when [today] cannot be true: a target came within this many of
  /// the last pulls, and nobody entered when.
  final int? sixWithin;

  /// What the next pull starts from: [today], or what the rules let expect
  /// where that cannot be true.
  final GachaPity pity;

  bool get missesSix => sixWithin != null;
  bool get isImpossible => today > gachaMaxPity;

  /// Whether [pity] is only an estimate.
  bool get isEstimate => missesSix || isImpossible;

  /// Within how many of the last pulls the latest target of [rows] came that
  /// the number of the group leaves out; null when it leaves out none.
  /// [records] are those of the whole group.
  ///
  /// The number has no room for a target when it is as high as all the pulls
  /// since the banner's first record. A six-star the user gave the day of can
  /// be the target when the banner has a record of that day or before.
  static int? _sixWithin(
    GachaPityEntry? entry,
    List<GachaRecord> records,
    Iterable<GachaRowPlan> rows,
  ) {
    final from = entry?.from ?? 0;
    final today = gachaPityToday(entry, records);
    int? result;
    void add(int pulls) =>
        result = math.max(1, math.min(result ?? pulls, pulls));
    if (entry?.sixWithin case final within?) {
      add(within + gachaRecordedSince(records, from));
    }
    for (final row in rows) {
      if (row.came.isEmpty || row.records.isEmpty) {
        continue;
      }
      final first = row.records.map((record) => record.day).reduce(math.min);
      if ((entry?.isSixDay ?? false) && first < from) {
        continue;
      }
      final since = gachaRecordedSince(records, first);
      if (today >= since) {
        add(since);
      }
    }
    return result;
  }
}

/// What the user set for one banner.
final class GachaRowPlan {
  const GachaRowPlan({
    this.pulls = 0,
    this.records = const [],
    this.came = const {},
    this.targets = const [],
    this.rateUps,
    this.freePulls,
    this.ticketPulls,
    this.signIn = true,
  });

  /// The name in [came] of a rate-up the data does not name.
  static const unnamed = '';

  /// Pulls to spend on it, from now on.
  final int pulls;

  /// The pulls really made, by day.
  final List<GachaRecord> records;

  /// The operators the user got with them; [unnamed] for one without a name.
  final Set<String> came;

  int get recorded => gachaRecordedSince(records, 0);

  bool hasCome(String? target) => came.contains(target ?? unnamed);

  /// The operators [pool]'s odds are shown of; null for a rate-up without a
  /// name.
  List<String?> targetsOn(GachaPool pool) =>
      targets.isNotEmpty ? targets : [gachaDefaultTarget(pool)];

  /// The operators to show the odds of; the banner's own rate-up else.
  final List<String> targets;

  /// The number of six-star rate-ups, where the data does not say it.
  final int? rateUps;

  /// The user's numbers for what only this banner takes; null for the
  /// default.
  final int? freePulls;
  final int? ticketPulls;

  /// Whether the sign-in events before this banner count.
  final bool signIn;

  bool get isDefault => toJson().isEmpty;

  /// With [record] in the place of [old]. A new one takes the place of as
  /// many planned pulls.
  GachaRowPlan withRecord(GachaRecord record, {GachaRecord? old}) => copyWith(
        pulls: old == null ? math.max(0, pulls - record.pulls) : pulls,
        records: _merged([
          for (final entry in records)
            if (old == null || !entry.isSameAs(old)) entry,
          record,
        ]),
      );

  /// One record for every day and what is known of its price, by day.
  static List<GachaRecord> _merged(Iterable<GachaRecord> records) {
    final days = <(int, bool?, int), GachaRecord>{};
    for (final entry in records) {
      final key = (entry.day, entry.paid, entry._settledBits);
      final old = days[key];
      days[key] = old == null
          ? entry
          : GachaRecord(
              day: entry.day,
              pulls: math.min(gachaPlanMaxPulls, entry.pulls + old.pulls),
              paid: entry.paid,
              settled: {
                for (final MapEntry(:key, :value) in entry.settled.entries)
                  key: value + (old.settled[key] ?? 0),
              },
            );
    }
    return [...days.values]..sort((a, b) {
        // The order of one day must not depend on `sort`.
        for (final difference in [
          a.day - b.day,
          (a.paid == null ? 0 : (a.paid! ? 1 : 2)) -
              (b.paid == null ? 0 : (b.paid! ? 1 : 2)),
          a._settledBits - b._settledBits,
        ]) {
          if (difference != 0) {
            return difference;
          }
        }
        return 0;
      });
  }

  /// Without records nothing came of them either.
  GachaRowPlan withoutRecord(GachaRecord record) {
    final left = [
      for (final entry in records)
        if (!entry.isSameAs(record)) entry,
    ];
    return copyWith(records: left, came: left.isEmpty ? const {} : came);
  }

  /// Whether [target] came. Once every one of [targets] has, there is
  /// nothing left to pull for: the planned pulls go.
  GachaRowPlan withCome(
    String? target, {
    required bool came,
    required List<String?> targets,
  }) {
    final all = {...this.came}..remove(target ?? unnamed);
    if (came) {
      all.add(target ?? unnamed);
      // Only the latest are kept, as many as are read again.
      while (all.length > gachaPlanMaxCame) {
        all.remove(all.first);
      }
    }
    return copyWith(
      came: all,
      pulls: came && targets.every((id) => all.contains(id ?? unnamed))
          ? 0
          : pulls,
    );
  }

  /// With [picked] as the targets on [pool]. Who came stays: they did, and
  /// the pulls since the last six-star depend on it. A rate-up without a name
  /// gets the one that is chosen for it.
  GachaRowPlan withTargets(List<String> picked, GachaPool pool) {
    final row = copyWith(targets: picked);
    if (!came.contains(unnamed) || picked.length != 1) {
      return row;
    }
    return row.copyWith(
      came: {
        for (final id in came)
          if (id != unnamed) id,
        picked.single,
      },
    );
  }

  /// The targets on [pool] and after them who else came with the recorded
  /// pulls; null for a rate-up without a name.
  List<String?> cameChoicesOn(GachaPool pool) {
    final targets = targetsOn(pool);
    return [
      ...targets,
      for (final id in came)
        if (!targets.contains(id == unnamed ? null : id))
          id == unnamed ? null : id,
    ];
  }

  GachaRowPlan copyWith({
    int? pulls,
    List<GachaRecord>? records,
    Set<String>? came,
    List<String>? targets,
    int? rateUps,
    int? freePulls,
    int? ticketPulls,
    bool? signIn,
  }) =>
      GachaRowPlan(
        pulls: pulls ?? this.pulls,
        records: records ?? this.records,
        came: came ?? this.came,
        targets: targets ?? this.targets,
        rateUps: rateUps ?? this.rateUps,
        freePulls: freePulls ?? this.freePulls,
        ticketPulls: ticketPulls ?? this.ticketPulls,
        signIn: signIn ?? this.signIn,
      );

  factory GachaRowPlan.fromJson(Object? json) {
    if (json is! Map) {
      return const GachaRowPlan();
    }
    final targets = json['targets'];
    final records = json['made'];
    final came = json['came'];
    return GachaRowPlan(
      pulls: _amount(json['pulls'], max: gachaPlanMaxPulls),
      records: _merged([
        if (records is String)
          for (final entry in records.split(' ').take(gachaPlanMaxRecords))
            if (GachaRecord.tryParse(entry) case final record?) record,
      ]),
      came: {
        if (came is List) ...came.whereType<String>().take(gachaPlanMaxCame),
      },
      targets: [
        if (targets is List)
          for (final id
              in targets.whereType<String>().toSet().take(gachaPlanMaxTargets))
            if (id.isNotEmpty) id,
      ],
      rateUps: switch (json['rateUps']) {
        final int count when count > 0 && count <= gachaPlanMaxRateUps => count,
        _ => null,
      },
      freePulls: _amountOrNull(json['free'], max: gachaPlanMaxPulls),
      ticketPulls: _amountOrNull(json['tickets'], max: gachaPlanMaxPulls),
      signIn: json['signIn'] != false,
    );
  }

  Map<String, Object?> toJson() => {
        if (pulls != 0) 'pulls': pulls,
        if (records.isNotEmpty)
          'made': [for (final record in records) record.toText()].join(' '),
        if (came.isNotEmpty) 'came': [...came],
        if (targets.isNotEmpty) 'targets': targets,
        if (rateUps != null) 'rateUps': rateUps,
        if (freePulls != null) 'free': freePulls,
        if (ticketPulls != null) 'tickets': ticketPulls,
        if (!signIn) 'signIn': false,
      };
}

/// The most six-star rate-ups the user can say a banner has.
const gachaPlanMaxRateUps = 4;

/// A banner the user added.
final class GachaCustomBanner {
  const GachaCustomBanner({
    required this.id,
    required this.name,
    required this.day,
    required this.ruleType,
  });

  /// The types that can be chosen, as the table names them.
  static const ruleTypes = [
    'SINGLE',
    'DOUBLE',
    'LIMITED',
    'LINKAGE',
    'CLASSIC_DOUBLE',
  ];

  /// `custom:1`; no banner of the game has a colon in its id.
  final String id;
  static const idPrefix = 'custom:';

  final String name;
  final int day;
  final String ruleType;

  /// The banner with the rules the newest one of its type has in [data].
  GachaPool toPool(GachaData data) {
    GachaPool? newest;
    for (final pool in data.pools) {
      if (pool.ruleType == ruleType && !pool.isUnreleased) {
        newest = pool;
        break;
      }
    }
    final guarantee = newest?.guarantee;
    return GachaPool(
      id: id,
      name: name,
      ruleType: ruleType,
      openTime: 0,
      endTime: 0,
      guarantee: guarantee == null
          ? null
          : GachaGuarantee(
              pulls: guarantee.pulls,
              repeats: guarantee.repeats,
            ),
      selectionName: newest?.selectionName,
    );
  }

  static GachaCustomBanner? tryParse(Object? json) {
    if (json is! Map) {
      return null;
    }
    final id = json['id'];
    final day = json['day'];
    final name = json['name'];
    final type = json['type'];
    if (id is! String ||
        !id.startsWith(idPrefix) ||
        day is! num ||
        !ruleTypes.contains(type)) {
      return null;
    }
    return GachaCustomBanner(
      id: id,
      name: name is String
          ? name.substring(0, math.min(name.length, gachaPlanMaxName))
          : '',
      day: _amount(day),
      ruleType: type as String,
    );
  }

  Map<String, Object?> toJson() =>
      {'id': id, 'name': name, 'day': day, 'type': ruleType};
}

/// Everything the user set for one region.
final class GachaPlan {
  const GachaPlan({
    this.entered = const {},
    this.convertPrime = false,
    this.selectionRule = true,
    this.income = const GachaIncomeSettings(),
    this.rows = const {},
    this.custom = const [],
    this.pity = const {},
  });

  /// What the user entered; the account's numbers else.
  final Map<GachaCurrency, GachaEntry> entered;

  /// Whether Originite Prime pays for pulls once the orundum is used up.
  final bool convertPrime;

  /// Whether `gachaSelectionPulls` counts.
  final bool selectionRule;
  final GachaIncomeSettings income;

  /// By banner id; only banners with something set.
  final Map<String, GachaRowPlan> rows;
  final List<GachaCustomBanner> custom;

  /// Pulls since the last six-star, by [gachaPityGroup].
  final Map<String, GachaPityEntry> pity;

  /// How many records of pulls there are; at most [gachaPlanMaxRecords].
  int get recordCount =>
      rows.values.fold(0, (sum, row) => sum + row.records.length);

  GachaRowPlan row(String id) => rows[id] ?? const GachaRowPlan();

  GachaPlan copyWith({
    Map<GachaCurrency, GachaEntry>? entered,
    bool? convertPrime,
    bool? selectionRule,
    GachaIncomeSettings? income,
    Map<String, GachaRowPlan>? rows,
    List<GachaCustomBanner>? custom,
    Map<String, GachaPityEntry>? pity,
  }) =>
      GachaPlan(
        entered: entered ?? this.entered,
        convertPrime: convertPrime ?? this.convertPrime,
        selectionRule: selectionRule ?? this.selectionRule,
        income: income ?? this.income,
        rows: rows ?? this.rows,
        custom: custom ?? this.custom,
        pity: pity ?? this.pity,
      );

  /// With [count] of [currency] as of [day]; the others keep theirs.
  ///
  /// Who counts a currency after recording pulls has paid with it: the pulls
  /// it paid for until now, by [charges] (`GachaLedger.charges`), are out of
  /// the number. What another currency paid for still comes out of that one.
  GachaPlan withEntered(
    GachaCurrency currency,
    int count,
    int day, {
    required List<GachaCharge> charges,
  }) =>
      copyWith(
        entered: {...entered, currency: (count: count, day: day)},
        rows: _withRecords((id, record) {
          if (record.paid != null ||
              record.day > day ||
              record.settled.containsKey(currency)) {
            return record;
          }
          final paidBy = charges
                  .where(
                    (charge) =>
                        charge.id == id && charge.record.isSameAs(record),
                  )
                  .firstOrNull
                  ?.paidBy ??
              const <GachaCurrency, int>{};
          final pulls = (paidBy[currency] ?? 0) +
              // It is paid as orundum.
              (currency == GachaCurrency.orundum
                  ? paidBy[GachaCurrency.prime] ?? 0
                  : 0);
          return pulls == 0 && record.day < day
              // Its day says it.
              ? record
              : GachaRecord(
                  day: record.day,
                  pulls: record.pulls,
                  settled: {...record.settled, currency: pulls},
                );
        }),
      );

  /// The rows with every record as [change] makes it.
  Map<String, GachaRowPlan> _withRecords(
    GachaRecord Function(String id, GachaRecord record) change,
  ) =>
      {
        for (final MapEntry(key: id, value: row) in rows.entries)
          id: row.records.isEmpty
              ? row
              : row.copyWith(
                  records: GachaRowPlan._merged(
                    [for (final record in row.records) change(id, record)],
                  ),
                ),
      };

  /// Without what was entered for [currencies]. The numbers in their place
  /// know nothing of the pulls recorded since.
  GachaPlan withoutEntered(Set<GachaCurrency> currencies) => copyWith(
        entered: {...entered}
          ..removeWhere((currency, _) => currencies.contains(currency)),
        rows: _withRecords(
          (_, record) => record.settled.keys.any(currencies.contains)
              ? GachaRecord(
                  day: record.day,
                  pulls: record.pulls,
                  settled: {...record.settled}
                    ..removeWhere((key, _) => currencies.contains(key)),
                )
              : record,
        ),
      );

  GachaPlan withRow(String id, GachaRowPlan row) => copyWith(
        rows: {...rows}
          ..remove(id)
          ..addAll({if (!row.isDefault) id: row}),
      );

  /// With [pulls] since the last six-star as of [today]. [records] are those
  /// of the group. A day the user gave for the six-star stays as long as the
  /// number can be true with it.
  GachaPlan withPity(
    String group,
    int pulls, {
    required int today,
    List<GachaRecord> records = const [],
  }) {
    GachaPityEntry of(int from, {bool isSixDay = false}) => GachaPityEntry(
          count: pulls - gachaRecordedSince(records, from),
          from: from,
          isSixDay: isSixDay,
        );
    final old = pity[group];
    final kept = old != null && old.isSixDay && old.sixWithin == null
        ? of(old.from, isSixDay: true)
        : null;
    final entry = kept != null && kept.count >= 0 ? kept : of(today);
    return withPityEntry(
      group,
      // Nothing to say that is not so without an entry.
      !entry.isSixDay && pulls == 0 && records.isEmpty ? null : entry,
    );
  }

  /// Null forgets what was set for [group].
  GachaPlan withPityEntry(String group, GachaPityEntry? entry) => copyWith(
        pity: {...pity}
          ..remove(group)
          ..addAll({if (entry != null) group: entry}),
      );

  /// Adds [banner], or puts it in the place of the one with its id.
  GachaPlan withCustom(GachaCustomBanner banner) => copyWith(
        custom: [
          for (final entry in custom)
            if (entry.id != banner.id) entry,
          banner,
        ],
      );

  /// Without the banners of [ids] and what was set for them.
  GachaPlan without(Set<String> ids) => copyWith(
        rows: {...rows}..removeWhere((id, _) => ids.contains(id)),
        custom: [
          for (final banner in custom)
            if (!ids.contains(banner.id)) banner,
        ],
        pity: {...pity}..removeWhere((group, _) => ids.contains(group)),
      );

  /// An id no custom banner has.
  String nextCustomId() {
    var number = 1;
    final used = {for (final banner in custom) banner.id};
    while (used.contains('${GachaCustomBanner.idPrefix}$number')) {
      number++;
    }
    return '${GachaCustomBanner.idPrefix}$number';
  }

  factory GachaPlan.fromJson(Object? json) {
    if (json is! Map) {
      return const GachaPlan();
    }
    final holdings = json['holdings'];
    final rows = json['rows'];
    final custom = json['custom'];
    final pity = json['pity'];
    return GachaPlan(
      entered: {
        if (holdings is Map)
          for (final currency in GachaCurrency.values)
            if (holdings[currency.name]
                case {'count': final num count, 'day': final num day})
              currency: (count: _amount(count), day: _amount(day)),
      },
      convertPrime: json['prime'] == true,
      selectionRule: json['selection'] != false,
      income: GachaIncomeSettings.fromJson(json['income']),
      rows: {
        if (rows is Map)
          for (final MapEntry(:key, :value) in rows.entries)
            if (key is String)
              if (GachaRowPlan.fromJson(value) case final row
                  when !row.isDefault)
                key: row,
      },
      custom: [
        if (custom is List)
          for (final entry in custom.take(gachaPlanMaxCustom))
            if (GachaCustomBanner.tryParse(entry) case final banner?) banner,
      ],
      pity: {
        if (pity is Map)
          for (final MapEntry(:key, :value) in pity.entries)
            if (key is String)
              if (GachaPityEntry.tryParse(value) case final entry?) key: entry,
      },
    );
  }

  /// Empty when nothing was set.
  Map<String, Object?> toJson() => {
        if (entered.isNotEmpty)
          'holdings': {
            for (final MapEntry(:key, :value) in entered.entries)
              key.name: {'count': value.count, 'day': value.day},
          },
        if (convertPrime) 'prime': true,
        if (!selectionRule) 'selection': false,
        if (income.toJson() case final settings when settings.isNotEmpty)
          'income': settings,
        if (rows.isNotEmpty)
          'rows': {
            for (final MapEntry(:key, :value) in rows.entries)
              key: value.toJson(),
          },
        if (custom.isNotEmpty)
          'custom': [for (final banner in custom) banner.toJson()],
        if (pity.isNotEmpty)
          'pity': {
            for (final MapEntry(:key, :value) in pity.entries)
              key: value.toJson(),
          },
      };
}

/// The pulls since the last six-star carry over to the next banner of the
/// same group.
///
/// `dicRecruit6StarHint` sends SINGLE, DOUBLE and SPECIAL banners to the
/// rules of standard headhunting and CLASSIC, CLASSIC_DOUBLE and FESCLASSIC
/// to those of kernel headhunting; that these two share a count, and that
/// every other banner has one of its own, is our reading of it.
String gachaPityGroup(GachaPool pool) => switch (pool.kind) {
      GachaBannerKind.standard || GachaBannerKind.orienteering => 'standard',
      GachaBannerKind.kernel || GachaBannerKind.kernelLocating => 'kernel',
      _ => pool.id,
    };

/// The banner with [id], of the game or of the user; null when [data] has it
/// no more.
GachaPool? _poolOf(GachaData data, GachaPlan plan, String id) =>
    data.pool(id) ??
    plan.custom.where((banner) => banner.id == id).firstOrNull?.toPool(data);

/// The count the banner with [id] belongs to; its own when [data] has it no
/// more.
String _pityGroupOf(GachaData data, GachaPlan plan, String id) =>
    switch (_poolOf(data, plan, id)) {
      final pool? => gachaPityGroup(pool),
      null => id,
    };

/// The rows of [plan] with recorded pulls by the count their banner belongs
/// to ([gachaPityGroup]), those of banners that are over as well.
Map<String, List<GachaRowPlan>> gachaRecordedByGroup(
  GachaData data,
  GachaPlan plan,
) {
  final groups = <String, List<GachaRowPlan>>{};
  for (final MapEntry(key: id, value: row) in plan.rows.entries) {
    if (row.records.isNotEmpty) {
      (groups[_pityGroupOf(data, plan, id)] ??= []).add(row);
    }
  }
  return groups;
}

/// [plan] without the banners of [ids] and what was set for them. Their
/// recorded pulls stay in the number since the last six-star that other
/// banners share, and so does it that a target came within them which the
/// number leaves out.
GachaPlan gachaForget(GachaData data, GachaPlan plan, Set<String> ids) {
  final forgotten = <String, List<GachaRowPlan>>{};
  for (final id in ids) {
    if (plan.row(id) case final row when row.records.isNotEmpty) {
      (forgotten[_pityGroupOf(data, plan, id)] ??= []).add(row);
    }
  }
  final result = plan.without(ids);
  final left = gachaRecordedByGroup(data, result);
  final all = gachaRecordedByGroup(data, plan);
  return result.copyWith(
    pity: {
      ...result.pity,
      for (final MapEntry(key: group, value: rows) in forgotten.entries)
        // A count of a banner's own goes with it.
        if (!ids.contains(group))
          group: () {
            final entry =
                plan.pity[group] ?? const GachaPityEntry(count: 0, from: 0);
            int since(Iterable<GachaRowPlan>? rows) => gachaRecordedSince(
                  [
                    for (final row in rows ?? const <GachaRowPlan>[])
                      ...row.records
                  ],
                  entry.from,
                );
            final within = GachaPityCount._sixWithin(
              entry,
              [for (final row in all[group]!) ...row.records],
              rows,
            );
            return entry.plus(
              since(rows),
              sixWithin: within == null
                  ? null
                  : math.max(0, within - since(left[group])),
            );
          }(),
    },
  );
}

/// A banner in the order of the schedule.
final class GachaScheduleRow {
  const GachaScheduleRow({
    required this.pool,
    required this.day,
    this.isOpen = false,
    this.isEstimate = false,
    this.isCustom = false,
  });

  final GachaPool pool;

  /// The day the pulls are made: the banner's first one, today when it is
  /// open, the first of the month when only a month is estimated.
  final int day;
  final bool isOpen;
  final bool isEstimate;
  final bool isCustom;

  String get id => pool.id;
}

/// The banners that are open or still to come, with [custom] ones among
/// them. A banner of another region without an estimate has no place in a
/// schedule and is left out.
List<GachaScheduleRow> gachaSchedule(
  GachaData data, {
  required DateTime now,
  List<GachaCustomBanner> custom = const [],
  bool includeUnreleased = true,
}) {
  final seconds = now.millisecondsSinceEpoch ~/ Duration.millisecondsPerSecond;
  final today = gachaDayOf(now.toLocal());
  final rows = <({GachaScheduleRow row, int order})>[
    for (final pool in data.pools)
      if (pool.isUnreleased)
        if (pool.estimatedOpenTime case final time? when includeUnreleased)
          (
            row: GachaScheduleRow(
              pool: pool,
              day: math.max(today, _firstOfMonth(time)),
              isEstimate: true,
            ),
            order: time,
          )
        else
          ...const []
      else if (pool.endTime >= seconds)
        (
          row: GachaScheduleRow(
            pool: pool,
            day: math.max(today, gachaDayOfSeconds(pool.openTime)),
            isOpen: pool.isOpenAt(seconds),
          ),
          // Of the open ones, what ends first is pulled first.
          order: pool.isOpenAt(seconds) ? pool.endTime : pool.openTime,
        ),
    for (final banner in custom)
      (
        row: GachaScheduleRow(
          pool: banner.toPool(data),
          day: math.max(today, banner.day),
          isCustom: true,
        ),
        order: 0,
      ),
  ];
  int rank(GachaScheduleRow row) => row.isOpen
      ? 0
      : row.isEstimate
          ? 2
          : 1;
  rows.sort((a, b) {
    for (final difference in [
      a.row.day - b.row.day,
      rank(a.row) - rank(b.row),
      a.order.compareTo(b.order),
      a.row.id.compareTo(b.row.id),
    ]) {
      if (difference != 0) {
        return difference;
      }
    }
    return 0;
  });
  return [for (final entry in rows) entry.row];
}

/// What can pay for pulls.
final class GachaWallet {
  const GachaWallet({
    this.orundum = 0,
    this.permits = 0,
    this.prime = 0,
    this.kernelPermits = 0,
  });

  final int orundum;
  final int permits;
  final int prime;
  final int kernelPermits;

  bool get isEmpty =>
      orundum == 0 && permits == 0 && prime == 0 && kernelPermits == 0;

  GachaWallet operator +(GachaWallet other) => GachaWallet(
        orundum: orundum + other.orundum,
        permits: permits + other.permits,
        prime: prime + other.prime,
        kernelPermits: kernelPermits + other.kernelPermits,
      );

  /// Without the amounts of the currencies [keeps] is false for.
  GachaWallet where(bool Function(GachaCurrency currency) keeps) => GachaWallet(
        orundum: keeps(GachaCurrency.orundum) ? orundum : 0,
        permits: keeps(GachaCurrency.permits) ? permits : 0,
        prime: keeps(GachaCurrency.prime) ? prime : 0,
        kernelPermits: keeps(GachaCurrency.kernel) ? kernelPermits : 0,
      );

  /// The pulls on any banner this pays for, kernel permits left out.
  int pulls(GachaIncome costs, {required bool convertPrime}) =>
      permits +
      (orundum + (convertPrime ? prime * costs.primeOrundum : 0)) ~/
          costs.pullOrundum;
}

enum GachaIncomeKind {
  daily,
  weekly,
  annihilation,
  monthlyCard,
  monthlyPermits,

  /// `GachaIncomeSettings.otherPulls`.
  other,

  /// A sign-in event, from the tables.
  signIn,

  /// The user's estimate for an event.
  allowance,
}

/// One line of what came in before a banner.
final class GachaIncomeLine {
  const GachaIncomeLine({
    required this.kind,
    required this.gives,
    this.times = 1,
    this.eventName,
    this.group,
    this.unreleasedSource,
    this.estimatedTime,
    this.counted = true,
  });

  final GachaIncomeKind kind;
  final GachaWallet gives;

  /// Days, weeks or months, by [kind].
  final int times;

  /// The event of a [GachaIncomeKind.signIn] or
  /// [GachaIncomeKind.allowance].
  final String? eventName;
  final GachaEventGroup? group;

  /// The region an event has its name from when it is not out in this one,
  /// and when it is estimated to begin here, in epoch seconds.
  final String? unreleasedSource;
  final int? estimatedTime;

  /// False for a sign-in event the user left out.
  final bool counted;
}

/// How the pulls of a banner are paid.
final class GachaSpending {
  const GachaSpending({
    this.freePulls = 0,
    this.ticketPulls = 0,
    this.kernelPermits = 0,
    this.permits = 0,
    this.orundum = 0,
    this.prime = 0,
    this.missing = 0,
  });

  final int freePulls;
  final int ticketPulls;
  final int kernelPermits;
  final int permits;

  /// Orundum that was there; what [prime] was converted to is not in it.
  final int orundum;
  final int prime;

  /// Pulls nothing is left to pay for.
  final int missing;

  /// For pulls that were made: something did pay for them.
  GachaSpending withoutMissing() => GachaSpending(
        freePulls: freePulls,
        ticketPulls: ticketPulls,
        kernelPermits: kernelPermits,
        permits: permits,
        orundum: orundum,
        prime: prime,
      );

  GachaSpending operator +(GachaSpending other) => GachaSpending(
        freePulls: freePulls + other.freePulls,
        ticketPulls: ticketPulls + other.ticketPulls,
        kernelPermits: kernelPermits + other.kernelPermits,
        permits: permits + other.permits,
        orundum: orundum + other.orundum,
        prime: prime + other.prime,
        missing: missing + other.missing,
      );
}

/// A banner of the schedule with the numbers that belong to it.
final class GachaLedgerRow {
  const GachaLedgerRow({
    required this.row,
    required this.plan,
    required this.income,
    required this.freePulls,
    required this.freeDefault,
    required this.ticketPulls,
    required this.ticketDefault,
    required this.kernelPulls,
    required this.available,
    required this.recorded,
    required this.spending,
    required this.after,
    required this.remaining,
    required this.pityGroup,
    required this.pity,
    required this.pityCarried,
    required this.count,
    required this.groupRecords,
  });

  final GachaScheduleRow row;
  final GachaRowPlan plan;

  /// What came in since the banner before it.
  final List<GachaIncomeLine> income;

  /// Pulls only this banner takes, and what they are without the user. Of
  /// the free ones those from today on that no recorded pull took; of the tickets all, those that
  /// recorded pulls took ([recorded]) as well.
  final int freePulls;
  final int freeDefault;
  final int ticketPulls;
  final int ticketDefault;

  /// Kernel permits; 0 on a banner that is none.
  final int kernelPulls;

  /// Every pull that can be made on it, the ones above included.
  final int available;

  /// How the recorded pulls were paid, by our order. Only what the holdings
  /// still have to pay has a place in it ([GachaRecord.isCountedIn]).
  final GachaSpending recorded;

  /// How the planned pulls are paid.
  final GachaSpending spending;

  /// What is left for the banners after it.
  final GachaWallet after;

  /// [after] in pulls. What only this banner takes is not in it.
  final int remaining;

  final String pityGroup;

  /// Pulls without a six-star when this banner's planned pulls begin.
  final GachaPity pity;

  /// Whether pulls are planned on an earlier banner of the group: [pity] is
  /// what the rules let expect after them.
  final bool pityCarried;

  /// The number of the group as of today, from what the user entered and
  /// recorded for all banners of it.
  final GachaPityCount count;

  /// The recorded pulls of all banners of the group.
  final List<GachaRecord> groupRecords;

  String get id => row.id;
  GachaPool get pool => row.pool;
  int get bannerOnly => freePulls + ticketPulls;
  bool get isPlanned => plan.pulls > 0;
  bool get isRecorded => plan.records.isNotEmpty;

  /// Whether pulls can have been made on it: it is open, or the user's own
  /// and due.
  bool canRecord(int today) => row.isOpen || (row.isCustom && row.day <= today);

  /// The operators to show the odds of; null for a rate-up without a name.
  List<String?> get targets => plan.targetsOn(pool);
}

/// Whose odds a banner shows until the user chose: the operator with a
/// guarantee, else the first rate-up; null when the data names none.
String? gachaDefaultTarget(GachaPool pool) =>
    pool.guarantee?.operatorId ?? pool.featured6.firstOrNull;

/// The schedule with its numbers.
final class GachaLedger {
  const GachaLedger({
    required this.rows,
    required this.costs,
    required this.holdings,
    required this.total,
    required this.gone,
    required this.counts,
    required this.charges,
    required this.charged,
  });

  final List<GachaLedgerRow> rows;
  final GachaIncome costs;
  final GachaHoldings holdings;

  /// What all planned pulls take together.
  final GachaSpending total;

  /// Banners with planned or recorded pulls that ended or left the data.
  final Set<String> gone;

  /// The pulls since the last six-star by [gachaPityGroup], of every group
  /// with a banner in [rows] or recorded pulls.
  final Map<String, GachaPityCount> counts;

  /// The recorded pulls the holdings still have to pay, in the order they do.
  final List<GachaCharge> charges;

  /// What they take together.
  final GachaWallet charged;

  /// How many recorded pulls of the banners of [ids] the holdings still pay.
  int unpaidOf(Set<String> ids) => charges.fold(
        0,
        (sum, charge) => ids.contains(charge.id) ? sum + charge.pulls : sum,
      );

  Iterable<GachaLedgerRow> get planned => rows.where((row) => row.isPlanned);

  int get plannedPulls => planned.fold(0, (sum, row) => sum + row.plan.pulls);

  /// The last banner with planned pulls.
  GachaLedgerRow? get lastPlanned => planned.lastOrNull;
}

/// The default of a banner's free pulls: `freeCount` for every day of the
/// window, a part of a day counted as one.
///
/// Our assumption: the table has 1 for a window of two weeks and does not
/// say whether that is one pull or one a day. The planner calls the number
/// an estimate and lets the user change it.
///
/// With [now] the days that have passed are left out: nobody gets their
/// pulls any more. The window of an unreleased banner is that of its source
/// region and always counts in full.
///
/// With [through] they are those of the days up to that one, itself included.
int gachaFreePullsOf(
  GachaData data,
  String poolId, {
  DateTime? now,
  int? through,
}) {
  final seconds = now == null
      ? 0
      : now.millisecondsSinceEpoch ~/ Duration.millisecondsPerSecond;
  final int? last;
  if (through == null) {
    last = null;
  } else {
    final date = gachaDateOf(through + 1);
    last = DateTime(date.year, date.month, date.day).millisecondsSinceEpoch ~/
        Duration.millisecondsPerSecond;
  }
  int days(int from, int to) => math.max(
        0,
        ((math.min(to, last ?? to) - from) / Duration.secondsPerDay).ceil(),
      );
  var pulls = 0;
  for (final entry in data.freePulls) {
    if (entry.poolId == poolId) {
      pulls +=
          entry.count * days(math.max(entry.openTime, seconds), entry.endTime);
    }
  }
  for (final entry in data.aheadFreePulls) {
    if (entry.poolId == poolId) {
      pulls += entry.count * days(entry.openTime, entry.endTime);
    }
  }
  return pulls;
}

/// The pulls of the tickets for one banner that sign-in events give. A
/// ticket no sign-in gives counts for nothing.
int gachaTicketPullsOf(GachaData data, EventsData? events, String poolId) {
  final worth = {
    for (final ticket in data.tickets)
      if (ticket.poolId == poolId) ticket.itemId: ticket.pulls,
  };
  if (events == null || worth.isEmpty) {
    return 0;
  }
  var pulls = 0;
  for (final event in events.events) {
    for (final reward in event.signIn?.totals ?? const <EventReward>[]) {
      pulls += reward.count * (worth[reward.id] ?? 0);
    }
  }
  return pulls;
}

const _orundumId = EventSignIn.orundumId;
const _primeId = '4002';

/// Item id to the pulls it is worth.
const _permitPulls = {'7003': 1, '7004': 10};
const _kernelPermitPulls = {'classic_gacha': 1, 'classic_gacha_10': 10};

/// What [signIn] gives of the currencies [counts] is true for.
GachaWallet _signInGives(
  EventSignIn signIn,
  bool Function(GachaCurrency currency) counts,
) {
  var orundum = 0;
  var prime = 0;
  var permits = 0;
  var kernel = 0;
  for (final EventReward(:id, :count) in signIn.totals) {
    orundum += id == _orundumId ? count : 0;
    prime += id == _primeId ? count : 0;
    permits += count * (_permitPulls[id] ?? 0);
    kernel += count * (_kernelPermitPulls[id] ?? 0);
  }
  return GachaWallet(
    orundum: counts(GachaCurrency.orundum) ? orundum : 0,
    prime: counts(GachaCurrency.prime) ? prime : 0,
    permits: counts(GachaCurrency.permits) ? permits : 0,
    kernelPermits: counts(GachaCurrency.kernel) ? kernel : 0,
  );
}

/// An event opens with a collaboration banner when they start this close to
/// each other; tw opens some of them half a day apart.
const _sameOpening = Duration.secondsPerDay;

/// The group of an event; null for one without stages to earn from.
GachaEventGroup? _groupOf(EventKind kind, int start, Set<int> collaborations) {
  switch (kind) {
    case EventKind.sideStory || EventKind.intermezzo || EventKind.mainStory:
      return collaborations.any((time) => (time - start).abs() <= _sameOpening)
          ? GachaEventGroup.collaboration
          : GachaEventGroup.story;
    case EventKind.vignette || EventKind.special:
      return GachaEventGroup.mini;
    case EventKind.signIn || EventKind.other:
      return null;
  }
}

/// The income of events, by the day it counts from: an event that begins
/// after the day of the holdings counts in full from its first day, for
/// every currency by its own day. One of another region counts from the
/// first of its estimated month.
List<({int day, GachaIncomeLine line})> _eventIncome({
  required GachaData data,
  required EventsData events,
  required GachaIncomeSettings settings,
  required int Function(GachaCurrency currency) since,
  required int today,
  required bool includeUnreleased,
}) {
  final own = <int>{};
  final ahead = <int>{};
  for (final pool in data.pools) {
    if (pool.kind == GachaBannerKind.collaboration) {
      (pool.isUnreleased ? ahead : own).add(pool.openTime);
    }
  }
  GachaIncomeLine? allowance(
    GachaEventGroup? group,
    String name, {
    String? source,
    int? time,
  }) {
    final pulls = group == null ? 0 : settings.allowanceOf(group);
    return pulls == 0
        ? null
        : GachaIncomeLine(
            kind: GachaIncomeKind.allowance,
            gives: GachaWallet(permits: pulls),
            eventName: name,
            group: group,
            unreleasedSource: source,
            estimatedTime: time,
          );
  }

  final lines = <({int day, GachaIncomeLine line})>[];
  for (final event in events.events) {
    final day = gachaDayOfSeconds(event.startTime);
    bool counts(GachaCurrency currency) => day > since(currency);
    if (event.signIn case final signIn?) {
      final gives = _signInGives(signIn, counts);
      if (!gives.isEmpty) {
        lines.add(
          (
            day: day,
            line: GachaIncomeLine(
              kind: GachaIncomeKind.signIn,
              gives: gives,
              eventName: event.name,
            ),
          ),
        );
      }
    }
    // An estimate is in pulls, which come as permits.
    if (!counts(GachaCurrency.permits)) {
      continue;
    }
    if (allowance(_groupOf(event.kind, event.startTime, own), event.name)
        case final line?) {
      lines.add((day: day, line: line));
    }
  }
  if (includeUnreleased) {
    for (final event in events.upcoming) {
      final time = event.estimatedStartTime;
      if (time == null) {
        continue;
      }
      if (allowance(
        _groupOf(event.kind, event.sourceStartTime, ahead),
        event.name,
        source: event.unreleasedSource,
        time: time,
      )
          case final line?) {
        lines.add((day: math.max(today, _firstOfMonth(time)), line: line));
      }
    }
  }
  // `sort` may swap two events of one day.
  final order = [for (var index = 0; index < lines.length; index++) index]
    ..sort(
      (a, b) =>
          lines[a].day != lines[b].day ? lines[a].day - lines[b].day : a - b,
    );
  return [for (final index in order) lines[index]];
}

/// The regular income after the day [since] gives for what it is paid in, up
/// to and with [to]: full days, full weeks and first days of a month. The
/// rule is ours; the help sheet says it. Lines are the difference to [from],
/// so that no part of a week is lost between two banners.
List<GachaIncomeLine> _regularIncome({
  required GachaIncomeSettings settings,
  required GachaIncome? table,
  required int Function(GachaCurrency currency) since,
  required int from,
  required int to,
}) {
  final paidSince = since(GachaCurrency.orundum);
  int days(int day) => math.max(0, day - paidSince);
  final dayCount = days(to) - days(from);
  final weekCount = days(to) ~/ 7 - days(from) ~/ 7;
  final monthCount =
      gachaMonthStarts(math.max(from, since(GachaCurrency.permits)), to);

  GachaIncomeLine? line(GachaIncomeSource source) {
    if (!settings.isOn(source)) {
      return null;
    }
    final (kind, times) = switch (source) {
      GachaIncomeSource.daily => (GachaIncomeKind.daily, dayCount),
      GachaIncomeSource.weekly => (GachaIncomeKind.weekly, weekCount),
      GachaIncomeSource.annihilation => (
          GachaIncomeKind.annihilation,
          weekCount,
        ),
      GachaIncomeSource.monthlyCard => (GachaIncomeKind.monthlyCard, dayCount),
      GachaIncomeSource.monthlyPermits => (
          GachaIncomeKind.monthlyPermits,
          monthCount,
        ),
    };
    final total = times * settings.amountOf(source, table);
    return total <= 0
        ? null
        : GachaIncomeLine(
            kind: kind,
            times: times,
            gives: source == GachaIncomeSource.monthlyPermits
                ? GachaWallet(permits: total)
                : GachaWallet(orundum: total),
          );
  }

  return [
    for (final source in GachaIncomeSource.values)
      if (line(source) case final entry?) entry,
    if (monthCount * settings.otherPulls > 0)
      GachaIncomeLine(
        kind: GachaIncomeKind.other,
        times: monthCount,
        gives: GachaWallet(permits: monthCount * settings.otherPulls),
      ),
  ];
}

/// What [settings] bring in within 30 days, as the panel shows it: four full
/// weeks and one first day of a month.
GachaWallet gachaMonthlyIncome(
  GachaIncomeSettings settings,
  GachaIncome? table,
) {
  int amount(GachaIncomeSource source) =>
      settings.isOn(source) ? settings.amountOf(source, table) : 0;
  return GachaWallet(
    orundum: (amount(GachaIncomeSource.daily) +
                amount(GachaIncomeSource.monthlyCard)) *
            30 +
        (amount(GachaIncomeSource.weekly) +
                amount(GachaIncomeSource.annihilation)) *
            4,
    permits: amount(GachaIncomeSource.monthlyPermits) + settings.otherPulls,
  );
}

/// Goes down the schedule: what comes in before every banner, what can be
/// pulled on it, what is spent and what is left for the next.
///
/// Permits of the banner itself and free pulls go first, kernel permits
/// next, then permits, orundum and last Originite Prime.
///
/// Recorded pulls come off before any planned one, as far as the holdings
/// still have what they cost: they are made, wherever their banner stands in
/// the schedule. The planned pulls of a banner change what the next one of
/// its count starts from.
GachaLedger gachaLedger({
  required GachaData data,
  required GachaPlan plan,
  required GachaHoldings holdings,
  required DateTime now,
  EventsData? events,
  bool includeUnreleased = true,
}) {
  final costs = data.income ?? gachaFallbackIncome;
  final today = gachaDayOf(now.toLocal());
  // A clock that went back must not make days disappear.
  int since(GachaCurrency currency) =>
      math.min(holdings.dayOf(currency), today);
  final schedule = gachaSchedule(
    data,
    now: now,
    custom: plan.custom,
    includeUnreleased: includeUnreleased,
  );
  final eventLines = events == null
      ? const <({int day, GachaIncomeLine line})>[]
      : _eventIncome(
          data: data,
          events: events,
          settings: plan.income,
          since: since,
          today: today,
          includeUnreleased: includeUnreleased,
        );

  var wallet = GachaWallet(
    orundum: holdings.orundum,
    permits: holdings.permits,
    prime: holdings.prime,
    kernelPermits: holdings.kernelPermits,
  );
  var from = GachaCurrency.values.map(since).reduce(math.min);
  var nextEvent = 0;
  var total = const GachaSpending();
  final recorded = gachaRecordedByGroup(data, plan);
  GachaPityCount countOf(String group) =>
      GachaPityCount.of(plan.pity[group], recorded[group] ?? const []);
  final counts = {for (final group in recorded.keys) group: countOf(group)};
  final pity = <String, GachaPity>{};
  final started = <String>{};
  final rows = <GachaLedgerRow>[];

  final listed = {for (final row in schedule) row.id};
  final gone = {
    for (final MapEntry(key: id, value: row) in plan.rows.entries)
      if ((row.pulls > 0 || row.records.isNotEmpty) && !listed.contains(id))
        // One that is only hidden with the unreleased content stays.
        if (!(data.pool(id)?.isUnreleased ?? false)) id,
  };
  ({int free, int tickets}) ownDefaults(GachaScheduleRow row) => row.isCustom
      ? (free: 0, tickets: 0)
      : (
          free: gachaFreePullsOf(data, row.id, now: now),
          tickets: gachaTicketPullsOf(data, events, row.id),
        );
  // The free pulls a record can have taken: the days up to its own had them.
  int Function(int day) freeThrough(String id) =>
      (day) => gachaFreePullsOf(data, id, through: day);
  final made = {
    for (final row in schedule)
      if (plan.row(row.id) case final rowPlan when rowPlan.records.isNotEmpty)
        row.id: _recorded(
          rowPlan,
          // Who says there are none did not have any before either.
          free: row.isOpen && rowPlan.freePulls != 0
              ? freeThrough(row.id)
              : (_) => 0,
          tickets: rowPlan.ticketPulls ?? ownDefaults(row).tickets,
        ),
  };
  final goneMade = {
    for (final id in gone)
      id: _recorded(
        plan.row(id),
        free: switch (plan.row(id).freePulls) {
          final pulls? => (_) => pulls,
          null => freeThrough(id),
        },
        tickets:
            plan.row(id).ticketPulls ?? gachaTicketPullsOf(data, events, id),
      ),
  };
  final madePaid = <String, GachaSpending>{};
  final charges = <GachaCharge>[];
  var charged = const GachaWallet();

  /// Takes what the holdings still have to pay of the recorded pulls.
  void payRecorded() {
    void pay(String id, _Recorded made, {required bool kernel}) {
      for (final (record, pulls) in made.toPay) {
        final paid = _charge(
          wallet,
          costs,
          holdings,
          record: record,
          pulls: pulls,
          kernel: kernel,
          convertPrime: plan.convertPrime,
        );
        if (paid.pulls == 0) {
          continue;
        }
        wallet = paid.after;
        final spending = paid.spending;
        madePaid[id] = (madePaid[id] ?? const GachaSpending()) + spending;
        charged += GachaWallet(
          orundum: spending.orundum,
          permits: spending.permits,
          prime: spending.prime,
          kernelPermits: spending.kernelPermits,
        );
        charges.add(
          GachaCharge(
            id: id,
            record: record,
            pulls: paid.pulls,
            paidBy: paid.paidBy,
          ),
        );
      }
    }

    for (final MapEntry(key: id, value: made) in goneMade.entries) {
      pay(id, made, kernel: data.pool(id)?.kind.isKernel ?? false);
    }
    for (final row in schedule) {
      if (made[row.id] case final made?) {
        pay(row.id, made, kernel: row.pool.kind.isKernel);
      }
    }
  }

  if (schedule.isEmpty) {
    payRecorded();
  }
  for (final row in schedule) {
    final rowPlan = plan.row(row.id);
    final income = _regularIncome(
      settings: plan.income,
      table: data.income,
      since: since,
      from: from,
      to: row.day,
    );
    while (
        nextEvent < eventLines.length && eventLines[nextEvent].day <= row.day) {
      final line = eventLines[nextEvent++].line;
      income.add(
        line.kind == GachaIncomeKind.signIn && !rowPlan.signIn
            ? GachaIncomeLine(
                kind: line.kind,
                gives: line.gives,
                eventName: line.eventName,
                counted: false,
              )
            : line,
      );
    }
    from = math.max(from, row.day);
    for (final line in income) {
      if (line.counted) {
        wallet += line.gives;
      }
    }

    if (rows.isEmpty) {
      payRecorded();
    }

    final (free: freeLeft, tickets: ticketDefault) = ownDefaults(row);
    final rowMade = made[row.id];
    // A recorded pull of today can have taken today's.
    final freeDefault = rowMade == null
        ? freeLeft
        : math.min(
            freeLeft,
            math.max(0, gachaFreePullsOf(data, row.id) - rowMade.free),
          );
    final free = rowPlan.freePulls ?? freeDefault;
    final tickets = rowPlan.ticketPulls ?? ticketDefault;
    final ticketsLeft = tickets - (rowMade?.tickets ?? 0);
    final kernel = row.pool.kind.isKernel ? wallet.kernelPermits : 0;
    final available = free +
        ticketsLeft +
        kernel +
        wallet.pulls(costs, convertPrime: plan.convertPrime);
    final paid = _pay(
      wallet,
      costs,
      pulls: rowPlan.pulls,
      free: free,
      tickets: ticketsLeft,
      kernel: kernel,
      convertPrime: plan.convertPrime,
    );
    wallet = paid.after;
    total += paid.spending;

    final group = gachaPityGroup(row.pool);
    final count = counts[group] ??= countOf(group);
    final start = pity[group] ??= count.pity;
    rows.add(
      GachaLedgerRow(
        row: row,
        plan: rowPlan,
        income: income,
        freePulls: free,
        freeDefault: freeDefault,
        ticketPulls: tickets,
        ticketDefault: ticketDefault,
        kernelPulls: kernel,
        available: available,
        recorded: GachaSpending(
              freePulls: rowMade?.free ?? 0,
              ticketPulls: rowMade?.tickets ?? 0,
            ) +
            (madePaid[row.id] ?? const GachaSpending()),
        spending: paid.spending,
        after: wallet,
        remaining: wallet.pulls(costs, convertPrime: plan.convertPrime),
        pityGroup: group,
        pity: start,
        pityCarried: started.contains(group),
        count: count,
        groupRecords: [
          for (final row in recorded[group] ?? const <GachaRowPlan>[])
            ...row.records,
        ],
      ),
    );
    if (rowPlan.pulls > 0) {
      started.add(group);
      pity[group] = start.after(
        rowPlan.pulls,
        odds: _sureSix(row.pool, rowPlan.recorded),
      );
    }
  }

  return GachaLedger(
    rows: rows,
    costs: costs,
    holdings: holdings,
    total: total,
    gone: gone,
    counts: counts,
    charges: charges,
    charged: charged,
  );
}

/// When the operator of [pool]'s guarantee comes, which is a six-star too;
/// [recorded] pulls are behind. For the pulls since the last six-star nothing
/// else on a banner matters.
GachaOdds _sureSix(GachaPool pool, int recorded) {
  final odds =
      gachaOddsOf(pool, target: pool.guarantee?.operatorId, rateUps: 1).odds;
  return (odds ?? const GachaOdds(share: 0)).afterMiss(recorded);
}

typedef _Recorded = ({
  int free,
  int tickets,
  List<(GachaRecord record, int pulls)> toPay,
});

/// How the recorded pulls of [row] were paid, by day: the banner's own pulls
/// went first, the [free] ones of the days up to that of the record and the
/// [tickets]. What is left to pay is without the pulls that are settled.
_Recorded _recorded(
  GachaRowPlan row, {
  required int Function(int day) free,
  required int tickets,
}) {
  var freeUsed = 0;
  var ticketsLeft = tickets;
  final toPay = <(GachaRecord, int)>[];
  for (final record in row.records) {
    final ofFree =
        math.min(record.pulls, math.max(0, free(record.day) - freeUsed));
    freeUsed += ofFree;
    final ofTickets = math.min(record.pulls - ofFree, ticketsLeft);
    ticketsLeft -= ofTickets;
    final open = record.pulls - ofFree - ofTickets - record.settledPulls;
    if (open > 0) {
      toPay.add((record, open));
    }
  }
  return (free: freeUsed, tickets: tickets - ticketsLeft, toPay: toPay);
}

/// Takes [pulls] of [record] out of the currencies whose number still has
/// them. Once orundum, which pays last, is without them, so is all that no
/// permit pays for.
({
  int pulls,
  GachaSpending spending,
  Map<GachaCurrency, int> paidBy,
  GachaWallet after,
}) _charge(
  GachaWallet wallet,
  GachaIncome costs,
  GachaHoldings holdings, {
  required GachaRecord record,
  required int pulls,
  required bool kernel,
  required bool convertPrime,
}) {
  final orundumCounted = record.isCountedIn(GachaCurrency.orundum, holdings);
  bool pays(GachaCurrency currency) =>
      !record.isCountedIn(currency, holdings) &&
      switch (currency) {
        GachaCurrency.kernel => kernel,
        GachaCurrency.prime => convertPrime && !orundumCounted,
        GachaCurrency.orundum || GachaCurrency.permits => true,
      };
  final purse = wallet.where(pays);
  final (:spending, :after) = _pay(
    purse,
    costs,
    pulls: pulls,
    kernel: purse.kernelPermits,
    convertPrime: convertPrime,
  );
  final paid = pulls - spending.missing;
  final permits = spending.permits + spending.kernelPermits;
  final ofOrundum = spending.orundum ~/ costs.pullOrundum;
  return (
    pulls: orundumCounted ? paid : pulls,
    // The pulls were made: something did pay for them.
    spending: spending.withoutMissing(),
    paidBy: {
      if (spending.kernelPermits > 0)
        GachaCurrency.kernel: spending.kernelPermits,
      if (spending.permits > 0) GachaCurrency.permits: spending.permits,
      if (ofOrundum > 0) GachaCurrency.orundum: ofOrundum,
      if (paid - permits - ofOrundum case final ofPrime when ofPrime > 0)
        GachaCurrency.prime: ofPrime,
    },
    after: after + wallet.where((currency) => !pays(currency)),
  );
}

({GachaSpending spending, GachaWallet after}) _pay(
  GachaWallet wallet,
  GachaIncome costs, {
  required int pulls,
  required int kernel,
  required bool convertPrime,
  int free = 0,
  int tickets = 0,
}) {
  var open = pulls;
  int take(int from) {
    final taken = math.min(open, from);
    open -= taken;
    return taken;
  }

  final freeUsed = take(free);
  final ticketsUsed = take(tickets);
  final kernelUsed = take(kernel);
  final permitsUsed = take(wallet.permits);
  final paid = take(
    (wallet.orundum + (convertPrime ? wallet.prime * costs.primeOrundum : 0)) ~/
        costs.pullOrundum,
  );
  final price = paid * costs.pullOrundum;
  final lacking = math.max(0, price - wallet.orundum);
  final primeUsed = (lacking / costs.primeOrundum).ceil();
  return (
    spending: GachaSpending(
      freePulls: freeUsed,
      ticketPulls: ticketsUsed,
      kernelPermits: kernelUsed,
      permits: permitsUsed,
      orundum: price - lacking,
      prime: primeUsed,
      missing: open,
    ),
    after: GachaWallet(
      orundum: wallet.orundum + primeUsed * costs.primeOrundum - price,
      permits: wallet.permits - permitsUsed,
      prime: wallet.prime - primeUsed,
      kernelPermits: wallet.kernelPermits - kernelUsed,
    ),
  );
}
