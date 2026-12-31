import 'dart:math' as math;

import '../domain/region_reference.dart';
import '../domain/stage.dart';

/// The effects an enemy can be immune to, in the order of the enemy table's
/// `*Immune` attributes: the nine the codex always lists.
const enemyStatuses = [
  'stun',
  'silence',
  'sleep',
  'frozen',
  'levitate',
  'disarmedCombat',
  'feared',
  'palsy',
  'attract',
];

/// The six groups of choices the codex filters by.
enum EnemyFacet { rank, race, attack, motion, damage, immunity }

/// The stats the archive grades with a letter, each with the name the grade
/// table (`levelInfoList`) gives it.
enum EnemyStat {
  hp('maxHP'),
  atk('attack'),
  def('def'),
  res('magicRes'),
  moveSpeed('moveSpeed'),

  /// Seconds between attacks: the one stat where less is stronger.
  attackInterval('attackSpeed', lowerIsStronger: true);

  const EnemyStat(this.gradeKey, {this.lowerIsStronger = false});

  final String gradeKey;
  final bool lowerIsStronger;

  /// Null for the attack interval of an enemy that never attacks.
  double? of(EnemyStats stats) => switch (this) {
        hp => stats.maxHp.toDouble(),
        atk => stats.atk.toDouble(),
        def => stats.def.toDouble(),
        res => stats.magicResistance,
        moveSpeed => stats.moveSpeed,
        attackInterval => enemyAttackInterval(stats),
      };
}

/// What the list is ordered by. Stats are those of the base level.
enum EnemySort {
  archive,
  code,
  name,
  hp,
  atk,
  def,
  res,
  moveSpeed,
  weight;

  /// Whether the first choice of this order starts with the highest value.
  bool get startsDescending => switch (this) {
        archive || code || name => false,
        _ => true,
      };
}

/// The text and choices that narrow the list. Inside a facet any chosen
/// value is enough; across facets (and the text) all must hold.
class EnemyFilters {
  const EnemyFilters({
    this.query = '',
    this.facets = const {},
    this.reinforcedOnly = false,
    this.aheadOnly = false,
  });

  final String query;
  final Map<EnemyFacet, Set<String>> facets;

  /// Only enemies with a level above the base one.
  final bool reinforcedOnly;

  /// Only the enemies of the regions ahead ([EnemyAhead]): the region's own
  /// archive then has none to show.
  final bool aheadOnly;

  Set<String> of(EnemyFacet facet) => facets[facet] ?? const {};

  /// Facets with a choice, plus the two switches; the text is not counted
  /// (the search field shows it).
  int get activeCount =>
      facets.values.where((values) => values.isNotEmpty).length +
      (reinforcedOnly ? 1 : 0) +
      (aheadOnly ? 1 : 0);

  bool get isEmpty => query.trim().isEmpty && activeCount == 0;

  EnemyFilters withQuery(String query) => EnemyFilters(
        query: query,
        facets: facets,
        reinforcedOnly: reinforcedOnly,
        aheadOnly: aheadOnly,
      );

  EnemyFilters withFacet(EnemyFacet facet, Set<String> values) => EnemyFilters(
        query: query,
        facets: {
          for (final entry in facets.entries)
            if (entry.key != facet) entry.key: entry.value,
          if (values.isNotEmpty) facet: Set.unmodifiable(values),
        },
        reinforcedOnly: reinforcedOnly,
        aheadOnly: aheadOnly,
      );

  EnemyFilters withReinforcedOnly(bool value) => EnemyFilters(
        query: query,
        facets: facets,
        reinforcedOnly: value,
        aheadOnly: aheadOnly,
      );

  EnemyFilters withAheadOnly(bool value) => EnemyFilters(
        query: query,
        facets: facets,
        reinforcedOnly: reinforcedOnly,
        aheadOnly: value,
      );

  /// The same text with no facet chosen.
  EnemyFilters cleared() => EnemyFilters(query: query);

