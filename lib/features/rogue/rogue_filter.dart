import 'package:flutter/foundation.dart';

import '../../domain/packs/rogue_events.dart';
import '../../domain/packs/rogue_guide.dart';
import '../../domain/packs/rogue_mechanics.dart';

/// What the collectibles tab can narrow the list to besides the rarity.
enum RogueRelicTrait {
  /// Has one version per difficulty grade.
  graded,

  /// Named by the choice of an encounter.
  event,

  /// Changes a boss.
  swap,

  /// Has to be unlocked first.
  locked,

  /// A cursed collectible.
  cursed;

  bool matches(RogueRelic relic) => switch (this) {
        graded => relic.grades.isNotEmpty,
        event => relic.events.isNotEmpty,
        swap => relic.swaps.isNotEmpty,
        locked => relic.unlock.isNotEmpty,
        cursed => relic.isCursed,
      };
}

/// The search text and filters of the collectibles tab.
@immutable
class RogueRelicFilter {
  const RogueRelicFilter({
    this.query = '',
    this.rarities = const {},
    this.traits = const {},
    this.heldOnly = false,
  });

  final String query;
  final Set<RogueRarity> rarities;

  /// A collectible has to have all of them.
  final Set<RogueRelicTrait> traits;

  /// Only what is marked as held in the current run.
  final bool heldOnly;

  /// Facets in use; the search text has its own clear button, and
  /// [heldOnly] its own switch.
  int get activeCount => rarities.length + traits.length;

  RogueRelicFilter copyWith({
    String? query,
    Set<RogueRarity>? rarities,
    Set<RogueRelicTrait>? traits,
    bool? heldOnly,
  }) {
    return RogueRelicFilter(
      query: query ?? this.query,
      rarities: rarities ?? this.rarities,
      traits: traits ?? this.traits,
      heldOnly: heldOnly ?? this.heldOnly,
    );
  }
}

/// The matches of a [RogueRelicFilter] with what each facet option would
/// leave.
final class RogueRelicView {
  const RogueRelicView({
    required this.relics,
    required this.rarityCounts,
    required this.traitCounts,
  });

  final List<RogueRelic> relics;

  /// Matches of the search and the traits, whatever rarity is chosen.
  final Map<RogueRarity, int> rarityCounts;

  /// Matches of everything chosen together with the trait.
  final Map<RogueRelicTrait, int> traitCounts;
}

/// [held] are the ids of the collectibles marked as held.
RogueRelicView applyRogueRelicFilter(
  List<RogueRelic> relics,
  RogueRelicFilter filter, {
  Set<String> held = const {},
}) {
  final query = filter.query.trim().toLowerCase();
  final matching = [
    for (final relic in relics)
      if ((!filter.heldOnly || held.contains(relic.id)) &&
          _relicMatches(relic, query) &&
          filter.traits.every((trait) => trait.matches(relic)))
        relic,
  ];
  final shown = [
    for (final relic in matching)
      if (filter.rarities.isEmpty || filter.rarities.contains(relic.rarity))
        relic,
  ];
  return RogueRelicView(
    relics: shown,
    rarityCounts: {
      for (final rarity in RogueRarity.values)
        rarity: matching.where((relic) => relic.rarity == rarity).length,
    },
    traitCounts: {
      for (final trait in RogueRelicTrait.values)
        trait: shown.where(trait.matches).length,
    },
  );
}

bool _relicMatches(RogueRelic relic, String query) {
  if (query.isEmpty) {
    return true;
  }
  return _isNumber(relic.number, query) ||
      relic.name.toLowerCase().contains(query) ||
      rogueSearchText(relic.effect).contains(query) ||
      relic.grades
          .any((version) => rogueSearchText(version.effect).contains(query));
}

/// Whether [query], in lower case, is the archive [number]: `012`, also typed
/// as `12`, or the lettered `PCS01` of the first theme.
bool _isNumber(String number, String query) {
  final value = int.tryParse(query);
  return number.toLowerCase() == query ||
      (value != null && int.tryParse(number) == value);
}

/// The search text and the kind the events tab is narrowed to.
@immutable
class RogueEventFilter {
  const RogueEventFilter({this.query = '', this.kind});

  final String query;

  /// A node type, '' for the encounters without one; null for every kind.
  final String? kind;
}

/// Encounters with one title: the game has several versions of some.
final class RogueEventGroup {
  const RogueEventGroup(this.events);

  /// Never empty.
  final List<RogueEvent> events;

  RogueEvent get first => events.first;

  /// The kind of its versions; '' as soon as two differ.
  String get kind =>
      events.every((event) => event.kind == first.kind) ? first.kind : '';
}

