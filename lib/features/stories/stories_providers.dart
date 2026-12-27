import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/operator.dart';
import '../../domain/packs/stories.dart';
import '../../domain/stage.dart';
import '../../domain/story_script.dart';
import '../../services/story_service.dart';
import '../shared/region_async.dart';
import '../shared/region_snapshot_providers.dart';

/// A region's story archive. Reloads after a sync, which may have seen a
/// newer pack. Invalidate the region's entry to try a failed load again.
final storiesDataOfProvider =
    FutureProvider.family<StoriesData, RegionCode>((ref, region) {
  ref.watch(dataRevisionProvider);
  final service = ref.watch(storyServiceProvider);
  return retriedOnReturn(ref, region, () => service.load(region));
});

/// [storiesDataOfProvider] of the selected region.
final storiesDataProvider = ofSelectedRegion(storiesDataOfProvider);

/// A script by its path; null when there is no text upstream. The service
/// keeps what was read, so the entry goes with the page.
final storyScriptOfProvider = FutureProvider.autoDispose
    .family<StoryScript?, (RegionCode, String)>((ref, key) {
  final (region, path) = key;
  return ref.watch(storyServiceProvider).script(region, path);
});

/// [storyScriptOfProvider] of the selected region.
final storyScriptProvider =
    ofSelectedRegionFamilyAutoDispose(storyScriptOfProvider);

/// An official synopsis by `StoryEpisode.info`; null when there is none.
/// Watch it for the episodes of an opened set only: each is a download.
final storySynopsisOfProvider = FutureProvider.autoDispose
    .family<String?, (RegionCode, String)>((ref, key) {
  final (region, path) = key;
  return ref.watch(storyServiceProvider).synopsis(region, path);
});

/// [storySynopsisOfProvider] of the selected region.
final storySynopsisProvider =
    ofSelectedRegionFamilyAutoDispose(storySynopsisOfProvider);

/// The operators the pages name, from the region's snapshot, which may be
/// missing: they then show the archive's own text and no link.
class StoryOperators {
  StoryOperators(Iterable<OperatorDetail> operators)
      : byId = {for (final operator in operators) operator.id: operator} {
    final shared = <String>{};
    for (final operator in operators) {
      final name = operator.name.trim();
      // Nobody in a story of this region is an operator it does not have.
      if (name.isEmpty || operator.unreleasedSource != null) {
        continue;
      }
      if (_byName.containsKey(name)) {
        shared.add(name);
      }
      _byName[name] = operator;
    }
    shared.forEach(_byName.remove);
  }

  final Map<String, OperatorDetail> byId;
  final _byName = <String, OperatorDetail>{};

  /// The only operator called exactly [speaker]; a script has no more of a
  /// speaker than the name.
  OperatorDetail? named(String speaker) => _byName[speaker.trim()];

  static final empty = StoryOperators(const []);
}

/// The stages of a region by id: where an episode plays.
final storyStagesOfProvider =
    FutureProvider.family<Map<String, StageSummary>, RegionCode>(
        (ref, region) async {
  final snapshot = await ref.watch(regionSnapshotOfProvider(region).future);
  return {
    for (final stage in snapshot?.stages ?? const <StageSummary>[])
      stage.stageId: stage,
  };
});

/// [storyStagesOfProvider] of the selected region.
final storyStagesProvider = ofSelectedRegion(storyStagesOfProvider);

final storyOperatorsOfProvider =
    FutureProvider.family<StoryOperators, RegionCode>((ref, region) async {
  final snapshot = await ref.watch(regionSnapshotOfProvider(region).future);
  return snapshot == null
      ? StoryOperators.empty
      : StoryOperators(snapshot.operators);
});

/// [storyOperatorsOfProvider] of the selected region.
final storyOperatorsProvider = ofSelectedRegion(storyOperatorsOfProvider);
