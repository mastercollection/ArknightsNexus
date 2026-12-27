/// Everything the guide of one Integrated Strategies theme lists except its
/// events (`RogueEvents`), which are read only by their own tab.
final class RogueGuide {
  const RogueGuide({
    required this.floors,
    required this.nodeTypes,
    required this.operations,
    required this.relics,
    required this.squads,
    required this.modes,
    required this.endings,
    this.resources = const {},
  });

  final List<RogueFloor> floors;
  final List<RogueNodeType> nodeTypes;
  final List<RogueOperation> operations;

  /// In the order of the game's archive.
  final List<RogueRelic> relics;
  final List<RogueSquad> squads;
  final List<RogueMode> modes;
  final List<RogueEnding> endings;

  /// The game's names of what a run starts with.
  final Map<RogueResource, String> resources;

  /// Also finds an entry by the id of its emergency operation or of another
  /// version of it.
  RogueOperation? operation(String stageId) {
    for (final operation in operations) {
      if (operation.layoutOf(stageId) != null) {
        return operation;
      }
    }
    return null;
  }

  /// Also finds a collectible by the id of one of its graded versions.
  RogueRelic? relic(String relicId) {
    for (final relic in relics) {
      if (relic.id == relicId ||
          relic.grades.any((version) => version.id == relicId)) {
        return relic;
      }
    }
    return null;
  }

  RogueNodeType? nodeType(String id) {
    for (final type in nodeTypes) {
      if (type.id == id) {
        return type;
      }
    }
    return null;
  }

  /// Whether any entry is from a region that is ahead.
  bool get hasUnreleased =>
      floors.any((floor) => floor.unreleasedSource != null) ||
      relics.any((relic) => relic.unreleasedSource != null) ||
      squads.any(
        (squad) =>
            squad.unreleasedSource != null ||
            squad.levels.any((level) => level.unreleasedSource != null),
      ) ||
      endings.any((ending) => ending.unreleasedSource != null) ||
      modes.any(
        (mode) => mode.grades.any((grade) => grade.unreleasedSource != null),
      ) ||
      operations.any(
        (operation) =>
            operation.layouts.any((layout) => layout.unreleasedSource != null),
      );

  /// The guide without what the region has not released, nor any mention of
  /// it in what it has.
  RogueGuide released() {
    if (!hasUnreleased) {
      return this;
    }
    final hiddenOperations = {
      for (final operation in operations)
        if (operation.unreleasedSource != null) operation.id,
    };
    final hiddenRelics = {
      for (final relic in relics)
        if (relic.unreleasedSource != null) relic.id,
    };
    final hiddenEndings = {
      for (final ending in endings)
        if (ending.unreleasedSource != null) ending.id,
    };
    return RogueGuide(
      floors: [
        for (final floor in floors)
          if (floor.unreleasedSource == null) floor,
      ],
      nodeTypes: nodeTypes,
      operations: [
        for (final operation in operations)
          if (operation.unreleasedSource == null)
            operation.copyWith(
              layouts: [
                for (final layout in operation.layouts)
                  if (layout.unreleasedSource == null) layout,
              ],
              swaps: [
                for (final swap in operation.swaps)
                  if (!hiddenOperations.contains(swap.operationId) &&
                      !hiddenRelics.contains(swap.relicId))
                    swap,
              ],
              endings: [
                for (final id in operation.endings)
                  if (!hiddenEndings.contains(id)) id,
              ],
            ),
      ],
      relics: [
        for (final relic in relics)
          if (relic.unreleasedSource == null)
            relic.copyWith(
              swaps: [
                for (final (from, to) in relic.swaps)
                  if (!hiddenOperations.contains(from) &&
                      !hiddenOperations.contains(to))
                    (from, to),
              ],
            ),
      ],
      squads: [
        for (final squad in squads)
          if (squad.unreleasedSource == null)
            squad.withLevels([
              for (final level in squad.levels)
                if (level.unreleasedSource == null) level,
            ]),
      ],
      modes: [
        for (final mode in modes)
          mode.withGrades([
            for (final grade in mode.grades)
              if (grade.unreleasedSource == null) grade,
          ]),
      ],
      endings: [
        for (final ending in endings)
          if (ending.unreleasedSource == null)
            ending.withOperations([
              for (final id in ending.operations)
                if (!hiddenOperations.contains(id)) id,
            ]),
      ],
      resources: resources,
    );
  }

