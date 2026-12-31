import 'dart:math' as math;

/// The data of the `autochess` pack (Stronghold Protocol), one shard each:
/// the list of seasons ([indexShard]) and one per season id. Exactly one of
/// the two parts is set.
final class AutochessData {
  const AutochessData({this.index, this.season});

  /// The shard with [index].
  static const indexShard = 'index';

  final AutochessIndex? index;
  final AutochessSeason? season;

  factory AutochessData.fromJson(Map<String, Object?> json) {
    final index = json['index'];
    final season = json['season'];
    return AutochessData(
      index: index is Map ? AutochessIndex.fromJson(_map(index)) : null,
      season: season is Map ? AutochessSeason.fromJson(_map(season)) : null,
    );
  }

  Map<String, Object?> toJson() => {
        if (index != null) 'index': index!.toJson(),
        if (season != null) 'season': season!.toJson(),
      };
}

/// The seasons a region's players can read about.
final class AutochessIndex {
  const AutochessIndex({this.seasons = const [], this.foes = const {}});

  /// Newest first, those of a region ahead included.
  final List<AutochessSeasonInfo> seasons;

  /// What each season is fought against, by its id: for the page of an enemy,
  /// which would otherwise need every season. Empty in packs from before
  /// build revision 3.
  final Map<String, AutochessFoes> foes;

  factory AutochessIndex.fromJson(Map<String, Object?> json) => AutochessIndex(
        seasons: _list(json['seasons'], AutochessSeasonInfo.fromJson),
        foes: {
          for (final MapEntry(:key, :value) in _map(json['foes']).entries)
            if (value is Map) key: AutochessFoes.fromJson(_map(value)),
        },
      );

  Map<String, Object?> toJson() => {
        'seasons': [for (final season in seasons) season.toJson()],
        if (foes.isNotEmpty)
          'foes': {
            for (final MapEntry(:key, :value) in foes.entries)
              key: value.toJson(),
          },
      };
}

/// The enemies a season names and the level files of its rounds, which name
/// the others.
final class AutochessFoes {
  const AutochessFoes({this.enemyIds = const [], this.levelIds = const []});

  /// Those of [season], each once.
  factory AutochessFoes.of(AutochessSeason season) => AutochessFoes(
        enemyIds: {
          for (final enemies in season.enemies.values)
            for (final enemy in enemies) ...[
              enemy.enemyId,
              ...enemy.escortIds,
              ...enemy.eliteEscortIds,
            ],
          for (final boss in season.bosses) ...[boss.enemyId, boss.handbookId],
        }.toList()
          ..sort(),
        levelIds: {
          for (final mode in season.modes)
            for (final round in mode.rounds)
              for (final battle in round.battles) battle.levelId.toLowerCase(),
        }.toList()
          ..sort(),
      );

  final List<String> enemyIds;

  /// Lower case, as `levelIndexKey` gives them.
  final List<String> levelIds;

  factory AutochessFoes.fromJson(Map<String, Object?> json) => AutochessFoes(
        enemyIds: _strings(json['enemies']),
        levelIds: _strings(json['levels']),
      );

  Map<String, Object?> toJson() => {
        if (enemyIds.isNotEmpty) 'enemies': enemyIds,
        if (levelIds.isNotEmpty) 'levels': levelIds,
      };
}

final class AutochessSeasonInfo {
  const AutochessSeasonInfo({
    required this.id,
    required this.name,
    required this.startTime,
    this.endTime,
    this.unreleasedSource,
  });

  /// `act2autochess`; also the name of the season's shard.
  final String id;

  /// As the game writes it. Two seasons can have the same: show a season
  /// with `autochessSeasonLabel`.
  final String name;

  /// Epoch seconds, in the region the season comes from.
  final int startTime;

  /// Epoch seconds; null for a season that stays.
  final int? endTime;

  /// The region the season was copied from because this one does not have it
  /// yet, by its code (`cn`); null for a season of its own.
  final String? unreleasedSource;

  /// Whether the season is open at [epochSeconds] where it comes from.
  bool isRunningAt(int epochSeconds) {
    final endTime = this.endTime;
    return epochSeconds >= startTime &&
        (endTime == null || epochSeconds <= endTime);
  }

  factory AutochessSeasonInfo.fromJson(Map<String, Object?> json) =>
      AutochessSeasonInfo(
        id: _string(json['id']),
        name: _string(json['name']),
        startTime: _int(json['start']),
        endTime: _optInt(json['end']),
        unreleasedSource: _optString(json['source']),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'start': startTime,
        if (endTime != null) 'end': endTime,
        if (unreleasedSource != null) 'source': unreleasedSource,
      };
}

/// Everything of one season.
final class AutochessSeason {
  const AutochessSeason({
    required this.info,
    required this.rules,
    this.modes = const [],
    this.pieces = const [],
    this.bonds = const [],
    this.items = const [],
    this.bands = const [],
    this.choices = const [],
    this.bosses = const [],
    this.enemies = const {},
    this.enemyTypes = const [],
    this.standIns = const [],
    this.stages = const [],
    this.rewards = const [],
    this.rewardsRenew = false,
    this.shop = const [],
    this.shopPrizes = const [],
    this.tokenId,
    this.tokenName = '',
    this.pointName = '',
    this.tips = const [],
  });

  final AutochessSeasonInfo info;
  final AutochessRules rules;

  /// In the game's order.
  final List<AutochessMode> modes;

