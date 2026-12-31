/// The data of the `stories` pack: the story archive of a region (which sets
/// there are, their episodes, what the game says about them) and the game's
/// storylines. The scripts and synopses themselves are files of their own,
/// fetched one by one (`StoryService`).
///
/// A set only a region ahead has stands here with that region's texts and
/// says so ([StorySet.unreleasedSource]).
///
/// Times are epoch seconds.
library;

/// The groups of the archive.
enum StoryKind {
  /// A chapter of the main story.
  main,

  /// An event with a story of its own.
  event,

  /// A collection of short stories (`MINI_ACTIVITY`).
  mini,

  /// A story of an operator.
  record;

  static StoryKind parse(Object? name) =>
      values.where((kind) => kind.name == name).firstOrNull ?? event;
}

/// One script of a set.
final class StoryEpisode {
  const StoryEpisode({
    required this.script,
    this.code = '',
    this.name = '',
    this.tag = '',
    this.info = '',
    this.stageId,
  });

  /// `storyTxt`: the path of the script (`obt/main/level_main_01-07_beg`).
  final String script;

  /// `1-7`; empty for the ones that have none.
  final String code;
  final String name;

  /// The game's word for when it plays: 'Before Operation', 'After
  /// Operation' or 'Interlude'.
  final String tag;

  /// `storyInfo`: the path of the official synopsis; empty without one.
  final String info;

  /// The stage it plays at.
  final String? stageId;

  /// The last segment of [script], unique over all episodes: what the
  /// address of the reader has.
  String get id => script.split('/').last;

  /// Nearly every synopsis has the path of its script under this folder.
  static const _infoFolder = 'info/';

  factory StoryEpisode._fromJson(
    Map<String, Object?> json,
    List<String> tags,
  ) {
    final script = json['s']! as String;
    return StoryEpisode(
      script: script,
      code: json['c'] as String? ?? '',
      name: json['n'] as String? ?? '',
      tag: switch (json['t']) {
        final int index when index < tags.length => tags[index],
        _ => '',
      },
      info: json['i'] as String? ?? '$_infoFolder$script',
      stageId: json['g'] as String?,
    );
  }

  Map<String, Object?> _toJson(List<String> tags) => {
        's': script,
        if (code.isNotEmpty) 'c': code,
        if (name.isNotEmpty) 'n': name,
        if (tag.isNotEmpty) 't': tags.indexOf(tag),
        if (info != '$_infoFolder$script') 'i': info,
        if (stageId != null) 'g': stageId,
      };
}

/// A chapter, an event, a collection or the story of an operator.
final class StorySet {
  const StorySet({
    required this.id,
    required this.kind,
    this.name = '',
    this.startTime,
    this.operatorId,
    this.description = '',
    this.tags = const [],
    this.galleryId,
    this.episodes = const [],
    this.unreleasedSource,
  });

  /// The id in the archive. Of a [StoryKind.event] or [StoryKind.mini] it is
  /// also the id of the event.
  final String id;
  final StoryKind kind;
  final String name;

  /// When the event ran first in the region the set comes from: this one, or
  /// [unreleasedSource]. Null for the other kinds.
  final int? startTime;

  /// Whose story a [StoryKind.record] is.
  final String? operatorId;

  /// The game's text about the story, on the storyline page; empty for the
  /// sets that are on none.
  final String description;

  /// The game's own words for it ('Beginner', 'Special Terrain').
  final List<String> tags;

  /// Its group in the picture gallery.
  final String? galleryId;
  final List<StoryEpisode> episodes;

  /// The region ahead whose texts and files these are ('cn'); null for a set
  /// the region has itself.
  final String? unreleasedSource;

  static final _chapter = RegExp(r'^main_(\d+)$');

  /// The number of a main story chapter, from 0.
  int? get chapter => switch (_chapter.firstMatch(id)) {
        final match? => int.parse(match[1]!),
        null => null,
      };

  /// The place of the episode [episodeId]; -1 when the set lacks it.
  int indexOf(String episodeId) =>
      episodes.indexWhere((episode) => episode.id == episodeId);

  factory StorySet._fromJson(Object? json, List<String> tags) {
    final map = json! as Map<String, Object?>;
    return StorySet(
      id: map['id']! as String,
      kind: StoryKind.parse(map['kind']),
      name: map['name'] as String? ?? '',
      startTime: map['start'] as int?,
      operatorId: map['operator'] as String?,
      description: map['desc'] as String? ?? '',
      tags: _strings(map['tags']),
      galleryId: map['gallery'] as String?,
      episodes: [
        for (final episode in map['episodes'] as List? ?? const [])
          StoryEpisode._fromJson(episode as Map<String, Object?>, tags),
      ],
      unreleasedSource: map['source'] as String?,
    );
  }

  Map<String, Object?> _toJson(List<String> episodeTags) => {
        'id': id,
        'kind': kind.name,
        if (name.isNotEmpty) 'name': name,
        if (startTime != null) 'start': startTime,
        if (operatorId != null) 'operator': operatorId,
        if (description.isNotEmpty) 'desc': description,
        if (tags.isNotEmpty) 'tags': tags,
        if (galleryId != null) 'gallery': galleryId,
        if (unreleasedSource != null) 'source': unreleasedSource,
        'episodes': [
          for (final episode in episodes) episode._toJson(episodeTags),
        ],
      };
}

/// One set on a [Storyline], with the sets of other places the game says to
/// read before or after it.
final class StorylineStep {
  const StorylineStep({
    required this.setId,
    this.act = '',
    this.before = const [],
    this.after = const [],
  });

