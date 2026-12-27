import 'raw_helpers.dart';

/// What `stage_table.json` says about the storylines.
class RawStorylineTable {
  const RawStorylineTable({
    this.storylines = const {},
    this.sets = const {},
    this.tags = const {},
    this.galleryGroups = const {},
    this.galleryStories = const [],
  });

  final Map<String, RawStoryline> storylines;
  final Map<String, RawStorylineSet> sets;
  final Map<String, RawStorylineTag> tags;

  /// The ids of `cgGalleryGroups`, which are ids of [sets].
  final Set<String> galleryGroups;

  /// Of every picture of the gallery that names a script: the set it is
  /// under and that script.
  final List<({String setId, String script})> galleryStories;

  factory RawStorylineTable.fromJson(Map<String, Object?> json) {
    return RawStorylineTable(
      storylines: rawMapOf(json['storylines'], RawStoryline.fromJson),
      sets: rawMapOf(json['storylineStorySets'], RawStorylineSet.fromJson),
      tags: rawMapOf(json['storylineTags'], RawStorylineTag.fromJson),
      galleryGroups: rawMap(json['cgGalleryGroups']).keys.toSet(),
      galleryStories: [
        for (final display in rawMap(json['cgGalleryDisplays']).values)
          if (rawMap(display)
              case {
                'storySetId': final String setId,
                'relatedStoryId': final String script,
              })
            (setId: setId, script: script),
      ],
    );
  }
}

class RawStoryline {
  const RawStoryline({
    required this.id,
    this.type = '',
    this.sortId = 0,
    this.name = '',
    this.locations = const [],
  });

  final String id;

  /// `CONTINUE`, or `DISCRETE` for a line of independent stories.
  final String type;
  final int sortId;
  final String name;
  final List<RawStorylineLocation> locations;

  factory RawStoryline.fromJson(Map<String, Object?> json) {
    return RawStoryline(
      id: rawString(json, 'storylineId'),
      type: rawString(json, 'storylineType'),
      sortId: rawInt(json, 'sortId'),
      name: rawString(json, 'storylineName'),
      locations: rawMapOf(
        json['locations'],
        RawStorylineLocation.fromJson,
      ).values.toList(),
    );
  }
}

class RawStorylineLocation {
  const RawStorylineLocation({
    this.type = '',
    this.sortId = 0,
    this.setId,
    this.splitName = '',
  });

  /// `STORY_SET`; `BEFORE` and `AFTER`, a set of another place that the game
  /// points to from the one after or before it; `MAINLINE_SPLIT`, the
  /// heading of an act.
  final String type;
  final int sortId;
  final String? setId;

  /// The act's name, in English in every region.
  final String splitName;

  factory RawStorylineLocation.fromJson(Map<String, Object?> json) {
    return RawStorylineLocation(
      type: rawString(json, 'locationType'),
      sortId: rawInt(json, 'sortId'),
      setId: rawOptString(json, 'relevantStorySetId'),
      splitName: rawString(rawMap(json['mainlineSplitData']), 'subName'),
    );
  }
}

class RawStorylineSet {
  const RawStorylineSet({
    required this.id,
    this.zoneId,
    this.activityId,
    this.desc = '',
    this.tags = const [],
  });

  final String id;

  /// The chapter of the main story, for those that are one.
  final String? zoneId;
  final String? activityId;
  final String desc;
  final List<String> tags;

  factory RawStorylineSet.fromJson(Map<String, Object?> json) {
    final main = rawMap(json['mainlineData']);
    final side = rawMap(json['ssData']);
    final collect = rawMap(json['collectData']);
    return RawStorylineSet(
      id: rawString(json, 'storySetId'),
      zoneId: rawOptString(main, 'zoneId'),
      activityId: rawOptString(json, 'relevantActivityId'),
      desc: [
        for (final data in [main, side, collect]) rawString(data, 'desc'),
      ].firstWhere((text) => text.isNotEmpty, orElse: () => ''),
      tags: [
        ...rawStringList(main['tags']),
        ...rawStringList(side['tags']),
      ],
    );
  }
}

class RawStorylineTag {
  const RawStorylineTag({this.sortId = 0, this.name = ''});

  final int sortId;
  final String name;

  factory RawStorylineTag.fromJson(Map<String, Object?> json) =>
      RawStorylineTag(
        sortId: rawInt(json, 'sortId'),
        name: rawString(json, 'tagDesc'),
      );
}