  /// Those the season offers, by tier; hidden ones are left out.
  final List<AutochessPiece> pieces;

  /// In the game's order ([AutochessBond.order]).
  final List<AutochessBond> bonds;
  final List<AutochessItem> items;
  final List<AutochessBand> bands;
  final List<AutochessChoice> choices;
  final List<AutochessBoss> bosses;

  /// The special enemies by [AutochessEnemyType.id].
  final Map<String, List<AutochessEnemy>> enemies;
  final List<AutochessEnemyType> enemyTypes;

  /// The enemies the level files put where others may come.
  final List<AutochessStandIn> standIns;
  final List<AutochessStage> stages;

  /// In the order they are reached.
  final List<AutochessReward> rewards;

  /// Whether the track of [rewards] starts over while the season runs
  /// (`periodicalRewards`). No table says after how long.
  final bool rewardsRenew;

  /// The season's shop; empty where the tables have none.
  final List<AutochessShopGood> shop;

  /// What the shop gives on top for the sum spent in it
  /// ([AutochessReward.points]); empty where the tables have none.
  final List<AutochessReward> shopPrizes;

  /// What [shop] is paid in, and in the seasons without one what [rewards]
  /// count: its item id and its name.
  final String? tokenId;
  final String tokenName;

  /// What [AutochessReward.points] of [rewards] count, in the game's words;
  /// empty where no table names it.
  final String pointName;

  /// The game's own hints about the rules, from its loading screens.
  final List<String> tips;

  factory AutochessSeason.fromJson(Map<String, Object?> json) {
    final enemies = json['enemies'];
    return AutochessSeason(
      info: AutochessSeasonInfo.fromJson(_map(json['info'])),
      rules: AutochessRules.fromJson(_map(json['rules'])),
      modes: _list(json['modes'], AutochessMode.fromJson),
      pieces: _list(json['pieces'], AutochessPiece.fromJson),
      bonds: _list(json['bonds'], AutochessBond.fromJson),
      items: _list(json['items'], AutochessItem.fromJson),
      bands: _list(json['bands'], AutochessBand.fromJson),
      choices: _list(json['choices'], AutochessChoice.fromJson),
      bosses: _list(json['bosses'], AutochessBoss.fromJson),
      enemies: {
        if (enemies is Map)
          for (final MapEntry(:key, :value) in enemies.entries)
            '$key': _list(value, AutochessEnemy.fromJson),
      },
      enemyTypes: _list(json['enemyTypes'], AutochessEnemyType.fromJson),
      standIns: _list(json['standIns'], AutochessStandIn.fromJson),
      stages: _list(json['stages'], AutochessStage.fromJson),
      rewards: _list(json['rewards'], AutochessReward.fromJson),
      rewardsRenew: json['rewardsRenew'] == true,
      shop: _list(json['shop'], AutochessShopGood.fromJson),
      shopPrizes: _list(json['shopPrizes'], AutochessReward.fromJson),
      tokenId: _optString(json['token']),
      tokenName: _string(json['tokenName']),
      pointName: _string(json['pointName']),
      tips: _strings(json['tips']),
    );
  }

  Map<String, Object?> toJson() => {
        'info': info.toJson(),
        'rules': rules.toJson(),
        if (modes.isNotEmpty) 'modes': [for (final e in modes) e.toJson()],
        if (pieces.isNotEmpty) 'pieces': [for (final e in pieces) e.toJson()],
        if (bonds.isNotEmpty) 'bonds': [for (final e in bonds) e.toJson()],
        if (items.isNotEmpty) 'items': [for (final e in items) e.toJson()],
        if (bands.isNotEmpty) 'bands': [for (final e in bands) e.toJson()],
        if (choices.isNotEmpty)
          'choices': [for (final e in choices) e.toJson()],
        if (bosses.isNotEmpty) 'bosses': [for (final e in bosses) e.toJson()],
        if (enemies.isNotEmpty)
          'enemies': {
            for (final MapEntry(:key, :value) in enemies.entries)
              key: [for (final e in value) e.toJson()],
          },
        if (enemyTypes.isNotEmpty)
          'enemyTypes': [for (final e in enemyTypes) e.toJson()],
        if (standIns.isNotEmpty)
          'standIns': [for (final e in standIns) e.toJson()],
        if (stages.isNotEmpty) 'stages': [for (final e in stages) e.toJson()],
        if (rewards.isNotEmpty)
          'rewards': [for (final e in rewards) e.toJson()],
        if (rewardsRenew) 'rewardsRenew': true,
        if (shop.isNotEmpty) 'shop': [for (final e in shop) e.toJson()],
        if (shopPrizes.isNotEmpty)
          'shopPrizes': [for (final e in shopPrizes) e.toJson()],
        if (tokenId != null) 'token': tokenId,
        if (tokenName.isNotEmpty) 'tokenName': tokenName,
        if (pointName.isNotEmpty) 'pointName': pointName,
        if (tips.isNotEmpty) 'tips': tips,
      };
}

/// The numbers that hold for the whole season.
final class AutochessRules {
  const AutochessRules({
    required this.maxDeck,
    required this.maxBoard,
    required this.storeSize,
    required this.refreshPrice,
    this.maxEquipment,
    this.diyLimits = const {},
    this.piecePrices = const {},
  });

  /// The places on the bench beside the board (`maxDeckChessCnt`). The table
  /// calls the bench the deck: the pieces on the board do not count here.
  final int maxDeck;