  @override
  bool operator ==(Object other) =>
      other is EnemyFilters &&
      other.query == query &&
      other.reinforcedOnly == reinforcedOnly &&
      other.aheadOnly == aheadOnly &&
      other.facets.length == facets.length &&
      facets.entries.every((entry) {
        final theirs = other.facets[entry.key];
        return theirs != null &&
            theirs.length == entry.value.length &&
            theirs.containsAll(entry.value);
      });

  @override
  int get hashCode => Object.hash(
        query,
        reinforcedOnly,
        aheadOnly,
        Object.hashAllUnordered([
          for (final entry in facets.entries)
            Object.hash(entry.key, Object.hashAllUnordered(entry.value)),
        ]),
      );
}

/// The region's enemy archive: its entries in the archive's order, the text
/// and facet search over them, and where a stat stands among them.
///
/// Built once per snapshot; every lookup afterwards is a scan of at most a
/// few thousand prepared rows.
class EnemyCodex {
  EnemyCodex._({
    required this.entries,
    required Map<String, EnemyEntry> byId,
    required this.races,
    required List<EnemyGradeRow> grades,
    required _Rows rows,
    required Map<EnemyStat, List<double>> sorted,
  })  : _byId = byId,
        _grades = grades,
        _rows = rows,
        _sorted = sorted;

  /// [enemies] are all the enemies of a snapshot; the archive lists those
  /// with a place in it (`sortId`) that it does not hide.
  factory EnemyCodex.build(
    List<EnemyEntry> enemies,
    RegionReference reference,
  ) {
    final entries = [
      for (final enemy in enemies)
        if (isArchiveEnemy(enemy)) enemy,
    ]..sort((a, b) => a.sortId.compareTo(b.sortId));
    final sorted = <EnemyStat, List<double>>{};
    for (final stat in EnemyStat.values) {
      sorted[stat] = [
        for (final entry in entries)
          if (entry.levels[0] case final base?)
            if (stat.of(base) case final value?) value,
      ]..sort();
    }
    return EnemyCodex._(
      entries: List.unmodifiable(entries),
      byId: {for (final enemy in enemies) enemy.enemyId: enemy},
      races: reference.races,
      grades: reference.enemyGrades,
      rows: _Rows(entries),
      sorted: sorted,
    );
  }

  /// The archive's enemies, in its order.
  final List<EnemyEntry> entries;

  /// Race names by race id, in the game's order.
  final Map<String, String> races;

  final Map<String, EnemyEntry> _byId;
  final List<EnemyGradeRow> _grades;
  final _Rows _rows;
  final Map<EnemyStat, List<double>> _sorted;

  /// Any enemy of the region, in the archive or not (a stage may use one
  /// the archive hides).
  EnemyEntry? operator [](String enemyId) => _byId[enemyId];

  /// The name of a race; its id when the region has no name for it.
  String raceName(String raceId) => races[raceId] ?? raceId;

  /// The enemies the archive shows together with [entry] and that it lists
  /// itself, in the entry's order.
  List<EnemyEntry> linked(EnemyEntry entry) => [
        for (final id in entry.linkEnemies)
          if (_byId[id] case final other? when isArchiveEnemy(other)) other,
      ];

  /// The entries [filters] keeps, ordered by [sort].
  List<EnemyEntry> search(
    EnemyFilters filters, {
    EnemySort sort = EnemySort.archive,
    bool descending = false,
  }) =>
      filters.aheadOnly
          ? const []
          : _rows.search(filters, sort: sort, descending: descending);