/// The encounters of the theme by title, in the table's order.
List<RogueEventGroup> groupRogueEvents(List<RogueEvent> events) {
  final byTitle = <String, List<RogueEvent>>{};
  for (final event in events) {
    (byTitle[event.title] ??= []).add(event);
  }
  return [for (final group in byTitle.values) RogueEventGroup(group)];
}

/// The versions of the encounter [event], itself included.
RogueEventGroup rogueEventGroupOf(RogueEvents events, RogueEvent event) =>
    RogueEventGroup([
      for (final other in events.events)
        if (other.title == event.title) other,
    ]);

List<RogueEventGroup> applyRogueEventFilter(
  List<RogueEventGroup> groups,
  RogueEventFilter filter,
) {
  final query = filter.query.trim().toLowerCase();
  return [
    for (final group in groups)
      if ((filter.kind == null || filter.kind == group.kind) &&
          (query.isEmpty ||
              group.events.any((event) => _eventMatches(event, query))))
        group,
  ];
}

bool _eventMatches(RogueEvent event, String query) =>
    event.title.toLowerCase().contains(query) ||
    event.choices.any(
      (choice) =>
          choice.title.toLowerCase().contains(query) ||
          rogueSearchText(choice.effect).contains(query),
    );

final _markup = RegExp(r'<@[^>]*>|</>|<color[^>]*>|</color>|</?i>');

String stripRogueMarkup(String text) => text.replaceAll(_markup, '');

/// [text] as it reads on the screen, in lower case.
String rogueSearchText(String text) => stripRogueMarkup(text).toLowerCase();

/// The rule in a briefing: the lines the game highlights, '' without one.
/// Operations of one name differ in it, which the prose above it does not
/// tell.
String rogueBriefingRule(String briefing) => [
      for (final line in briefing.split('\n'))
        if (line.contains('<@')) stripRogueMarkup(line),
    ].join(' ');

/// Descriptions that all start with the same line: that line and what is
/// left of each. The table repeats the line for every hidden place.
(String, List<String>) splitSharedFirstLine(List<String> texts) {
  if (texts.length < 2) {
    return (texts.isEmpty ? '' : texts.first, const []);
  }
  final first = texts.first.split('\n').first;
  if (texts.any((text) => text.split('\n').first != first)) {
    return ('', texts);
  }
  return (
    first,
    [
      for (final text in texts)
        if (text.length > first.length) text.substring(first.length).trim(),
    ],
  );
}

/// The search text and the section the mechanics tab is narrowed to.
@immutable
class RogueMechanicFilter {
  const RogueMechanicFilter({this.query = '', this.section});

  final String query;

  /// The id of a section; null for all of them.
  final String? section;
}

/// The matches of a search in the mechanics, and how many each section has.
final class RogueMechanicView {
  const RogueMechanicView({
    required this.sections,
    required this.counts,
    required this.shown,
    required this.total,
  });

  /// The chosen section, or every one with a match.
  final List<RogueMechanicSection> sections;

  /// Matches of the search by section id, whatever section is chosen.
  final Map<String, int> counts;

  /// Entries in [sections], and in all of the theme.
  final int shown;
  final int total;
}

/// [textOf] turns the codes among the texts into what the page shows, so
/// that a search for `희귀` finds what is labelled with it.
RogueMechanicView applyRogueMechanicFilter(
  RogueMechanics mechanics,
  RogueMechanicFilter filter, {
  String Function(String text) textOf = _asIs,
}) {
  final query = filter.query.trim().toLowerCase();
  bool matches(RogueMechanic entry) =>
      query.isEmpty ||
      [
        entry.name,
        entry.group,
        entry.effect,
        ...entry.facts.values,
        for (final level in entry.levels) ...[
          level.label,
          level.effect,
          ...level.facts.values,
        ],
      ].any((text) => rogueSearchText(textOf(text)).contains(query));

  final matching = [
    for (final section in mechanics.sections)
      RogueMechanicSection(
        id: section.id,
        text: section.text,
        entries: [
          for (final entry in section.entries)
            if (matches(entry)) entry,
        ],
      ),
  ];
  final sections = [
    for (final section in matching)
      if (section.entries.isNotEmpty &&
          (filter.section == null || filter.section == section.id))
        section,
  ];
  int entriesIn(List<RogueMechanicSection> sections) =>
      sections.fold(0, (sum, section) => sum + section.entries.length);
  return RogueMechanicView(
    sections: sections,
    counts: {
      for (final section in matching) section.id: section.entries.length,
    },
    shown: entriesIn(sections),
    total: entriesIn(mechanics.sections),
  );
}

String _asIs(String text) => text;