  factory RogueGuide.fromJson(Map<String, Object?> json) => RogueGuide(
        floors: _listOf(json['floors'], RogueFloor.fromJson),
        nodeTypes: _listOf(json['nodes'], RogueNodeType.fromJson),
        operations: _listOf(json['operations'], RogueOperation.fromJson),
        relics: _listOf(json['relics'], RogueRelic.fromJson),
        squads: _listOf(json['squads'], RogueSquad.fromJson),
        modes: _listOf(json['modes'], RogueMode.fromJson),
        endings: _listOf(json['endings'], RogueEnding.fromJson),
        resources: _resourcesOf(json['resources'], (value) => value as String),
      );

  Map<String, Object?> toJson() => {
        'floors': [for (final floor in floors) floor.toJson()],
        'nodes': [for (final type in nodeTypes) type.toJson()],
        'operations': [for (final entry in operations) entry.toJson()],
        'relics': [for (final relic in relics) relic.toJson()],
        'squads': [for (final squad in squads) squad.toJson()],
        'modes': [for (final mode in modes) mode.toJson()],
        'endings': [for (final ending in endings) ending.toJson()],
        'resources': _resourcesJson(resources),
      };
}

/// A floor of the run. The table repeats a name for every portal and copy of
/// a floor; those are one entry.
final class RogueFloor {
  const RogueFloor({
    required this.name,
    required this.texts,
    this.number,
    this.isHidden = false,
    this.nodeTypes = const [],
    this.unreleasedSource,
  });

  final String name;

  /// The descriptions of its copies, without repeats.
  final List<String> texts;

  /// The floor in the ids of its operations; null for a place without one.
  final int? number;
  final bool isHidden;

  /// The [RogueNodeType.id]s its random nodes can become; empty when the
  /// theme does not say.
  final List<String> nodeTypes;

  /// The region its text is from while the pack's own region has not released
  /// it; null for everything else.
  final String? unreleasedSource;

  RogueFloor from(String source) => RogueFloor(
        name: name,
        texts: texts,
        number: number,
        isHidden: isHidden,
        nodeTypes: nodeTypes,
        unreleasedSource: source,
      );

  factory RogueFloor.fromJson(Map<String, Object?> json) => RogueFloor(
        name: json['name']! as String,
        texts: _strings(json['texts']),
        number: (json['number'] as num?)?.toInt(),
        isHidden: json['hidden'] == true,
        nodeTypes: _strings(json['nodes']),
        unreleasedSource: json['from'] as String?,
      );

  Map<String, Object?> toJson() => {
        'name': name,
        if (texts.isNotEmpty) 'texts': texts,
        if (number != null) 'number': number,
        if (isHidden) 'hidden': true,
        if (nodeTypes.isNotEmpty) 'nodes': nodeTypes,
        if (unreleasedSource != null) 'from': unreleasedSource,
      };
}

/// A kind of node on the map, with the game's own text.
final class RogueNodeType {
  const RogueNodeType({
    required this.id,
    required this.name,
    required this.text,
  });

  /// `BATTLE_NORMAL`, `SHOP`, ...
  final String id;
  final String name;
  final String text;

  factory RogueNodeType.fromJson(Map<String, Object?> json) => RogueNodeType(
        id: json['id']! as String,
        name: json['name']! as String,
        text: json['text'] as String? ?? '',
      );

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'text': text};
}

/// Where the guide lists an operation. Read from its id: the table has no
/// such field.
enum RogueOperationGroup {
  /// A node of a floor.
  floor,

  /// The end of a floor or of the run.
  boss,

  /// Started by an event.
  encounter,

  /// Everything else (traders, duels, a theme's own modes).
  other;

  static RogueOperationGroup parse(Object? name) => values.firstWhere(
        (group) => group.name == name,
        orElse: () => other,
      );
}

/// One battle: a normal operation with its emergency version, and the other
/// versions the game may load for it.
final class RogueOperation {
  const RogueOperation({
    required this.id,
    required this.code,
    required this.name,
    required this.text,
    required this.group,
    required this.layouts,
    this.floor,
    this.emergencyText = '',
    this.swaps = const [],
    this.endings = const [],
    this.unreleasedSource,
  });

  /// The id of the normal operation of the first layout.
  final String id;
  final String code;
  final String name;

  /// The briefing.
  final String text;
  final RogueOperationGroup group;

