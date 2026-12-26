import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/packs/events.dart';
import '../../../domain/stage.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../events/events_providers.dart';
import '../../shared/region_snapshot_providers.dart';
import '../../stages/stage_format.dart';
import '../../stages/stages_screen.dart';
import '../search_match.dart';
import 'search_source.dart';

/// Stages by code, name and zone. Story Mode copies are left out, as in the
/// stage list; the other variants carry their difficulty.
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
/// name at once, and by those zones when it is there.
final stagesSearchIndexProvider =
    FutureProvider<SearchIndex<SearchHit>>((ref) async {
  final i18n = ref.watch(i18nProvider);
  final events = switch (ref.watch(eventsDataProvider)) {
    // Not the value a reload keeps, which may be another region's.
    AsyncData(:final value) => value,
    _ => null,
  };
  final snapshot = await ref.watch(regionSnapshotProvider.future);
  return stagesSearchIndex(
    snapshot?.stages ?? const [],
    i18n,
    events: events,
  );
});

/// In the stage table's order, normal stages before the variants of any.
SearchIndex<SearchHit> stagesSearchIndex(
  Iterable<StageSummary> stages,
  NexusI18n i18n, {
  EventsData? events,
}) {
  final normal = <StageSummary>[];
  final variants = <StageSummary>[];
  for (final stage in stages) {
    final difficulty = StageDifficulty.of(stage);
    if (difficulty != null) {
      (difficulty == StageDifficulty.normal ? normal : variants).add(stage);
    }
  }
  final listed = [...normal, ...variants];
  String zone(StageSummary stage) => switch (stage.zoneName) {
        final name? when name.trim().isNotEmpty => name,
        _ => events?.zoneTitle(stage.zoneId) ?? '',
      };
  final hits = withTwinIds([
    for (final stage in listed)
      SearchHit(
        sourceId: 'stages',
        id: stage.stageId,
        code: stage.code,
        title: stage.name,
        subtitle: searchSubtitle([zone(stage)]),
        label: switch (StageDifficulty.of(stage)!) {
          StageDifficulty.normal => '',
          final variant => i18n.t(variant.labelKey),
        },
      ),
  ]);
  return SearchIndex([
    for (final (index, stage) in listed.indexed)
      SearchEntry(
        hits[index],
        id: stage.stageId,
        names: [stage.name],
        codes: [stage.code],
        details: [zone(stage)],
      ),
  ]);
}
