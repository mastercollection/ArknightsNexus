import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data_sources/region_code.dart';
import '../../domain/operator.dart';
import '../../i18n/nexus_i18n.dart';
import 'region_async.dart';
import 'region_snapshot_providers.dart';

/// Normalizes a search box value for [operatorMatchesQuery]: trimmed, lower
/// case, with runs of white space (also the no-break space some game names
/// carry) as one space.
String operatorSearchNeedle(String query) => _fold(query);

String _fold(String text) =>
    text.replaceAll(_whitespace, ' ').trim().toLowerCase();

final _whitespace = RegExp(r'[\s\u00a0]+');

/// What only an operator's detail names: its skills and talents. The list
/// search reads them from the snapshot ([operatorSearchNamesProvider]).
class OperatorSearchNames {
  const OperatorSearchNames({this.skills = const [], this.talents = const []});

  /// Each skill and each talent once, in the game's order.
  factory OperatorSearchNames.of(OperatorDetail operator) {
    return OperatorSearchNames(
      skills: {for (final skill in operator.skills) skill.name}.toList(),
      talents: {for (final talent in operator.talents) talent.name}.toList(),
    );
  }

  final List<String> skills;
  final List<String> talents;
}

/// The part of an operator a search can match, best first: a search lists
/// name matches before the others.
enum OperatorSearchField {
  name,
  codename,
  profession,
  branch,
  tag,
  term,
  affiliation,
  skill,
  talent,
}

/// How a needle matched an operator.
class OperatorSearchHit {
  const OperatorSearchHit(
    this.field, {
    this.exact = false,
    this.prefix = false,
  });

  /// The weakest field a word of the needle needed.
  final OperatorSearchField field;

  /// The needle is the whole name or code name.
  final bool exact;

  /// The name or code name starts with the needle.
  final bool prefix;

  /// The name or the code name matched: these come first in a result list.
  bool get isName =>
      field == OperatorSearchField.name ||
      field == OperatorSearchField.codename;

  /// Lower is better: a whole name, a name starting with the needle, a name
  /// containing it, then the other fields in [OperatorSearchField] order.
  int get rank {
    if (!isName) {
      return 3 + field.index;
    }
    return exact ? 0 : (prefix ? 1 : 2);
  }
}

/// Operator search of the list and the plan picker: [needle] (see
/// [operatorSearchNeedle]) matches the name, the code name, the raw and the
/// translated profession (e.g. "메딕"), the branch, recruitment tags, status
/// term names, teams, nations and groups, and with [names] also skill and
/// talent names. Every word of the needle has to match something. An empty
/// needle matches everything.
bool operatorMatchesQuery(
  OperatorSummary operator,
  String needle,
  NexusI18n i18n, {
  OperatorSearchNames? names,
}) {
  if (needle.isEmpty) {
    return true;
  }
  return _SearchEntry(operator, i18n, names).hit(needle) != null;
}

/// How [needle] matches [operator], or null when it does not (an empty
/// needle included). See [operatorMatchesQuery].
OperatorSearchHit? operatorSearchHit(
  OperatorSummary operator,
  String needle,
  NexusI18n i18n, {
  OperatorSearchNames? names,
}) {
  if (needle.isEmpty) {
    return null;
  }
  return _SearchEntry(operator, i18n, names).hit(needle);
}

/// What a suggestion stands for, in the order the dropdown lists them.
enum OperatorSuggestionKind {
  operator,
  profession,
  branch,
  tag,
  term,
  affiliation,
  skill,
  talent,
}

/// One line of the search dropdown.
class OperatorSuggestion {
  const OperatorSuggestion({
    required this.kind,
    required this.label,
    required this.value,
    this.operator,
    this.operatorCount = 0,
  });

  final OperatorSuggestionKind kind;

  /// The matched text, as the data spells it.
  final String label;

  /// The operator id, the raw profession, the branch id, the tag, the term
  /// name or the faction id: what the list filters by. For a skill or a
  /// talent it is the name itself.
  final String value;

  /// The operator of an [OperatorSuggestionKind.operator] line, and of a
  /// skill or talent only one operator has.
  final OperatorSummary? operator;

  /// How many operators the line stands for.
  final int operatorCount;

  @override
  String toString() => label;
}

/// The searchable text of a list of operators, folded once so every
/// keystroke only compares strings.
class OperatorSearchIndex {
  /// [forms] holds the ids among [operators] that are a further class of
  /// another one (Amiya's). They are found like the others, but the counts
  /// of the dropdown leave them out: nobody has one operator more by them.
  OperatorSearchIndex(
    Iterable<OperatorSummary> operators,
    NexusI18n i18n, {
    Map<String, OperatorSearchNames> names = const {},
    this.forms = const {},
  }) : _entries = {
          for (final operator in operators)
            operator.id: _SearchEntry(operator, i18n, names[operator.id]),
        };

  final Map<String, _SearchEntry> _entries;
  final Set<String> forms;

