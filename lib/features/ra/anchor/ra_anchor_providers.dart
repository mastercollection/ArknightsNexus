import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../data_sources/region_code.dart';
import '../../../services/ra_anchor_service.dart';
import '../../shared/region_async.dart';
import 'ra_anchor_index.dart';
import 'ra_anchor_paths.dart';

/// The selected region's guide. Reloads with the region and after a sync,
/// which may have seen a newer pack.
final raAnchorIndexOfProvider =
    FutureProvider.family<RaAnchorIndex, RegionCode>((ref, region) {
  ref.watch(dataRevisionProvider);
  final service = ref.watch(raAnchorServiceProvider);
  return retriedOnReturn(
    ref,
    region,
    () async => RaAnchorIndex(await service.guide(region)),
  );
});

/// [raAnchorIndexOfProvider] of the selected region.
final raAnchorIndexProvider = ofSelectedRegion(raAnchorIndexOfProvider);

/// The enemies of a stage, by stage id. A scenario's come from the level
/// index, which may be missing where the guide is there.
final raAnchorEnemiesOfProvider =
    FutureProvider.family<List<String>, (RegionCode, String)>((ref, key) {
  final (region, stageId) = key;
  ref.watch(dataRevisionProvider);
  final service = ref.watch(raAnchorServiceProvider);
  return retriedOnReturn(ref, region, () => service.enemies(region, stageId));
});

/// [raAnchorEnemiesOfProvider] of the selected region.
final raAnchorEnemiesProvider =
    ofSelectedRegionFamily(raAnchorEnemiesOfProvider);

/// The one search of the guide; every tab narrows its list with it. Each page
/// of the guide has its own, and its own [raAnchorSectionProvider] of the
/// events: see `RaAnchorScreen`.
final raAnchorQueryProvider = StateProvider.autoDispose<String>((ref) => '');

/// Which part of a tab is open, for the tabs that have parts.
final raAnchorSectionProvider =
    StateProvider.autoDispose.family<int, RaAnchorTab>((ref, tab) => 0);

/// The place of the scenes among the parts of the events tab.
const raAnchorScenesSection = 1;

/// What the lists are narrowed to, by the name of the filter.
final raAnchorFilterProvider =
    StateProvider.autoDispose.family<String?, String>((ref, name) => null);
