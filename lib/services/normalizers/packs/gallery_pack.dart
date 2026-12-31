import '../../../core/errors/app_failure.dart';
import '../../../data_sources/region_code.dart';
import '../../../domain/packs/gallery.dart';
import '../../../domain/packs/pack_spec.dart';
import '../../../raw_models/gallery_stage_table.dart';
import '../../../raw_models/gallery_story_review_table.dart';
import '../game_text.dart';
import 'stories_pack.dart' show insertAhead;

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

  /// 2: pictures of parts as one, and the stories of the regions ahead.
  @override
  int get buildRevision => 2;

  @override
  List<String> get tables => const [_stageTable, _storyTable];

  @override
  List<RegionCode> sourceRegions(RegionCode region) => aheadRegionsOf(region);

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
    var data = _normalize(
      RawGalleryStageTable.fromJson(stageTable),
      rawGalleryStorySets(storyTable),
    );
    for (final MapEntry(key: region, value: source) in input.sources.entries) {
      data = _withAhead(
        data,
        _normalize(
          RawGalleryStageTable.fromJson(source.tables[_stageTable] ?? const {}),
          rawGalleryStorySets(source.tables[_storyTable] ?? const {}),
          source: region.value,
        ),
      );
    }
    return {
      '': GalleryData(
        lines: [
          for (final line in data.lines)
            if (line.groups.isNotEmpty) line,
        ],
      ),
    };
  }

  @override
  Map<String, Object?> encode(GalleryData data) => data.toJson();

  @override
  GalleryData decode(Map<String, Object?> json) => GalleryData.fromJson(json);
}

/// [data] with the stories [ahead] alone has, each on its storyline. Those of
/// a storyline [data] lacks stand with the stories that are on none.
GalleryData _withAhead(GalleryData data, GalleryData ahead) {
  bool isAhead(GalleryGroup group) => data.group(group.id) == null;
  final known = {for (final line in data.lines) line.id};
  final others = [
    for (final line in ahead.lines)
      if (line.id.isEmpty || !known.contains(line.id))
        ...line.groups.where(isAhead),
  ];
  return GalleryData(
    lines: [
      for (final line in data.lines)
        GalleryLine(
          id: line.id,
          name: line.name,
          groups: line.id.isEmpty
              ? [...line.groups, ...others]
              : insertAhead(
                  line.groups,
                  [
                    for (final theirs in ahead.lines)
                      if (theirs.id == line.id) ...theirs.groups,
                  ],
                  idOf: (group) => group.id,
                  isAhead: isAhead,
                ),
        ),
      if (others.isNotEmpty && !known.contains(''))
        GalleryLine(id: '', name: '', groups: others),
    ],
  );
}

typedef _Episode = ({RawGalleryStorySet set, GalleryEpisode episode});

/// With the storylines that have no illustrations.
GalleryData _normalize(
  RawGalleryStageTable stages,
  Iterable<RawGalleryStorySet> stories, {
  String? source,
}) {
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
    final group = _group(raw, stages, episodes, source);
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
        GalleryLine(
          id: storyline.storylineId,
          name: _text(storyline.name),
          groups: _inOrder(
            groupsOf[storyline.storylineId] ?? const [],
            storyline.setOrder,
          ),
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
  String? source,
) {
  RawGalleryStorySet? set;
  final illustrations = <GalleryIllustration>[];
  for (final id in raw.displays) {
    final display = stages.displays[id];
    if (display == null) {
      continue;
    }
    final pages = _pages(display.cgList, stages.cgs);
    if (pages.isEmpty) {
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
        pictures: [for (final page in pages) ...page.parts],
        joined: [
          for (final page in pages)
            if (page.isJoined) page,
        ],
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
    unreleasedSource: source,
    illustrations: illustrations,
  );
}

/// The pictures [cgIds] name, each once. One put together from parts is named
/// after a part; the one that is not (`60_i11_1M`) is an image of its middle,
/// so the parts show all of it.
List<GalleryPage> _pages(List<String> cgIds, Map<String, RawGalleryCg> cgs) {
  final named = [
    for (final id in cgIds)
      if (id.isNotEmpty)
        switch (cgs[id]) {
          RawGalleryCg(:final parts, :final vertical) when parts.length > 1 =>
            GalleryPage(parts, vertical: vertical),
          _ => GalleryPage([id]),
        },
  ];
  final parts = {
    for (final page in named)
      if (page.isJoined) ...page.parts,
  };
  final seen = <String>{};
  return [
    for (final page in named)
      if (page.isJoined || !parts.contains(page.parts.single))
        if (seen.add(page.parts.first)) page,
  ];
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
