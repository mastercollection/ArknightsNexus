import 'package:flutter/foundation.dart';

import '../../domain/packs/medals.dart';
import '../../services/medal_service.dart';
import '../search/search_match.dart' show searchFold;

/// What the codex files a medal by besides its page: the three grades of the
/// medals themselves, and the advanced versions, which have none of their
/// own.
enum MedalGrade { third, second, first, advanced }

/// Properties of a medal the codex filters by.
enum MedalTrait {
  /// Can be earned now and not for good.
  running,

  /// Cannot be earned now.
  closed,

  /// Only a region ahead has it.
  unreleased,
}

/// The grade of [medal]; null for one nobody knows.
MedalGrade? medalGradeOf(Medal medal) => medal.isAdvanced
    ? MedalGrade.advanced
    : switch (medal.rank) {
        1 => MedalGrade.first,
        2 => MedalGrade.second,
        3 => MedalGrade.third,
        _ => null,
      };

/// Whether [medal] has [trait] at [now] (seconds since 1970).
bool medalHasTrait(Medal medal, MedalTrait trait, int now) => switch (trait) {
      MedalTrait.unreleased => medal.isUnreleased,
      // The dates of an unreleased medal are another region's.
      _ when medal.isUnreleased => false,
      MedalTrait.running =>
        medalTimingAt(medal, now).status == MedalStatus.running,
      MedalTrait.closed => switch (medalTimingAt(medal, now).status) {
          MedalStatus.waiting || MedalStatus.over => true,
          MedalStatus.unlimited || MedalStatus.running => false,
        },
    };

/// The search and the filters of the codex. Within one group any chosen value
/// matches; the groups all have to.
@immutable
class MedalsFilter {
  const MedalsFilter({
    this.query = '',
    this.types = const {},
    this.grades = const {},
    this.traits = const {},
  });

  final String query;

  /// Pages of the book, by [MedalType.id].
  final Set<String> types;
  final Set<MedalGrade> grades;
  final Set<MedalTrait> traits;

  /// Filters set, the search not counted.
  int get activeCount => types.length + grades.length + traits.length;

  bool get isEmpty => activeCount == 0 && searchFold(query).isEmpty;

  MedalsFilter copyWith({
    String? query,
    Set<String>? types,
    Set<MedalGrade>? grades,
    Set<MedalTrait>? traits,
  }) =>
      MedalsFilter(
        query: query ?? this.query,
        types: types ?? this.types,
        grades: grades ?? this.grades,
        traits: traits ?? this.traits,
      );

  /// Without the filters; the search text stays.
  MedalsFilter cleared() => MedalsFilter(query: query);

  @override
  bool operator ==(Object other) =>
      other is MedalsFilter &&
      other.query == query &&
      setEquals(other.types, types) &&
      setEquals(other.grades, grades) &&
      setEquals(other.traits, traits);

  @override
  int get hashCode => Object.hash(
        query,
        Object.hashAllUnordered(types),
        Object.hashAllUnordered(grades),
        Object.hashAllUnordered(traits),
      );
}

/// A headed part of the codex: a set, or the medals of a page that are in
/// none.
class MedalsSection {
  const MedalsSection({
    required this.type,
    required this.medals,
    this.set,
    this.startsType = false,
    this.typeMedals = const [],
  });

  final MedalType type;
  final MedalSet? set;
  final List<Medal> medals;

  /// Whether it is the first of its page, and the medals the page shows.
  final bool startsType;
  final List<Medal> typeMedals;
}

/// How many medals each filter value would leave, with the other groups as
/// they are set. Medals the region does not have are counted only among
/// themselves: under [MedalTrait.unreleased], and everywhere once that is the
/// only trait chosen.
class MedalsFacetCounts {
  const MedalsFacetCounts({
    required this.types,
    required this.grades,
    required this.traits,
  });

  final Map<String, int> types;
  final Map<MedalGrade, int> grades;
  final Map<MedalTrait, int> traits;
}

/// The medals the pages can show and what it takes to search them.
class MedalsCatalog {
  MedalsCatalog({required this.data, required bool includeUnreleased})
      : medals = [
          for (final medal in data.medals)
            if (includeUnreleased || !medal.isUnreleased) medal,
        ],
        sets = [
          for (final set in data.sets)
            if (includeUnreleased || set.unreleasedSource == null) set,
        ],
        _includeUnreleased = includeUnreleased;

  final MedalsData data;
  final bool _includeUnreleased;

  /// In the book's order, the unreleased ones last.
  final List<Medal> medals;
  final List<MedalSet> sets;

  /// Medals of the region itself, and those it does not have yet.
  late final int ownCount = medals.where((medal) => !medal.isUnreleased).length;
  late final int unreleasedCount = medals.length - ownCount;

  /// The pages that have a medal to show.
  late final List<MedalType> types = [
    for (final type in data.types)
      if (_typeIds.contains(type.id)) type,
  ];
  late final Set<String> _typeIds = {for (final medal in medals) medal.typeId};

  late final Map<String, String> _haystacks = {
    for (final medal in medals) medal.id: _haystack(medal),
  };

  bool _shows(String? unreleasedSource) =>
      _includeUnreleased || unreleasedSource == null;

  /// Null for an id nobody has and for a medal the user does not want to see.
  Medal? medal(String? id) {
    final medal = data.medal(id);
    return medal != null && _shows(medal.unreleasedSource) ? medal : null;
  }