  /// Pieces on the board at once (`maxBattleChessCnt`).
  final int maxBoard;

  /// Items the store keeps (`storeCntMax`).
  final int storeSize;

  /// What new goods in the shop cost (`shopRefreshPrice`).
  final int refreshPrice;

  /// The places for equipment that no piece wears (`maxDeckEquipmentChessCnt`);
  /// null where the season sets no limit.
  final int? maxEquipment;

  /// Tier to how many own-choice pieces of it a run can have; empty where
  /// the season sets no limit.
  final Map<int, int> diyLimits;

  /// Tier to what an operator of it costs in the shop of a run.
  final Map<int, int> piecePrices;

  factory AutochessRules.fromJson(Map<String, Object?> json) => AutochessRules(
        maxDeck: _int(json['deck']),
        maxBoard: _int(json['board']),
        storeSize: _int(json['store']),
        refreshPrice: _int(json['refresh']),
        maxEquipment: _optInt(json['equipment']),
        diyLimits: _intsByTier(json['diy']),
        piecePrices: _intsByTier(json['prices']),
      );

  Map<String, Object?> toJson() => {
        'deck': maxDeck,
        'board': maxBoard,
        'store': storeSize,
        'refresh': refreshPrice,
        if (maxEquipment != null) 'equipment': maxEquipment,
        if (diyLimits.isNotEmpty)
          'diy': diyLimits.map((tier, count) => MapEntry('$tier', count)),
        if (piecePrices.isNotEmpty)
          'prices': piecePrices.map((tier, price) => MapEntry('$tier', price)),
      };
}

/// How a mode is played. [other] for a value this version does not know; the
/// name and texts of the mode say what it is.
enum AutochessModeType { local, single, multi, other }

/// A mode's difficulty (`modeDifficulty`); [other] as for
/// [AutochessModeType].
enum AutochessDifficulty { training, funny, fast, normal, hard, abyss, other }

final class AutochessMode {
  const AutochessMode({
    required this.id,
    required this.name,
    this.code = '',
    this.description = '',
    this.effects = const [],
    this.type = AutochessModeType.other,
    this.difficulty = AutochessDifficulty.other,
    this.difficultyText = '',
    this.factor,
    this.bondIds = const [],
    this.inactiveEnemyIds = const [],
    this.rounds = const [],
    this.shopLevels = const [],
    this.unlockText = '',
  });

  /// `mode_single_funny`.
  final String id;
  final String name;

  /// `AC-1`.
  final String code;
  final String description;

  /// What is different in the mode, one line each. Empty for every mode of
  /// act3, whose tables have no such lines.
  final List<String> effects;
  final AutochessModeType type;
  final AutochessDifficulty difficulty;

  /// The game's own mark for how hard the mode is (`difficultyDesc`: `+12`);
  /// empty where the season has none.
  final String difficultyText;

  /// The table's `factor` (1 to 1.5); null where the season has none. No
  /// table says what it multiplies: do not call it the enemies' strength.
  final double? factor;

  /// The bonds that exist in it.
  final List<String> bondIds;

  /// The special enemies that never come in it, by [AutochessEnemy.enemyId];
  /// all others of [AutochessSeason.enemies] can.
  final List<String> inactiveEnemyIds;

  /// In order; how many there are differs between modes.
  final List<AutochessRound> rounds;
  final List<AutochessShopLevel> shopLevels;

  /// What it takes to play it, in the game's words; empty for one that is
  /// open from the start.
  final String unlockText;

  factory AutochessMode.fromJson(Map<String, Object?> json) => AutochessMode(
        id: _string(json['id']),
        name: _string(json['name']),
        code: _string(json['code']),
        description: _string(json['desc']),
        effects: _strings(json['effects']),
        type: _enum(
          AutochessModeType.values,
          json['type'],
          AutochessModeType.other,
        ),
        difficulty: _enum(
          AutochessDifficulty.values,
          json['difficulty'],
          AutochessDifficulty.other,
        ),
        difficultyText: _string(json['difficultyText']),
        factor: _optDouble(json['factor']),
        bondIds: _strings(json['bonds']),
        inactiveEnemyIds: _strings(json['inactiveEnemies']),
        rounds: _list(json['rounds'], AutochessRound.fromJson),
        shopLevels: _list(json['shopLevels'], AutochessShopLevel.fromJson),
        unlockText: _string(json['unlock']),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        if (code.isNotEmpty) 'code': code,
        if (description.isNotEmpty) 'desc': description,
        if (effects.isNotEmpty) 'effects': effects,
        'type': type.name,
        'difficulty': difficulty.name,
        if (difficultyText.isNotEmpty) 'difficultyText': difficultyText,
        if (factor != null) 'factor': factor,
        if (bondIds.isNotEmpty) 'bonds': bondIds,
        if (inactiveEnemyIds.isNotEmpty) 'inactiveEnemies': inactiveEnemyIds,
        if (rounds.isNotEmpty) 'rounds': [for (final e in rounds) e.toJson()],
        if (shopLevels.isNotEmpty)
          'shopLevels': [for (final e in shopLevels) e.toJson()],
        if (unlockText.isNotEmpty) 'unlock': unlockText,
      };
}

final class AutochessRound {
  const AutochessRound({required this.number, this.battles = const []});

  /// Counted from 1.
  final int number;

  /// More than one: the game draws one of them (the bosses).
  final List<AutochessBattle> battles;

