/// The data of the `tower` pack: the areas ("towers") of Stationary Security
/// Service, their cards, equipment and medals, and the seasons.
///
/// Texts keep the game's markup (`<color=#FF4200>`, `<@ba.vup>`); read them
/// with `parseRichMarkup(colors: true)`. Times are epoch seconds.
library;

/// The parts of [text] a floor's description is made of: the initial danger
/// level, which the tables give only inside a coloured first line
/// (`<color=#FF4200>초기 위험 등급: 3\n</color>`), and the rest. The level is
/// null, and the text whole, when there is no such line.
(int?, String) splitTowerDanger(String text) {
  final clean = towerText(text);
  final match = _dangerLine.firstMatch(clean);
  return match == null
      ? (null, clean)
      : (int.parse(match[1]!), clean.substring(match.end).trim());
}

final _dangerLine = RegExp(r'^<color=[^>]*>[^<]*?(\d+)\s*</color>');

/// [text] with real line breaks: the CN table writes them as `\n` inside its
/// strings, the others do not. More than one empty line is cut to one.
String towerText(String text) =>
    text.replaceAll(r'\n', '\n').replaceAll(_emptyLines, '\n\n').trim();

final _emptyLines = RegExp(r'\n{3,}');

/// An item and how many of it.
final class TowerReward {
  const TowerReward({required this.itemId, required this.count});

  final String itemId;
  final int count;

  factory TowerReward.fromJson(Object? json) {
    final list = json! as List;
    return TowerReward(itemId: list[0] as String, count: list[1] as int);
  }

  Object toJson() => [itemId, count];
}

/// What clearing a floor gives.
final class TowerDrop {
  const TowerDrop({required this.itemId, required this.min, required this.max});

  final String itemId;
  final int min;
  final int max;

  factory TowerDrop.fromJson(Object? json) {
    final list = json! as List;
    return TowerDrop(
      itemId: list[0] as String,
      min: list[1] as int,
      max: list[2] as int,
    );
  }

  Object toJson() => [itemId, min, max];
}

enum TowerFloorKind {
  normal,

  /// `HIGHLEVEL`: the third floor of every area.
  high,
  boss;

  static TowerFloorKind parse(Object? name) =>
      values.where((kind) => kind.name == name).firstOrNull ?? normal;
}

/// A floor in one of its two versions.
final class TowerStage {
  const TowerStage({
    required this.stageId,
    this.danger,
    this.description = '',
    this.drops = const [],
  });

  final String stageId;

  /// The initial danger level.
  final int? danger;
  final String description;
  final List<TowerDrop> drops;

  factory TowerStage.fromJson(Object? json) {
    final map = json! as Map<String, Object?>;
    return TowerStage(
      stageId: map['id']! as String,
      danger: map['danger'] as int?,
      description: map['desc'] as String? ?? '',
      drops: _list(map['drops'], TowerDrop.fromJson),
    );
  }

  Map<String, Object?> toJson() => {
        'id': stageId,
        if (danger != null) 'danger': danger,
        if (description.isNotEmpty) 'desc': description,
        if (drops.isNotEmpty) 'drops': [for (final e in drops) e.toJson()],
      };
}

final class TowerFloor {
  const TowerFloor({
    required this.number,
    required this.code,
    required this.name,
    this.kind = TowerFloorKind.normal,
    required this.normal,
    this.emergency,
  });

  /// From 1.
  final int number;
  final String code;
  final String name;
  final TowerFloorKind kind;
  final TowerStage normal;

  /// The floor under emergency supply conditions; a training ground has none.
  /// Its description is stored only when it is not that of [normal].
  final TowerStage? emergency;

  /// The floor's description in the version shown.
  String descriptionOf({required bool emergency}) {
    final own = emergency ? this.emergency?.description ?? '' : '';
    return own.isEmpty ? normal.description : own;
  }

