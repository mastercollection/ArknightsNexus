/// The data of the `crisis` pack: the seasons of the Holographic Combat
/// Matrix, their stages with the contracts, and their medals.
///
/// Texts keep the game's markup (`<@recalrune.nag>`) and the `{max_hp:0%}`
/// placeholders, which [HologramContract.values] fills. Times are epoch
/// seconds.
library;

final class CrisisData {
  const CrisisData({this.seasons = const []});

  /// Newest first.
  final List<HologramSeason> seasons;

  /// The stage [stageId] with its season; null for an id no season has.
  (HologramSeason, HologramStage)? find(String stageId) {
    for (final season in seasons) {
      for (final stage in season.stages) {
        if (stage.id == stageId) {
          return (season, stage);
        }
      }
    }
    return null;
  }

  factory CrisisData.fromJson(Map<String, Object?> json) =>
      CrisisData(seasons: _list(json['seasons'], HologramSeason.fromJson));

  Map<String, Object?> toJson() => {
        'seasons': [for (final season in seasons) season.toJson()],
      };
}

final class HologramSeason {
  const HologramSeason({
    required this.id,
    required this.number,
    required this.start,
    this.source,
    this.unreleased = false,
    this.stages = const [],
    this.medals = const [],
  });

  final String id;
  final int number;

  /// When it began in the region of [source], or in the pack's own one.
  final int start;

  /// The region whose table the season comes from while the pack's own has
  /// none: the contracts are in that region's language.
  final String? source;

  /// The pack's region does not know the season at all. With [source] and
  /// without this, its medal table has the season's medals.
  final bool unreleased;

  final List<HologramStage> stages;

  /// The season's medal first, then two per stage.
  final List<HologramMedal> medals;

  /// The medals of [stageId], the lower score first.
  List<HologramMedal> medalsOf(String stageId) => [
        for (final medal in medals)
          if (medal.stageId == stageId) medal,
      ];

  factory HologramSeason.fromJson(Object? json) {
    final map = json! as Map<String, Object?>;
    return HologramSeason(
      id: map['id']! as String,
      number: map['n']! as int,
      start: map['start'] as int? ?? 0,
      source: map['source'] as String?,
      unreleased: map['unreleased'] == true,
      stages: _list(map['stages'], HologramStage.fromJson),
      medals: _list(map['medals'], HologramMedal.fromJson),
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'n': number,
        if (start != 0) 'start': start,
        if (source != null) 'source': source,
        if (unreleased) 'unreleased': true,
        'stages': [for (final stage in stages) stage.toJson()],
        if (medals.isNotEmpty) 'medals': [for (final m in medals) m.toJson()],
      };
}

final class HologramMedal {
  const HologramMedal({
    required this.id,
    required this.name,
    this.obtain = '',
    this.description = '',
    this.stageId,
    this.score,
    this.needs = const [],
  });

  final String id;
  final String name;

  /// The game's words on how to get it; empty for the season's medal, which
  /// comes with the medals of the higher score.
  final String obtain;
  final String description;

  /// The stage and the score it asks for; null for the season's medal.
  final String? stageId;
  final int? score;

  /// The medals that have to be there first.
  final List<String> needs;

  factory HologramMedal.fromJson(Object? json) {
    final map = json! as Map<String, Object?>;
    return HologramMedal(
      id: map['id']! as String,
      name: map['name']! as String,
      obtain: map['obtain'] as String? ?? '',
      description: map['desc'] as String? ?? '',
      stageId: map['stage'] as String?,
      score: map['score'] as int?,
      needs: _strings(map['needs']),
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        if (obtain.isNotEmpty) 'obtain': obtain,
        if (description.isNotEmpty) 'desc': description,
        if (stageId != null) 'stage': stageId,
        if (score != null) 'score': score,
        if (needs.isNotEmpty) 'needs': needs,
      };
}

final class HologramStage {
  const HologramStage({
    required this.id,
    required this.levelId,
    required this.code,
    required this.title,
    this.seriesName = '',
    this.sourceZone = '',
    this.description = '',
    this.medalScores = const [],
    this.contracts = const [],
  });