  factory AutochessRound.fromJson(Map<String, Object?> json) => AutochessRound(
        number: _int(json['number']),
        battles: _list(json['battles'], AutochessBattle.fromJson),
      );

  Map<String, Object?> toJson() => {
        'number': number,
        'battles': [for (final e in battles) e.toJson()],
      };
}

final class AutochessBattle {
  const AutochessBattle({required this.levelId, this.bossId});

  /// The level file with the round's enemies. The files of
  /// [AutochessSeason.stages] have the map and no enemies.
  final String levelId;

  /// [AutochessBoss.id], in a boss round.
  final String? bossId;

  factory AutochessBattle.fromJson(Map<String, Object?> json) =>
      AutochessBattle(
        levelId: _string(json['level']),
        bossId: _optString(json['boss']),
      );

  Map<String, Object?> toJson() => {
        'level': levelId,
        if (bossId != null) 'boss': bossId,
      };
}

/// A level of the shop during a run.
final class AutochessShopLevel {
  const AutochessShopLevel({
    required this.level,
    required this.upgradePrice,
    required this.pieceCount,
    required this.itemCount,
  });

  final int level;

  /// What the next level costs at first; 0 at the last one, where the tables
  /// have a filler (99 or 11) that the pack leaves out.
  final int upgradePrice;

  /// How many pieces and items it offers at once.
  final int pieceCount;
  final int itemCount;

  factory AutochessShopLevel.fromJson(Map<String, Object?> json) =>
      AutochessShopLevel(
        level: _int(json['level']),
        upgradePrice: _int(json['price']),
        pieceCount: _int(json['pieces']),
        itemCount: _int(json['items']),
      );

  Map<String, Object?> toJson() => {
        'level': level,
        'price': upgradePrice,
        'pieces': pieceCount,
        'items': itemCount,
      };
}

/// What a piece is made from: an operator with given values ([preset]), one
/// with the player's own ([normal]), or a free slot for an operator of the
/// player's choice ([diy]).
enum AutochessPieceKind { preset, normal, diy, other }

final class AutochessPiece {
  const AutochessPiece({
    required this.id,
    required this.goldenId,
    required this.kind,
    required this.tier,
    required this.name,
    required this.normal,
    required this.golden,
    this.charId,
    this.tmplId,
    this.moduleId,
    this.backupCharId,
    this.skillIndex = 0,
    this.bondIds = const [],
    this.upgradeCount = 0,
    this.profession,
    this.backupName = '',
  });

  /// `chess_char_1_01_a`: the id of the normal form, which stands for the
  /// piece everywhere else ([AutochessBond.pieceIds]).
  final String id;
  final String goldenId;
  final AutochessPieceKind kind;

  /// 1 to 6.
  final int tier;

  /// The operator; null for a [AutochessPieceKind.diy] slot.
  final String? charId;

  /// The form of the operator (Amiya's), when it is not [charId] itself.
  final String? tmplId;
  final String? moduleId;

  /// Who stands in for a player without [charId]; null when nobody else
  /// does.
  final String? backupCharId;

  /// The operator's name; empty for a [AutochessPieceKind.diy] slot.
  final String name;

  /// Which skill it uses, counted from 0.
  final int skillIndex;
  final AutochessPieceForm normal;
  final AutochessPieceForm golden;
  final List<String> bondIds;

  /// How many normal ones make a golden one.
  final int upgradeCount;

  /// The class, by the app's name for it (`Vanguard`); null for a
  /// [AutochessPieceKind.diy] slot.
  final String? profession;

  /// The name of [backupCharId].
  final String backupName;

  factory AutochessPiece.fromJson(Map<String, Object?> json) => AutochessPiece(
        id: _string(json['id']),
        goldenId: _string(json['goldenId']),
        kind: _enum(
          AutochessPieceKind.values,
          json['kind'],
          AutochessPieceKind.other,
        ),
        tier: _int(json['tier']),
        charId: _optString(json['char']),
        tmplId: _optString(json['tmpl']),
        moduleId: _optString(json['module']),
        backupCharId: _optString(json['backup']),
        name: _string(json['name']),
        skillIndex: _int(json['skill']),
        normal: AutochessPieceForm.fromJson(_map(json['normal'])),
        golden: AutochessPieceForm.fromJson(_map(json['golden'])),
        bondIds: _strings(json['bonds']),
        upgradeCount: _int(json['upgradeCount']),
        profession: _optString(json['class']),
        backupName: _string(json['backupName']),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'goldenId': goldenId,
        'kind': kind.name,
        'tier': tier,
        if (charId != null) 'char': charId,
        if (tmplId != null) 'tmpl': tmplId,
        if (moduleId != null) 'module': moduleId,
        if (backupCharId != null) 'backup': backupCharId,
        if (name.isNotEmpty) 'name': name,
        if (skillIndex != 0) 'skill': skillIndex,
        'normal': normal.toJson(),
        'golden': golden.toJson(),
        if (bondIds.isNotEmpty) 'bonds': bondIds,
        if (upgradeCount != 0) 'upgradeCount': upgradeCount,
        if (profession != null) 'class': profession,
        if (backupName.isNotEmpty) 'backupName': backupName,
      };
}

/// A piece as it is normal or golden.
final class AutochessPieceForm {
  const AutochessPieceForm({
    this.elite = 0,
    this.level = 1,
    this.skillLevel = 1,
    this.moduleLevel = 0,
    this.traits = const [],
    this.equipSlots,
  });

