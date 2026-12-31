/// The data of the `gallery` pack: the story illustrations the game's own
/// gallery shows, grouped by story and filed under its storylines.
///
/// A story only a region ahead has stands here with that region's texts and
/// says so ([GalleryGroup.unreleasedSource]).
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

/// One picture to look at: usually one image, else the images it is put
/// together from, which join without a gap.
final class GalleryPage {
  const GalleryPage(this.parts, {this.vertical = false});

  /// Image ids from left to right, or from top to bottom when [vertical].
  final List<String> parts;
  final bool vertical;

  bool get isJoined => parts.length > 1;

  /// An image alone is its id, joined ones are a list that begins with their
  /// direction.
  static GalleryPage _fromJson(Object? json) => switch (json) {
        [final String direction, ...final parts] =>
          GalleryPage(parts.cast<String>(), vertical: direction == _down),
        _ => GalleryPage([json! as String]),
      };

  Object _toJson() =>
      isJoined ? [vertical ? _down : _across, ...parts] : parts.single;

  static const _down = 'v';
  static const _across = 'h';
}

/// One entry of the gallery: a title and a caption with its pictures.
final class GalleryIllustration {
  const GalleryIllustration({
    required this.id,
    required this.title,
    required this.caption,
    required this.pictures,
    this.joined = const [],
    this.episode,
  });

  final String id;
  final String title;
  final String caption;

  /// Every image, by id, in the order to look at them; never empty. A picture
  /// the game puts together from parts stands here as its parts.
  final List<String> pictures;

  /// Which of [pictures] join into one, each a run of them.
  final List<GalleryPage> joined;

  /// [pictures] as they are looked at: with the parts of one as one.
  List<GalleryPage> get pages {
    final byFirst = {for (final page in joined) page.parts.first: page};
    final pages = <GalleryPage>[];
    for (var i = 0; i < pictures.length; i += pages.last.parts.length) {
      pages.add(byFirst[pictures[i]] ?? GalleryPage([pictures[i]]));
    }
    return pages;
  }

  /// Null for the few the game names no episode for.
  final GalleryEpisode? episode;

  factory GalleryIllustration._fromJson(
    Map<Object?, Object?> json,
    List<GalleryEpisode> episodes,
  ) {
    final pages = [
      for (final page in json['pics']! as List) GalleryPage._fromJson(page),
    ];
    return GalleryIllustration(
      id: json['id']! as String,
      title: json['title']! as String,
      caption: json['text'] as String? ?? '',
      pictures: [for (final page in pages) ...page.parts],
      joined: [
        for (final page in pages)
          if (page.isJoined) page,
      ],
      episode: switch (json['ep']) {
        final int index => episodes[index],
        _ => null,
      },
    );
  }
}

/// The illustrations of one story: a chapter or an event.
final class GalleryGroup {
  GalleryGroup({
    required this.id,
    required this.name,
    required this.illustrations,
    this.setId,
    this.unreleasedSource,
  });

  /// `setId_mainline_0_1`.
  final String id;
  final String name;

  /// The story's id in the story list (`main_0`, `act9d0`); null when the
  /// game's tables do not say which story it is.
  final String? setId;

  /// In the game's order; never empty.
  final List<GalleryIllustration> illustrations;

  /// The region ahead whose texts these are ('cn'); null for a story the
  /// region has itself.
  final String? unreleasedSource;

  /// Number of the main story's chapter; null for other stories.
  late final int? chapter =
      int.tryParse(_chapterSet.firstMatch(setId ?? '')?[1] ?? '');

  /// Images to load: the parts of a picture count one by one.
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
      unreleasedSource: map['source'] as String?,
      illustrations: [
        for (final item in map['items'] as List)
          GalleryIllustration._fromJson(item as Map, episodes),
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
      if (unreleasedSource != null) 'source': unreleasedSource,
      if (episodes.isNotEmpty)
        'episodes': [for (final episode in episodes.values) episode.toJson()],
      'items': [
        for (final illustration in illustrations)
          {
            'id': illustration.id,
            'title': illustration.title,
            if (illustration.caption.isNotEmpty) 'text': illustration.caption,
            'pics': [for (final page in illustration.pages) page._toJson()],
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

  /// The stories the region has itself.
  List<GalleryGroup> get released => [
        for (final group in groups)
          if (group.unreleasedSource == null) group,
      ];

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

  /// This without the stories only a region ahead has, for a page that hides
  /// unreleased content.
  late final GalleryData released =
      _groups.values.every((group) => group.unreleasedSource == null)
          ? this
          : GalleryData(
              lines: [
                for (final line in lines)
                  if (line.released.isNotEmpty)
                    GalleryLine(
                      id: line.id,
                      name: line.name,
                      groups: line.released,
                    ),
              ],
            );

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