  /// The values of [facet] the archive has, in the order the filter shows
  /// them: the game's order for races, fixed orders for the rest.
  List<String> options(EnemyFacet facet) {
    final present = <String>{
      for (final row in _rows.all) ...row.values[facet.index],
    };
    final order = switch (facet) {
      EnemyFacet.rank => const ['NORMAL', 'ELITE', 'BOSS'],
      EnemyFacet.race => races.keys.toList(),
      EnemyFacet.attack => const ['MELEE', 'RANGED', 'ALL', 'NONE'],
      EnemyFacet.motion => const ['WALK', 'FLY'],
      EnemyFacet.damage => const ['PHYSIC', 'MAGIC', 'HEAL', 'NO_DAMAGE'],
      EnemyFacet.immunity => enemyStatuses,
    };
    return [
      for (final value in order)
        if (present.contains(value)) value,
      // A value the fixed orders do not know yet still gets a chip.
      for (final value in present)
        if (!order.contains(value)) value,
    ];
  }

  /// How many entries each value of [facet] would give with the rest of
  /// [filters] as it is: the number a chip shows.
  Map<String, int> counts(EnemyFilters filters, EnemyFacet facet) =>
      filters.aheadOnly ? const {} : _rows.counts(filters, facet);

  /// The share (0 to 1) of the archive's enemies that [value] beats at
  /// [stat], by their base stats: a higher value, or a shorter attack
  /// interval. Enemies that never attack are left out of the interval's
  /// count.
  double shareBeaten(EnemyStat stat, double value) {
    final values = _sorted[stat] ?? const [];
    if (values.isEmpty) {
      return 0;
    }
    final beaten = stat.lowerIsStronger
        ? values.length - _upperBound(values, value)
        : _lowerBound(values, value);
    return beaten / values.length;
  }

  /// The archive's letter for [value] at [stat] (`S+`, `B`, ...); null when
  /// the region has no grade table or no bracket holds the value.
  ///
  /// A bracket holds its lower bound and not its upper one: the lowest
  /// brackets start at 0, which only that reading places.
  String? grade(EnemyStat stat, double value) {
    for (final row in _grades) {
      final range = row.ranges[stat.gradeKey];
      if (range == null) {
        continue;
      }
      if (value >= range.min && (range.max < 0 || value < range.max)) {
        return row.grade;
      }
    }
    return null;
  }
}

/// The enemies the regions ahead already have, next to the archive of the
/// region that lacks them. They are never among its entries, its counts or
/// what its stats are compared with.
class EnemyAhead {
  EnemyAhead._(this.entries, this._byId, this._sources, this._rows);

  /// [enemies] with the region each comes from, in the order of the regions.
  /// One that [codex] knows by now is left out.
  factory EnemyAhead.build(
    EnemyCodex codex,
    List<(String source, EnemyEntry enemy)> enemies,
  ) {
    final byId = <String, EnemyEntry>{};
    final sources = <String, String>{};
    final order = <String, int>{};
    for (final (source, enemy) in enemies) {
      if (codex[enemy.enemyId] != null || byId.containsKey(enemy.enemyId)) {
        continue;
      }
      byId[enemy.enemyId] = enemy;
      sources[enemy.enemyId] = source;
      order[source] ??= order.length;
    }
    final entries = [
      for (final enemy in byId.values)
        if (isArchiveEnemy(enemy)) enemy,
    ]..sort((a, b) {
        // The places in two archives do not compare.
        final bySource =
            order[sources[a.enemyId]]!.compareTo(order[sources[b.enemyId]]!);
        return bySource != 0 ? bySource : a.sortId.compareTo(b.sortId);
      });
    return EnemyAhead._(
      List.unmodifiable(entries),
      byId,
      sources,
      _Rows(entries),
    );
  }

  /// For a region nobody is ahead of, and while unreleased content is off.
  static final none =
      EnemyAhead._(const [], const {}, const {}, _Rows(const []));

  /// Those the archive of their region lists, in its order.
  final List<EnemyEntry> entries;

  final Map<String, EnemyEntry> _byId;
  final Map<String, String> _sources;
  final _Rows _rows;