  /// How [needle] matches the operator, or null when it does not (or the
  /// operator is not in the index). An empty needle matches nothing here:
  /// callers skip the search for it.
  OperatorSearchHit? hit(String operatorId, String needle) {
    if (needle.isEmpty) {
      return null;
    }
    return _entries[operatorId]?.hit(needle);
  }

  /// Up to [limit] dropdown lines for [needle]: operators whose name or
  /// code name matches (names starting with it first), then professions,
  /// branches, recruitment tags, status terms and factions, then skills and
  /// talents. Each kind gets a few lines so one kind does not fill the
  /// dropdown. [include] leaves operators out (the ones a preference
  /// hides).
  List<OperatorSuggestion> suggestions(
    String needle, {
    int limit = 8,
    bool Function(OperatorSummary operator)? include,
  }) {
    if (needle.isEmpty || limit <= 0) {
      return const [];
    }
    final operators = <(int, OperatorSuggestion)>[];
    final grouped = <OperatorSuggestionKind, Map<String, _Group>>{};

    void collect(
      OperatorSuggestionKind kind,
      _SearchEntry entry,
      List<_Text> texts, [
      List<String>? values,
    ]) {
      for (final (index, text) in texts.indexed) {
        if (!text.folded.contains(needle)) {
          continue;
        }
        final value = values == null ? text.raw : values[index];
        final group = grouped
            .putIfAbsent(kind, () => {})
            .putIfAbsent(value, () => _Group(text, needle));
        if (forms.contains(entry.operator.id)) {
          group.forms.add(entry.operator);
        } else {
          group.operators.add(entry.operator);
        }
      }
    }

    for (final entry in _entries.values) {
      if (include != null && !include(entry.operator)) {
        continue;
      }
      final byName = entry.nameHit(needle);
      if (byName != null) {
        operators.add(
          (
            byName.rank * 2 +
                (byName.field == OperatorSearchField.name ? 0 : 1),
            OperatorSuggestion(
              kind: OperatorSuggestionKind.operator,
              label: entry.operator.name,
              value: entry.operator.id,
              operator: entry.operator,
              operatorCount: 1,
            ),
          ),
        );
      }
      collect(OperatorSuggestionKind.skill, entry, entry.skills);
      collect(OperatorSuggestionKind.talent, entry, entry.talents);
      if (forms.contains(entry.operator.id)) {
        // The other lines are filters, which count and list operators.
        continue;
      }
      collect(
        OperatorSuggestionKind.profession,
        entry,
        [entry.professionLabel],
        [entry.operator.profession],
      );
      collect(
        OperatorSuggestionKind.branch,
        entry,
        [entry.branch],
        [entry.branchValue],
      );
      collect(OperatorSuggestionKind.tag, entry, entry.tags);
      collect(OperatorSuggestionKind.term, entry, entry.terms);
      collect(
        OperatorSuggestionKind.affiliation,
        entry,
        entry.affiliations,
        entry.affiliationValues,
      );
    }

    // The list's own order (newest first) breaks ties.
    final ranked = [
      for (final (index, (rank, suggestion)) in operators.indexed)
        (rank, index, suggestion),
    ]..sort((a, b) {
        final byRank = a.$1.compareTo(b.$1);
        return byRank != 0 ? byRank : a.$2.compareTo(b.$2);
      });

    final result = <OperatorSuggestion>[
      for (final (_, _, suggestion) in ranked.take(_operatorLines)) suggestion,
    ];
    for (final kind in OperatorSuggestionKind.values) {
      final groups = grouped[kind];
      if (groups == null) {
        continue;
      }
      final lines = [
        for (final MapEntry(key: value, value: group) in groups.entries)
          (group, value),
      ]..sort((a, b) {
          final byPrefix = (a.$1.prefix ? 0 : 1) - (b.$1.prefix ? 0 : 1);
          if (byPrefix != 0) {
            return byPrefix;
          }
          final byCount = b.$1.named.length.compareTo(a.$1.named.length);
          return byCount != 0
              ? byCount
              : a.$1.text.folded.compareTo(b.$1.text.folded);
        });
      for (final (group, value) in lines.take(_otherLines)) {
        result.add(
          OperatorSuggestion(
            kind: kind,
            label: group.text.raw,
            value: value,
            operator: group.named.length == 1 ? group.named.first : null,
            operatorCount: group.named.length,
          ),
        );
      }
    }
    return result.length <= limit ? result : result.sublist(0, limit);
  }

  static const _operatorLines = 4;
  static const _otherLines = 2;
}

/// Skill and talent names by operator id, from the region's cached
/// snapshot; empty until the region has data. Loading it decodes the whole
/// snapshot (on a background isolate on native builds), so the list shows
/// first and the search widens when this arrives.
final operatorSearchNamesOfProvider =
    FutureProvider.family<Map<String, OperatorSearchNames>, RegionCode>(
        (ref, region) async {
  final snapshot = await ref.watch(regionSnapshotOfProvider(region).future);
  return {
    for (final operator in snapshot?.operators ?? const <OperatorDetail>[])
      operator.id: OperatorSearchNames.of(operator),
  };
});

