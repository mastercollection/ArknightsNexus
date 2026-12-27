/// What a banner is, from the table's `gachaRuleType`.
enum GachaBannerKind {
  /// NORMAL, SINGLE, DOUBLE.
  standard,

  /// LIMITED: the festival banners.
  limited,

  /// LINKAGE: a collaboration.
  collaboration,

  /// CLASSIC, CLASSIC_DOUBLE.
  kernel,

  /// FESCLASSIC: kernel operators, with rate-ups the player picks.
  kernelLocating,

  /// SPECIAL: the player picks three operators of each rarity.
  orienteering,

  /// BACKFLOW (the number 11 in three regions): the same, for players who
  /// come back.
  returning,

  /// ATTAIN: the six-stars come from a list.
  celebration,

  /// CLASSIC_ATTAIN.
  kernelCelebration,

  /// A type this app does not know.
  other;

  static GachaBannerKind of(String ruleType) => switch (ruleType) {
        'NORMAL' || 'SINGLE' || 'DOUBLE' => standard,
        'LIMITED' => limited,
        'LINKAGE' => collaboration,
        'CLASSIC' || 'CLASSIC_DOUBLE' => kernel,
        'FESCLASSIC' => kernelLocating,
        'SPECIAL' => orienteering,
        'BACKFLOW' || '11' => returning,
        'ATTAIN' => celebration,
        'CLASSIC_ATTAIN' => kernelCelebration,
        _ => other,
      };

  /// Whether the banner draws from the kernel operators.
  bool get isKernel =>
      this == kernel || this == kernelLocating || this == kernelCelebration;
}

/// The operator a banner makes certain (`limitParam`, `linkageParam`).
final class GachaGuarantee {
  const GachaGuarantee({
    required this.pulls,
    this.operatorId,
    this.repeats = false,
  });

  /// The pull by which the operator is there.
  final int pulls;

  /// Null when the table does not name it: the banner's featured six-star.
  final String? operatorId;

  /// Counts again after every time the operator came; else once per banner.
  final bool repeats;

  factory GachaGuarantee.fromJson(Object? json) {
    final list = json! as List;
    return GachaGuarantee(
      pulls: _int(list[0]),
      operatorId: list.length > 1 ? list[1] as String? : null,
      repeats: list.length > 2 && list[2] == 1,
    );
  }

  List<Object?> toJson() => [
        pulls,
        if (operatorId != null || repeats) operatorId,
        if (repeats) 1,
      ];
}

/// One banner. Times are seconds since 1970.
final class GachaPool {
  const GachaPool({
    required this.id,
    required this.name,
    required this.ruleType,
    required this.openTime,
    required this.endTime,
    this.featured6 = const [],
    this.featured5 = const [],
    this.inferred = const {},
    this.choices6 = const [],
    this.choices5 = const [],
    this.only6 = const [],
    this.share6,
    this.share5,
    this.fiveStarWithin = 10,
    this.guarantee,
    this.selectionName,
    this.unreleasedSource,
    this.estimatedOpenTime,
  });

  final String id;

  /// The game's own title. Many banners have the same general sentence, so
  /// show the type and the dates with it.
  final String name;

  /// `gachaRuleType` as the table writes it.
  final String ruleType;

  /// The banner's own dates; those of [unreleasedSource] when it is set.
  final int openTime;
  final int endTime;

  /// The rate-ups the data names or gives away ([inferred]); empty when the
  /// table says nothing, which is so for most standard banners.
  final List<String> featured6;
  final List<String> featured5;

  /// The ones among the rate-ups this app concluded from the date the
  /// operator joined the game.
  final Set<String> inferred;

  /// What the player picks the rate-ups from; empty on a banner without a
  /// choice.
  final List<String> choices6;
  final List<String> choices5;

  /// The six-stars of a celebration banner: nothing else comes.
  final List<String> only6;

  /// The rate-ups' part of their rarity, where the table has it.
  final double? share6;
  final double? share5;

  /// A five-star or better comes within this many first pulls; 0 without
  /// such a rule.
  final int fiveStarWithin;

  final GachaGuarantee? guarantee;

  /// The game's name for the rule that lets a banner's rate-up come for
  /// certain after enough pulls. The tables name it without its numbers.
  final String? selectionName;

  /// Region code (`cn`) of a banner this region has not had.
  final String? unreleasedSource;

  /// When it may open here; null without an estimate and for the region's
  /// own banners.
  final int? estimatedOpenTime;

  GachaBannerKind get kind => GachaBannerKind.of(ruleType);

  bool get isUnreleased => unreleasedSource != null;

  bool isOpenAt(int epochSeconds) =>
      !isUnreleased && openTime <= epochSeconds && epochSeconds <= endTime;