  factory TowerFloor.fromJson(Object? json) {
    final map = json! as Map<String, Object?>;
    final emergency = map['emergency'];
    return TowerFloor(
      number: map['n']! as int,
      code: map['code']! as String,
      name: map['name']! as String,
      kind: TowerFloorKind.parse(map['kind']),
      normal: TowerStage.fromJson(map['normal']),
      emergency: emergency == null ? null : TowerStage.fromJson(emergency),
    );
  }

  Map<String, Object?> toJson() => {
        'n': number,
        'code': code,
        'name': name,
        if (kind != TowerFloorKind.normal) 'kind': kind.name,
        'normal': normal.toJson(),
        if (emergency case final emergency?) 'emergency': emergency.toJson(),
      };
}

/// The one-time reward for reaching floor [floor] in a single run.
final class TowerLadderStep {
  const TowerLadderStep({required this.floor, required this.rewards});

  final int floor;
  final List<TowerReward> rewards;

  factory TowerLadderStep.fromJson(Object? json) {
    final list = json! as List;
    return TowerLadderStep(
      floor: list[0] as int,
      rewards: _list(list[1], TowerReward.fromJson),
    );
  }

  Object toJson() => [
        floor,
        [for (final reward in rewards) reward.toJson()],
      ];
}

/// What a medal asks of a run.
enum TowerMedalKind {
  /// The area is completed.
  clear,

  /// The area is completed under emergency supply conditions.
  emergency,

  /// The table's `perfect` flag; the game only hints at it.
  perfect;

  static TowerMedalKind parse(Object? name) =>
      values.where((kind) => kind.name == name).firstOrNull ?? clear;
}

final class TowerMedal {
  const TowerMedal({
    required this.id,
    required this.name,
    this.kind = TowerMedalKind.clear,
    this.hidden = false,
    this.obtain = '',
    this.description = '',
  });

  final String id;
  final String name;
  final TowerMedalKind kind;
  final bool hidden;

  /// The game's words on how to get it.
  final String obtain;
  final String description;

  factory TowerMedal.fromJson(Object? json) {
    final map = json! as Map<String, Object?>;
    return TowerMedal(
      id: map['id']! as String,
      name: map['name']! as String,
      kind: TowerMedalKind.parse(map['kind']),
      hidden: map['hidden'] == true,
      obtain: map['obtain'] as String? ?? '',
      description: map['desc'] as String? ?? '',
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        if (kind != TowerMedalKind.clear) 'kind': kind.name,
        if (hidden) 'hidden': true,
        if (obtain.isNotEmpty) 'obtain': obtain,
        if (description.isNotEmpty) 'desc': description,
      };
}

final class Tower {
  const Tower({
    required this.id,
    required this.name,
    this.isTraining = false,
    this.client = '',
    this.description = '',
    this.dangerText = '',
    this.emergencyText = '',
    this.floors = const [],
    this.ladder = const [],
    this.bossId,
    this.bossName,
    this.cardId,
    this.curseCardIds = const [],
    this.medals = const [],
    this.unreleasedSource,
  });

  final String id;
  final String name;
  final bool isTraining;

  /// Who asked for the service.
  final String client;
  final String description;

  /// What the danger level does to the enemies.
  final String dangerText;

  /// What the emergency supply conditions add; empty without them.
  final String emergencyText;
  final List<TowerFloor> floors;
  final List<TowerLadderStep> ladder;

  final String? bossId;
  final String? bossName;

  /// The leader card of the area, in [TowerData.cards].
  final String? cardId;
  final List<String> curseCardIds;
  final List<TowerMedal> medals;

  /// The region whose tables this comes from while the pack's own region
  /// does not have the area; its texts are in that region's language.
  final String? unreleasedSource;

  bool get hasEmergency => floors.any((floor) => floor.emergency != null);

