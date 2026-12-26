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