  factory GachaPool.fromJson(Object? json) {
    final map = json! as Map;
    return GachaPool(
      id: map['id'] as String,
      name: map['name'] as String? ?? '',
      ruleType: map['type'] as String? ?? '',
      openTime: _int(map['open']),
      endTime: _int(map['end']),
      featured6: _strings(map['up6']),
      featured5: _strings(map['up5']),
      inferred: _strings(map['inferred']).toSet(),
      choices6: _strings(map['pick6']),
      choices5: _strings(map['pick5']),
      only6: _strings(map['only6']),
      share6: (map['share6'] as num?)?.toDouble(),
      share5: (map['share5'] as num?)?.toDouble(),
      fiveStarWithin: map.containsKey('five') ? _int(map['five']) : 10,
      guarantee:
          map['sure'] == null ? null : GachaGuarantee.fromJson(map['sure']),
      selectionName: map['selection'] as String?,
      unreleasedSource: map['source'] as String?,
      estimatedOpenTime: (map['estimate'] as num?)?.toInt(),
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'type': ruleType,
        'open': openTime,
        'end': endTime,
        if (featured6.isNotEmpty) 'up6': featured6,
        if (featured5.isNotEmpty) 'up5': featured5,
        if (inferred.isNotEmpty) 'inferred': inferred.toList(),
        if (choices6.isNotEmpty) 'pick6': choices6,
        if (choices5.isNotEmpty) 'pick5': choices5,
        if (only6.isNotEmpty) 'only6': only6,
        if (share6 != null) 'share6': share6,
        if (share5 != null) 'share5': share5,
        if (fiveStarWithin != 10) 'five': fiveStarWithin,
        if (guarantee != null) 'sure': guarantee!.toJson(),
        if (selectionName != null) 'selection': selectionName,
        if (unreleasedSource != null) 'source': unreleasedSource,
        if (estimatedOpenTime != null) 'estimate': estimatedOpenTime,
      };
}

/// Free pulls on a banner (`freeGacha`).
final class GachaFreePulls {
  const GachaFreePulls({
    required this.poolId,
    required this.openTime,
    required this.endTime,
    required this.count,
  });

  final String poolId;
  final int openTime;
  final int endTime;

  /// `freeCount`: 1 on every banner that has them, 0 on one early banner.
  final int count;

  factory GachaFreePulls.fromJson(Object? json) {
    final list = json! as List;
    return GachaFreePulls(
      poolId: list[0] as String,
      openTime: _int(list[1]),
      endTime: _int(list[2]),
      count: _int(list[3]),
    );
  }

  List<Object?> toJson() => [poolId, openTime, endTime, count];
}

/// An item that pays for pulls on one banner only.
final class GachaTicket {
  const GachaTicket({
    required this.itemId,
    required this.endTime,
    required this.pulls,
    this.poolId,
  });

  final String itemId;
  final int endTime;

  /// 1 or 10.
  final int pulls;

  /// Null when no banner fits.
  final String? poolId;

  factory GachaTicket.fromJson(Object? json) {
    final list = json! as List;
    return GachaTicket(
      itemId: list[0] as String,
      endTime: _int(list[1]),
      pulls: _int(list[2]),
      poolId: list.length > 3 ? list[3] as String? : null,
    );
  }

  List<Object?> toJson() =>
      [itemId, endTime, pulls, if (poolId != null) poolId];
}

/// What the game's tables say about pulls and what pays for them.
final class GachaIncome {
  const GachaIncome({
    required this.pullOrundum,
    required this.primeOrundum,
    this.dailyMissions = 0,
    this.weeklyMissions = 0,
    this.annihilation = 0,
    this.monthlyCard = 0,
    this.monthlyPermits = 0,
  });

  /// Orundum for one pull (`advancedGachaCrystalCost`).
  final int pullOrundum;

  /// Orundum for one Originite Prime (`diamondToShdRate`).
  final int primeOrundum;

  /// Orundum of all daily missions, a day.
  final int dailyMissions;

  /// Orundum of all weekly missions, a week.
  final int weeklyMissions;

  /// The weekly orundum limit of Annihilation for an account that has
  /// raised it as far as it goes.
  final int annihilation;

  /// Orundum of the monthly card, a day.
  final int monthlyCard;

  /// Headhunting Permits of the monthly sign-in, a month.
  final int monthlyPermits;

  factory GachaIncome.fromJson(Object? json) {
    final map = json! as Map;
    return GachaIncome(
      pullOrundum: _int(map['pull']),
      primeOrundum: _int(map['prime']),
      dailyMissions: _int(map['daily']),
      weeklyMissions: _int(map['weekly']),
      annihilation: _int(map['annihilation']),
      monthlyCard: _int(map['card']),
      monthlyPermits: _int(map['permits']),
    );
  }

