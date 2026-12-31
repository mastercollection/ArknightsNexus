import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/errors/app_failure.dart';
import '../../data_sources/region_code.dart';
import '../../domain/level_ref.dart';
import '../../domain/packs/crisis.dart';
import '../../domain/packs/level_index.dart';
import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/crisis_service.dart';
import '../../services/level_index_service.dart';
import '../shared/app_prefs.dart';
import '../shared/region_async.dart';
import '../shared/region_snapshot_providers.dart';

final crisisDataOfProvider =
    FutureProvider.family<CrisisData, RegionCode>((ref, region) {
  ref.watch(dataRevisionProvider);
  final service = ref.watch(crisisServiceProvider);
  return retriedOnReturn(ref, region, () => service.load(region));
});

/// [crisisDataOfProvider] of the selected region.
final crisisDataProvider = ofSelectedRegion(crisisDataOfProvider);

/// The seasons the list shows: an unreleased one only while the reader wants
/// to see such content. A link opens its stages all the same.
final crisisSeasonsProvider = Provider<List<HologramSeason>>((ref) {
  final data = ref.watch(crisisDataProvider).valueOrNull;
  final includeUnreleased = ref.watch(includeUnreleasedProvider);
  return [
    for (final season in data?.seasons ?? const <HologramSeason>[])
      if (includeUnreleased || !season.unreleased) season,
  ];
});

/// What the pages look up in the region's snapshot.
class CrisisLookup {
  const CrisisLookup({this.stages = const {}, this.enemyIds = const {}});

  /// By code, the stage a matrix stage of that code is modelled on.
  final Map<String, StageSummary> stages;

  /// The enemies that have a page.
  final Set<String> enemyIds;
}

final crisisLookupOfProvider =
    FutureProvider.family<CrisisLookup, RegionCode>((ref, region) async {
  final snapshot = await ref.watch(regionSnapshotOfProvider(region).future);
  if (snapshot == null) {
    return const CrisisLookup();
  }
  final stages = <String, StageSummary>{};
  for (final stage in snapshot.stages) {
    // A Challenge Mode copy has the code of its stage.
    if (stage.difficulty != 'NORMAL' || stage.stageId.contains('#')) {
      continue;
    }
    final before = stages[stage.code];
    if (before == null || _environmentRank(stage) > _environmentRank(before)) {
      stages[stage.code] = stage;
    }
  }
  return CrisisLookup(
    stages: stages,
    enemyIds: {for (final enemy in snapshot.enemies) enemy.enemyId},
  );
});

/// From chapter 9 on a code names up to three stages, one per environment;
/// the matrix table does not say which it means, and the enemies of the
/// standard and the adverse one are the same. Linking the hardest is our own
/// choice.
int _environmentRank(StageSummary stage) => switch (stage.diffGroup) {
      'TOUGH' => 2,
      'EASY' => 0,
      _ => 1,
    };

final crisisLookupProvider = Provider<CrisisLookup>(
  (ref) =>
      ref
          .watch(crisisLookupOfProvider(ref.watch(regionProvider)))
          .valueOrNull ??
      const CrisisLookup(),
);

/// The level file of [stage]. A region that does not have the season has no
/// file of it either.
LevelRef crisisLevelRef(HologramSeason season, HologramStage stage) => LevelRef(
      levelId: stage.levelId,
      code: stage.code,
      title: stage.title,
      source: switch (season) {
        HologramSeason(unreleased: true, :final source?) =>
          RegionCode.parse(source),
        _ => null,
      },
    );

/// The battle of a matrix stage, and its entry in the level index; without
/// the entry nobody can say how many of an enemy come.
typedef CrisisBattle = ({StageDetail detail, LevelIndexEntry? entry});

final crisisBattleOfProvider = FutureProvider.autoDispose
    .family<CrisisBattle, (RegionCode, String)>((ref, key) async {
  final (region, stageId) = key;
  ref.watch(dataRevisionProvider);
  final data = await ref.watch(crisisDataOfProvider(region).future);
  final found = data.find(stageId);
  if (found == null) {
    throw InvalidInputFailure('Unknown matrix stage $stageId');
  }
  final (season, stage) = found;
  final level = crisisLevelRef(season, stage);
  final index = ref.watch(levelIndexServiceProvider);
  final stages = ref.watch(stageServiceProvider);

  Future<LevelIndexEntry?> entryOf(RegionCode region) async {
    try {
      return await index.level(region, stage.levelId);
    } on PackUnavailableFailure {
      return null;
    }
  }

  final entry = await entryOf(level.source ?? region);
  final detail = await stages.levelDetail(region, level);
  return (detail: detail, entry: entry);
});

/// [crisisBattleOfProvider] of the selected region.
final crisisBattleProvider =
    ofSelectedRegionFamilyAutoDispose(crisisBattleOfProvider);
