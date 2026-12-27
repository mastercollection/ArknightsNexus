import 'raw_helpers.dart';

/// `story_review_table.json`: every set of story episodes of the archive.
Map<String, RawStoryGroup> rawStoryGroups(Map<String, Object?> json) =>
    rawMapOf(json, RawStoryGroup.fromJson);

class RawStoryGroup {
  const RawStoryGroup({
    required this.id,
    this.name = '',
    this.entryType = '',
    this.startTime = 0,
    this.episodes = const [],
  });

  final String id;
  final String name;

  /// `MAINLINE`, `ACTIVITY`, `MINI_ACTIVITY`, or `NONE` for the story of an
  /// operator.
  final String entryType;

  /// Epoch seconds; 0 or -1 for what has no date.
  final int startTime;
  final List<RawStoryEpisode> episodes;

  factory RawStoryGroup.fromJson(Map<String, Object?> json) {
    return RawStoryGroup(
      id: rawString(json, 'id'),
      name: rawString(json, 'name'),
      entryType: rawString(json, 'entryType'),
      startTime: rawInt(json, 'startTime'),
      episodes: rawListOf(json['infoUnlockDatas'], RawStoryEpisode.fromJson),
    );
  }
}

class RawStoryEpisode {
  const RawStoryEpisode({
    this.sort = 0,
    this.code = '',
    this.name = '',
    this.tag = '',
    this.script = '',
    this.info = '',
    this.stageId,
  });

  final int sort;

  /// `1-7`, `GT-1`; empty for a third of them.
  final String code;
  final String name;

  /// 'Before Operation', in the region's language.
  final String tag;

  /// `storyTxt`: the path of the script.
  final String script;

  /// `storyInfo`: the path of the synopsis; empty for one without.
  final String info;

  /// The stage whose clear unlocks it; never more than one is listed.
  final String? stageId;

  factory RawStoryEpisode.fromJson(Map<String, Object?> json) {
    final stages = rawListOf(
      json['requiredStages'],
      (stage) => rawString(stage, 'stageId'),
    );
    return RawStoryEpisode(
      sort: rawInt(json, 'storySort'),
      code: rawString(json, 'storyCode'),
      name: rawString(json, 'storyName'),
      tag: rawString(json, 'avgTag'),
      script: rawString(json, 'storyTxt'),
      info: rawString(json, 'storyInfo'),
      stageId: stages.isEmpty ? null : stages.first,
    );
  }
}
