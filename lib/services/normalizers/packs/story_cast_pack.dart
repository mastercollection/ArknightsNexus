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
    final sets = <String, Map<String, Map<String, int>>>{};
    final total = <String, int>{};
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
        (sets[group.id] ??= {})[episode.script.split('/').last] = speakers;
        for (final MapEntry(key: name, value: lines) in speakers.entries) {
          total[name] = (total[name] ?? 0) + lines;
        }
      }
    }
    if (sets.isEmpty) {
      throw const ParseFailure('No script names a speaker');
    }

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
