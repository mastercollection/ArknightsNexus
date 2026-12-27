import '../../domain/packs/stories.dart';
import '../search/search_match.dart' show searchFold, searchSpellings;
import 'stories_providers.dart';

/// A set the list's search found, with the episodes it found in it; none when
/// the set itself matches.
typedef StoryMatch = ({StorySet set, List<StoryEpisode> episodes});

/// The region's own sets of [kind] in the order the page lists them: as the
/// pack has them, the stories of operators by the operators' names.
List<StorySet> storySetsOf(
  StoriesData data,
  StoryKind kind,
  StoryOperators operators,
) {
  final sets = data.ofKind(kind).toList();
  if (kind != StoryKind.record) {
    return sets;
  }
  // A list sort is not stable, and an operator can have several stories.
  final keyed = [
    for (final (index, set) in sets.indexed)
      (operators.byId[set.operatorId]?.name, index, set),
  ]..sort((a, b) {
      final (nameA, indexA, _) = a;
      final (nameB, indexB, _) = b;
      if (nameA == null || nameB == null) {
        return nameA == nameB ? indexA - indexB : (nameA == null ? 1 : -1);
      }
      final order = nameA.toLowerCase().compareTo(nameB.toLowerCase());
      return order != 0 ? order : indexA - indexB;
    });
  return [for (final (_, _, set) in keyed) set];
}

/// The sets of [sets] whose name, chapter or operator, or the code or name of
/// an episode, contains [query].
List<StoryMatch> searchStories(
  Iterable<StorySet> sets,
  String query,
  StoryOperators operators, {
  List<String> Function(int chapter)? chapterNames,
}) {
  final needle = searchFold(query);
  if (needle.isEmpty) {
    return const [];
  }
  bool matches(String text) =>
      text.isNotEmpty &&
      searchSpellings(searchFold(text)).any((text) => text.contains(needle));
  // Of a code its start counts: `1-1` is no place to list `11-1`.
  bool hasCode(String code) => searchFold(code).startsWith(needle);

  final found = <StoryMatch>[];
  for (final set in sets) {
    final chapter = set.chapter;
    if (matches(set.name) ||
        (chapter != null &&
            [
              // As the game writes it on the chapter's cover.
              'EPISODE ${chapter.toString().padLeft(2, '0')}',
              ...?chapterNames?.call(chapter),
            ].any(matches)) ||
        matches(operators.byId[set.operatorId]?.name ?? '')) {
      found.add((set: set, episodes: const []));
      continue;
    }
    final episodes = [
      for (final episode in set.episodes)
        if (hasCode(episode.code) || matches(episode.name)) episode,
    ];
    if (episodes.isNotEmpty) {
      found.add((set: set, episodes: episodes));
    }
  }
  return found;
}