  final String id;

  /// Upstream level id (`Obt/Recalrune/level_recalrune_01-01`).
  final String levelId;

  /// The code of the stage it is modelled on (`7-18`).
  final String code;

  /// In the region's language when its medal table names the stage.
  final String title;

  /// What the game calls its set of contracts.
  final String seriesName;

  /// The episode or stage group of the stage it is modelled on, for a region
  /// whose stage list lacks that stage.
  final String sourceZone;
  final String description;

  /// The scores that give a medal, ascending.
  final List<int> medalScores;

  /// In the game's order.
  final List<HologramContract> contracts;

  HologramContract? contract(String id) =>
      contracts.where((contract) => contract.id == id).firstOrNull;

  factory HologramStage.fromJson(Object? json) {
    final map = json! as Map<String, Object?>;
    return HologramStage(
      id: map['id']! as String,
      levelId: map['level']! as String,
      code: map['code'] as String? ?? '',
      title: map['title'] as String? ?? '',
      seriesName: map['series'] as String? ?? '',
      sourceZone: map['zone'] as String? ?? '',
      description: map['desc'] as String? ?? '',
      medalScores: _list(map['scores'], (score) => score! as int),
      contracts: _list(map['contracts'], HologramContract.fromJson),
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'level': levelId,
        'code': code,
        'title': title,
        if (seriesName.isNotEmpty) 'series': seriesName,
        if (sourceZone.isNotEmpty) 'zone': sourceZone,
        if (description.isNotEmpty) 'desc': description,
        if (medalScores.isNotEmpty) 'scores': medalScores,
        'contracts': [for (final contract in contracts) contract.toJson()],
      };
}

final class HologramContract {
  const HologramContract({
    required this.id,
    required this.score,
    this.essential = false,
    this.group,
    this.description = '',
    this.values = const {},
    this.effects = const [],
  });

  final String id;
  final int score;

  /// Must be on; one of its [group] when it has one.
  final bool essential;

  /// At most one contract of a group is on.
  final String? group;

  final String description;

  /// The numbers the placeholders of [description] stand for.
  final Map<String, double> values;
  final List<HologramEffect> effects;

  factory HologramContract.fromJson(Object? json) {
    final map = json! as Map<String, Object?>;
    return HologramContract(
      id: map['id']! as String,
      score: map['score'] as int? ?? 0,
      essential: map['essential'] == true,
      group: map['group'] as String?,
      description: map['desc'] as String? ?? '',
      values: _numbers(map['values']),
      effects: _list(map['effects'], HologramEffect.fromJson),
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        if (score != 0) 'score': score,
        if (essential) 'essential': true,
        if (group != null) 'group': group,
        if (description.isNotEmpty) 'desc': description,
        if (values.isNotEmpty) 'values': values,
        if (effects.isNotEmpty)
          'effects': [for (final e in effects) e.toJson()],
      };
}

/// What an effect of a contract does, as far as the app reads it.
enum HologramEffectKind {
  /// Adds a part to an enemy attribute: 0.5 is +50 %.
  enemyPart,

  /// Multiplies an enemy attribute.
  enemyFactor,

  /// Adds to an enemy attribute.
  enemyAdd,

  /// Another enemy spawns in the place of [HologramEffect.from].
  enemyReplace,

  /// Switches hidden groups of the level on or off.
  groupsOn,
  groupsOff,

  /// The life points the stage has.
  lifePoints,

  /// Adds to how many units can be deployed at once.
  deployLimit,

  /// The operators a squad may have.
  squadLimit,

  /// Multiplies the time a deployment point takes.
  costInterval,

  /// Adds to, or multiplies, the deployment cost.
  costAdd,
  costFactor,

  /// Adds to (seconds), or multiplies, the redeployment time.
  redeployAdd,
  redeployFactor,

  /// Operators that cannot be used.
  exclude,

  /// Tiles nothing can be placed on.
  forbidTiles,

  /// What only the contract's text says.
  other;

