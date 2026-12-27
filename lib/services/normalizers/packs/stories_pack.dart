import '../../../core/errors/app_failure.dart';
import '../../../domain/packs/pack_spec.dart';
import '../../../domain/packs/stories.dart';
import '../../../raw_models/stories_handbook_table.dart';
import '../../../raw_models/stories_review_table.dart';
import '../../../raw_models/stories_stage_table.dart';
import '../game_text.dart';

/// The story archive of a region; see [StoriesData].
const storiesPack = StoriesPackSpec();

const _reviewTable = 'story_review_table.json';
const _handbookTable = 'handbook_info_table.json';
const _stageTable = 'stage_table.json';

final class StoriesPackSpec extends PackSpec<StoriesData> {
  const StoriesPackSpec();

  @override
  String get id => 'stories';

  @override
  int get formatVersion => 1;

  /// 2: the stage of every episode is one of the stage table.
  @override
  int get buildRevision => 2;

  /// Only the region's own: a set it has not released yet would need the
  /// region its files come from in every address.
  @override
  List<String> get tables => const [_reviewTable, _handbookTable, _stageTable];

  @override
  Map<String, StoriesData> normalize(PackInput input) {
    final groups = rawStoryGroups(input.tables[_reviewTable] ?? const {});
    if (groups.values.every((group) => group.episodes.isEmpty)) {
      throw const ParseFailure(
        'story_review_table.json has no episodes',
        source: _reviewTable,
      );
    }
    return {
      '': _StoriesNormalizer(
        groups,
        rawStoryOperators(input.tables[_handbookTable] ?? const {}),
        RawStorylineTable.fromJson(input.tables[_stageTable] ?? const {}),
      ).build(),
    };
  }

  @override
  Map<String, Object?> encode(StoriesData data) => data.toJson();

  @override
  StoriesData decode(Map<String, Object?> json) => StoriesData.fromJson(json);
}

final class _StoriesNormalizer {
  _StoriesNormalizer(this.groups, this.operators, this.table);

  final Map<String, RawStoryGroup> groups;
  final Map<String, String> operators;
  final RawStorylineTable table;

  /// The set of the archive each storyline set is, by the latter's id.
  late final Map<String, String> _setIds = _matchSets();

  late final Map<String, RawStorylineSet> _onLine = {
    for (final MapEntry(:key, :value) in _setIds.entries)
      value: table.sets[key]!,
  };

  StoriesData build() {
    final sets = [
      for (final group in groups.values)
        if (group.episodes.isNotEmpty) _set(group),
    ];
    List<StorySet> ofKind(
      StoryKind kind,
      int Function(StorySet a, StorySet b) compare,
    ) =>
        [
          for (final set in sets)
            if (set.kind == kind) set,
        ]..sort(compare);
    int newestFirst(StorySet a, StorySet b) =>
        (b.startTime ?? 0).compareTo(a.startTime ?? 0);
    return StoriesData(
      sets: [
        ...ofKind(
          StoryKind.main,
          (a, b) => (a.chapter ?? 0).compareTo(b.chapter ?? 0),
        ),
        ...ofKind(StoryKind.event, newestFirst),
        ...ofKind(StoryKind.mini, newestFirst),
        for (final set in sets)
          if (set.kind == StoryKind.record) set,
      ],
      storylines: [
        for (final line
            in table.storylines.values.toList()
              ..sort((a, b) => a.sortId.compareTo(b.sortId)))
          _storyline(line),
      ],
    );
  }

  StorySet _set(RawStoryGroup group) {
    final kind = switch (group.entryType) {
      'MAINLINE' => StoryKind.main,
      'MINI_ACTIVITY' => StoryKind.mini,
      'NONE' => StoryKind.record,
      _ => StoryKind.event,
    };
    final onLine = _onLine[group.id];
    final tags = [
      for (final id in onLine?.tags ?? const <String>[])
        if (table.tags[id] case final tag?) tag,
    ]..sort((a, b) => a.sortId.compareTo(b.sortId));
    final dated = kind == StoryKind.event || kind == StoryKind.mini;
    return StorySet(
      id: group.id,
      kind: kind,
      name: gameText(group.name).trim(),
      startTime: dated && group.startTime > 0 ? group.startTime : null,
      operatorId: operators[group.id],
      description: gameText(onLine?.desc ?? '').trim(),
      tags: [for (final tag in tags) gameText(tag.name)],
      galleryId: onLine != null && table.galleryGroups.contains(onLine.id)
          ? onLine.id
          : null,
      // The table's own order, in which the stages unlock one another. Its
      // `storySort` puts 6-14 before 6-13 and a story between two stages
      // after the second.
      episodes: [
        for (final episode in group.episodes)
          if (episode.script.isNotEmpty)
            StoryEpisode(
              script: episode.script,
              code: episode.code.trim(),
              name: gameText(episode.name).trim(),
              tag: gameText(episode.tag).trim(),
              info: episode.info,
              stageId: episode.stageId,
            ),
      ],
    );
  }

  /// A storyline names a chapter by its zone and an event by its activity.
  /// The newest chapters have neither: they ran as an event whose id the
  /// archive does not know. The scripts their pictures belong to tell which
  /// chapter it is, as long as they are all of one.
  Map<String, String> _matchSets() {
    final groupOfScript = {
      for (final group in groups.values)
        for (final episode in group.episodes) episode.script: group.id,
    };
    final byPictures = <String, Set<String>>{};
    for (final (:setId, :script) in table.galleryStories) {
      if (groupOfScript[script] case final group?) {
        (byPictures[setId] ??= {}).add(group);
      }
    }
    return {
      for (final set in table.sets.values)
        if (switch ((set.zoneId, set.activityId, byPictures[set.id])) {
          (final zone?, _, _) when groups.containsKey(zone) => zone,
          (_, final activity?, _) when groups.containsKey(activity) => activity,
          (_, _, final found?) when found.length == 1 => found.first,
          _ => null,
        }
            case final group?)
          set.id: group,
    };
  }

  Storyline _storyline(RawStoryline raw) {
    final steps = <StorylineStep>[];
    var act = '';
    var before = <String>[];
    for (final location in [...raw.locations]
      ..sort((a, b) => a.sortId.compareTo(b.sortId))) {
      if (location.type == 'MAINLINE_SPLIT') {
        act = location.splitName;
        continue;
      }
      final setId = _setIds[location.setId];
      if (setId == null) {
        continue;
      }
      switch (location.type) {
        case 'STORY_SET':
          steps.add(StorylineStep(setId: setId, act: act, before: before));
          act = '';
          before = [];
        case 'BEFORE':
          before.add(setId);
        case 'AFTER' when steps.isNotEmpty:
          final last = steps.last;
          steps.last = StorylineStep(
            setId: last.setId,
            act: last.act,
            before: last.before,
            after: [...last.after, setId],
          );
      }
    }
    return Storyline(
      id: raw.id,
      name: gameText(raw.name),
      independent: raw.type == 'DISCRETE',
      steps: steps,
    );
  }
}
