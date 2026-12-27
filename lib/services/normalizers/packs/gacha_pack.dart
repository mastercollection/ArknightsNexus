import 'dart:math' as math;

import '../../../core/errors/app_failure.dart';
import '../../../data_sources/region_code.dart';
import '../../../domain/packs/gacha.dart';
import '../../../domain/packs/pack_spec.dart';
import '../../../raw_models/character.dart';
import '../../../raw_models/gacha_campaign_table.dart';
import '../../../raw_models/gacha_checkin_table.dart';
import '../../../raw_models/gacha_const_table.dart';
import '../../../raw_models/gacha_mission_table.dart';
import '../../../raw_models/gacha_operators.dart';
import '../../../raw_models/gacha_pools.dart';
import '../../../raw_models/handbook_info.dart';
import '../recruit_normalizer.dart';

/// The banners of a region and who headhunting gives; see [GachaData].
const gachaPack = GachaPackSpec();

const _gachaTable = 'gacha_table.json';
const _characterTable = 'character_table.json';
const _uniequipTable = 'uniequip_table.json';
const _handbookTable = 'handbook_info_table.json';
const _constTable = 'gamedata_const.json';
const _missionTable = 'mission_table.json';
const _checkinTable = 'checkin_table.json';
const _campaignTable = 'campaign_table.json';

const _orundumId = '4003';
const _permitId = '7003';

final class GachaPackSpec extends PackSpec<GachaData> {
  const GachaPackSpec();

  @override
  String get id => 'gacha';

  @override
  int get formatVersion => 1;

  @override
  int get buildRevision => 2;

  @override
  List<String> get tables => const [
        _gachaTable,
        _characterTable,
        _uniequipTable,
        _handbookTable,
        _constTable,
        _missionTable,
        _checkinTable,
        _campaignTable,
      ];

  /// The income is the region's own.
  @override
  List<String> get sourceTables => const [
        _gachaTable,
        _characterTable,
        _uniequipTable,
        _handbookTable,
      ];

  /// CN alone, not every region ahead: the EN banners are the region's own
  /// ones under other ids.
  @override
  List<RegionCode> sourceRegions(RegionCode region) =>
      region == RegionCode.cn ? const [] : const [RegionCode.cn];

  @override
  Map<String, GachaData> normalize(PackInput input) {
    final own = _Side(input.tables);
    final source = input.sources[RegionCode.cn];
    final ahead = source == null ? null : _Side(source.tables);
    return {'': _build(own, ahead, _income(input.tables))};
  }

  @override
  Map<String, Object?> encode(GachaData data) => data.toJson();

  @override
  GachaData decode(Map<String, Object?> json) => GachaData.fromJson(json);
}

Map<String, Object?> _table(
  Map<String, Map<String, Object?>> tables,
  String name,
) =>
    tables[name] ?? (throw ParseFailure('$name is missing', source: name));

/// Null when the table does not say what a pull costs: nothing can be
/// planned then.
GachaIncome? _income(Map<String, Map<String, Object?>> tables) {
  final constants = RawGachaConstTable.fromJson(_table(tables, _constTable));
  final missions = RawGachaMissionTable.fromJson(_table(tables, _missionTable));
  final checkin = RawGachaCheckinTable.fromJson(_table(tables, _checkinTable));
  final campaign =
      RawGachaCampaignTable.fromJson(_table(tables, _campaignTable));
  if (constants.pullOrundum <= 0 || constants.primeOrundum <= 0) {
    return null;
  }

  T? latest<T>(List<T> entries, int Function(T entry) time) => entries.isEmpty
      ? null
      : entries.reduce((a, b) => time(b) > time(a) ? b : a);
  int orundum(List<RawGachaMissionReward> rewards, String? groupId) => [
        for (final reward in rewards)
          if (reward.groupId == groupId) reward.items[_orundumId] ?? 0,
      ].fold(0, (sum, count) => sum + count);

  // Weekdays and weekends have a list each. They give the same; should they
  // ever differ, the smaller one is the safe number.
  final daily = [
    for (final groupId in latest(
          missions.dailyPeriods,
          (period) => period.startTime,
        )?.rewardGroupIds ??
        const <String>[])
      orundum(missions.dailyRewards, groupId),
  ];
  return GachaIncome(
    pullOrundum: constants.pullOrundum,
    primeOrundum: constants.primeOrundum,
    dailyMissions: daily.isEmpty ? 0 : daily.reduce(math.min),
    weeklyMissions: orundum(
      missions.weeklyRewards,
      latest(missions.weeklyRewards, (reward) => reward.beginTime)?.groupId,
    ),
    annihilation:
        constants.annihilationBase + campaign.ladderFee + campaign.missionFee,
    monthlyCard:
        latest(checkin.cards, (card) => card.startTime)?.items[_orundumId] ?? 0,
    monthlyPermits:
        latest(checkin.months, (month) => month.startTime)?.items[_permitId] ??
            0,
  );
}

