import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
    final stages = await ref.watch(stagesSearchIndexProvider.future);
    final hits = searchHitsOf(stages.index, needle);
    if (!hits.any((hit) => stages.namelessZones.containsKey(hit.id))) {
      return hits;
    }
    // The stage table has no name for event, tower and Annihilation zones;
    // the event data does. The hits do not wait for it.
    final events = ref.watch(eventsDataProvider).valueOrNull;
    return [
      for (final hit in hits)
        switch (stages.namelessZones[hit.id]) {
          final zoneId? => hit.copyWith(
              subtitle: searchSubtitle([
                events?.zoneTitle(zoneId),
                hit.subtitle,
              ]),
            ),
          _ => hit,
        },
    ];
  }

  @override
  Future<SearchHit?> find(Ref ref, String hitId) async =>
      (await ref.watch(stagesSearchIndexProvider.future)).index[hitId]?.value;

  @override
  String locationOf(String hitId) => StagesScreen.detailPath(hitId);
}

final stagesSearchIndexProvider =
    FutureProvider<StagesSearchIndex>((ref) async {
  final i18n = ref.watch(i18nProvider);
  final snapshot = await ref.watch(regionSnapshotProvider.future);
  return StagesSearchIndex.build(snapshot?.stages ?? const [], i18n);
});

class StagesSearchIndex {
  const StagesSearchIndex._(this.index, this.namelessZones);

  /// In the stage table's order, normal stages before the variants of any.
  factory StagesSearchIndex.build(
    Iterable<StageSummary> stages,
    NexusI18n i18n,
  ) {
    final normal = <StageSummary>[];
    final variants = <StageSummary>[];
    for (final stage in stages) {
      final difficulty = StageDifficulty.of(stage);
      if (difficulty != null) {
        (difficulty == StageDifficulty.normal ? normal : variants).add(stage);
      }
    }
    final listed = [...normal, ...variants];
    final hits = withTwinIds([
      for (final stage in listed)
        SearchHit(
          sourceId: 'stages',
          id: stage.stageId,
          code: stage.code,
          title: stage.name,
          subtitle: searchSubtitle([stage.zoneName]),
          label: switch (StageDifficulty.of(stage)!) {
            StageDifficulty.normal => '',
            final variant => i18n.t(variant.labelKey),
          },
        ),
    ]);
    return StagesSearchIndex._(
      SearchIndex([
        for (final (index, stage) in listed.indexed)
          SearchEntry(
            hits[index],
            id: stage.stageId,
            names: [stage.code, stage.name],
            details: [stage.zoneName ?? ''],
          ),
      ]),
      {
        for (final stage in listed)
          if (stage.zoneName?.trim().isEmpty ?? true)
            stage.stageId: stage.zoneId,
      },
    );
  }

  final SearchIndex<SearchHit> index;

  /// The zone id of every stage whose zone the stage table leaves nameless.
  final Map<String, String> namelessZones;
}