  /// Any of them, in an archive or not: a stage of a region ahead can have
  /// one the archive hides.
  EnemyEntry? operator [](String enemyId) => _byId[enemyId];

  /// The region code (`cn`) [enemyId] comes from; null for one of the
  /// region's own.
  String? sourceOf(String enemyId) => _sources[enemyId];

  /// The [entries] that [filters] keeps, ordered by [sort].
  List<EnemyEntry> search(
    EnemyFilters filters, {
    EnemySort sort = EnemySort.archive,
    bool descending = false,
  }) =>
      _rows.search(filters, sort: sort, descending: descending);

  /// See [EnemyCodex.counts].
  Map<String, int> counts(EnemyFilters filters, EnemyFacet facet) =>
      _rows.counts(filters, facet);

  /// The enemies its archive shows together with [entry] and lists itself.
  /// [codex] has those that the region has already.
  List<EnemyEntry> linked(EnemyEntry entry, EnemyCodex codex) => [
        for (final id in entry.linkEnemies)
          if (codex[id] ?? _byId[id] case final other?
              when isArchiveEnemy(other))
            other,
      ];
}

/// Archive entries prepared for searching.
class _Rows {
  _Rows(List<EnemyEntry> entries)
      : all = [
          for (final (order, entry) in entries.indexed) _Row.of(entry, order),
        ];

  final List<_Row> all;

  List<EnemyEntry> search(
    EnemyFilters filters, {
    EnemySort sort = EnemySort.archive,
    bool descending = false,
  }) {
    final tokens = _tokens(filters.query);
    final matches = [
      for (final row in all)
        if (_matches(row, filters, tokens)) row,
    ];
    if (sort != EnemySort.archive) {
      matches.sort((a, b) {
        final order = _compare(a, b, sort);
        // Equal values keep the archive's order in both directions.
        return order != 0
            ? (descending ? -order : order)
            : a.order.compareTo(b.order);
      });
    } else if (descending) {
      return [for (final row in matches.reversed) row.entry];
    }
    return [for (final row in matches) row.entry];
  }

  Map<String, int> counts(EnemyFilters filters, EnemyFacet facet) {
    final others = filters.withFacet(facet, const {});
    final tokens = _tokens(filters.query);
    final counts = <String, int>{};
    for (final row in all) {
      if (!_matches(row, others, tokens)) {
        continue;
      }
      for (final value in row.values[facet.index]) {
        counts[value] = (counts[value] ?? 0) + 1;
      }
    }
    return counts;
  }

  bool _matches(_Row row, EnemyFilters filters, List<String> tokens) {
    if (filters.reinforcedOnly && row.entry.levels.length < 2) {
      return false;
    }
    for (final MapEntry(key: facet, value: chosen) in filters.facets.entries) {
      if (chosen.isNotEmpty && !row.values[facet.index].any(chosen.contains)) {
        return false;
      }
    }
    for (final token in tokens) {
      if (!row.text.contains(token)) {
        return false;
      }
    }
    return true;
  }

  int _compare(_Row a, _Row b, EnemySort sort) {
    switch (sort) {
      case EnemySort.archive:
        return a.order.compareTo(b.order);
      case EnemySort.code:
        return compareEnemyCodes(a.entry.enemyIndex, b.entry.enemyIndex);
      case EnemySort.name:
        return a.sortName.compareTo(b.sortName);
      case EnemySort.hp:
        return a.base.maxHp.compareTo(b.base.maxHp);
      case EnemySort.atk:
        return a.base.atk.compareTo(b.base.atk);
      case EnemySort.def:
        return a.base.def.compareTo(b.base.def);
      case EnemySort.res:
        return a.base.magicResistance.compareTo(b.base.magicResistance);
      case EnemySort.moveSpeed:
        return a.base.moveSpeed.compareTo(b.base.moveSpeed);
      case EnemySort.weight:
        return a.base.massLevel.compareTo(b.base.massLevel);
    }
  }
}