GachaData _build(_Side own, _Side? ahead, GachaIncome? income) {
  final newestFirst = own.table.pools.toList()
    ..sort((a, b) => b.openTime.compareTo(a.openTime));
  final poolIds = {for (final pool in own.table.pools) pool.id};
  final limitedByEnd = <int, List<String>>{};
  for (final pool in own.table.pools) {
    if (pool.limitedId.isNotEmpty) {
      (limitedByEnd[pool.endTime] ??= []).add(pool.id);
    }
  }
  String? limitedEnding(int time) => switch (limitedByEnd[time]) {
        [final id] => id,
        _ => null,
      };
  String? known(String id) => poolIds.contains(id) ? id : null;
  GachaFreePulls freePulls(RawGachaFreePulls entry) => GachaFreePulls(
        poolId: entry.poolId,
        openTime: entry.openTime,
        endTime: entry.endTime,
        count: entry.count,
      );
  final aheadPools =
      ahead == null ? const <GachaPool>[] : _aheadPools(own, ahead);
  final aheadPoolIds = {for (final pool in aheadPools) pool.id};

  return GachaData(
    pools: [
      for (final pool in newestFirst) own.pool(pool),
      ...aheadPools,
    ],
    headhunting: own.headhunting,
    kernelIds: {
      for (final id in own.newestFirst)
        if (own.characters[id]!.kernel) id,
    },
    aheadIds: {
      if (ahead != null)
        for (final ids in ahead.headhunting.values)
          for (final id in ids)
            if (!own.characters.containsKey(id)) id,
    },
    recruitOnlyIds: own.recruitOnly,
    festivalIds: {...own.festival, ...?ahead?.festival},
    collaborationIds: {
      ...own.collaboration,
      ...?ahead?.collaboration,
    },
    freePulls: [for (final entry in own.table.freePulls) freePulls(entry)],
    aheadFreePulls: [
      if (ahead != null)
        for (final entry in ahead.table.freePulls)
          if (aheadPoolIds.contains(entry.poolId)) freePulls(entry),
    ],
    income: income,
    tickets: [
      for (final ticket in own.table.limitedTickets)
        GachaTicket(
          itemId: ticket.itemId,
          endTime: ticket.endTime,
          pulls: 10,
          // The table names no banner; the ticket ends with a limited one.
          poolId: limitedEnding(ticket.endTime),
        ),
      for (final ticket in own.table.collabTickets)
        GachaTicket(
          itemId: ticket.itemId,
          endTime: ticket.endTime,
          pulls: _tenPullTicket.hasMatch(ticket.itemId) ? 10 : 1,
          poolId: known(ticket.poolId),
        ),
      for (final ticket in own.table.bannerTickets)
        GachaTicket(
          itemId: ticket.itemId,
          endTime: ticket.endTime,
          pulls: ticket.isTen ? 10 : 1,
          poolId: known(ticket.poolId),
        ),
    ],
  );
}

/// `LINKAGE_TKT_GACHA_10_7401`; cn has `LINKAGE_TKT_GACHA_7701` too, for one
/// pull. The table's own `isTen` is false on every one of them in tw.
final _tenPullTicket = RegExp('_GACHA_10(_|\$)');

/// How many of the newest matches the estimate is the median of, and how
/// many it needs at least.
const _estimateWindow = 5;
const _estimateMinimum = 3;

