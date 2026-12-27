import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../data_sources/region_code.dart';
import '../../../domain/level_ref.dart';
import '../../../domain/packs/autochess.dart';
import '../../../domain/stage.dart';
import '../../enemies/enemies_tool.dart';
import '../../enemies/enemy_providers.dart';
import '../../shared/app_prefs.dart';
import '../../shared/preview_content.dart';
import '../../shared/region_async.dart';
import '../../tools/nexus_tool.dart';
import '../../tools/tool_registry.dart';

/// A level file of a season: its id, and the region ahead whose files have
/// it (`cn`), null for the reader's own.
typedef AutochessLevelKey = (String levelId, String? source);

AutochessLevelKey autochessLevelKey(AutochessSeason season, String levelId) =>
    (levelId, season.info.unreleasedSource);

/// The battle of a level file of the region.
final autochessLevelOfProvider = FutureProvider.autoDispose
    .family<StageDetail, (RegionCode, AutochessLevelKey)>((ref, key) {
  final (region, (levelId, source)) = key;
  ref.watch(dataRevisionProvider);
  final service = ref.watch(stageServiceProvider);
  return retriedOnReturn(
    ref,
    region,
    () => service.levelDetail(
      region,
      LevelRef(
        levelId: levelId,
        source: RegionCode.values
            .where((region) => region.value == source)
            .firstOrNull,
      ),
    ),
  );
});

/// [autochessLevelOfProvider] of the selected region.
final autochessLevelProvider =
    ofSelectedRegionFamilyAutoDispose(autochessLevelOfProvider);

/// Finds an enemy in the region's archive, else in that of a region ahead
/// while the user wants unreleased content. Null for one neither has, and
/// until they are loaded.
final autochessEnemyLookupProvider =
    Provider.autoDispose<EnemyEntry? Function(String enemyId)>((ref) {
  final codex = ref.watch(enemyCodexProvider).valueOrNull;
  final ahead = ref.watch(includeUnreleasedProvider)
      ? ref.watch(previewEnemiesProvider).valueOrNull
      : null;
  return (enemyId) => codex?[enemyId] ?? ahead?.enemy(enemyId);
});

/// Whether the app has pages for enemies.
final autochessEnemyPagesProvider = Provider.autoDispose<bool>(
  (ref) => ref.watch(nexusToolsProvider).offers(enemiesTool),
);