  /// The floor number, only in [RogueOperationGroup.floor].
  final int? floor;

  /// What the emergency operation adds.
  final String emergencyText;

  /// Never empty; the first one is the operation as listed.
  final List<RogueLayout> layouts;

  /// The operations that can take this one's place in a run, and those whose
  /// place it can take.
  final List<RogueSwap> swaps;

  /// The [RogueEnding.id]s of the runs that end here.
  final List<String> endings;

  /// The region its text is from while the pack's own region has not released
  /// it; null for everything else.
  final String? unreleasedSource;

  bool get hasEmergency => layouts.any((layout) => layout.emergencyId != null);

  /// The layout whose normal or emergency operation is [stageId].
  RogueLayout? layoutOf(String stageId) {
    for (final layout in layouts) {
      if (layout.id == stageId || layout.emergencyId == stageId) {
        return layout;
      }
    }
    return null;
  }

  RogueOperation copyWith({
    List<RogueLayout>? layouts,
    List<RogueSwap>? swaps,
    List<String>? endings,
    String? unreleasedSource,
  }) =>
      RogueOperation(
        id: id,
        code: code,
        name: name,
        text: text,
        group: group,
        floor: floor,
        emergencyText: emergencyText,
        layouts: layouts ?? this.layouts,
        swaps: swaps ?? this.swaps,
        endings: endings ?? this.endings,
        unreleasedSource: unreleasedSource ?? this.unreleasedSource,
      );

  factory RogueOperation.fromJson(Map<String, Object?> json) => RogueOperation(
        id: json['id']! as String,
        code: json['code'] as String? ?? '',
        name: json['name']! as String,
        text: json['text'] as String? ?? '',
        group: RogueOperationGroup.parse(json['group']),
        floor: (json['floor'] as num?)?.toInt(),
        emergencyText: json['emergency'] as String? ?? '',
        layouts: _listOf(json['layouts'], RogueLayout.fromJson),
        swaps: _listOf(json['swaps'], RogueSwap.fromJson),
        endings: _strings(json['endings']),
        unreleasedSource: json['from'] as String?,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        if (code.isNotEmpty) 'code': code,
        'name': name,
        if (text.isNotEmpty) 'text': text,
        'group': group.name,
        if (floor != null) 'floor': floor,
        if (emergencyText.isNotEmpty) 'emergency': emergencyText,
        'layouts': [for (final layout in layouts) layout.toJson()],
        if (swaps.isNotEmpty) 'swaps': [for (final s in swaps) s.toJson()],
        if (endings.isNotEmpty) 'endings': endings,
        if (unreleasedSource != null) 'from': unreleasedSource,
      };
}

/// One level file of an operation.
final class RogueLayout {
  const RogueLayout({
    required this.id,
    required this.levelId,
    this.emergencyId,
    this.unreleasedSource,
  });

  /// The stage id, which also names the map picture.
  final String id;
  final String levelId;

  /// The emergency operation on the same level file; null when there is none.
  final String? emergencyId;

  /// The region its text is from while the pack's own region has not released
  /// it; null for everything else.
  final String? unreleasedSource;

  RogueLayout from(String source) => RogueLayout(
        id: id,
        levelId: levelId,
        emergencyId: emergencyId,
        unreleasedSource: source,
      );

  factory RogueLayout.fromJson(Map<String, Object?> json) => RogueLayout(
        id: json['id']! as String,
        levelId: json['level']! as String,
        emergencyId: json['emergency'] as String?,
        unreleasedSource: json['from'] as String?,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'level': levelId,
        if (emergencyId != null) 'emergency': emergencyId,
        if (unreleasedSource != null) 'from': unreleasedSource,
      };
}

/// A change of one operation for another during a run.
final class RogueSwap {
  const RogueSwap({
    required this.operationId,
    required this.isReplacement,
    this.relicId,
  });

  /// The other operation.
  final String operationId;

  /// True when [operationId] takes this operation's place, false when this
  /// one takes the place of [operationId].
  final bool isReplacement;

  /// The collectible that causes it. Null when a hidden rule of the theme
  /// does. The table has only an internal name for that (`ending_2`,
  /// `change_zone_3_boss`): each is about an ending or an event, which is what
  /// the pages say.
  final String? relicId;

  factory RogueSwap.fromJson(Map<String, Object?> json) => RogueSwap(
        operationId: json['op']! as String,
        isReplacement: json['out'] == true,
        relicId: json['relic'] as String?,
      );

