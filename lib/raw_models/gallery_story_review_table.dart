import 'raw_helpers.dart';

/// A story of `story_review_table.json` with its episodes: what the gallery
/// reads of it.
///
/// Models are deliberately tolerant: a missing or oddly typed field falls
/// back to an empty value.
class RawGalleryStorySet {
  const RawGalleryStorySet({
    required this.id,
    required this.name,
    required this.episodes,
  });

  factory RawGalleryStorySet.fromJson(Map<String, Object?> json) {
    return RawGalleryStorySet(
      id: rawString(json, 'id'),
      name: rawString(json, 'name'),
      episodes: rawListOf(
        json['infoUnlockDatas'],
        RawGalleryStoryEpisode.fromJson,
      ),
    );
  }

  final String id;
  final String name;
  final List<RawGalleryStoryEpisode> episodes;
}

class RawGalleryStoryEpisode {
  const RawGalleryStoryEpisode({
    required this.storyTxt,
    required this.code,
    required this.name,
    required this.tag,
  });

  factory RawGalleryStoryEpisode.fromJson(Map<String, Object?> json) {
    return RawGalleryStoryEpisode(
      storyTxt: rawString(json, 'storyTxt'),
      code: rawString(json, 'storyCode'),
      name: rawString(json, 'storyName'),
      tag: rawString(json, 'avgTag'),
    );
  }

  /// Path of the script, in lower case.
  final String storyTxt;
  final String code;
  final String name;
  final String tag;
}

/// The stories of the decoded table, whose keys are their ids.
Iterable<RawGalleryStorySet> rawGalleryStorySets(Map<String, Object?> table) =>
    rawMapOf(table, RawGalleryStorySet.fromJson).values;
