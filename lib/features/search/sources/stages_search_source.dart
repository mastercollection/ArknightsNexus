import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/stage.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../events/events_providers.dart';
import '../../shared/region_snapshot_providers.dart';
import '../../stages/stage_ahead.dart';
import '../../stages/stage_format.dart';
import '../../stages/stage_providers.dart';
import '../../stages/stages_screen.dart';
import '../search_match.dart';
import 'search_source.dart';

/// Stages by code, name and zone. The story environment copies are left out,
/// as in the stage list; the other variants carry their difficulty. Those of
/// the regions ahead come last, while the user includes unreleased content.
class StagesSearchSource extends SearchSource {
  const StagesSearchSource();

  @override
  String get id => 'stages';

  @override
  String get titleKey => 'search.group.stages';

  @override
  IconData get icon => Icons.terrain_outlined;

  @override
  bool available(Ref ref) => true;

  @override
  Future<List<SearchHit>> search(Ref ref, String needle) async {
    if (needle.isEmpty) {
      return const [];
    }
    return searchHitsOf(
      await ref.watch(stagesSearchIndexProvider.future),
      needle,
    );
  }

  @override
  Future<SearchHit?> find(Ref ref, String hitId) async =>
      (await ref.watch(stagesSearchIndexProvider.future))[hitId]?.value;

  @override
  String locationOf(String hitId) => StagesScreen.detailPath(hitId);
}

/// The stage table has no name for event, tower and Annihilation zones; the
/// event data does. The stages do not wait for it: they are found by code and
/// name at once, and by those zones when it is there. Nor do they wait for
/// the stages of the regions ahead.
final stagesSearchIndexProvider =
    FutureProvider<SearchIndex<SearchHit>>((ref) async {
  final i18n = ref.watch(i18nProvider);
  final events = ref.watch(eventsDataProvider).valueOrNull;
  final now = ref.watch(eventsClockProvider)();
  final ahead = ref.watch(stagesAheadProvider).valueOrNull;
  final snapshot = await ref.watch(
    regionSnapshotOfProvider(ref.watch(regionProvider)).future,
  );
  return stagesSearchIndex(
    snapshot?.stages ?? const [],
    StageZoneNames(
      i18n,
      events: events,
      nowSeconds: now.millisecondsSinceEpoch ~/ 1000,
    ),
    ahead: ahead,
  );
});

/// With their zones as [names] has them. In the stage table's order, normal
/// stages before the variants of any, then those of [ahead] that have a page.
SearchIndex<SearchHit> stagesSearchIndex(
  Iterable<StageSummary> stages,
  StageZoneNames names, {
  StagesAhead? ahead,
}) {
  final normal = <StageSummary>[];
  final variants = <StageSummary>[];
  for (final stage in stages) {
    // The story environment of a stage has the same code: it would be there
    // a second time.
    if (stage.diffGroup == 'EASY') {
      continue;
    }
    final difficulty = StageDifficulty.of(stage);
    if (difficulty != null) {
      (difficulty == StageDifficulty.normal ? normal : variants).add(stage);
    }
  }
  final coming = [
    for (final group in ahead?.groups ?? const <StageGroup>[])
      for (final zone in group.zones)
        for (final stage in zone.stages)
          if (stage.levelId != null) stage,
  ];
  final listed = [...normal, ...variants, ...coming];
  final zones = {
    for (final stage in listed)
      stage.stageId: switch (ahead?.of(stage.stageId)) {
        null => names.headingOf(stage) ?? '',
        final ahead => aheadLabel(stage, names, ahead.event),
      },
  };
  final hits = withTwinIds([
    for (final stage in listed)
      SearchHit(
        sourceId: 'stages',
        id: stage.stageId,
        code: stage.code,
        title: stage.name,
        subtitle: searchSubtitle([zones[stage.stageId]!]),
        label: switch (StageDifficulty.of(stage)!) {
          StageDifficulty.normal => '',
          final variant => names.i18n.t(variant.labelKey),
        },
        unreleasedSource: ahead?.of(stage.stageId)?.source,
      ),
  ]);
  return SearchIndex([
    for (final (index, stage) in listed.indexed)
      SearchEntry(
        hits[index],
        id: stage.stageId,
        names: [stage.name],
        codes: [stage.code],
        details: [zones[stage.stageId]!],
      ),
  ]);
}
