import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../data_sources/region_code.dart';
import '../domain/packs/level_index.dart';
import '../domain/packs/ra_anchor.dart';
import 'level_index_service.dart';
import 'normalizers/packs/ra_anchor_pack.dart';
import 'pack_service.dart';

/// Reclamation Algorithm, Relaunch Anchor, of a region.
///
/// Every method throws `PackUnavailableFailure` when a pack cannot be loaded;
/// `ToolFailureView` shows it. `PackService` keeps the decoded packs, so
/// calling these again costs nothing.
class RaAnchorService {
  const RaAnchorService(this._packs, this._levels);

  final PackService _packs;
  final LevelIndexService _levels;

  Future<RaAnchorGuide> guide(RegionCode region) =>
      _packs.load(region, raAnchorPack);

  /// The enemies the maps of [stageId] name, each once: on a frontier stage
  /// the game's own list, else those of the maps' level files. Empty for an
  /// unknown stage.
  Future<List<String>> enemies(RegionCode region, String stageId) async {
    final guide = await this.guide(region);
    final stage = guide.stages.where((e) => e.id == stageId).firstOrNull;
    if (stage == null || stage.enemies.isNotEmpty) {
      return stage?.enemies ?? const [];
    }
    final levelIds = [
      for (final mapId in stage.grid)
        if (guide.maps[mapId] case final levelId? when levelId.isNotEmpty)
          levelId,
    ];
    if (levelIds.isEmpty) {
      return const [];
    }
    final entries = await _levels.levels(region, levelIds);
    return {
      for (final levelId in levelIds)
        for (final enemy in entries[levelIndexKey(levelId)]?.enemies ??
            const <LevelIndexEnemy>[])
          enemy.enemyId,
    }.toList();
  }
}

final raAnchorServiceProvider = Provider<RaAnchorService>((ref) {
  return RaAnchorService(
    ref.watch(packServiceProvider),
    ref.watch(levelIndexServiceProvider),
  );
});