/// One archive entry prepared for searching.
class _Row {
  _Row({
    required this.entry,
    required this.order,
    required this.base,
    required this.sortName,
    required this.text,
    required this.values,
  });

  factory _Row.of(EnemyEntry entry, int order) {
    final base = enemyBaseStats(entry);
    return _Row(
      entry: entry,
      order: order,
      base: base,
      sortName: enemySortName(entry.name),
      text: [
        entry.name,
        entry.enemyIndex ?? '',
        for (final line in enemyAbilityLines(entry)) plainEnemyText(line.text),
      ].join('\n').toLowerCase(),
      values: [
        {entry.levelType},
        base.enemyTags.toSet(),
        {base.applyWay},
        {base.motion},
        entry.damageType.toSet(),
        base.immunities.toSet(),
      ],
    );
  }

  final EnemyEntry entry;

  /// Its place in the archive's order.
  final int order;
  final EnemyStats base;

  /// What the name order compares.
  final String sortName;

  /// Name, code and ability text, lower case.
  final String text;

  /// The entry's values per [EnemyFacet], by the facet's index.
  final List<Set<String>> values;
}

/// Whether the archive lists [enemy]: it has a place in it and is not
/// hidden. The rest are stage devices, duplicates and summons.
bool isArchiveEnemy(EnemyEntry enemy) =>
    enemy.sortId > 0 && !enemy.hideInHandbook;

const _noStats = EnemyStats(
  maxHp: 0,
  atk: 0,
  def: 0,
  magicResistance: 0,
  moveSpeed: 0,
  attackSpeed: 100,
  baseAttackTime: 0,
  blockCnt: 1,
  massLevel: 0,
  rangeRadius: 0,
  lifePointReduce: 0,
  hpRecoveryPerSec: 0,
  applyWay: 'NONE',
  motion: 'WALK',
);

/// The stats of the base level (0); every enemy of the tables has one.
EnemyStats enemyBaseStats(EnemyEntry entry) =>
    entry.levels[0] ??
    (entry.levels.isEmpty ? _noStats : entry.levels[enemyLevels(entry).first]!);

/// The levels of [entry], lowest first: 0 is the base enemy, the others are
/// what stages call for when they field a reinforced one.
List<int> enemyLevels(EnemyEntry entry) => entry.levels.keys.toList()..sort();

/// The ability lines with their styles; for a snapshot older than the
/// styles, the plain lines.
List<EnemyAbilityLine> enemyAbilityLines(EnemyEntry entry) =>
    entry.abilityLines.isNotEmpty
        ? entry.abilityLines
        : [for (final text in entry.abilities) EnemyAbilityLine(text: text)];

final _markup = RegExp(r'<[@$][^>]*>|</>');

/// [text] without the game's `<@...>`, `<$...>` and `</>` marks. A name in
/// angle brackets (`<우르수스 평민>`) is text and stays.
String plainEnemyText(String text) => text.replaceAll(_markup, '');

/// Seconds between two attacks, with the attack speed applied; null for an
/// enemy that does not attack.
double? enemyAttackInterval(EnemyStats stats) {
  if (stats.baseAttackTime <= 0) {
    return null;
  }
  return stats.attackSpeed > 0
      ? stats.baseAttackTime * 100 / stats.attackSpeed
      : stats.baseAttackTime;
}

final _nameLead = RegExp('^[\\s\'"‘’“”「『《〈<\\[(（【]+');

/// What the name order compares instead of [name]: the name without the
/// spaces, quotes and brackets it starts with, in lower case. The tables
/// quote about one name in seven (`'밍딩'`, `“明定”`, `「ミンディン」`) and
/// start a few with a space; ordered as written, all of those would come
/// before every other name.
String enemySortName(String name) =>
    name.trim().replaceFirst(_nameLead, '').toLowerCase();

final _codeParts = RegExp(r'^(\D*)(\d*)(.*)$');

