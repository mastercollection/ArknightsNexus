import '../../../../raw_models/rogue_topic_table.dart';

/// What the guide and the events of one theme both look up.
final class RogueTheme {
  RogueTheme(this.raw)
      : _baseRelics = _baseRelicsOf(raw),
        nodeTypeIds = _nodeTypeIdsOf(raw);

  final RawRogueDetail raw;

  /// By the id of any version of a graded collectible: the id of the first.
  final Map<String, String> _baseRelics;

  /// By node type: the one the guide lists for it. The table has some twice
  /// under two ids (`STORY`, `STORY_HIDDEN`) with the same text.
  final Map<String, String> nodeTypeIds;

  /// The collectible the guide lists for [itemId]; null for another item.
  String? relicOf(String itemId) {
    final item = raw.items[itemId];
    if (item == null || item.type != relicItemType || item.name.isEmpty) {
      return null;
    }
    return _baseRelics[itemId] ?? itemId;
  }

  /// The collectibles [text] names, in the order it does.
  List<String> relicsNamedIn(String text) {
    final pattern = _itemNamePattern;
    if (pattern == null) {
      return const [];
    }
    return {
      // A tag ends a word: English texts lack the space before some.
      for (final match in pattern.allMatches(text.replaceAll(_markup, '|')))
        if (_relicsByName[match[0]!] case final id?) id,
    }.toList();
  }

  static final _markup = RegExp('<@[^>]*>|</>');

  /// Null for a name that two collectibles share.
  late final _relicsByName = () {
    final byName = <String, String?>{};
    for (final item in raw.items.values) {
      if (relicOf(item.id) case final id?) {
        byName.update(
          item.name,
          (known) => known == id ? id : null,
          ifAbsent: () => id,
        );
      }
    }
    return byName;
  }();

  /// Any item's name, the longest first: a collectible's name can be a part
  /// of another item's (a theme 4 fragment has one in it), or in English of a
  /// longer word. A name of one letter would match too much.
  late final _itemNamePattern = () {
    final names = {
      for (final item in raw.items.values)
        if (item.name.length > 1) item.name,
    }.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    return names.isEmpty
        ? null
        : RegExp(
            '(?<![A-Za-z])(?:${names.map(RegExp.escape).join('|')})'
            '(?![A-Za-z])',
          );
  }();

  static const relicItemType = 'RELIC';

  static Map<String, String> _baseRelicsOf(RawRogueDetail raw) => {
        for (final group in raw.relicGrades)
          if (group.isNotEmpty)
            for (final version in group)
              version.relicId: sortedRelicGrades(group).first.relicId,
      };

  static Map<String, String> _nodeTypeIdsOf(RawRogueDetail raw) {
    final seen = <(String, String), String>{};
    return {
      for (final MapEntry(key: id, value: type) in raw.nodeTypes.entries)
        if (type.name.isNotEmpty)
          id: seen.putIfAbsent((type.name, type.description), () => id),
    };
  }
}

/// The versions of a collectible, the lowest grade first.
List<RawRogueRelicGrade> sortedRelicGrades(List<RawRogueRelicGrade> group) =>
    [...group]..sort((a, b) => a.grade.compareTo(b.grade));
