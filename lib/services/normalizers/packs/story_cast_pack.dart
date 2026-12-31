import '../../../core/errors/app_failure.dart';
import '../../../data_sources/arknights_data_source.dart';
import '../../../domain/packs/pack_spec.dart';
import '../../../domain/packs/story_cast.dart';
import '../../../raw_models/character.dart';
import '../../../raw_models/stories_review_table.dart';
import 'story_cast/story_speakers.dart';

/// Who speaks in which story; see [StoryCastData].
const storyCastPack = StoryCastPackSpec();

const _reviewTable = 'story_review_table.json';

/// Reads every script of the story archive, so the generator needs the
/// region's `gamedata/story` folder.
final class StoryCastPackSpec extends PackSpec<StoryCastData> {
  const StoryCastPackSpec();

  @override
  String get id => 'story_cast';

  @override
  int get formatVersion => 1;

  @override
  int get buildRevision => 2;

  @override
  bool get needsScripts => true;

  /// Only the region's own stories: a name is matched with the operators of
  /// the same region.
  @override
  List<String> get tables =>
      const [_reviewTable, ArknightsDataSource.characterTableFile];

  @override
  Map<String, StoryCastData> normalize(PackInput input) {
    final scripts = input.scripts;
    if (scripts == null) {
      throw const ParseFailure('The story scripts are missing');
    }

    // Set to episode to speaker to lines. An episode has the id the `stories`
    // pack gives it.
    final written = <String, Map<String, Map<String, int>>>{};
    for (final group
        in rawStoryGroups(input.tables[_reviewTable] ?? const {}).values) {
      for (final episode in group.episodes) {
        // Six stories of `act13mini` have no script in any region.
        final script =
            episode.script.isEmpty ? null : scripts.read(episode.script);
        final speakers =
            script == null ? const <String, int>{} : storySpeakers(script);
        if (speakers.isEmpty) {
          continue;
        }
        (written[group.id] ??= {})[episode.script.split('/').last] = speakers;
      }
    }
    if (written.isEmpty) {
      throw const ParseFailure('No script names a speaker');
    }

    final sets = _oneSpellingEach(written);
    final total =
        _sum([for (final episodes in sets.values) ...episodes.values]);
    final names = _mostLinesFirst(total);
    final indexes = {for (final (index, name) in names.indexed) name: index};
    final operators = _operatorsByName(
      RawCharacterTable.fromJson(
        input.tables[ArknightsDataSource.characterTableFile] ?? const {},
      ),
    );
    return {
      '': StoryCastData(
        names: names,
        operators: {
          for (final (index, name) in names.indexed)
            if (operators[name] case final id?) index: id,
        },
        sets: {
          for (final MapEntry(key: setId, value: episodes) in sets.entries)
            setId: {
              for (final MapEntry(key: id, value: speakers) in episodes.entries)
                id: [
                  for (final name in _mostLinesFirst(speakers)) ...[
                    indexes[name]!,
                    speakers[name]!,
                  ],
                ],
            },
        },
      ),
    };
  }

  /// [sets] with one name for what the scripts spell in several ways: with
  /// full-width or plain signs anywhere, and with other capitals within one
  /// set only. In TW `FROST` is an operator and `Frost` somebody else, who
  /// share no set.
  static Map<String, Map<String, Map<String, int>>> _oneSpellingEach(
    Map<String, Map<String, Map<String, int>>> sets,
  ) {
    final byWidth = _spellings(
      _sum([for (final episodes in sets.values) ...episodes.values]),
      _plainWidth,
    );
    return {
      for (final MapEntry(key: setId, value: episodes) in sets.entries)
        setId: () {
          final plain = {
            for (final MapEntry(key: id, value: speakers) in episodes.entries)
              id: _renamed(speakers, byWidth),
          };
          final byCase =
              _spellings(_sum(plain.values), (name) => name.toLowerCase());
          return {
            for (final MapEntry(key: id, value: speakers) in plain.entries)
              id: _renamed(speakers, byCase),
          };
        }(),
    };
  }

  static Map<String, int> _sum(Iterable<Map<String, int>> parts) {
    final sum = <String, int>{};
    for (final part in parts) {
      for (final MapEntry(key: name, value: lines) in part.entries) {
        sum[name] = (sum[name] ?? 0) + lines;
      }
    }
    return sum;
  }

  /// Every name of [lines] to the one with most lines among those with the
  /// same [key].
  static Map<String, String> _spellings(
    Map<String, int> lines,
    String Function(String name) key,
  ) {
    final chosen = <String, String>{};
    for (final name in _mostLinesFirst(lines)) {
      chosen.putIfAbsent(key(name), () => name);
    }
    return {for (final name in lines.keys) name: chosen[key(name)]!};
  }

  static Map<String, int> _renamed(
    Map<String, int> speakers,
    Map<String, String> names,
  ) =>
      _sum([
        for (final MapEntry(key: name, value: lines) in speakers.entries)
          {names[name]!: lines},
      ]);

  /// [name] with the full-width forms of the ASCII signs (U+FF01 to U+FF5E)
  /// as plain ones.
  static String _plainWidth(String name) => String.fromCharCodes([
        for (final rune in name.runes)
          rune >= 0xFF01 && rune <= 0xFF5E ? rune - 0xFEE0 : rune,
      ]);

  /// The names of [lines], the one with most first; those with the same
  /// number in the order they first speak.
  static List<String> _mostLinesFirst(Map<String, int> lines) {
    final order = [
      for (final (index, entry) in lines.entries.indexed)
        (name: entry.key, lines: entry.value, index: index),
    ]..sort((a, b) {
        final byLines = b.lines.compareTo(a.lines);
        return byLines != 0 ? byLines : a.index.compareTo(b.index);
      });
    return [for (final entry in order) entry.name];
  }

  /// The operators a player can own, by name: the reserve operators share
  /// theirs with one of them each. A name two operators have is nobody's.
  static Map<String, String> _operatorsByName(RawCharacterTable table) {
    final byName = <String, String>{};
    final shared = <String>{};
    for (final MapEntry(key: id, value: character)
        in table.characters.entries) {
      final name = character.name.trim();
      if (name.isEmpty ||
          character.isNotObtainable ||
          character.profession == 'TOKEN' ||
          character.profession == 'TRAP') {
        continue;
      }
      if (byName.containsKey(name)) {
        shared.add(name);
      }
      byName[name] = id;
    }
    shared.forEach(byName.remove);
    return byName;
  }

  @override
  Map<String, Object?> encode(StoryCastData data) => data.toJson();

  @override
  StoryCastData decode(Map<String, Object?> json) =>
      StoryCastData.fromJson(json);
}