  final String setId;

  /// The name of the act that begins here; English in every region.
  final String act;
  final List<String> before;
  final List<String> after;

  factory StorylineStep.fromJson(Object? json) {
    final map = json! as Map<String, Object?>;
    return StorylineStep(
      setId: map['set']! as String,
      act: map['act'] as String? ?? '',
      before: _strings(map['before']),
      after: _strings(map['after']),
    );
  }

  Map<String, Object?> toJson() => {
        'set': setId,
        if (act.isNotEmpty) 'act': act,
        if (before.isNotEmpty) 'before': before,
        if (after.isNotEmpty) 'after': after,
      };
}

/// One of the game's own story arcs, in the order the game lists it.
final class Storyline {
  const Storyline({
    required this.id,
    this.name = '',
    this.independent = false,
    this.steps = const [],
  });

  final String id;
  final String name;

  /// Its stories do not continue one another (`DISCRETE`).
  final bool independent;
  final List<StorylineStep> steps;

  /// This with the sets that pass [test] only.
  Storyline _where(bool Function(String setId) test) => Storyline(
        id: id,
        name: name,
        independent: independent,
        steps: [
          for (final step in steps)
            if (test(step.setId)) step,
        ],
      );

  factory Storyline.fromJson(Object? json) {
    final map = json! as Map<String, Object?>;
    return Storyline(
      id: map['id']! as String,
      name: map['name'] as String? ?? '',
      independent: map['independent'] as bool? ?? false,
      steps: [
        for (final step in map['steps'] as List? ?? const [])
          StorylineStep.fromJson(step),
      ],
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        if (name.isNotEmpty) 'name': name,
        if (independent) 'independent': true,
        'steps': [for (final step in steps) step.toJson()],
      };
}

/// The place of a set on a storyline.
typedef StorylinePlace = ({Storyline line, int index});

final class StoriesData {
  StoriesData({this.sets = const [], this.storylines = const []});

  /// Chapters by number, events and collections newest first, operator
  /// stories in the archive's order; then those of the regions ahead, see
  /// [ahead].
  final List<StorySet> sets;

  /// In the game's order, the main story first.
  final List<Storyline> storylines;

  late final Map<String, StorySet> _byId = {
    for (final set in sets) set.id: set,
  };

  late final Map<String, StorylinePlace> _places = {
    for (final line in storylines)
      for (final (index, step) in line.steps.indexed)
        step.setId: (line: line, index: index),
  };

  late final Map<String, List<(StorySet, StoryEpisode)>> _byStage = () {
    final byStage = <String, List<(StorySet, StoryEpisode)>>{};
    for (final set in sets) {
      for (final episode in set.episodes) {
        if (episode.stageId case final stageId?) {
          (byStage[stageId] ??= []).add((set, episode));
        }
      }
    }
    return byStage;
  }();

  StorySet? set(String id) => _byId[id];

  /// The episodes that play at a stage, in reading order: up to four, all of
  /// one set.
  List<(StorySet, StoryEpisode)> episodesAt(String stageId) =>
      _byStage[stageId] ?? const [];

  /// The region's own sets of a kind.
  Iterable<StorySet> ofKind(StoryKind kind) =>
      sets.where((set) => set.kind == kind && set.unreleasedSource == null);

  /// The sets only the regions ahead have, those of the nearest one first.
  /// Within a region chapters go by number, events and collections by their
  /// start, the next to come first, and operator stories by the archive's
  /// order.
  late final List<StorySet> ahead = [
    for (final set in sets)
      if (set.unreleasedSource != null) set,
  ];

  /// This without [ahead], for a page that hides unreleased content.
  late final StoriesData released = ahead.isEmpty
      ? this
      : StoriesData(
          sets: [
            for (final set in sets)
              if (set.unreleasedSource == null) set,
          ],
          storylines: [for (final line in storylines) line._where(isReleased)],
        );

  /// Whether the region has the set [id] itself; also true for an id the
  /// archive does not know.
  bool isReleased(String id) => _byId[id]?.unreleasedSource == null;

  /// How many of the region's own sets are on [line].
  int countOn(Storyline line) =>
      line.steps.where((step) => isReleased(step.setId)).length;

  /// The number of the set at [place] among the region's own on its line,
  /// from 1; null for a set of a region ahead.
  int? numberOf(StorylinePlace place) {
    final (:line, :index) = place;
    return isReleased(line.steps[index].setId)
        ? line.steps
            .take(index + 1)
            .where((step) => isReleased(step.setId))
            .length
        : null;
  }

  /// Null for a set that is on no storyline. None is on two.
  StorylinePlace? placeOf(String setId) => _places[setId];

  factory StoriesData.fromJson(Map<String, Object?> json) {
    final tags = _strings(json['episodeTags']);
    return StoriesData(
      sets: [
        for (final set in json['sets'] as List? ?? const [])
          StorySet._fromJson(set, tags),
      ],
      storylines: [
        for (final line in json['storylines'] as List? ?? const [])
          Storyline.fromJson(line),
      ],
    );
  }

  /// An episode's tag is one of three words, stored once.
  Map<String, Object?> toJson() {
    final tags = {
      for (final set in sets)
        for (final episode in set.episodes)
          if (episode.tag.isNotEmpty) episode.tag,
    }.toList();
    return {
      'episodeTags': tags,
      'sets': [for (final set in sets) set._toJson(tags)],
      'storylines': [for (final line in storylines) line.toJson()],
    };
  }
}

List<String> _strings(Object? json) => [
      for (final value in json as List? ?? const []) value as String,
    ];