/// Orders archive codes the way they read: `B2` before `B10`, a bare number
/// before any letters, an enemy without a code last.
int compareEnemyCodes(String? a, String? b) {
  if (a == null || b == null) {
    return a == b ? 0 : (a == null ? 1 : -1);
  }
  final left = _codeParts.firstMatch(a)!;
  final right = _codeParts.firstMatch(b)!;
  final prefix = left.group(1)!.compareTo(right.group(1)!);
  if (prefix != 0) {
    return prefix;
  }
  final leftNumber = int.tryParse(left.group(2)!);
  final rightNumber = int.tryParse(right.group(2)!);
  if (leftNumber != rightNumber) {
    if (leftNumber == null || rightNumber == null) {
      return leftNumber == null ? -1 : 1;
    }
    return leftNumber.compareTo(rightNumber);
  }
  return left.group(3)!.compareTo(right.group(3)!);
}

/// The game's floor for a hit: an attack never deals less than this share
/// of its ATK, whatever the DEF or RES.
const minimumDamageShare = 0.05;

/// The highest ATK whose physical hit on [def] still deals only the
/// minimum damage: physical damage is `max(ATK - DEF, 5% of ATK)`, so the
/// floor holds up to `DEF / 0.95`. Null without DEF. Effects that ignore or
/// lower DEF are not counted.
int? minimumDamageAtk(int def) =>
    def <= 0 ? null : (def / (1 - minimumDamageShare)).floor();

/// The share of an Arts hit that gets through [res]:
/// `max(1 - RES / 100, 5%)`.
double artsDamageShare(double res) =>
    math.max(1 - res / 100, minimumDamageShare);

/// The tiles an attack radius reaches from the middle of the enemy's own
/// tile, as offsets `(dx, dy)` from it: those whose centre is no farther
/// than [radius] tiles. An estimate of the game's rule, good for a picture.
List<(int, int)> enemyRangeTiles(double radius) {
  if (radius <= 0) {
    return const [];
  }
  final reach = radius.floor();
  return [
    for (var dy = -reach; dy <= reach; dy++)
      for (var dx = -reach; dx <= reach; dx++)
        if (dx * dx + dy * dy <= radius * radius + 1e-9) (dx, dy),
  ];
}

/// Values that share the part of their key before the first dot
/// (`shield.atk`, `shield.def`): one block of an enemy's talent values.
class EnemyValueGroup {
  const EnemyValueGroup({
    required this.name,
    required this.values,
    this.indexes = const [],
  });

  /// Empty for values whose key has no dot.
  final String name;

  /// The values with the group's name cut from their keys.
  final List<EnemyValue> values;

  /// Where each of [values] stands in the list that was grouped.
  final List<int> indexes;
}

/// [values] grouped by key prefix, groups and values in the data's order.
List<EnemyValueGroup> groupEnemyValues(List<EnemyValue> values) {
  final groups = <String, List<EnemyValue>>{};
  final indexes = <String, List<int>>{};
  for (final (index, value) in values.indexed) {
    final dot = value.key.indexOf('.');
    final name = dot <= 0 ? '' : value.key.substring(0, dot);
    (groups[name] ??= []).add(
      dot <= 0
          ? value
          : EnemyValue(
              key: value.key.substring(dot + 1),
              value: value.value,
              text: value.text,
            ),
    );
    (indexes[name] ??= []).add(index);
  }
  return [
    for (final MapEntry(key: name, value: members) in groups.entries)
      EnemyValueGroup(name: name, values: members, indexes: indexes[name]!),
  ];
}

/// Where a raw value of a reinforced level stands against the base level.
enum EnemyValueOrigin {
  /// The level lists it with the base level's value.
  same,

  /// The level lists it with another value, or the base level lacks it.
  changed,

  /// The level does not list it: it is the base level's value.
  inherited,
}

