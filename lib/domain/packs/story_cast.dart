/// The data of the `story_cast` pack: who speaks how many lines in which
/// episode, by the names the scripts give their speakers.
final class StoryCastData {
  const StoryCastData({
    this.names = const [],
    this.operators = const {},
    this.sets = const {},
  });

  /// Every speaker, the one with most lines first, as the scripts write it
  /// most often.
  final List<String> names;

  /// Index in [names] to the id of the operator with exactly that name.
  final Map<int, String> operators;

  /// Story set id to episode id to its speakers: index in [names], lines,
  /// index, lines, ...
  final Map<String, Map<String, List<int>>> sets;

  /// The sets [operatorId] speaks in under the operator's own name, most
  /// lines first; those with the same number in the order of [sets].
  List<StoryAppearance> ofOperator(String operatorId) {
    final indexes = {
      for (final MapEntry(key: index, value: id) in operators.entries)
        if (id == operatorId) index,
    };
    if (indexes.isEmpty) {
      return const [];
    }
    final result = <StoryAppearance>[];
    for (final MapEntry(key: setId, value: episodes) in sets.entries) {
      var lines = 0;
      var count = 0;
      for (final speakers in episodes.values) {
        final spoken = _pairs(speakers)
            .where((pair) => indexes.contains(pair.$1))
            .fold(0, (sum, pair) => sum + pair.$2);
        if (spoken > 0) {
          lines += spoken;
          count++;
        }
      }
      if (lines > 0) {
        result.add(
          StoryAppearance(setId: setId, episodes: count, lines: lines),
        );
      }
    }
    return _mostLinesFirst(result, (entry) => entry.lines);
  }

  /// The speakers of a set, most lines first; empty for a set without a
  /// script.
  List<StorySpeaker> ofSet(String setId) {
    final lines = <int, int>{};
    for (final speakers
        in sets[setId]?.values ?? const Iterable<List<int>>.empty()) {
      for (final (index, count) in _pairs(speakers)) {
        lines[index] = (lines[index] ?? 0) + count;
      }
    }
    return _mostLinesFirst(
      [
        for (final MapEntry(key: index, value: count) in lines.entries)
          if (index >= 0 && index < names.length)
            StorySpeaker(
              name: names[index],
              operatorId: operators[index],
              lines: count,
            ),
      ],
      (entry) => entry.lines,
    );
  }

  static Iterable<(int, int)> _pairs(List<int> speakers) sync* {
    for (var i = 0; i + 1 < speakers.length; i += 2) {
      yield (speakers[i], speakers[i + 1]);
    }
  }

  /// `List.sort` may swap equal entries.
  static List<T> _mostLinesFirst<T>(List<T> entries, int Function(T) lines) {
    final order = [for (var i = 0; i < entries.length; i++) i]..sort((a, b) {
        final byLines = lines(entries[b]).compareTo(lines(entries[a]));
        return byLines != 0 ? byLines : a.compareTo(b);
      });
    return [for (final index in order) entries[index]];
  }

  factory StoryCastData.fromJson(Map<String, Object?> json) {
    final names = json['names'];
    final operators = json['operators'];
    final sets = json['sets'];
    return StoryCastData(
      names: [
        if (names is List)
          for (final name in names) '$name',
      ],
      operators: {
        if (operators is Map)
          for (final MapEntry(:key, :value) in operators.entries)
            if (int.tryParse('$key') case final index?) index: '$value',
      },
      sets: {
        if (sets is Map)
          for (final MapEntry(key: setId, value: episodes) in sets.entries)
            if (episodes is Map)
              '$setId': {
                for (final MapEntry(key: id, value: speakers)
                    in episodes.entries)
                  '$id': [
                    if (speakers is List)
                      for (final number in speakers)
                        if (number is num) number.toInt(),
                  ],
              },
      },
    );
  }

  Map<String, Object?> toJson() => {
        'names': names,
        // `jsonEncode` takes no numbers as keys.
        'operators': {
          for (final MapEntry(:key, :value) in operators.entries) '$key': value,
        },
        'sets': sets,
      };
}

/// A story set an operator speaks in.
final class StoryAppearance {
  const StoryAppearance({
    required this.setId,
    required this.episodes,
    required this.lines,
  });

  final String setId;

  /// In how many of its episodes.
  final int episodes;
  final int lines;
}

/// Somebody who speaks in a story set.
final class StorySpeaker {
  const StorySpeaker({
    required this.name,
    this.operatorId,
    required this.lines,
  });

  final String name;

  /// Null for everybody who is no playable operator.
  final String? operatorId;
  final int lines;
}