  Map<String, Object?> toJson() => {
        'op': operationId,
        if (isReplacement) 'out': true,
        if (relicId != null) 'relic': relicId,
      };
}

enum RogueRarity {
  normal,
  rare,
  superRare;

  static RogueRarity parse(Object? name) => values.firstWhere(
        (rarity) => rarity.name == name,
        orElse: () => normal,
      );
}

/// A collectible.
final class RogueRelic {
  const RogueRelic({
    required this.id,
    required this.name,
    required this.effect,
    required this.text,
    this.number = '',
    this.rarity = RogueRarity.normal,
    this.isCursed = false,
    this.unlock = '',
    this.grades = const [],
    this.events = const [],
    this.swaps = const [],
    this.unreleasedSource,
  });

  /// Also names its picture.
  final String id;

  /// The number the archive prints (`001`); empty when it is not in there.
  final String number;
  final String name;
  final String effect;

  /// The flavour text.
  final String text;
  final RogueRarity rarity;
  final bool isCursed;

  /// How it is unlocked; empty when it always can appear.
  final String unlock;

  /// Its versions by difficulty, the lowest grade first; empty when it has
  /// only one.
  final List<RogueRelicGrade> grades;

  /// The events with a choice that names it (`RogueEvent.id`).
  final List<String> events;

  /// The operations it changes: from, to.
  final List<(String, String)> swaps;

  /// The region its text is from while the pack's own region has not released
  /// it; null for everything else.
  final String? unreleasedSource;

  RogueRelic copyWith({
    List<String>? events,
    List<(String, String)>? swaps,
    String? unreleasedSource,
  }) =>
      RogueRelic(
        id: id,
        number: number,
        name: name,
        effect: effect,
        text: text,
        rarity: rarity,
        isCursed: isCursed,
        unlock: unlock,
        grades: grades,
        events: events ?? this.events,
        swaps: swaps ?? this.swaps,
        unreleasedSource: unreleasedSource ?? this.unreleasedSource,
      );

  factory RogueRelic.fromJson(Map<String, Object?> json) => RogueRelic(
        id: json['id']! as String,
        number: json['number'] as String? ?? '',
        name: json['name']! as String,
        effect: json['effect'] as String? ?? '',
        text: json['text'] as String? ?? '',
        rarity: RogueRarity.parse(json['rarity']),
        isCursed: json['cursed'] == true,
        unlock: json['unlock'] as String? ?? '',
        grades: _listOf(json['grades'], RogueRelicGrade.fromJson),
        events: _strings(json['events']),
        swaps: [
          for (final pair in json['swaps'] as List? ?? const [])
            ((pair as List)[0] as String, pair[1] as String),
        ],
        unreleasedSource: json['from'] as String?,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        if (number.isNotEmpty) 'number': number,
        'name': name,
        if (effect.isNotEmpty) 'effect': effect,
        if (text.isNotEmpty) 'text': text,
        if (rarity != RogueRarity.normal) 'rarity': rarity.name,
        if (isCursed) 'cursed': true,
        if (unlock.isNotEmpty) 'unlock': unlock,
        if (grades.isNotEmpty) 'grades': [for (final g in grades) g.toJson()],
        if (events.isNotEmpty) 'events': events,
        if (swaps.isNotEmpty)
          'swaps': [
            for (final (from, to) in swaps) [from, to],
          ],
        if (unreleasedSource != null) 'from': unreleasedSource,
      };
}

/// The version of a collectible from one difficulty grade on.
final class RogueRelicGrade {
  const RogueRelicGrade({
    required this.id,
    required this.grade,
    required this.effect,
  });

  final String id;
  final int grade;
  final String effect;

  factory RogueRelicGrade.fromJson(Map<String, Object?> json) =>
      RogueRelicGrade(
        id: json['id']! as String,
        grade: (json['grade']! as num).toInt(),
        effect: json['effect'] as String? ?? '',
      );

  Map<String, Object?> toJson() => {'id': id, 'grade': grade, 'effect': effect};
}

/// A squad with its upgrades.
final class RogueSquad {
  const RogueSquad({
    required this.id,
    required this.name,
    required this.levels,
    this.outcomes = const [],
    this.unreleasedSource,
  });

  final String id;
  final String name;

  /// The base squad, then its upgrades.
  final List<RogueSquadLevel> levels;

