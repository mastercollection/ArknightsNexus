import 'dart:collection';

/// The part of a set that was read last.
final class StoryPlace {
  const StoryPlace(this.episodeId, {this.block = 0, this.finished = false});

  final String episodeId;

  /// The block of the script at the top of the page.
  final int block;

  /// The end of the episode was on the page.
  final bool finished;

  @override
  bool operator ==(Object other) =>
      other is StoryPlace &&
      other.episodeId == episodeId &&
      other.block == block &&
      other.finished == finished;

  @override
  int get hashCode => Object.hash(episodeId, block, finished);
}

/// What the story pages keep in `toolState['stories']`: how the reader shows
/// a script, and where each set was left. The sets have the same ids in
/// every region, so their places hold in all of them.
final class StoriesState {
  const StoriesState({
    this.fontSize = defaultFontSize,
    this.doctorName = '',
    this.scenePictures = false,
    this.places = const {},
  });

  static const defaultFontSize = 16;
  static const minFontSize = 13;
  static const maxFontSize = 24;

  /// Longer than any name the game accepts; the state has a size limit.
  static const maxDoctorName = 20;

  /// Our own number: with the longest ids some 16 KB, half of what a tool
  /// may keep.
  static const maxPlaces = 200;

  final int fontSize;

  /// Empty for the game's own word.
  final String doctorName;

  /// Whether a change of scene offers its background.
  final bool scenePictures;

  /// By set, the one read last at the end.
  final Map<String, StoryPlace> places;

  StoriesState copyWith({
    int? fontSize,
    String? doctorName,
    bool? scenePictures,
  }) =>
      StoriesState(
        fontSize: fontSize ?? this.fontSize,
        doctorName: doctorName ?? this.doctorName,
        scenePictures: scenePictures ?? this.scenePictures,
        places: places,
      );

  /// With [place] as the last one read; the oldest over [maxPlaces] go.
  StoriesState withPlace(String setId, StoryPlace place) {
    final next = LinkedHashMap.of(places)
      ..remove(setId)
      ..[setId] = place;
    while (next.length > maxPlaces) {
      next.remove(next.keys.first);
    }
    return StoriesState(
      fontSize: fontSize,
      doctorName: doctorName,
      scenePictures: scenePictures,
      places: next,
    );
  }

  /// Anything in [json] that makes no sense is left at its default: it may
  /// come from an imported file.
  factory StoriesState.fromJson(Map<String, Object?>? json) {
    var state = StoriesState(
      fontSize: switch (json?['font']) {
        final int size => size.clamp(minFontSize, maxFontSize),
        _ => defaultFontSize,
      },
      doctorName: switch (json?['doctor']) {
        final String name => cleanDoctorName(name),
        _ => '',
      },
      scenePictures: json?['scenes'] == true,
    );
    if (json?['sets'] case final List<Object?> sets) {
      for (final entry in sets) {
        if (entry
            case [final String setId, final String episodeId, final int block]
            when block >= -1) {
          state = state.withPlace(
            setId,
            block < 0
                ? StoryPlace(episodeId, finished: true)
                : StoryPlace(episodeId, block: block),
          );
        }
      }
    }
    return state;
  }

  /// A place is `[set, episode, block]`, with -1 for a finished episode: the
  /// block is of no use then. A list, because the order counts.
  Map<String, Object?> toJson() => {
        if (fontSize != defaultFontSize) 'font': fontSize,
        if (doctorName.isNotEmpty) 'doctor': doctorName,
        if (scenePictures) 'scenes': true,
        if (places.isNotEmpty)
          'sets': [
            for (final MapEntry(:key, :value) in places.entries)
              [key, value.episodeId, value.finished ? -1 : value.block],
          ],
      };
}

/// [name] on one line, within [StoriesState.maxDoctorName] characters.
String cleanDoctorName(String name) {
  final line = name.replaceAll(RegExp(r'\s+'), ' ').trim();
  return String.fromCharCodes(line.runes.take(StoriesState.maxDoctorName))
      .trim();
}
