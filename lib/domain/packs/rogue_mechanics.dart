/// The themes whose mechanics are read. A new one has no mechanics tab until
/// its own are added here and to the normalizer.
const rogueThemesWithMechanics = {
  'rogue_1',
  'rogue_2',
  'rogue_3',
  'rogue_4',
  'rogue_5',
  'rogue_6',
};

/// What only one Integrated Strategies theme has: its foldartals, its
/// Tongbao, its weather. No two themes share them, so all of them are told
/// in the same words: a list of sections whose entries have an effect, and
/// steps where the effect grows.
///
/// A text that starts with `@` is no text of the game but a code the app has
/// a string for (`rogue.mech.code.<code>`).
final class RogueMechanics {
  const RogueMechanics({required this.sections});

  /// In the order the page shows them.
  final List<RogueMechanicSection> sections;

  bool get isEmpty => sections.isEmpty;

  RogueMechanicSection? section(String id) {
    for (final section in sections) {
      if (section.id == id) {
        return section;
      }
    }
    return null;
  }

  /// The mechanics without what the region has not released.
  RogueMechanics released() => RogueMechanics(
        sections: [
          for (final section in sections)
            if (section.released() case final released
                when released.entries.isNotEmpty)
              released,
        ],
      );

  factory RogueMechanics.fromJson(Map<String, Object?> json) => RogueMechanics(
        sections: _listOf(json['sections'], RogueMechanicSection.fromJson),
      );

  Map<String, Object?> toJson() => {
        'sections': [for (final section in sections) section.toJson()],
      };
}

final class RogueMechanicSection {
  const RogueMechanicSection({
    required this.id,
    required this.entries,
    this.text = '',
  });

  /// Names the section in the app (`rogue.mech.<id>`).
  final String id;

  /// What the game says about all of it; empty when it says nothing.
  final String text;
  final List<RogueMechanic> entries;

  RogueMechanicSection released() => RogueMechanicSection(
        id: id,
        text: text,
        entries: [
          for (final entry in entries)
            if (entry.unreleasedSource == null) entry,
        ],
      );

  factory RogueMechanicSection.fromJson(Map<String, Object?> json) =>
      RogueMechanicSection(
        id: json['id']! as String,
        text: json['text'] as String? ?? '',
        entries: _listOf(json['entries'], RogueMechanic.fromJson),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        if (text.isNotEmpty) 'text': text,
        'entries': [for (final entry in entries) entry.toJson()],
      };
}

final class RogueMechanic {
  const RogueMechanic({
    required this.id,
    this.name = '',
    this.group = '',
    this.effect = '',
    this.text = '',
    this.levels = const [],
    this.facts = const {},
    this.relicIds = const [],
    this.operatorIds = const [],
    this.rewards = const [],
    this.unreleasedSource,
  });

  final String id;

  /// Empty for what the game itself does not name.
  final String name;

  /// The kind it is listed under within its section; may be empty.
  final String group;
  final String effect;

  /// The flavour text.
  final String text;

  /// The steps of what grows, or the outcomes of what is rolled.
  final List<RogueMechanicLevel> levels;

  /// Values by what they are (`rogue.mech.fact.<key>`), in order.
  final Map<String, String> facts;

  /// Collectibles it leads to.
  final List<String> relicIds;

  /// Operators it belongs to.
  final List<String> operatorIds;

  /// What the player gets for completing it, outside the run.
  final List<RogueReward> rewards;

  /// The region its text is from while the pack's own region has not released
  /// it; null for everything else.
  final String? unreleasedSource;

  /// The entry as one of [source], under [group] where the region has a name
  /// for its kind.
  RogueMechanic from(String source, {String? group}) => RogueMechanic(
        id: id,
        name: name,
        group: group ?? this.group,
        effect: effect,
        text: text,
        levels: levels,
        facts: facts,
        relicIds: relicIds,
        operatorIds: operatorIds,
        rewards: rewards,
        unreleasedSource: source,
      );

  factory RogueMechanic.fromJson(Map<String, Object?> json) => RogueMechanic(
        id: json['id']! as String,
        name: json['name'] as String? ?? '',
        group: json['group'] as String? ?? '',
        effect: json['effect'] as String? ?? '',
        text: json['text'] as String? ?? '',
        levels: _listOf(json['levels'], RogueMechanicLevel.fromJson),
        facts: _facts(json['facts']),
        relicIds: _strings(json['relics']),
        operatorIds: _strings(json['operators']),
        rewards: _listOf(json['rewards'], RogueReward.fromJson),
        unreleasedSource: json['source'] as String?,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        if (name.isNotEmpty) 'name': name,
        if (group.isNotEmpty) 'group': group,
        if (effect.isNotEmpty) 'effect': effect,
        if (text.isNotEmpty) 'text': text,
        if (levels.isNotEmpty)
          'levels': [for (final level in levels) level.toJson()],
        if (facts.isNotEmpty) 'facts': facts,
        if (relicIds.isNotEmpty) 'relics': relicIds,
        if (operatorIds.isNotEmpty) 'operators': operatorIds,
        if (rewards.isNotEmpty)
          'rewards': [for (final reward in rewards) reward.toJson()],
        if (unreleasedSource != null) 'source': unreleasedSource,
      };
}

/// An item the player keeps, not one of the run.
final class RogueReward {
  const RogueReward({
    required this.id,
    required this.count,
    this.type = defaultType,
  });

  /// Of the item table.
  final String id;
  final int count;

  /// The game's reward type: `MATERIAL`, `CARD_EXP`, `GOLD`.
  final String type;

  static const defaultType = 'MATERIAL';

  factory RogueReward.fromJson(Map<String, Object?> json) => RogueReward(
        id: json['id']! as String,
        count: (json['count']! as num).toInt(),
        type: json['type'] as String? ?? defaultType,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'count': count,
        if (type != defaultType) 'type': type,
      };
}

final class RogueMechanicLevel {
  const RogueMechanicLevel({
    this.label = '',
    this.effect = '',
    this.text = '',
    this.facts = const {},
  });

  final String label;
  final String effect;
  final String text;
  final Map<String, String> facts;

  factory RogueMechanicLevel.fromJson(Map<String, Object?> json) =>
      RogueMechanicLevel(
        label: json['label'] as String? ?? '',
        effect: json['effect'] as String? ?? '',
        text: json['text'] as String? ?? '',
        facts: _facts(json['facts']),
      );

  Map<String, Object?> toJson() => {
        if (label.isNotEmpty) 'label': label,
        if (effect.isNotEmpty) 'effect': effect,
        if (text.isNotEmpty) 'text': text,
        if (facts.isNotEmpty) 'facts': facts,
      };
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

Map<String, String> _facts(Object? value) =>
    (value as Map?)?.cast<String, String>() ?? const {};