  /// The effects a squad with a random effect can get.
  final List<String> outcomes;

  /// The region its text is from while the pack's own region has not released
  /// it; null for everything else.
  final String? unreleasedSource;

  RogueSquad from(String source) => RogueSquad(
        id: id,
        name: name,
        levels: levels,
        outcomes: outcomes,
        unreleasedSource: source,
      );

  RogueSquad withLevels(List<RogueSquadLevel> levels) => RogueSquad(
        id: id,
        name: name,
        levels: levels,
        outcomes: outcomes,
        unreleasedSource: unreleasedSource,
      );

  factory RogueSquad.fromJson(Map<String, Object?> json) => RogueSquad(
        id: json['id']! as String,
        name: json['name']! as String,
        levels: _listOf(json['levels'], RogueSquadLevel.fromJson),
        outcomes: _strings(json['outcomes']),
        unreleasedSource: json['from'] as String?,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'levels': [for (final level in levels) level.toJson()],
        if (outcomes.isNotEmpty) 'outcomes': outcomes,
        if (unreleasedSource != null) 'from': unreleasedSource,
      };
}

final class RogueSquadLevel {
  const RogueSquadLevel({
    required this.id,
    required this.name,
    required this.effect,
    this.unlock = '',
    this.unreleasedSource,
  });

  /// The item the level is; the base level's is the squad's own.
  final String id;
  final String name;
  final String effect;
  final String unlock;

  /// Set for a level only a region ahead has of a squad the pack's own
  /// region has; see [RogueSquad.unreleasedSource].
  final String? unreleasedSource;

  RogueSquadLevel from(String source) => RogueSquadLevel(
        id: id,
        name: name,
        effect: effect,
        unlock: unlock,
        unreleasedSource: source,
      );

  factory RogueSquadLevel.fromJson(Map<String, Object?> json) =>
      RogueSquadLevel(
        id: json['id'] as String? ?? '',
        name: json['name']! as String,
        effect: json['effect'] as String? ?? '',
        unlock: json['unlock'] as String? ?? '',
        unreleasedSource: json['from'] as String?,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'effect': effect,
        if (unlock.isNotEmpty) 'unlock': unlock,
        if (unreleasedSource != null) 'from': unreleasedSource,
      };
}

/// What a run starts with, in the order the guide lists it.
enum RogueResource { hp, maxHp, shield, hope, gold, key, squadCapacity }

/// A mode of a theme and its difficulty grades.
final class RogueMode {
  const RogueMode({
    required this.id,
    required this.name,
    required this.grades,
    this.text = '',
  });

  /// `EASY`, `NORMAL`, `MONTH_TEAM`, `CHALLENGE`.
  final String id;
  final String name;

  /// The game's line below the name.
  final String text;

  /// Never empty; a mode without a choice of difficulty has one.
  final List<RogueGrade> grades;

  RogueMode withGrades(List<RogueGrade> grades) =>
      RogueMode(id: id, name: name, text: text, grades: grades);

  factory RogueMode.fromJson(Map<String, Object?> json) => RogueMode(
        id: json['id']! as String,
        name: json['name']! as String,
        text: json['text'] as String? ?? '',
        grades: _listOf(json['grades'], RogueGrade.fromJson),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        if (text.isNotEmpty) 'text': text,
        'grades': [for (final grade in grades) grade.toJson()],
      };
}

final class RogueGrade {
  const RogueGrade({
    required this.grade,
    required this.rule,
    this.summary = '',
    this.scorePercent = 0,
    this.unlock = '',
    this.start = const {},
    this.growth,
    this.unreleasedSource,
  });

  final int grade;

  /// What this grade adds to the ones below it.
  final String rule;

  /// What the game sums up as in effect at this grade; empty when it says
  /// nothing beyond [rule].
  final String summary;

  /// Score multiplier in percent; 0 when the mode has none.
  final int scorePercent;
  final String unlock;

  /// Empty when the start depends on the chosen squad or challenge.
  final Map<RogueResource, int> start;

  /// How much stronger enemies get with every floor; null when the game says
  /// nothing about it.
  final RogueGrowth? growth;

  /// The region its text is from while the pack's own region has not released
  /// it; null for everything else.
  final String? unreleasedSource;

  RogueGrade from(String source) => RogueGrade(
        grade: grade,
        rule: rule,
        summary: summary,
        scorePercent: scorePercent,
        unlock: unlock,
        start: start,
        growth: growth,
        unreleasedSource: source,
      );

