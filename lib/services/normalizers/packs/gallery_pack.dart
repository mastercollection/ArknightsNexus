import '../../../core/errors/app_failure.dart';
import '../../../domain/packs/gallery.dart';
import '../../../domain/packs/pack_spec.dart';
import '../../../raw_models/gallery_stage_table.dart';
import '../../../raw_models/gallery_story_review_table.dart';
import '../game_text.dart';

/// The story illustrations of a region; see [GalleryData].
const galleryPack = GalleryPackSpec();

const _stageTable = 'stage_table.json';
const _storyTable = 'story_review_table.json';

final class GalleryPackSpec extends PackSpec<GalleryData> {
  const GalleryPackSpec();

  @override
  String get id => 'gallery';

  @override
  int get formatVersion => 1;

  @override
  List<String> get tables => const [_stageTable, _storyTable];

  @override
  Map<String, GalleryData> normalize(PackInput input) {
    final stageTable = input.tables[_stageTable];
    if (stageTable == null || stageTable['cgGalleryGroups'] is! Map) {
      throw const ParseFailure(
        'stage_table.json has no `cgGalleryGroups`',
        source: _stageTable,
      );
    }
    final storyTable = input.tables[_storyTable];
    if (storyTable == null) {
      throw const ParseFailure(
        'story_review_table.json is missing',
        source: _storyTable,
      );
    }
    return {
      '': _normalize(
        RawGalleryStageTable.fromJson(stageTable),
        rawGalleryStorySets(storyTable),
      ),
    };
  }

  @override
  Map<String, Object?> encode(GalleryData data) => data.toJson();

  @override
  GalleryData decode(Map<String, Object?> json) => GalleryData.fromJson(json);
}

typedef _Episode = ({RawGalleryStorySet set, GalleryEpisode episode});

GalleryData _normalize(
  RawGalleryStageTable stages,
  Iterable<RawGalleryStorySet> stories,
) {
  final episodes = <String, _Episode>{
    for (final set in stories)
      for (final episode in set.episodes)
        episode.storyTxt.toLowerCase(): (
          set: set,
          episode: GalleryEpisode(
            id: episode.storyTxt.toLowerCase().split('/').last,
            code: _text(episode.code),
            name: _text(episode.name),
            tag: _text(episode.tag),
          ),
        ),
  };

  final storylines = {
    for (final storyline in stages.storylines) storyline.storylineId: storyline,
  };
  final groupsOf = <String, List<GalleryGroup>>{};
  for (final raw in stages.groups) {
    final group = _group(raw, stages, episodes);
    if (group != null) {
      final known = storylines.containsKey(raw.storylineId);
      (groupsOf[known ? raw.storylineId : ''] ??= []).add(group);
    }
  }

  return GalleryData(
    lines: [
      for (final storyline
          in storylines.values.toList()
            ..sort((a, b) => a.sortId.compareTo(b.sortId)))
        if (groupsOf[storyline.storylineId] case final groups?)
          GalleryLine(
            id: storyline.storylineId,
            name: _text(storyline.name),
            groups: _inOrder(groups, storyline.setOrder),
          ),
      if (groupsOf[''] case final groups?)
        GalleryLine(id: '', name: '', groups: groups),
    ],
  );
}

/// Null when there is nothing to show.
GalleryGroup? _group(
  RawGalleryGroup raw,
  RawGalleryStageTable stages,
  Map<String, _Episode> episodes,
) {
  RawGalleryStorySet? set;
  final illustrations = <GalleryIllustration>[];
  for (final id in raw.displays) {
    final display = stages.displays[id];
    if (display == null) {
      continue;
    }
    final pictures = <String>{
      for (final cgId in display.cgList)
        if (cgId.isNotEmpty) ...[
          // Most pictures put together from parts are named after one of
          // them; one that is not is a picture of its own.
          if (stages.cgs[cgId]?.parts.contains(cgId) != true) cgId,
          ...?stages.cgs[cgId]?.parts,
        ],
    }.toList();
    if (pictures.isEmpty) {
      continue;
    }
    final episode = episodes[display.relatedStoryId.toLowerCase()];
    // All episodes of a group are of one story.
    set ??= episode?.set;
    illustrations.add(
      GalleryIllustration(
        id: id,
        title: _text(display.name),
        caption: _text(display.description),
        pictures: pictures,
        episode: episode?.episode,
      ),
    );
  }
  if (illustrations.isEmpty) {
    return null;
  }
  final name = _text(set?.name ?? '');
  return GalleryGroup(
    id: raw.storySetId,
    name: name.isEmpty ? raw.storySetId : name,
    setId: set?.id,
    illustrations: illustrations,
  );
}

/// [groups] by their place in [order]; those without one stay behind the
/// others, in the order of the table.
List<GalleryGroup> _inOrder(List<GalleryGroup> groups, Map<String, int> order) {
  final indexed = groups.indexed.toList()
    ..sort((a, b) {
      final placeA = order[a.$2.id];
      final placeB = order[b.$2.id];
      if (placeA == placeB) {
        return a.$1.compareTo(b.$1);
      }
      if (placeA == null || placeB == null) {
        return placeA == null ? 1 : -1;
      }
      return placeA.compareTo(placeB);
    });
  return [for (final (_, group) in indexed) group];
}

String _text(String text) => gameText(text).trim();