  MedalSet? set(String? id) {
    final set = data.set(id);
    return set != null && _shows(set.unreleasedSource) ? set : null;
  }

  /// The set of the event [eventId]; null when it gives none.
  MedalSet? setOfEvent(String eventId) => set(data.setOfEvent(eventId)?.id);

  /// The medals of [set] in its order.
  List<Medal> medalsOf(MedalSet set) => [
        for (final medal in data.medalsOf(set))
          if (_shows(medal.unreleasedSource)) medal,
      ];

  /// The events [ids] name.
  List<MedalEvent> events(Iterable<String> ids) => [
        for (final id in ids)
          if (data.event(id) case final event?
              when _shows(event.unreleasedSource))
            event,
      ];

  /// The events that give [medal], by itself or with its set.
  List<MedalEvent> eventsOf(Medal medal) => events({
        ...medal.eventIds,
        ...?data.set(medal.setId)?.eventIds,
      });

  String typeName(Medal medal) => data.type(medal.typeId)?.name ?? medal.typeId;

  String _haystack(Medal medal) => [
        medal.name,
        medal.condition,
        data.set(medal.setId)?.name ?? '',
        for (final event in eventsOf(medal)) event.name,
        // A word of the search never contains a line break, so none can match
        // across two texts.
      ].map(searchFold).join('\n');

  static List<String> _wordsOf(String query) {
    final needle = searchFold(query);
    return needle.isEmpty ? const [] : needle.split(' ');
  }

  bool _matches(
    Medal medal,
    MedalsFilter filter,
    List<String> words,
    int now,
    bool Function(Medal medal) isCovered, {
    bool types = true,
    bool grades = true,
    bool traits = true,
  }) =>
      (!types || filter.types.isEmpty || filter.types.contains(medal.typeId)) &&
      (!grades ||
          filter.grades.isEmpty ||
          filter.grades.contains(medalGradeOf(medal))) &&
      (!traits ||
          filter.traits.isEmpty ||
          filter.traits.any((trait) => medalHasTrait(medal, trait, now))) &&
      // Found by its text, a covered medal would say what it covers.
      (words.isEmpty ||
          !isCovered(medal) && words.every(_haystacks[medal.id]!.contains));

  /// The medals [filter] leaves, in the codex's order.
  List<Medal> search(
    MedalsFilter filter, {
    required int now,
    required bool Function(Medal medal) isCovered,
  }) {
    final words = _wordsOf(filter.query);
    return [
      for (final medal in medals)
        if (_matches(medal, filter, words, now, isCovered)) medal,
    ];
  }

  /// [found] (from [search]) in the parts the codex shows: page by page, on
  /// each page its sets and then what is in none.
  List<MedalsSection> sections(List<Medal> found) {
    final bySet = <(String, String?), List<Medal>>{};
    final byType = <String, List<Medal>>{};
    for (final medal in found) {
      (bySet[(medal.typeId, medal.setId)] ??= []).add(medal);
      (byType[medal.typeId] ??= []).add(medal);
    }
    // In a set its own order holds.
    List<Medal>? medalsIn(MedalType type, MedalSet set) {
      final medals = bySet[(type.id, set.id)];
      if (medals == null) {
        return null;
      }
      final places = {
        for (final (index, id) in set.medalIds.indexed) id: index,
      };
      return medals..sort((a, b) => places[a.id]! - places[b.id]!);
    }

    final sections = <MedalsSection>[];
    for (final type in data.types) {
      final parts = [
        for (final set in data.sets)
          if (medalsIn(type, set) case final medals?)
            (set: set, medals: medals),
        if (bySet[(type.id, null)] case final medals?)
          (set: null, medals: medals),
      ];
      for (final (index, part) in parts.indexed) {
        sections.add(
          MedalsSection(
            type: type,
            set: part.set,
            medals: part.medals,
            startsType: index == 0,
            typeMedals: byType[type.id]!,
          ),
        );
      }
    }
    return sections;
  }

  /// Every value the codex has, in a fixed order, so that none moves or
  /// vanishes while filters are set.
  MedalsFacetCounts counts(
    MedalsFilter filter, {
    required int now,
    required bool Function(Medal medal) isCovered,
  }) {
    final words = _wordsOf(filter.query);
    final types = {for (final type in this.types) type.id: 0};
    final grades = {for (final grade in MedalGrade.values) grade: 0};
    final traits = {
      for (final trait in MedalTrait.values)
        if (trait != MedalTrait.unreleased || unreleasedCount > 0) trait: 0,
    };
    final aheadOnly = setEquals(filter.traits, {MedalTrait.unreleased});
    void count<K>(Map<K, int> counts, K key) {
      if (counts[key] case final value?) {
        counts[key] = value + 1;
      }
    }

    for (final medal in medals) {
      bool matches({
        bool types = true,
        bool grades = true,
        bool traits = true,
      }) =>
          _matches(
            medal,
            filter,
            words,
            now,
            isCovered,
            types: types,
            grades: grades,
            traits: traits,
          );
      if (medal.isUnreleased == aheadOnly) {
        if (matches(types: false)) {
          count(types, medal.typeId);
        }
        if (matches(grades: false)) {
          count(grades, medalGradeOf(medal));
        }
      }
      if (matches(traits: false)) {
        for (final trait in MedalTrait.values) {
          if (medalHasTrait(medal, trait, now)) {
            count(traits, trait);
          }
        }
      }
    }
    return MedalsFacetCounts(types: types, grades: grades, traits: traits);
  }
}