  factory Tower.fromJson(Object? json) {
    final map = json! as Map<String, Object?>;
    return Tower(
      id: map['id']! as String,
      name: map['name']! as String,
      isTraining: map['training'] == true,
      client: map['client'] as String? ?? '',
      description: map['desc'] as String? ?? '',
      dangerText: map['danger'] as String? ?? '',
      emergencyText: map['emergency'] as String? ?? '',
      floors: _list(map['floors'], TowerFloor.fromJson),
      ladder: _list(map['ladder'], TowerLadderStep.fromJson),
      bossId: map['boss'] as String?,
      bossName: map['bossName'] as String?,
      cardId: map['card'] as String?,
      curseCardIds: _strings(map['curses']),
      medals: _list(map['medals'], TowerMedal.fromJson),
      unreleasedSource: map['source'] as String?,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        if (isTraining) 'training': true,
        if (client.isNotEmpty) 'client': client,
        if (description.isNotEmpty) 'desc': description,
        if (dangerText.isNotEmpty) 'danger': dangerText,
        if (emergencyText.isNotEmpty) 'emergency': emergencyText,
        'floors': [for (final floor in floors) floor.toJson()],
        if (ladder.isNotEmpty) 'ladder': [for (final e in ladder) e.toJson()],
        if (bossId != null) 'boss': bossId,
        if (bossName != null) 'bossName': bossName,
        if (cardId != null) 'card': cardId,
        if (curseCardIds.isNotEmpty) 'curses': curseCardIds,
        if (medals.isNotEmpty) 'medals': [for (final e in medals) e.toJson()],
        if (unreleasedSource != null) 'source': unreleasedSource,
      };
}

/// An auxiliary module of a leader card, or a curse card: a name and what
/// it does.
final class TowerModule {
  const TowerModule({
    required this.id,
    required this.name,
    required this.description,
    this.unreleasedSource,
  });

  final String id;
  final String name;
  final String description;

  /// See [Tower.unreleasedSource]; set on curse cards only, a module goes
  /// with its card.
  final String? unreleasedSource;

  factory TowerModule.fromJson(Object? json) {
    final list = json! as List;
    return TowerModule(
      id: list[0] as String,
      name: list[1] as String,
      description: list[2] as String,
      unreleasedSource: list.length > 3 ? list[3] as String : null,
    );
  }

  Object toJson() => [
        id,
        name,
        description,
        if (unreleasedSource != null) unreleasedSource,
      ];
}

/// A leader card: of a season, or of one area.
final class TowerCard {
  const TowerCard({
    required this.id,
    required this.name,
    required this.description,
    this.towerId,
    this.modules = const [],
    this.unreleasedSource,
  });

  final String id;
  final String name;
  final String description;

  /// The area it belongs to; null for a season card.
  final String? towerId;
  final List<TowerModule> modules;

  /// See [Tower.unreleasedSource].
  final String? unreleasedSource;

  bool get isSeasonCard => towerId == null;

  factory TowerCard.fromJson(Object? json) {
    final map = json! as Map<String, Object?>;
    return TowerCard(
      id: map['id']! as String,
      name: map['name']! as String,
      description: map['desc'] as String? ?? '',
      towerId: map['tower'] as String?,
      modules: _list(map['modules'], TowerModule.fromJson),
      unreleasedSource: map['source'] as String?,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        if (description.isNotEmpty) 'desc': description,
        if (towerId != null) 'tower': towerId,
        if (modules.isNotEmpty)
          'modules': [for (final e in modules) e.toJson()],
        if (unreleasedSource != null) 'source': unreleasedSource,
      };
}

/// One of the two kinds of tactical equipment of a class.
final class TowerEquipment {
  const TowerEquipment({
    required this.profession,
    required this.type,
    required this.description,
    this.isDefault = false,
  });

  /// `Vanguard`, `Guard`, ... as `OperatorSummary.profession` has it.
  final String profession;

  /// `A` or `B`.
  final String type;
  final String description;

  /// Active until the player picks the other one.
  final bool isDefault;