  factory RogueGrade.fromJson(Map<String, Object?> json) => RogueGrade(
        grade: (json['grade']! as num).toInt(),
        rule: json['rule'] as String? ?? '',
        summary: json['summary'] as String? ?? '',
        scorePercent: (json['score'] as num?)?.toInt() ?? 0,
        unlock: json['unlock'] as String? ?? '',
        start: _resourcesOf(json['start'], (value) => (value! as num).toInt()),
        growth: switch (json['growth']) {
          [final num atk, final num hp] =>
            RogueGrowth(atkPercent: atk.toInt(), hpPercent: hp.toInt()),
          _ => null,
        },
        unreleasedSource: json['from'] as String?,
      );

  Map<String, Object?> toJson() => {
        'grade': grade,
        'rule': rule,
        if (summary.isNotEmpty) 'summary': summary,
        if (scorePercent != 0) 'score': scorePercent,
        if (unlock.isNotEmpty) 'unlock': unlock,
        if (start.isNotEmpty) 'start': _resourcesJson(start),
        if (growth case final growth?)
          'growth': [growth.atkPercent, growth.hpPercent],
        if (unreleasedSource != null) 'from': unreleasedSource,
      };
}

/// The percentages of a grade's text: enemies gain them with every floor.
final class RogueGrowth {
  const RogueGrowth({required this.atkPercent, required this.hpPercent});

  final int atkPercent;
  final int hpPercent;
}

/// An ending of a theme.
final class RogueEnding {
  const RogueEnding({
    required this.id,
    required this.name,
    required this.text,
    this.change = '',
    this.operations = const [],
    this.stories = const [],
    this.unreleasedSource,
  });

  final String id;
  final String name;
  final String text;

  /// What the game says when a run turns to this ending.
  final String change;

  /// Its last operations ([RogueOperation.id]); empty when the table names
  /// none.
  final List<String> operations;

  /// The stories it unlocks in the archive, each with the game's hint.
  final List<RogueEndingStory> stories;

  /// The region its text is from while the pack's own region has not released
  /// it; null for everything else.
  final String? unreleasedSource;

  RogueEnding withOperations(
    List<String> operations, {
    String? unreleasedSource,
  }) =>
      RogueEnding(
        id: id,
        name: name,
        text: text,
        change: change,
        operations: operations,
        stories: stories,
        unreleasedSource: unreleasedSource ?? this.unreleasedSource,
      );

  factory RogueEnding.fromJson(Map<String, Object?> json) => RogueEnding(
        id: json['id']! as String,
        name: json['name']! as String,
        text: json['text'] as String? ?? '',
        change: json['change'] as String? ?? '',
        operations: _strings(json['operations']),
        stories: _listOf(json['stories'], RogueEndingStory.fromJson),
        unreleasedSource: json['from'] as String?,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'text': text,
        if (change.isNotEmpty) 'change': change,
        if (operations.isNotEmpty) 'operations': operations,
        if (stories.isNotEmpty)
          'stories': [for (final s in stories) s.toJson()],
        if (unreleasedSource != null) 'from': unreleasedSource,
      };
}

final class RogueEndingStory {
  const RogueEndingStory({required this.name, required this.unlock});

  final String name;
  final String unlock;

  factory RogueEndingStory.fromJson(Map<String, Object?> json) =>
      RogueEndingStory(
        name: json['name']! as String,
        unlock: json['unlock'] as String? ?? '',
      );

  Map<String, Object?> toJson() => {'name': name, 'unlock': unlock};
}

List<T> _listOf<T>(
  Object? value,
  T Function(Map<String, Object?> json) convert,
) =>
    [
      for (final entry in value as List? ?? const [])
        convert((entry as Map).cast()),
    ];

List<String> _strings(Object? value) =>
    [for (final entry in value as List? ?? const []) entry as String];

Map<RogueResource, T> _resourcesOf<T>(
  Object? value,
  T Function(Object? value) convert,
) {
  final json = (value as Map?)?.cast<String, Object?>() ?? const {};
  return {
    for (final resource in RogueResource.values)
      if (json[resource.name] case final entry?) resource: convert(entry),
  };
}

Map<String, Object?> _resourcesJson(Map<RogueResource, Object> values) => {
      for (final MapEntry(:key, :value) in values.entries) key.name: value,
    };