/// The skills and talent values of a reinforced level, completed with those
/// of the base level.
///
/// A level's row replaces the base level's skill list and talent values
/// only when it has its own, and then it mostly lists just what it changes
/// (Patriot's reinforced level names one of his three skills). The rest is
/// taken from the base level here, on the assumption that the game keeps
/// it: every entry says where it comes from, so a page can show which.
///
/// Rows repeat keys (a boss lists `aura3.mult` twice, another names two
/// skills `triggerAoe`), so entries are paired by key and by which of its
/// repeats they are, and the origins are kept by position, not by key.
class EnemyLevelParameters {
  const EnemyLevelParameters._({
    required this.skills,
    required this.talents,
    required this.skillOrigins,
    required this.skillValueOrigins,
    required this.talentOrigins,
  });

  /// [level] against [base]. Without a base (the base level itself, or an
  /// enemy as a stage fields it) everything is [level]'s own.
  factory EnemyLevelParameters.of(EnemyStats level, [EnemyStats? base]) {
    if (base == null || identical(level, base)) {
      return EnemyLevelParameters._(
        skills: level.skills,
        talents: level.talents,
        skillOrigins: _all(level.skills.length, EnemyValueOrigin.same),
        skillValueOrigins: [
          for (final skill in level.skills)
            _all(skill.values.length, EnemyValueOrigin.same),
        ],
        talentOrigins: _all(level.talents.length, EnemyValueOrigin.same),
      );
    }
    final talentOrigins = <EnemyValueOrigin>[];
    final talents = _mergeValues(base.talents, level.talents, talentOrigins);

    final skills = <EnemySkill>[];
    final skillOrigins = <EnemyValueOrigin>[];
    final skillValueOrigins = <List<EnemyValueOrigin>>[];
    _pair<EnemySkill>(base.skills, level.skills, (skill) => skill.key, (
      before,
      skill,
    ) {
      if (skill == null) {
        skills.add(before!);
        skillOrigins.add(EnemyValueOrigin.inherited);
        skillValueOrigins.add(
          _all(before.values.length, EnemyValueOrigin.inherited),
        );
      } else if (before == null) {
        skills.add(skill);
        skillOrigins.add(EnemyValueOrigin.changed);
        skillValueOrigins.add(
          _all(skill.values.length, EnemyValueOrigin.changed),
        );
      } else {
        final origins = <EnemyValueOrigin>[];
        skills.add(
          EnemySkill(
            key: skill.key,
            cooldown: skill.cooldown,
            initCooldown: skill.initCooldown,
            spCost: skill.spCost,
            values: _mergeValues(before.values, skill.values, origins),
          ),
        );
        skillOrigins.add(
          skill.cooldown != before.cooldown ||
                  skill.initCooldown != before.initCooldown ||
                  skill.spCost != before.spCost
              ? EnemyValueOrigin.changed
              : EnemyValueOrigin.same,
        );
        skillValueOrigins.add(origins);
      }
    });
    return EnemyLevelParameters._(
      skills: skills,
      talents: talents,
      skillOrigins: skillOrigins,
      skillValueOrigins: skillValueOrigins,
      talentOrigins: talentOrigins,
    );
  }

  /// The base level's skills in its order, each as the level has it, then
  /// the skills only the level has.
  final List<EnemySkill> skills;

  /// The same for the talent values.
  final List<EnemyValue> talents;

  /// Of each of [skills] as a whole: [EnemyValueOrigin.changed] when its
  /// timing or cost differs or the base level lacks it.
  final List<EnemyValueOrigin> skillOrigins;

  /// Of the values of each of [skills], in their order; those of an
  /// inherited skill are inherited, those of a skill only the level has
  /// are changed.
  final List<List<EnemyValueOrigin>> skillValueOrigins;

  /// Of each of [talents].
  final List<EnemyValueOrigin> talentOrigins;

  /// Whether anything shown is the base level's and not the level's own.
  bool get hasInherited => _has(EnemyValueOrigin.inherited);