  factory TowerEquipment.fromJson(Object? json) {
    final list = json! as List;
    return TowerEquipment(
      profession: list[0] as String,
      type: list[1] as String,
      description: list[2] as String,
      isDefault: list[3] as bool,
    );
  }

  Object toJson() => [profession, type, description, isDefault];
}

final class TowerMission {
  const TowerMission({required this.description, this.rewards = const []});

  final String description;
  final List<TowerReward> rewards;

  factory TowerMission.fromJson(Object? json) {
    final list = json! as List;
    return TowerMission(
      description: list[0] as String,
      rewards: _list(list[1], TowerReward.fromJson),
    );
  }

  Object toJson() => [
        description,
        [for (final reward in rewards) reward.toJson()],
      ];
}

/// Where a season is in time.
enum TowerSeasonPeriod { upcoming, running, ended }

final class TowerSeason {
  const TowerSeason({
    required this.id,
    required this.number,
    required this.name,
    required this.start,
    required this.end,
    this.towerIds = const [],
    this.returningTowerIds = const {},
    this.cardIds = const [],
    this.missions = const [],
    this.unreleasedSource,
  });

  final String id;
  final int number;
  final String name;

  /// Of the pack's region; of [unreleasedSource] when it is set.
  final int start;

  /// The last second.
  final int end;
  final List<String> towerIds;

  /// Those of [towerIds] an earlier season had already.
  final Set<String> returningTowerIds;

  /// The season's leader cards, in [TowerData.cards].
  final List<String> cardIds;
  final List<TowerMission> missions;

  /// See [Tower.unreleasedSource].
  final String? unreleasedSource;

  /// At [now] (epoch seconds). A season of another region has not come here,
  /// whatever its own dates say.
  TowerSeasonPeriod periodAt(int now) => unreleasedSource != null || now < start
      ? TowerSeasonPeriod.upcoming
      : now <= end
          ? TowerSeasonPeriod.running
          : TowerSeasonPeriod.ended;

  factory TowerSeason.fromJson(Object? json) {
    final map = json! as Map<String, Object?>;
    return TowerSeason(
      id: map['id']! as String,
      number: map['n']! as int,
      name: map['name']! as String,
      start: map['start']! as int,
      end: map['end']! as int,
      towerIds: _strings(map['towers']),
      returningTowerIds: _strings(map['returning']).toSet(),
      cardIds: _strings(map['cards']),
      missions: _list(map['missions'], TowerMission.fromJson),
      unreleasedSource: map['source'] as String?,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'n': number,
        'name': name,
        'start': start,
        'end': end,
        'towers': towerIds,
        if (returningTowerIds.isNotEmpty)
          'returning': returningTowerIds.toList(),
        'cards': cardIds,
        if (missions.isNotEmpty)
          'missions': [for (final e in missions) e.toJson()],
        if (unreleasedSource != null) 'source': unreleasedSource,
      };
}

/// Limits and texts of the whole mode.
final class TowerRules {
  const TowerRules({
    this.caps = const [],
    this.ladderText = '',
    this.moduleText = '',
  });

  /// The most of each token the floors give before the game resets the
  /// count. The tables do not say how often it does.
  final List<TowerReward> caps;

  /// The game's words for a [TowerLadderStep], with `{0}` for the floor.
  final String ladderText;

  /// When a run picks its auxiliary module, in the game's words.
  final String moduleText;

  factory TowerRules.fromJson(Object? json) {
    final map = json is Map<String, Object?> ? json : const <String, Object?>{};
    return TowerRules(
      caps: _list(map['caps'], TowerReward.fromJson),
      ladderText: map['ladder'] as String? ?? '',
      moduleText: map['module'] as String? ?? '',
    );
  }