/// The banners of [ahead] that [own] has not had.
///
/// Pool ids of two regions share nothing, so the regions are compared by
/// their banners for one certain operator, a festival's limited one or a
/// collaboration's, which each region has once. How much later the newest of
/// these came here, added to every other banner's date, tells which banners
/// fall after the newest one this region has announced.
List<GachaPool> _aheadPools(_Side own, _Side ahead) {
  final theirs = _anchors(ahead.table.pools);
  final matches = [
    for (final MapEntry(key: operatorId, value: pool)
        in _anchors(own.table.pools).entries)
      if (theirs[operatorId] case final other?)
        (
          at: pool.openTime,
          theirs: other.openTime,
          delay: pool.openTime - other.openTime,
        ),
  ]..sort((a, b) => a.at.compareTo(b.at));
  if (matches.isEmpty) {
    return const [];
  }
  final newestOwn =
      own.table.pools.map((pool) => pool.openTime).reduce(math.max);
  final had = _anchors(own.table.pools);
  final shift = matches.last.delay;
  final estimate = matches.length < _estimateMinimum
      ? null
      : _median([
          for (final match in matches.skip(
            math.max(0, matches.length - _estimateWindow),
          ))
            match.delay,
        ]);
  final early = _cameEarly(
    own.table.pools,
    ahead.table.pools,
    since: (own: matches.last.at, ahead: matches.last.theirs),
  );
  final missing = [
    for (final pool in ahead.table.pools)
      if (pool.openTime + shift > newestOwn &&
          !had.containsKey(_anchor(pool)) &&
          !early.contains(pool.id))
        pool,
  ]..sort((a, b) => b.openTime.compareTo(a.openTime));
  return [
    for (final pool in missing)
      ahead.pool(
        pool,
        unreleasedSource: RegionCode.cn.value,
        estimatedOpenTime: estimate == null ? null : pool.openTime + estimate,
      ),
  ];
}

/// How far from its estimate a banner may have opened to be the same one.
const _sameBannerWithin = 21 * 24 * 60 * 60;

/// The ids of the banners of [ahead] that opened in [own] sooner than the
/// delay says, and so would be listed next to themselves: some weeks run
/// closer to CN than others. Most banners name no operator, but both
/// regions run them in one order: the third `DOUBLE` after the newest match
/// ([since], its date in each) is the third in both.
Set<String> _cameEarly(
  List<RawGachaPool> own,
  List<RawGachaPool> ahead, {
  required ({int own, int ahead}) since,
}) {
  Map<String, List<RawGachaPool>> byRule(List<RawGachaPool> pools, int after) {
    final result = <String, List<RawGachaPool>>{};
    for (final pool in pools) {
      if (pool.openTime > after) {
        (result[pool.ruleType] ??= []).add(pool);
      }
    }
    for (final list in result.values) {
      list.sort((a, b) => a.openTime.compareTo(b.openTime));
    }
    return result;
  }

  final ours = byRule(own, since.own);
  final theirs = byRule(ahead, since.ahead);
  final delay = since.own - since.ahead;
  return {
    for (final MapEntry(key: rule, value: pools) in theirs.entries)
      for (final (index, pool) in pools.indexed)
        if (ours[rule]?.elementAtOrNull(index) case final same?
            when same.main6 == pool.main6 &&
                same.sub6 == pool.sub6 &&
                (pool.openTime + delay - same.openTime).abs() <=
                    _sameBannerWithin)
          pool.id,
  };
}

String? _anchor(RawGachaPool pool) => pool.limitedId.isNotEmpty
    ? pool.limitedId
    : pool.collabTargetId.isNotEmpty
        ? pool.collabTargetId
        : null;

Map<String, RawGachaPool> _anchors(List<RawGachaPool> pools) => {
      for (final pool in pools)
        if (_anchor(pool) case final id?) id: pool,
    };

int _median(List<int> values) {
  values.sort();
  final middle = values.length ~/ 2;
  return values.length.isOdd
      ? values[middle]
      : (values[middle - 1] + values[middle]) ~/ 2;
}