  /// Whether the level changes any skill or value.
  bool get hasChanged => _has(EnemyValueOrigin.changed);

  bool _has(EnemyValueOrigin origin) =>
      skillOrigins.contains(origin) ||
      talentOrigins.contains(origin) ||
      skillValueOrigins.any((origins) => origins.contains(origin));
}

List<EnemyValueOrigin> _all(int length, EnemyValueOrigin origin) =>
    List.filled(length, origin);

/// Pairs the entries of a reinforced level's row with those of the base
/// level by key; where a row repeats a key, its n-th entry stands for the
/// base level's n-th. Calls [each] for the base entries in their order,
/// with the level's entry or null, then for the entries only the level
/// has, in its order and with a null base entry.
void _pair<T>(
  List<T> base,
  List<T> level,
  String Function(T entry) keyOf,
  void Function(T? before, T? own) each,
) {
  final own = <String, List<T>>{};
  for (final entry in level) {
    (own[keyOf(entry)] ??= []).add(entry);
  }
  // How many of the level's entries of a key the base level has taken.
  final paired = <String, int>{};
  for (final before in base) {
    final key = keyOf(before);
    final index = paired[key] ?? 0;
    final entries = own[key];
    if (entries == null || index >= entries.length) {
      each(before, null);
    } else {
      paired[key] = index + 1;
      each(before, entries[index]);
    }
  }
  final seen = <String, int>{};
  for (final entry in level) {
    final key = keyOf(entry);
    final index = seen[key] ?? 0;
    seen[key] = index + 1;
    if (index >= (paired[key] ?? 0)) {
      each(null, entry);
    }
  }
}

/// [base] in its order with the values [level] has for the same keys, then
/// the values only [level] has; [origins] gets where each of them comes
/// from, in the same order.
List<EnemyValue> _mergeValues(
  List<EnemyValue> base,
  List<EnemyValue> level,
  List<EnemyValueOrigin> origins,
) {
  final merged = <EnemyValue>[];
  _pair<EnemyValue>(base, level, (value) => value.key, (before, value) {
    if (value == null) {
      merged.add(before!);
      origins.add(EnemyValueOrigin.inherited);
    } else {
      merged.add(value);
      origins.add(
        before != null &&
                value.value == before.value &&
                value.text == before.text
            ? EnemyValueOrigin.same
            : EnemyValueOrigin.changed,
      );
    }
  });
  return merged;
}

/// A raw value as the table has it: its text when it has one (with the
/// number when that says something too), else the number with up to four
/// decimals.
String formatEnemyValue(EnemyValue value) {
  final text = value.text?.trim() ?? '';
  final number = value.value;
  if (text.isNotEmpty) {
    return number == null || number == 0
        ? text
        : '${_rawNumber(number)} ($text)';
  }
  return number == null ? '' : _rawNumber(number);
}

String _rawNumber(double value) {
  if (value == value.roundToDouble()) {
    return value.toStringAsFixed(0);
  }
  return value.toStringAsFixed(4).replaceFirst(RegExp(r'0+$'), '');
}

List<String> _tokens(String query) => [
      for (final token in query.toLowerCase().split(RegExp(r'\s+')))
        if (token.isNotEmpty) token,
    ];

/// The first index whose value is not below [value].
int _lowerBound(List<double> sorted, double value) {
  var low = 0;
  var high = sorted.length;
  while (low < high) {
    final middle = (low + high) >> 1;
    if (sorted[middle] < value) {
      low = middle + 1;
    } else {
      high = middle;
    }
  }
  return low;
}

/// The first index whose value is above [value].
int _upperBound(List<double> sorted, double value) {
  var low = 0;
  var high = sorted.length;
  while (low < high) {
    final middle = (low + high) >> 1;
    if (sorted[middle] <= value) {
      low = middle + 1;
    } else {
      high = middle;
    }
  }
  return low;
}
