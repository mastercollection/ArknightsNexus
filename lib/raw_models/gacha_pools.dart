import 'raw_helpers.dart';

/// The banner side of `gacha_table.json`: the pools, their rate-ups and what
/// gives pulls on them. Recruitment, which shares the table, is read by
/// `RecruitNormalizer`.
///
/// Tolerant: a field that is missing or has another type is empty, so one odd
/// pool never costs the others.
class RawGachaPoolTable {
  const RawGachaPoolTable({
    this.pools = const [],
    this.freePulls = const [],
    this.limitedTickets = const [],
    this.collabTickets = const [],
    this.bannerTickets = const [],
    this.choiceShares = const {},
  });

  final List<RawGachaPool> pools;

  /// `freeGacha`.
  final List<RawGachaFreePulls> freePulls;

  /// `limitTenGachaItem`: these name no pool, only when they end.
  final List<RawGachaTicket> limitedTickets;

  /// `linkageTenGachaItem`; cn and tw call the list `linkageGachaItem`.
  final List<RawGachaTicket> collabTickets;

  /// `normalGachaItem`: tickets of single banners.
  final List<RawGachaTicket> bannerTickets;

  /// `specialGachaPercentDict`: rarity (1 to 6) to the share the picked
  /// operators of a SPECIAL banner take of that rarity. The table counts
  /// rarity from 0.
  final Map<int, double> choiceShares;

  factory RawGachaPoolTable.fromJson(Map<String, Object?> json) {
    final linkage = json['linkageTenGachaItem'] ?? json['linkageGachaItem'];
    return RawGachaPoolTable(
      pools: rawListOf(json['gachaPoolClient'], RawGachaPool.fromJson),
      freePulls: rawListOf(json['freeGacha'], RawGachaFreePulls.fromJson),
      limitedTickets:
          rawListOf(json['limitTenGachaItem'], RawGachaTicket.fromJson),
      collabTickets: rawListOf(linkage, RawGachaTicket.fromJson),
      bannerTickets:
          rawListOf(json['normalGachaItem'], RawGachaTicket.fromJson),
      choiceShares: {
        for (final MapEntry(:key, :value)
            in rawMap(json['specialGachaPercentDict']).entries)
          if (int.tryParse(key) case final rarity?)
            if (value is num) rarity + 1: value.toDouble(),
      },
    );
  }
}

/// One entry of `gachaPoolClient`.
class RawGachaPool {
  const RawGachaPool({
    required this.id,
    required this.name,
    required this.ruleType,
    required this.openTime,
    required this.endTime,
    this.guaranteeName = '',
    this.fiveStarWithin = 0,
    this.main6 = '',
    this.sub6 = '',
    this.rare5 = const [],
    this.attain6 = const [],
    this.choices = const {},
    this.pickShares = const {},
    this.limitedId = '',
    this.limitedFreeCount = 0,
    this.collabTargetId = '',
    this.collabTargetCount = 0,
    this.collabLoopCount = 0,
  });

  final String id;
  final String name;

  /// `gachaRuleType`; kr, en and jp write one of them as the number 11.
  final String ruleType;

  /// Seconds since 1970.
  final int openTime;
  final int endTime;

  /// The game's name of the banner's selection rule ("Standard Selection").
  final String guaranteeName;

  /// `guarantee5Count` while `guarantee5Avail` is not 0; else 0.
  final int fiveStarWithin;

  /// `dynMeta.main6RarityCharId`, `sub6RarityCharId`, `rare5CharList`.
  final String main6;
  final String sub6;
  final List<String> rare5;

  /// `dynMeta.attainRare6CharList`.
  final List<String> attain6;

  /// `dynMeta.rarityPickCharDict`: rarity (1 to 6) to the operators the
  /// player picks the rate-ups from.
  final Map<int, List<String>> choices;

  /// `dynMeta.pickUpPerCharPercent`: rarity to the share of each picked one.
  final Map<int, double> pickShares;

  /// `limitParam`.
  final String limitedId;
  final int limitedFreeCount;

  /// `linkageParam`.
  final String collabTargetId;
  final int collabTargetCount;
  final int collabLoopCount;

  factory RawGachaPool.fromJson(Map<String, Object?> json) {
    final meta = rawMap(json['dynMeta']);
    final limit = rawMap(json['limitParam']);
    final linkage = rawMap(json['linkageParam']);
    return RawGachaPool(
      id: rawString(json, 'gachaPoolId'),
      name: rawString(json, 'gachaPoolName').trim(),
      ruleType: rawString(json, 'gachaRuleType'),
      openTime: rawInt(json, 'openTime'),
      endTime: rawInt(json, 'endTime'),
      guaranteeName: rawString(json, 'guaranteeName').trim(),
      fiveStarWithin: rawInt(json, 'guarantee5Avail') == 0
          ? 0
          : rawInt(json, 'guarantee5Count'),
      main6: rawString(meta, 'main6RarityCharId'),
      sub6: rawString(meta, 'sub6RarityCharId'),
      rare5: rawStringList(meta['rare5CharList']),
      attain6: rawStringList(meta['attainRare6CharList']),
      choices: {
        for (final MapEntry(:key, :value)
            in rawMap(meta['rarityPickCharDict']).entries)
          if (_tier(key) case final rarity?) rarity: rawStringList(value),
      },
      pickShares: {
        for (final MapEntry(:key, :value)
            in rawMap(meta['pickUpPerCharPercent']).entries)
          if (_tier(key) case final rarity?)
            if (value is num) rarity: value.toDouble(),
      },
      limitedId: rawString(limit, 'limitedCharId'),
      limitedFreeCount: rawInt(limit, 'freeCount'),
      collabTargetId: rawString(linkage, 'guaranteeTarget6Char'),
      collabTargetCount: rawInt(linkage, 'guaranteeTarget6Count'),
      collabLoopCount: rawInt(linkage, 'loopTarget6Count'),
    );
  }
}

/// `TIER_6` to 6.
int? _tier(String key) =>
    key.startsWith('TIER_') ? int.tryParse(key.substring(5)) : null;

class RawGachaFreePulls {
  const RawGachaFreePulls({
    required this.poolId,
    required this.openTime,
    required this.endTime,
    required this.count,
  });

  final String poolId;
  final int openTime;
  final int endTime;
  final int count;

  factory RawGachaFreePulls.fromJson(Map<String, Object?> json) {
    return RawGachaFreePulls(
      poolId: rawString(json, 'poolId'),
      openTime: rawInt(json, 'openTime'),
      endTime: rawInt(json, 'endTime'),
      count: rawInt(json, 'freeCount'),
    );
  }
}

class RawGachaTicket {
  const RawGachaTicket({
    required this.itemId,
    required this.endTime,
    this.poolId = '',
    this.isTen = false,
  });

  final String itemId;
  final int endTime;

  /// Empty in `limitTenGachaItem`.
  final String poolId;

  /// Only `normalGachaItem` can be trusted with it: tw has false on every
  /// ten-pull collaboration ticket, and other regions leave it out.
  final bool isTen;

  factory RawGachaTicket.fromJson(Map<String, Object?> json) {
    return RawGachaTicket(
      itemId: rawString(json, 'itemId'),
      endTime: rawInt(json, 'endTime'),
      poolId: rawString(json, 'gachaPoolId'),
      isTen: json['isTen'] == true,
    );
  }
}