  final int elite;
  final int level;

  /// 1 to 7, then 8 to 10 for the masteries.
  final int skillLevel;

  /// The stage of [AutochessPiece.moduleId], 0 without one. For a
  /// [AutochessPieceKind.diy] slot the stage the table gives to whatever
  /// module the player's operator has.
  final int moduleLevel;
  final List<AutochessTrait> traits;

  /// How much equipment it wears; null where the tables do not say.
  final int? equipSlots;

  factory AutochessPieceForm.fromJson(Map<String, Object?> json) =>
      AutochessPieceForm(
        elite: _int(json['elite']),
        level: _int(json['level']),
        skillLevel: _int(json['skill']),
        moduleLevel: _int(json['module']),
        traits: _list(json['traits'], AutochessTrait.fromJson),
        equipSlots: _optInt(json['slots']),
      );

  Map<String, Object?> toJson() => {
        if (elite != 0) 'elite': elite,
        'level': level,
        'skill': skillLevel,
        if (moduleLevel != 0) 'module': moduleLevel,
        if (traits.isNotEmpty) 'traits': [for (final e in traits) e.toJson()],
        if (equipSlots != null) 'slots': equipSlots,
      };
}

/// What a piece does in this mode beside its own skills (`garrison`).
final class AutochessTrait {
  const AutochessTrait({
    required this.text,
    this.triggerKind = '',
    this.triggerText = '',
  });

  final String text;

  /// When it happens: the table's own name (`SERVER_GAIN`) and the game's
  /// words for it.
  final String triggerKind;
  final String triggerText;

  factory AutochessTrait.fromJson(Map<String, Object?> json) => AutochessTrait(
        text: _string(json['text']),
        triggerKind: _string(json['trigger']),
        triggerText: _string(json['when']),
      );

  Map<String, Object?> toJson() => {
        'text': text,
        if (triggerKind.isNotEmpty) 'trigger': triggerKind,
        if (triggerText.isNotEmpty) 'when': triggerText,
      };
}

enum AutochessBondKind { core, regular }

/// Which pieces a bond counts: those on the board, those of the whole deck,
/// or every piece of the board whether it belongs to the bond or not.
enum AutochessBondScope { board, boardAndDeck, boardAllPieces }

/// When a bond is on: from `counts[0]` pieces ([atLeast]); from `counts[0]`
/// on and off again from `counts[1]` ([below]); from `counts[0]` golden
/// pieces ([goldenAtLeast]). [other]: only the text says it.
enum AutochessBondRule { atLeast, below, goldenAtLeast, other }

final class AutochessBond {
  const AutochessBond({
    required this.id,
    required this.name,
    required this.kind,
    required this.counts,
    this.scope = AutochessBondScope.board,
    this.rule = AutochessBondRule.atLeast,
    this.phases,
    required this.text,
    this.values = const [],
    this.pieceIds = const [],
    this.maxInactive = -1,
    this.order = 0,
  });

  /// `yanShip`.
  final String id;
  final String name;
  final AutochessBondKind kind;

  /// The numbers of [rule].
  final List<int> counts;
  final AutochessBondScope scope;
  final AutochessBondRule rule;

  /// The steps of the bond, the first of which can be [counts] itself. Null
  /// when only [text] names them, which does not mean that there are none.
  final AutochessPhases? phases;

  /// What the bond does, with a placeholder (`{0:0%}`) for each of
  /// [values]; [textAt] fills them in.
  final String text;
  final List<AutochessTextValue> values;

  /// The pieces that belong to it, by [AutochessPiece.id].
  final List<String> pieceIds;

  /// The table's `maxInactiveBondCount`; -1 where it sets nothing.
  final int maxInactive;
  final int order;

  /// [text] with its numbers at [stacks] stacks.
  String textAt(int stacks) => text.replaceAllMapped(_placeholder, (match) {
        final index = int.parse(match[1]!);
        return index < values.length ? values[index].textAt(stacks) : match[0]!;
      });

  static final _placeholder = RegExp(r'\{(\d+)(?::[^{}]*)?\}');

  factory AutochessBond.fromJson(Map<String, Object?> json) {
    final phases = json['phases'];
    return AutochessBond(
      id: _string(json['id']),
      name: _string(json['name']),
      kind: _enum(
        AutochessBondKind.values,
        json['kind'],
        AutochessBondKind.regular,
      ),
      counts: _ints(json['counts']),
      scope: _enum(
        AutochessBondScope.values,
        json['scope'],
        AutochessBondScope.board,
      ),
      rule: _enum(
        AutochessBondRule.values,
        json['rule'],
        AutochessBondRule.other,
      ),
      phases: phases is Map ? AutochessPhases.fromJson(_map(phases)) : null,
      text: _string(json['text']),
      values: _list(json['values'], AutochessTextValue.fromJson),
      pieceIds: _strings(json['pieces']),
      maxInactive: _optInt(json['maxInactive']) ?? -1,
      order: _int(json['order']),
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'kind': kind.name,
        'counts': counts,
        'scope': scope.name,
        'rule': rule.name,
        if (phases != null) 'phases': phases!.toJson(),
        'text': text,
        if (values.isNotEmpty) 'values': [for (final e in values) e.toJson()],
        if (pieceIds.isNotEmpty) 'pieces': pieceIds,
        if (maxInactive != -1) 'maxInactive': maxInactive,
        if (order != 0) 'order': order,
      };
}

/// What the steps of a bond count: different operators on the board, or its
/// stacks.
enum AutochessPhaseKind { people, stacks, other }

/// The steps of a bond.
final class AutochessPhases {
  const AutochessPhases({required this.kind, required this.counts});

