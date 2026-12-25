/// The only parts of `handbook_info_table.json` the app reads: the key
/// order of `handbookDict` and each entry's `isLimited`. Upstream appends an
/// operator's entry when the operator is added to the game, so the key order
/// is the region's release order, oldest first. The rest of the entries
/// (profile texts, about 8 MB) is dropped as soon as these are read.
class RawHandbookInfoTable {
  const RawHandbookInfoTable({
    this.charIds = const [],
    this.limitedIds = const {},
  });

  /// Character ids in `handbookDict` key order, oldest first.
  final List<String> charIds;

  /// Ids of the operators the handbook marks as limited.
  final Set<String> limitedIds;

  factory RawHandbookInfoTable.fromJson(Map<String, Object?> json) {
    final dict = json['handbookDict'];
    return RawHandbookInfoTable(
      charIds: dict is Map ? List.unmodifiable(dict.keys.cast<String>()) : [],
      limitedIds: {
        if (dict is Map)
          for (final MapEntry(:key, :value) in dict.entries)
            if (key is String && value is Map && value['isLimited'] == true)
              key,
      },
    );
  }

  /// Release position per character id, counted from 1 so that higher is
  /// newer and 0 can stand for "not in the handbook".
  Map<String, int> releaseOrder() {
    return {
      for (var index = 0; index < charIds.length; index++)
        charIds[index]: index + 1,
    };
  }
}