  Map<String, Object?> toJson() => {
        'pull': pullOrundum,
        'prime': primeOrundum,
        'daily': dailyMissions,
        'weekly': weeklyMissions,
        'annihilation': annihilation,
        'card': monthlyCard,
        'permits': monthlyPermits,
      };
}

/// The `gacha` pack: a region's banners and who comes from headhunting.
final class GachaData {
  GachaData({
    this.pools = const [],
    this.headhunting = const {},
    this.kernelIds = const {},
    this.aheadIds = const {},
    this.recruitOnlyIds = const {},
    this.festivalIds = const {},
    this.collaborationIds = const {},
    this.freePulls = const [],
    this.tickets = const [],
    this.aheadFreePulls = const [],
    this.income,
  });

  /// The region's banners and, after them, the ones only another region has
  /// had; each part newest first.
  final List<GachaPool> pools;

  /// Rarity (3 to 6) to the operators the regular banners give, newest
  /// first: neither limited nor from recruitment alone. Kernel operators are
  /// among them; see [poolOf].
  final Map<int, List<String>> headhunting;

  final Set<String> kernelIds;

  /// Operators another region's regular banners give and this region has not
  /// released, newest first.
  final Set<String> aheadIds;

  /// Operators only public recruitment gives.
  final Set<String> recruitOnlyIds;

  /// The operators of the LIMITED banners, unreleased ones included.
  final Set<String> festivalIds;

  /// The operators of the collaborations' banners, unreleased ones included.
  final Set<String> collaborationIds;

  final List<GachaFreePulls> freePulls;
  final List<GachaTicket> tickets;

  /// The free pulls of the unreleased banners among [pools], with the dates
  /// of the region that had them.
  final List<GachaFreePulls> aheadFreePulls;

  /// Null in a pack written before it was added.
  final GachaIncome? income;

  late final Map<String, GachaPool> _byId = {
    for (final pool in pools) pool.id: pool,
  };

  /// Every operator only limited or collaboration banners give.
  late final Set<String> limitedIds = {...festivalIds, ...collaborationIds};

  GachaPool? pool(String id) => _byId[id];

  /// The operators of [rarity] a banner draws from. The kernel split counts
  /// for six and five stars only: without its kernel operators the standard
  /// side would have two four-stars and no three-star. That the lower
  /// rarities are on both sides is this app's reading.
  List<String> poolOf(int rarity, {required bool kernel}) {
    final all = headhunting[rarity] ?? const <String>[];
    if (rarity < 5) {
      return all;
    }
    return [
      for (final id in all)
        if (kernelIds.contains(id) == kernel) id,
    ];
  }

  factory GachaData.fromJson(Map<String, Object?> json) {
    final headhunting = json['headhunting'];
    return GachaData(
      pools: _list(json['pools'], GachaPool.fromJson),
      headhunting: {
        if (headhunting is Map)
          for (final MapEntry(:key, :value) in headhunting.entries)
            int.parse(key as String): _strings(value),
      },
      kernelIds: _strings(json['kernel']).toSet(),
      aheadIds: _strings(json['ahead']).toSet(),
      recruitOnlyIds: _strings(json['recruitOnly']).toSet(),
      festivalIds: _strings(json['festival']).toSet(),
      collaborationIds: _strings(json['collaboration']).toSet(),
      freePulls: _list(json['freePulls'], GachaFreePulls.fromJson),
      tickets: _list(json['tickets'], GachaTicket.fromJson),
      aheadFreePulls: _list(json['aheadFreePulls'], GachaFreePulls.fromJson),
      income:
          json['income'] == null ? null : GachaIncome.fromJson(json['income']),
    );
  }

  Map<String, Object?> toJson() => {
        'pools': [for (final pool in pools) pool.toJson()],
        'headhunting': {
          for (final MapEntry(:key, :value) in headhunting.entries)
            '$key': value,
        },
        'kernel': kernelIds.toList(),
        if (aheadIds.isNotEmpty) 'ahead': aheadIds.toList(),
        'recruitOnly': recruitOnlyIds.toList(),
        'festival': festivalIds.toList(),
        'collaboration': collaborationIds.toList(),
        'freePulls': [for (final entry in freePulls) entry.toJson()],
        'tickets': [for (final ticket in tickets) ticket.toJson()],
        if (aheadFreePulls.isNotEmpty)
          'aheadFreePulls': [
            for (final entry in aheadFreePulls) entry.toJson(),
          ],
        if (income != null) 'income': income!.toJson(),
      };
}

int _int(Object? value) => value is num ? value.toInt() : 0;

List<String> _strings(Object? value) =>
    value is List ? List.unmodifiable(value.cast<String>()) : const [];

List<T> _list<T>(Object? value, T Function(Object? json) read) =>
    value is List ? [for (final entry in value) read(entry)] : const [];