  final AutochessPhaseKind kind;

  /// Rising; never 0, which is no step.
  final List<int> counts;

  factory AutochessPhases.fromJson(Map<String, Object?> json) =>
      AutochessPhases(
        kind: _enum(
          AutochessPhaseKind.values,
          json['kind'],
          AutochessPhaseKind.other,
        ),
        counts: _ints(json['counts']),
      );

  Map<String, Object?> toJson() => {'kind': kind.name, 'counts': counts};
}

/// A number in the text of a bond that grows with its stacks.
final class AutochessTextValue {
  const AutochessTextValue({
    required this.base,
    this.perStack = 0,
    this.max,
    this.percent = false,
    this.decimals = 0,
  });

  final double base;
  final double perStack;

  /// Where it stops growing; null when nothing stops it.
  final double? max;

  /// Shown as a percentage: 0.23 is `23%`.
  final bool percent;
  final int decimals;

  double at(int stacks) {
    final value = base + perStack * stacks;
    final max = this.max;
    if (max == null) {
      return value;
    }
    return perStack < 0 ? math.max(value, max) : math.min(value, max);
  }

  /// [at] the way the game writes it.
  String textAt(int stacks) {
    final value = at(stacks) * (percent ? 100 : 1);
    // 0.285 * 100 is 28.499999999999996 and has to round like 28.5.
    final clean = double.parse(value.toStringAsPrecision(12));
    return '${clean.toStringAsFixed(decimals)}${percent ? '%' : ''}';
  }

  factory AutochessTextValue.fromJson(Map<String, Object?> json) =>
      AutochessTextValue(
        base: _double(json['base']),
        perStack: _double(json['perStack']),
        max: switch (json['max']) {
          final num max => max.toDouble(),
          _ => null,
        },
        percent: json['percent'] == true,
        decimals: _int(json['decimals']),
      );

  Map<String, Object?> toJson() => {
        'base': base,
        if (perStack != 0) 'perStack': perStack,
        if (max != null) 'max': max,
        if (percent) 'percent': true,
        if (decimals != 0) 'decimals': decimals,
      };
}

/// What an operator wears ([equipment]), or what is used up at once
/// ([magic]).
enum AutochessItemKind { equipment, magic, other }

final class AutochessItem {
  const AutochessItem({
    required this.id,
    required this.name,
    required this.text,
    required this.goldenText,
    required this.kind,
    required this.tier,
    this.price,
    this.inShop = true,
    this.usedUp = false,
    this.givesBond = false,
    this.damaztiBondId,
    this.fuseWithId,
    this.fuseResultId,
  });

  /// The id of the normal form.
  final String id;
  final String name;
  final String text;

  /// Empty for one that cannot be upgraded.
  final String goldenText;
  final AutochessItemKind kind;
  final int tier;
  final int? price;

  /// False for one the shop never offers.
  final bool inShop;

  /// Whether this equipment is destroyed when it is put on, or with the next
  /// round, so that nobody keeps wearing it.
  final bool usedUp;

  /// The table's `canGiveBond`, true for one item: Damazti Isomorph, which
  /// gives its wearer the [damaztiBondId] of the other equipment.
  final bool givesBond;

  /// The bond this item stands for ([AutochessBond.id]). The wearer has it
  /// only together with the item that [givesBond], never from this item
  /// alone.
  final String? damaztiBondId;

  /// The other half and the result where two items fuse.
  final String? fuseWithId;
  final String? fuseResultId;

  factory AutochessItem.fromJson(Map<String, Object?> json) => AutochessItem(
        id: _string(json['id']),
        name: _string(json['name']),
        text: _string(json['text']),
        goldenText: _string(json['goldenText']),
        kind: _enum(
          AutochessItemKind.values,
          json['kind'],
          AutochessItemKind.other,
        ),
        tier: _int(json['tier']),
        price: _optInt(json['price']),
        inShop: json['inShop'] != false,
        usedUp: json['usedUp'] == true,
        givesBond: json['givesBond'] == true,
        damaztiBondId: _optString(json['damaztiBond']),
        fuseWithId: _optString(json['fuseWith']),
        fuseResultId: _optString(json['fuseResult']),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'text': text,
        'goldenText': goldenText,
        'kind': kind.name,
        'tier': tier,
        if (price != null) 'price': price,
        if (!inShop) 'inShop': false,
        if (usedUp) 'usedUp': true,
        if (givesBond) 'givesBond': true,
        if (damaztiBondId != null) 'damaztiBond': damaztiBondId,
        if (fuseWithId != null) 'fuseWith': fuseWithId,
        if (fuseResultId != null) 'fuseResult': fuseResultId,
      };
}

/// What an enemy of a level file stands for ([AutochessStandIn]).
enum AutochessStandInKind { normal, elite, special }

/// An enemy the level files of the rounds put where one of the special
/// enemies or its escorts may come (`templateEnemy...`).
final class AutochessStandIn {
  const AutochessStandIn({
    required this.enemyId,
    required this.kind,
    this.air = false,
  });

  final String enemyId;
  final AutochessStandInKind kind;

  /// Whether the enemies that come there fly.
  final bool air;