  Map<String, Object?> toJson() => {
        'caps': [for (final cap in caps) cap.toJson()],
        'ladder': ladderText,
        'module': moduleText,
      };
}

/// Everything about the mode for one region.
final class TowerData {
  TowerData({
    this.towers = const [],
    this.cards = const [],
    this.curseCards = const [],
    this.equipment = const [],
    this.seasons = const [],
    this.retiredMedals = const {},
    this.rules = const TowerRules(),
  })  : _towers = {for (final tower in towers) tower.id: tower},
        _cards = {for (final card in cards) card.id: card},
        _curseCards = {for (final card in curseCards) card.id: card};

  /// In the game's order; the unreleased ones last.
  final List<Tower> towers;

  /// The leader cards of seasons and areas, in the game's order.
  final List<TowerCard> cards;
  final List<TowerModule> curseCards;

  /// Both kinds of every class, in the game's order.
  final List<TowerEquipment> equipment;

  /// Oldest first; the unreleased ones last.
  final List<TowerSeason> seasons;

  /// The medals of the areas the table no longer has, by area id.
  final Map<String, List<TowerMedal>> retiredMedals;
  final TowerRules rules;

  final Map<String, Tower> _towers;
  final Map<String, TowerCard> _cards;
  final Map<String, TowerModule> _curseCards;

  Tower? tower(String? id) => _towers[id];
  TowerCard? card(String? id) => _cards[id];
  TowerModule? curseCard(String? id) => _curseCards[id];

  /// The season running at [now] (epoch seconds) in the pack's region.
  TowerSeason? runningSeason(int now) => seasons
      .where((season) => season.periodAt(now) == TowerSeasonPeriod.running)
      .firstOrNull;

  Iterable<TowerSeason> seasonsOf(String towerId) =>
      seasons.where((season) => season.towerIds.contains(towerId));

  /// Whether [zoneId] is an area this mode had and the table dropped: its
  /// stages are still in the stage table. Areas are numbered in order, so
  /// one after the first the table has is newer than this pack instead.
  bool isRetired(String zoneId) {
    if (!isTowerArea(zoneId)) {
      return false;
    }
    final first = towers
        .where((tower) => !tower.isTraining && tower.unreleasedSource == null)
        .firstOrNull;
    return first != null && zoneId.compareTo(first.id) < 0;
  }

  factory TowerData.fromJson(Map<String, Object?> json) {
    final retired = json['retiredMedals'];
    return TowerData(
      towers: _list(json['towers'], Tower.fromJson),
      cards: _list(json['cards'], TowerCard.fromJson),
      curseCards: _list(json['curseCards'], TowerModule.fromJson),
      equipment: _list(json['equipment'], TowerEquipment.fromJson),
      seasons: _list(json['seasons'], TowerSeason.fromJson),
      retiredMedals: {
        if (retired is Map<String, Object?>)
          for (final MapEntry(:key, :value) in retired.entries)
            key: _list(value, TowerMedal.fromJson),
      },
      rules: TowerRules.fromJson(json['rules']),
    );
  }

  Map<String, Object?> toJson() => {
        'towers': [for (final tower in towers) tower.toJson()],
        'cards': [for (final card in cards) card.toJson()],
        'curseCards': [for (final card in curseCards) card.toJson()],
        'equipment': [for (final entry in equipment) entry.toJson()],
        'seasons': [for (final season in seasons) season.toJson()],
        'retiredMedals': {
          for (final MapEntry(:key, :value) in retiredMedals.entries)
            key: [for (final medal in value) medal.toJson()],
        },
        'rules': rules.toJson(),
      };
}

final _areaId = RegExp(r'^tower_n_\d+$');

/// Whether [zoneId] is the zone, and so the id, of an area that is not a
/// training ground (`tower_n_09`).
bool isTowerArea(String zoneId) => _areaId.hasMatch(zoneId);

List<T> _list<T>(Object? json, T Function(Object? json) convert) =>
    json is List ? [for (final entry in json) convert(entry)] : const [];

List<String> _strings(Object? json) =>
    json is List ? json.cast<String>() : const [];
