import 'raw_helpers.dart';

/// The parts of `stage_table.json` the gallery is made of.
///
/// Models are deliberately tolerant: a missing or oddly typed field falls
/// back to an empty value.
class RawGalleryStageTable {
  const RawGalleryStageTable({
    required this.groups,
    required this.displays,
    required this.cgs,
    required this.storylines,
  });

  factory RawGalleryStageTable.fromJson(Map<String, Object?> json) {
    return RawGalleryStageTable(
      groups:
          rawMapOf(json['cgGalleryGroups'], RawGalleryGroup.fromJson).values,
      displays: rawMapOf(json['cgGalleryDisplays'], RawGalleryDisplay.fromJson),
      cgs: rawMapOf(json['cgGalleryCgs'], RawGalleryCg.fromJson),
      storylines:
          rawMapOf(json['storylines'], RawGalleryStoryline.fromJson).values,
    );
  }

  final Iterable<RawGalleryGroup> groups;
  final Map<String, RawGalleryDisplay> displays;
  final Map<String, RawGalleryCg> cgs;
  final Iterable<RawGalleryStoryline> storylines;
}

/// A story's illustrations (`cgGalleryGroups`).
class RawGalleryGroup {
  const RawGalleryGroup({
    required this.storySetId,
    required this.storylineId,
    required this.displays,
  });

  factory RawGalleryGroup.fromJson(Map<String, Object?> json) {
    return RawGalleryGroup(
      storySetId: rawString(json, 'storySetId'),
      storylineId: rawString(json, 'storylineId'),
      displays: rawStringList(json['displays']),
    );
  }

  final String storySetId;
  final String storylineId;
  final List<String> displays;
}

/// A title and caption with its pictures (`cgGalleryDisplays`).
class RawGalleryDisplay {
  const RawGalleryDisplay({
    required this.cgList,
    required this.name,
    required this.description,
    required this.relatedStoryId,
  });

  factory RawGalleryDisplay.fromJson(Map<String, Object?> json) {
    return RawGalleryDisplay(
      cgList: rawStringList(json['cgList']),
      name: rawString(json, 'displayName'),
      description: rawString(json, 'displayDesc'),
      relatedStoryId: rawString(json, 'relatedStoryId'),
    );
  }

  final List<String> cgList;
  final String name;
  final String description;

  /// The script of the episode (`obt/main/level_main_01-07_end`).
  final String relatedStoryId;
}

/// A picture (`cgGalleryCgs`).
class RawGalleryCg {
  const RawGalleryCg({required this.parts, this.vertical = false});

  factory RawGalleryCg.fromJson(Map<String, Object?> json) {
    return RawGalleryCg(
      parts: rawListOf(
        json['compositeList'],
        (part) => rawString(part, 'cgId'),
      ).where((id) => id.isNotEmpty).toList(),
      vertical: rawString(json, 'compositeType') == 'VERTICAL',
    );
  }

  /// `compositeList`: the images a large picture is put together from, two
  /// or four of them; empty for all other pictures.
  final List<String> parts;

  /// `compositeType`: the [parts] go from top to bottom, not from left to
  /// right.
  final bool vertical;
}

/// A storyline with the places of its stories (`storylines`).
class RawGalleryStoryline {
  const RawGalleryStoryline({
    required this.storylineId,
    required this.name,
    required this.sortId,
    required this.setOrder,
  });

  factory RawGalleryStoryline.fromJson(Map<String, Object?> json) {
    final setOrder = <String, int>{};
    for (final value in rawMap(json['locations']).values) {
      final location = rawMap(value);
      final setId = rawString(location, 'relevantStorySetId');
      // `BEFORE` and `AFTER` places name the story of another storyline.
      if (setId.isNotEmpty &&
          rawString(location, 'locationType') == 'STORY_SET') {
        setOrder[setId] = rawInt(location, 'sortId');
      }
    }
    return RawGalleryStoryline(
      storylineId: rawString(json, 'storylineId'),
      name: rawString(json, 'storylineName'),
      sortId: rawInt(json, 'sortId'),
      setOrder: setOrder,
    );
  }

  final String storylineId;
  final String name;
  final int sortId;

  /// Place of each story in the storyline, by `storySetId`.
  final Map<String, int> setOrder;
}