/// The tables of one region and what follows from them alone.
final class _Side {
  _Side(Map<String, Map<String, Object?>> tables)
      : table = RawGachaPoolTable.fromJson(_table(tables, _gachaTable)),
        characters = {
          for (final MapEntry(:key, :value)
              in RawGachaCharacter.table(_table(tables, _characterTable))
                  .entries)
            if (value.isOperator) key: value,
        },
        moduleTimes = rawGachaModuleTimes(_table(tables, _uniequipTable)),
        handbook =
            RawHandbookInfoTable.fromJson(_table(tables, _handbookTable)),
        recruitDetail = tables[_gachaTable]!['recruitDetail'] {
    if (table.pools.isEmpty) {
      throw const ParseFailure(
        'gacha_table.json has no `gachaPoolClient`',
        source: _gachaTable,
      );
    }
  }

  final RawGachaPoolTable table;

  /// The operators a player can own.
  final Map<String, RawGachaCharacter> characters;
  final Map<String, int> moduleTimes;
  final RawHandbookInfoTable handbook;
  final Object? recruitDetail;

  late final Map<String, int> releaseOrder = handbook.releaseOrder();

  late final List<String> newestFirst = characters.keys.toList()
    ..sort(
      (a, b) => (releaseOrder[b] ?? 0).compareTo(releaseOrder[a] ?? 0),
    );

  late final Set<String> festival = {
    for (final pool in table.pools)
      if (pool.limitedId.isNotEmpty) pool.limitedId,
  };

  /// The handbook's `isLimited` marks the collaborations' operators only,
  /// those an event gave for free among them.
  late final Set<String> collaboration = {
    for (final id in handbook.limitedIds)
      if (_fromHeadhunting(id)) id,
  };

  late final Set<String> recruitOnly = _recruitOnly();

  /// The obtain text most six-stars have. It stands for recruitment and
  /// headhunting together.
  late final String _commonApproach = () {
    final counts = <String, int>{};
    for (final character in characters.values) {
      if (character.rarity == 6 && character.obtainApproach.isNotEmpty) {
        counts.update(
          character.obtainApproach,
          (count) => count + 1,
          ifAbsent: () => 1,
        );
      }
    }
    return counts.entries.fold(
      ('', 0),
      (best, entry) => entry.value > best.$2 ? (entry.key, entry.value) : best,
    ).$1;
  }();

  bool _fromHeadhunting(String id) =>
      _commonApproach.isNotEmpty &&
      (characters[id]?.obtainApproach.contains(_commonApproach) ?? false);

  late final Map<int, List<String>> headhunting = {
    for (final rarity in const [6, 5, 4, 3])
      rarity: [
        for (final id in newestFirst)
          if (characters[id]!.rarity == rarity &&
              _fromHeadhunting(id) &&
              !festival.contains(id) &&
              !collaboration.contains(id) &&
              !recruitOnly.contains(id))
            id,
      ],
  };

  late final Set<String> _regular = {
    for (final ids in headhunting.values) ...ids,
  };

  /// The operators whose name the recruitment rules print in green
  /// (`<@rc.eml>`): "only from recruitment, not from headhunting", as the
  /// line above the list says.
  Set<String> _recruitOnly() {
    final detail = recruitDetail;
    if (detail is! String) {
      return const {};
    }
    // The same text with the green names alone goes through the reader of
    // the recruitment pool, which knows how each region writes its names.
    final lines = <String>[];
    for (final line
        in detail.replaceAll(r'\n', '\n').replaceAll('\r', '').split('\n')) {
      if (line.contains('★') || line.startsWith('---')) {
        lines.add(line);
      } else {
        lines.add(
          [
            for (final match in _recruitOnlyMark.allMatches(line))
              match.group(1)!,
          ].join(' / '),
        );
      }
    }
    final data = const RecruitNormalizer().normalize(
      {'recruitDetail': lines.join('\n')},
      RawCharacterTable(
        characters: {
          for (final MapEntry(:key, :value) in characters.entries)
            key: RawCharacterEntry(
              name: value.name,
              profession: value.profession,
              rarity: value.rarity,
            ),
        },
      ),
    );
    return {for (final entry in data.pool) entry.operatorId};
  }