  factory AutochessStandIn.fromJson(Map<String, Object?> json) =>
      AutochessStandIn(
        enemyId: _string(json['id']),
        kind: _enum(
          AutochessStandInKind.values,
          json['kind'],
          AutochessStandInKind.normal,
        ),
        air: json['air'] == true,
      );

  Map<String, Object?> toJson() => {
        'id': enemyId,
        'kind': kind.name,
        if (air) 'air': true,
      };
}

/// A strategy: the one a player picks for a run.
final class AutochessBand {
  const AutochessBand({
    required this.id,
    required this.name,
    required this.text,
    required this.totalHp,
    this.modeIds = const [],
    this.relatedBondIds = const [],
    this.skills = const [],
  });

  final String id;
  final String name;
  final String text;

  /// The life points it starts with.
  final int totalHp;

  /// The modes it can be picked in, whichever way the season's table says
  /// it (the kinds of mode, or the modes left out).
  final List<String> modeIds;

  /// The bonds it is about; empty for most.
  final List<String> relatedBondIds;

  /// Empty where the season has none. More than one: the stages of one skill
  /// in the order they replace each other; the texts say when.
  final List<AutochessBandSkill> skills;

  factory AutochessBand.fromJson(Map<String, Object?> json) => AutochessBand(
        id: _string(json['id']),
        name: _string(json['name']),
        text: _string(json['text']),
        totalHp: _int(json['hp']),
        modeIds: _strings(json['modes']),
        relatedBondIds: _strings(json['bonds']),
        skills: _list(json['skills'], AutochessBandSkill.fromJson),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'text': text,
        'hp': totalHp,
        if (modeIds.isNotEmpty) 'modes': modeIds,
        if (relatedBondIds.isNotEmpty) 'bonds': relatedBondIds,
        if (skills.isNotEmpty) 'skills': [for (final e in skills) e.toJson()],
      };
}

final class AutochessBandSkill {
  const AutochessBandSkill({
    required this.text,
    required this.kind,
    this.cost = 0,
    this.uses = 0,
    this.limit = '',
  });

  final String text;

  /// The table's `skillType`: `ACTIVE`, `PASSIVE`, or `NONE` for one that is
  /// still locked.
  final String kind;
  final int cost;

  /// The table's `skillAvailCount`, which means nothing without [limit]. 0:
  /// the table sets no number, also for some that can be used again and again.
  final int uses;

  /// What [uses] counts, the table's `skillAvailType`: uses in a round
  /// (`ROUND_RESET`), in the whole run (`ALL_LIMIT`), or the rounds until the
  /// next one (`COOLDOWN`). Empty where it says nothing (`DEFAULT`).
  final String limit;

  factory AutochessBandSkill.fromJson(Map<String, Object?> json) =>
      AutochessBandSkill(
        text: _string(json['text']),
        kind: _string(json['kind']),
        cost: _int(json['cost']),
        uses: _int(json['uses']),
        limit: _string(json['limit']),
      );

  Map<String, Object?> toJson() => {
        'text': text,
        'kind': kind,
        if (cost != 0) 'cost': cost,
        if (uses != 0) 'uses': uses,
        if (limit.isNotEmpty) 'limit': limit,
      };
}

/// A choice the game offers between rounds.
final class AutochessChoice {
  const AutochessChoice({
    required this.name,
    required this.type,
    required this.text,
  });

  final String name;

  /// The table's `choiceType` (`EQUIP_FREE`, `BOUNTY_HUNT`, ...).
  final String type;
  final String text;

  factory AutochessChoice.fromJson(Map<String, Object?> json) =>
      AutochessChoice(
        name: _string(json['name']),
        type: _string(json['type']),
        text: _string(json['text']),
      );

  Map<String, Object?> toJson() => {'name': name, 'type': type, 'text': text};
}

final class AutochessBoss {
  const AutochessBoss({
    required this.id,
    required this.enemyId,
    required this.handbookId,
    this.hpByMode = const {},
    this.hidden = false,
  });

  /// `boss_1`; see [AutochessBattle.bossId].
  final String id;

  /// The enemy the level spawns.
  final String enemyId;

  /// The enemy its page is under; not [enemyId] for a few.
  final String handbookId;

  /// [AutochessMode.id] to the HP it has there. A mode without a number is
  /// not in it.
  final Map<String, num> hpByMode;

  /// Whether the game keeps it from the player until it comes.
  final bool hidden;

  factory AutochessBoss.fromJson(Map<String, Object?> json) => AutochessBoss(
        id: _string(json['id']),
        enemyId: _string(json['enemy']),
        handbookId: _string(json['handbook']),
        hpByMode: {
          for (final MapEntry(:key, :value) in _map(json['hp']).entries)
            if (value is num) key: value,
        },
        hidden: json['hidden'] == true,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'enemy': enemyId,
        'handbook': handbookId,
        if (hpByMode.isNotEmpty) 'hp': hpByMode,
        if (hidden) 'hidden': true,
      };
}

/// A special enemy that joins the enemies of the rounds.
final class AutochessEnemy {
  const AutochessEnemy({
    required this.enemyId,
    this.firstHalf = false,
    this.escortIds = const [],
    this.eliteEscortIds = const [],
  });

  final String enemyId;

  /// Whether it comes in the first half of a run, not in the second.
  final bool firstHalf;

  /// The enemies that come with it, and those that do as elites.
  final List<String> escortIds;
  final List<String> eliteEscortIds;

