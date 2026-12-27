/// The data of the `gallery` pack: the story illustrations the game's own
/// gallery shows, grouped by story and filed under its storylines.
///
/// Texts are clean: line breaks are real ones and there is no markup.
library;

/// The episode an illustration belongs to.
final class GalleryEpisode {
  const GalleryEpisode({
    required this.id,
    required this.name,
    this.code = '',
    this.tag = '',
  });

  /// The last segment of the episode's script, by which the reader opens it
  /// (`level_main_14-20_beg`).
  final String id;
  final String name;

  /// `14-20`; empty for the episodes that stand between two operations.
  final String code;

  /// The game's word for before, after or between operations.
  final String tag;

  factory GalleryEpisode.fromJson(Object? json) {
    final list = json! as List;
    return GalleryEpisode(
      id: list[0] as String,
      code: list[1] as String,
      name: list[2] as String,
      tag: list[3] as String,
    );
  }

  Object toJson() => [id, code, name, tag];
}

/// One entry of the gallery: a title and a caption with its pictures.
final class GalleryIllustration {
  const GalleryIllustration({
    required this.id,
    required this.title,
    required this.caption,
    required this.pictures,
    this.episode,
  });

  final String id;
  final String title;
  final String caption;

  /// Image ids in the order to look at them; never empty. A picture the game
  /// puts together from parts stands here as its parts, in the game's order:
  /// from top to bottom, or from left to right. When the picture itself is
  /// none of its parts, it stands before them.
  final List<String> pictures;

  /// Null for the few the game names no episode for.
  final GalleryEpisode? episode;
}

/// The illustrations of one story: a chapter or an event.
final class GalleryGroup {
  GalleryGroup({
    required this.id,
    required this.name,
    required this.illustrations,
    this.setId,
  });

  /// `setId_mainline_0_1`.
  final String id;
  final String name;

  /// The story's id in the story list (`main_0`, `act9d0`); null when the
  /// game's tables do not say which story it is.
  final String? setId;

  /// In the game's order; never empty.
  final List<GalleryIllustration> illustrations;

  /// Number of the main story's chapter; null for other stories.
  late final int? chapter =
      int.tryParse(_chapterSet.firstMatch(setId ?? '')?[1] ?? '');

  late final int pictureCount = illustrations.fold(
    0,
    (count, illustration) => count + illustration.pictures.length,
  );

  static final _chapterSet = RegExp(r'^main_(\d+)$');

  factory GalleryGroup.fromJson(Object? json) {
    final map = json! as Map;
    final episodes = [
      for (final episode in map['episodes'] as List? ?? const [])
        GalleryEpisode.fromJson(episode),
    ];
    return GalleryGroup(
      id: map['id'] as String,
      name: map['name'] as String,
      setId: map['set'] as String?,
      illustrations: [
        for (final item in map['items'] as List)
          GalleryIllustration(
            id: (item as Map)['id'] as String,
            title: item['title'] as String,
            caption: item['text'] as String? ?? '',
            pictures: (item['pics'] as List).cast<String>(),
            episode: switch (item['ep']) {
              final int index => episodes[index],
              _ => null,
            },
          ),
      ],
    );
  }

  /// Several illustrations share an episode, so each is written once.
  Map<String, Object?> toJson() {
    final episodes = <String, GalleryEpisode>{};
    for (final illustration in illustrations) {
      if (illustration.episode case final episode?) {
        episodes.putIfAbsent(episode.id, () => episode);
      }
    }
    final ids = episodes.keys.toList();
    return {
      'id': id,
      'name': name,
      if (setId != null) 'set': setId,
      if (episodes.isNotEmpty)
        'episodes': [for (final episode in episodes.values) episode.toJson()],
      'items': [
        for (final illustration in illustrations)
          {
            'id': illustration.id,
            'title': illustration.title,
            if (illustration.caption.isNotEmpty) 'text': illustration.caption,
            'pics': illustration.pictures,
            if (illustration.episode case final episode?)
              'ep': ids.indexOf(episode.id),
          },
      ],
    };
  }
}

/// A storyline of the game with the stories in its order.
final class GalleryLine {
  const GalleryLine({
    required this.id,
    required this.name,
    required this.groups,
  });

  final String id;

  /// Empty for the stories the game files under no storyline.
  final String name;
  final List<GalleryGroup> groups;

  factory GalleryLine.fromJson(Object? json) {
    final map = json! as Map;
    return GalleryLine(
      id: map['id'] as String,
      name: map['name'] as String,
      groups: [
        for (final group in map['groups'] as List) GalleryGroup.fromJson(group),
      ],
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'groups': [for (final group in groups) group.toJson()],
      };
}

final class GalleryData {
  GalleryData({this.lines = const []});

  /// Without empty ones.
  final List<GalleryLine> lines;

  late final Map<String, GalleryGroup> _groups = {
    for (final line in lines)
      for (final group in line.groups) group.id: group,
  };

  GalleryGroup? group(String id) => _groups[id];

  factory GalleryData.fromJson(Map<String, Object?> json) => GalleryData(
        lines: [
          for (final line in json['lines'] as List? ?? const [])
            GalleryLine.fromJson(line),
        ],
      );

  Map<String, Object?> toJson() => {
        'lines': [for (final line in lines) line.toJson()],
      };
}