  /// Who joined the game with a banner that opened at [time], in the
  /// handbook's order.
  ///
  /// The INITIAL module of an operator has the date it was given out. For a
  /// new operator that is the day it joined, for an older one the day its
  /// class got modules, so the date alone would name old operators too. The
  /// handbook lists operators in the order they joined: a new one stands
  /// after everyone who had a module before.
  List<String> _debuts(int time) {
    var newest = 0;
    for (final MapEntry(key: id, value: at) in moduleTimes.entries) {
      if (at < time) {
        newest = math.max(newest, releaseOrder[id] ?? 0);
      }
    }
    if (newest == 0) {
      // Nobody to compare with: the first modules went to old operators.
      return const [];
    }
    return [
      for (final MapEntry(key: id, value: at) in moduleTimes.entries)
        if (at == time && (releaseOrder[id] ?? 0) > newest) id,
    ]..sort((a, b) => releaseOrder[a]!.compareTo(releaseOrder[b]!));
  }

  GachaPool pool(
    RawGachaPool raw, {
    String? unreleasedSource,
    int? estimatedOpenTime,
  }) {
    final kind = GachaBannerKind.of(raw.ruleType);
    final named6 = [
      if (raw.limitedId.isNotEmpty) raw.limitedId,
      if (raw.collabTargetId.isNotEmpty) raw.collabTargetId,
      if (raw.main6.isNotEmpty) raw.main6,
      if (raw.sub6.isNotEmpty) raw.sub6,
    ];
    final debuts = switch (kind) {
      GachaBannerKind.standard || GachaBannerKind.limited => [
          for (final id in _debuts(raw.openTime))
            if (_regular.contains(id)) id,
        ],
      GachaBannerKind.collaboration => [
          for (final id in _debuts(raw.openTime))
            if (collaboration.contains(id)) id,
        ],
      _ => const <String>[],
    };
    final inferred = [
      for (final id in debuts)
        if (!named6.contains(id) && characters[id]!.rarity >= 5) id,
    ];
    List<String> inferredOf(int rarity) => [
          for (final id in inferred)
            if (characters[id]!.rarity == rarity) id,
        ];

    final picks = kind == GachaBannerKind.orienteering ||
        kind == GachaBannerKind.returning;
    return GachaPool(
      id: raw.id,
      name: raw.name,
      ruleType: raw.ruleType,
      openTime: raw.openTime,
      endTime: raw.endTime,
      featured6: [...named6, ...inferredOf(6)],
      featured5: [...raw.rare5, ...inferredOf(5)],
      inferred: inferred.toSet(),
      choices6: raw.choices[6] ?? const [],
      choices5: raw.choices[5] ?? const [],
      only6: raw.attain6,
      share6: picks ? table.choiceShares[6] : null,
      share5: picks ? table.choiceShares[5] : null,
      fiveStarWithin: raw.fiveStarWithin,
      guarantee: _guarantee(raw),
      selectionName: raw.guaranteeName.isEmpty ? null : raw.guaranteeName,
      unreleasedSource: unreleasedSource,
      estimatedOpenTime: estimatedOpenTime,
    );
  }

  static GachaGuarantee? _guarantee(RawGachaPool raw) {
    if (raw.limitedId.isNotEmpty && raw.limitedFreeCount > 0) {
      return GachaGuarantee(
        pulls: raw.limitedFreeCount,
        operatorId: raw.limitedId,
      );
    }
    if (raw.collabLoopCount > 0) {
      return GachaGuarantee(
        pulls: raw.collabLoopCount,
        operatorId: raw.collabTargetId.isEmpty ? null : raw.collabTargetId,
        repeats: true,
      );
    }
    if (raw.collabTargetCount > 0) {
      return GachaGuarantee(
        pulls: raw.collabTargetCount,
        operatorId: raw.collabTargetId.isEmpty ? null : raw.collabTargetId,
      );
    }
    return null;
  }
}

final _recruitOnlyMark = RegExp('<@rc\\.eml>(.*?)</>');