  static HologramEffectKind parse(Object? name) =>
      values.where((kind) => kind.name == name).firstOrNull ?? other;

  /// Whether it changes numbers of [HologramEffect.stats].
  bool get changesEnemyStats =>
      this == enemyPart || this == enemyFactor || this == enemyAdd;
}

final class HologramEffect {
  const HologramEffect({
    required this.kind,
    this.stats = const {},
    this.value,
    this.enemies = const [],
    this.enemiesExcept = const [],
    this.levelTypes = const [],
    this.onEnemies = false,
    this.talents = const [],
    this.groups = const [],
    this.from,
    this.to,
    this.professions = const [],
    this.position,
    this.tiles = const [],
  });

  final HologramEffectKind kind;

  /// By the field of `EnemyStats` (`maxHp`, `rangeRadius`).
  final Map<String, double> stats;

  /// The one number of an effect on the player's side.
  final double? value;

  /// Which enemies it is for; every one when all three are empty.
  final List<String> enemies;
  final List<String> enemiesExcept;

  /// `NORMAL`, `ELITE`, `BOSS`.
  final List<String> levelTypes;

  /// Only for [HologramEffectKind.other]: whether it is about enemies.
  final bool onEnemies;

  /// The talent values it changes, when it names no enemy: it is for the
  /// enemies that have one of them.
  final List<String> talents;

  /// Hidden groups of the level.
  final List<String> groups;

  /// The enemy that is replaced, and the one that comes instead.
  final String? from;
  final String? to;

  /// The classes it is for, by the names the app uses (`Vanguard`); every
  /// one when empty.
  final List<String> professions;

  /// `MELEE` or `RANGED` when it is for one kind of tile only.
  final String? position;

  /// As `row,column`, the way the table counts them.
  final List<String> tiles;

  /// Whether it is for the enemy [enemyId] of rank [levelType].
  bool isFor(String enemyId, String levelType) =>
      (enemies.isEmpty || enemies.contains(enemyId)) &&
      !enemiesExcept.contains(enemyId) &&
      (levelTypes.isEmpty || levelTypes.contains(levelType));

  factory HologramEffect.fromJson(Object? json) {
    final map = json! as Map<String, Object?>;
    return HologramEffect(
      kind: HologramEffectKind.parse(map['kind']),
      stats: _numbers(map['stats']),
      value: (map['value'] as num?)?.toDouble(),
      enemies: _strings(map['enemies']),
      enemiesExcept: _strings(map['except']),
      levelTypes: _strings(map['levels']),
      onEnemies: map['onEnemies'] == true,
      talents: _strings(map['talents']),
      groups: _strings(map['groups']),
      from: map['from'] as String?,
      to: map['to'] as String?,
      professions: _strings(map['classes']),
      position: map['position'] as String?,
      tiles: _strings(map['tiles']),
    );
  }

  Map<String, Object?> toJson() => {
        'kind': kind.name,
        if (stats.isNotEmpty) 'stats': stats,
        if (value != null) 'value': value,
        if (enemies.isNotEmpty) 'enemies': enemies,
        if (enemiesExcept.isNotEmpty) 'except': enemiesExcept,
        if (levelTypes.isNotEmpty) 'levels': levelTypes,
        if (onEnemies) 'onEnemies': true,
        if (talents.isNotEmpty) 'talents': talents,
        if (groups.isNotEmpty) 'groups': groups,
        if (from != null) 'from': from,
        if (to != null) 'to': to,
        if (professions.isNotEmpty) 'classes': professions,
        if (position != null) 'position': position,
        if (tiles.isNotEmpty) 'tiles': tiles,
      };
}

List<T> _list<T>(Object? json, T Function(Object? entry) read) =>
    json is List ? [for (final entry in json) read(entry)] : const [];

List<String> _strings(Object? json) => _list(json, (entry) => entry! as String);

Map<String, double> _numbers(Object? json) => {
      if (json is Map)
        for (final MapEntry(:key, :value) in json.entries)
          if (value is num) '$key': value.toDouble(),
    };