  factory AutochessEnemy.fromJson(Map<String, Object?> json) => AutochessEnemy(
        enemyId: _string(json['enemy']),
        firstHalf: json['firstHalf'] == true,
        escortIds: _strings(json['escorts']),
        eliteEscortIds: _strings(json['eliteEscorts']),
      );

  Map<String, Object?> toJson() => {
        'enemy': enemyId,
        if (firstHalf) 'firstHalf': true,
        if (escortIds.isNotEmpty) 'escorts': escortIds,
        if (eliteEscortIds.isNotEmpty) 'eliteEscorts': eliteEscortIds,
      };
}

final class AutochessEnemyType {
  const AutochessEnemyType({
    required this.id,
    required this.name,
    this.description = '',
  });

  /// `FLY`; the key of [AutochessSeason.enemies].
  final String id;
  final String name;
  final String description;

  factory AutochessEnemyType.fromJson(Map<String, Object?> json) =>
      AutochessEnemyType(
        id: _string(json['id']),
        name: _string(json['name']),
        description: _string(json['desc']),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        if (description.isNotEmpty) 'desc': description,
      };
}

/// A map of the season.
final class AutochessStage {
  const AutochessStage({
    required this.id,
    required this.levelId,
    this.modeIds = const [],
  });

  /// `act2autochess_m01`. No table has a name for it.
  final String id;

  /// The level file with the map; its one enemy is a placeholder.
  final String levelId;
  final List<String> modeIds;

  factory AutochessStage.fromJson(Map<String, Object?> json) => AutochessStage(
        id: _string(json['id']),
        levelId: _string(json['level']),
        modeIds: _strings(json['modes']),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'level': levelId,
        if (modeIds.isNotEmpty) 'modes': modeIds,
      };
}

/// What reaching a number of points gives.
final class AutochessReward {
  const AutochessReward({
    required this.points,
    this.level,
    required this.itemId,
    this.itemType = '',
    this.name,
    required this.count,
  });

  /// The sum it takes from the start of the track, also where the table has
  /// the cost of each step alone (`periodicalPointCost`).
  final int points;

  /// Which step of the reward track it is, where the season counts them.
  final int? level;
  final String itemId;

  /// `MATERIAL`, `GOLD`, `CHAR_SKIN`, ...
  final String itemType;

  /// The table's own name for something that is no item of the region; null
  /// for an item, and for what no table names.
  final String? name;
  final int count;

  factory AutochessReward.fromJson(Map<String, Object?> json) =>
      AutochessReward(
        points: _int(json['points']),
        level: _optInt(json['level']),
        itemId: _string(json['item']),
        itemType: _string(json['type']),
        name: _optString(json['name']),
        count: _int(json['count']),
      );

  Map<String, Object?> toJson() => {
        'points': points,
        if (level != null) 'level': level,
        'item': itemId,
        if (itemType.isNotEmpty) 'type': itemType,
        if (name != null) 'name': name,
        'count': count,
      };
}

/// A good of the season's shop.
final class AutochessShopGood {
  const AutochessShopGood({
    required this.itemId,
    this.itemType = '',
    this.name,
    required this.count,
    required this.price,
    this.stock,
  });

  final String itemId;

  /// As [AutochessReward.itemType].
  final String itemType;

  /// As [AutochessReward.name].
  final String? name;

  /// How many one purchase gives.
  final int count;
  final int price;

  /// How often it can be bought; null without a limit.
  final int? stock;

  factory AutochessShopGood.fromJson(Map<String, Object?> json) =>
      AutochessShopGood(
        itemId: _string(json['item']),
        itemType: _string(json['type']),
        name: _optString(json['name']),
        count: _int(json['count']),
        price: _int(json['price']),
        stock: _optInt(json['stock']),
      );

  Map<String, Object?> toJson() => {
        'item': itemId,
        if (itemType.isNotEmpty) 'type': itemType,
        if (name != null) 'name': name,
        'count': count,
        'price': price,
        if (stock != null) 'stock': stock,
      };
}

// The pack may be older or newer than the app: a field it lacks or writes
// otherwise reads as its default instead of failing the page.

String _string(Object? value) => value is String ? value : '';

String? _optString(Object? value) => value is String ? value : null;

int _int(Object? value) => value is num ? value.toInt() : 0;

int? _optInt(Object? value) => value is num ? value.toInt() : null;

double? _optDouble(Object? value) => value is num ? value.toDouble() : null;

double _double(Object? value) => value is num ? value.toDouble() : 0;

List<String> _strings(Object? value) => value is List
    ? [
        for (final entry in value)
          if (entry is String) entry,
      ]
    : const [];

List<int> _ints(Object? value) => value is List
    ? [
        for (final entry in value)
          if (entry is num) entry.toInt(),
      ]
    : const [];

Map<int, int> _intsByTier(Object? value) => {
      for (final MapEntry(:key, :value) in _map(value).entries)
        if (int.tryParse(key) case final tier?) tier: _int(value),
    };

Map<String, Object?> _map(Object? value) =>
    value is Map ? Map<String, Object?>.from(value) : const {};

List<T> _list<T>(
  Object? value,
  T Function(Map<String, Object?> json) convert,
) =>
    value is List
        ? [
            for (final entry in value)
              if (entry is Map) convert(_map(entry)),
          ]
        : const [];

T _enum<T extends Enum>(List<T> values, Object? name, T fallback) =>
    values.firstWhere((value) => value.name == name, orElse: () => fallback);
