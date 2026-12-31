import '../../../domain/packs/autochess.dart';

/// What a list of the guide is narrowed to.
final class GuideFilter {
  const GuideFilter({this.query = '', this.chosen = const {}});

  final String query;

  /// The chosen values by [GuideFacet.id].
  final Map<String, Set<String>> chosen;

  Set<String> of(String facetId) => chosen[facetId] ?? const {};

  int get activeCount =>
      chosen.values.fold(0, (count, values) => count + values.length);

  GuideFilter withQuery(String query) =>
      GuideFilter(query: query, chosen: chosen);

  GuideFilter withChosen(String facetId, Set<String> values) =>
      GuideFilter(query: query, chosen: {...chosen, facetId: values});
}

/// A way to narrow a list of [T]: an entry stays with one of the chosen
/// values.
final class GuideFacet<T> {
  const GuideFacet({
    required this.id,
    required this.label,
    required this.options,
    required this.valuesOf,
  });

  final String id;
  final String label;

  /// Each value with its name.
  final List<(String value, String label)> options;
  final Iterable<String> Function(T entry) valuesOf;
}

/// The entries that are left, and how many each option of a facet would
/// leave of what the other facets let through.
final class GuideView<T> {
  const GuideView({required this.entries, required this.counts});

  final List<T> entries;
  final Map<String, Map<String, int>> counts;
}

GuideView<T> applyGuideFilter<T>(
  List<T> entries,
  List<GuideFacet<T>> facets,
  GuideFilter filter, {
  required String Function(T entry) textOf,
}) {
  final query = filter.query.trim().toLowerCase();
  final found = query.isEmpty
      ? entries
      : [
          for (final entry in entries)
            if (autochessPlainText(textOf(entry)).toLowerCase().contains(query))
              entry,
        ];
  bool passes(T entry, {GuideFacet<T>? except}) => facets.every((facet) {
        final chosen = filter.of(facet.id);
        return identical(facet, except) ||
            chosen.isEmpty ||
            facet.valuesOf(entry).any(chosen.contains);
      });

  final counts = <String, Map<String, int>>{};
  for (final facet in facets) {
    final byValue = {for (final (value, _) in facet.options) value: 0};
    for (final entry in found) {
      if (passes(entry, except: facet)) {
        for (final value in facet.valuesOf(entry).toSet()) {
          byValue.update(value, (count) => count + 1, ifAbsent: () => 1);
        }
      }
    }
    counts[facet.id] = byValue;
  }
  return GuideView(
    entries: [
      for (final entry in found)
        if (passes(entry)) entry,
    ],
    counts: counts,
  );
}

final _markup = RegExp(r'<[@$][^<>]*>|</>|<color[^>]*>|</color>');

/// [text] without the markup of the game and on one line.
String autochessPlainText(String text) =>
    text.replaceAll(_markup, '').replaceAll(RegExp(r'\s*\n\s*'), ' ').trim();

/// The numbers of a bond's text by themselves, with as many digits as they
/// have: `0.9%`, `0.025%`, `5000`.
String autochessValue(double value, {required bool percent}) {
  final clean =
      double.parse((value * (percent ? 100 : 1)).toStringAsPrecision(10));
  final text =
      clean == clean.roundToDouble() ? '${clean.toInt()}' : clean.toString();
  return percent ? '$text%' : text;
}

/// The skills of [band] that say something its own text does not: for many
/// strategies the table has the text of the skill twice, now and then with
/// what it costs in brackets.
List<AutochessBandSkill> autochessOwnSkillTexts(AutochessBand band) {
  final text = _comparable(band.text);
  return [
    for (final skill in band.skills)
      if (!text.startsWith(_comparable(skill.text))) skill,
  ];
}

final _brackets = RegExp('[（(][^（）()]*[)）]');

String _comparable(String text) => autochessPlainText(text)
    .replaceAll(_brackets, '')
    .replaceAll(RegExp(r'\s'), '');