/// [operatorSearchNamesOfProvider] of the selected region.
final operatorSearchNamesProvider =
    ofSelectedRegion(operatorSearchNamesOfProvider);

class _Text {
  _Text(this.raw) : folded = _fold(raw);

  final String raw;
  final String folded;
}

class _Group {
  _Group(this.text, String needle) : prefix = text.folded.startsWith(needle);

  final _Text text;
  final bool prefix;
  final operators = <OperatorSummary>[];
  final forms = <OperatorSummary>[];

  /// Who the line stands for: the forms only where no operator has it.
  List<OperatorSummary> get named => operators.isEmpty ? forms : operators;
}

class _SearchEntry {
  _SearchEntry(this.operator, NexusI18n i18n, OperatorSearchNames? names)
      : name = _Text(operator.name),
        codename = _Text(operator.codename),
        professionRaw = _Text(operator.profession),
        professionLabel = _Text(i18n.profession(operator.profession)),
        branch = _Text(operator.branch),
        tags = [for (final tag in operator.tags) _Text(tag)],
        terms = [for (final term in operator.baTags) _Text(term)],
        affiliations = [
          for (final name in operator.nations) _Text(name),
          for (final name in operator.groups) _Text(name),
          for (final name in operator.teams) _Text(name),
        ],
        skills = [
          for (final skill in names?.skills ?? const <String>[]) _Text(skill),
        ],
        talents = [
          for (final talent in names?.talents ?? const <String>[])
            _Text(talent),
        ];

  final OperatorSummary operator;
  final _Text name;
  final _Text codename;
  final _Text professionRaw;
  final _Text professionLabel;
  final _Text branch;
  final List<_Text> tags;
  final List<_Text> terms;
  final List<_Text> affiliations;
  final List<_Text> skills;
  final List<_Text> talents;

  /// The branch id the list filters by; the name when the data has no id.
  String get branchValue {
    final id = operator.facets.subProfessionId;
    return id.isEmpty ? operator.branch : id;
  }

  /// The faction ids in the order of [affiliations]; a name stands in for
  /// an id the data does not carry.
  List<String> get affiliationValues {
    final facets = operator.facets;
    return [
      for (final (index, name) in operator.nations.indexed)
        index == 0 ? facets.nationId ?? name : name,
      for (final (index, name) in operator.groups.indexed)
        index == 0 ? facets.groupId ?? name : name,
      for (final (index, name) in operator.teams.indexed)
        index == 0 ? facets.teamId ?? name : name,
    ];
  }

  /// A hit on the name or the code name by the whole needle.
  OperatorSearchHit? nameHit(String needle) {
    for (final (field, text) in [
      (OperatorSearchField.name, name),
      (OperatorSearchField.codename, codename),
    ]) {
      if (text.folded.isEmpty || !text.folded.contains(needle)) {
        continue;
      }
      return OperatorSearchHit(
        field,
        exact: text.folded == needle,
        prefix: text.folded.startsWith(needle),
      );
    }
    return null;
  }

  OperatorSearchHit? hit(String needle) {
    final whole = nameHit(needle) ?? _fieldHit(needle);
    if (whole != null || !needle.contains(' ')) {
      return whole;
    }
    // Several words: each has to match something ("캐스터 기절"), and the
    // weakest match says how good the result is.
    OperatorSearchHit? weakest;
    for (final word in needle.split(' ')) {
      final hit = nameHit(word) ?? _fieldHit(word);
      if (hit == null) {
        return null;
      }
      if (weakest == null || hit.field.index > weakest.field.index) {
        weakest = hit;
      }
    }
    // Words scattered over a name are a name match, but not its start.
    return weakest == null ? null : OperatorSearchHit(weakest.field);
  }

  OperatorSearchHit? _fieldHit(String needle) {
    bool any(List<_Text> texts) =>
        texts.any((text) => text.folded.contains(needle));
    if (professionRaw.folded.contains(needle) ||
        professionLabel.folded.contains(needle)) {
      return const OperatorSearchHit(OperatorSearchField.profession);
    }
    if (branch.folded.contains(needle)) {
      return const OperatorSearchHit(OperatorSearchField.branch);
    }
    if (any(tags)) {
      return const OperatorSearchHit(OperatorSearchField.tag);
    }
    if (any(terms)) {
      return const OperatorSearchHit(OperatorSearchField.term);
    }
    if (any(affiliations)) {
      return const OperatorSearchHit(OperatorSearchField.affiliation);
    }
    if (any(skills)) {
      return const OperatorSearchHit(OperatorSearchField.skill);
    }
    if (any(talents)) {
      return const OperatorSearchHit(OperatorSearchField.talent);
    }
    return null;
  }
}
