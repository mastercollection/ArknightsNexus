import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/operator.dart';
import '../../domain/packs/stories.dart';
import '../../domain/stage.dart';
import '../../domain/story_script.dart';
import '../../i18n/nexus_i18n.dart' show regionProvider;
import '../../services/story_service.dart';
import '../shared/app_prefs.dart';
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
///
/// Without what only a region ahead has while the "include unreleased"
/// preference is off; the entries of the family always have it.
final storiesDataProvider = Provider<AsyncValue<StoriesData>>((ref) {
  final data = ref.watch(storiesDataOfProvider(ref.watch(regionProvider)));
  return ref.watch(includeUnreleasedProvider)
      ? data
      : data.whenData((data) => data.released);
});

/// A script by its path; null when there is no text upstream. The service
/// keeps what was read, so the entry goes with the page.
///
/// The region is the one the set's texts come from (`storyTextRegion`), which
/// is not always the selected one.
final storyScriptOfProvider = FutureProvider.autoDispose
    .family<StoryScript?, (RegionCode, String)>((ref, key) {
  final (region, path) = key;
  return ref.watch(storyServiceProvider).script(region, path);
});

/// An official synopsis by `StoryEpisode.info`; null when there is none. The
/// region is that of [storyScriptOfProvider]. Watch it for the episodes of an opened set only: each is a download.
final storySynopsisOfProvider = FutureProvider.autoDispose
    .family<String?, (RegionCode, String)>((ref, key) {
  final (region, path) = key;
  return ref.watch(storyServiceProvider).synopsis(region, path);
});

/// The operators the pages name, from the region's snapshot, which may be
/// missing: they then show the archive's own text and no link.
class StoryOperators {
  StoryOperators(Iterable<OperatorDetail> operators)
      : byId = {for (final operator in operators) operator.id: operator} {
    final shared = <_NameKey>{};
    for (final operator in operators) {
      final name = operator.name.trim();
      if (name.isEmpty) {
        continue;
      }
      final key = (operator.unreleasedSource, name);
      if (_byName.containsKey(key)) {
        shared.add(key);
      }
      _byName[key] = operator;
    }
    shared.forEach(_byName.remove);
  }

  final Map<String, OperatorDetail> byId;
  final _byName = <_NameKey, OperatorDetail>{};

  /// The only operator called exactly [speaker]; a script has no more of a
  /// speaker than the name.
  ///
  /// For a script of the region ahead [source] among the operators that come
  /// from there too: the others go by their names in this region, which that
  /// script does not use. Nor is anyone in a script of this region an
  /// operator it does not have.
  OperatorDetail? named(String speaker, {String? source}) =>
      _byName[(source, speaker.trim())];

  static final empty = StoryOperators(const []);
}

/// The region an operator's name comes from, null for this one, and the name.
typedef _NameKey = (String?, String);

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
