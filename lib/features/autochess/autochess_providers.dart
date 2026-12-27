import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/errors/app_failure.dart';
import '../../data_sources/region_code.dart';
import '../../domain/packs/autochess.dart';
import '../../services/normalizers/packs/autochess_pack.dart';
import '../../services/pack_service.dart';
import '../shared/region_async.dart';

/// The seasons of the region, those of a region ahead included whether or
/// not the user wants to see them. Null while the region's `autochess` pack
/// is not published; any other failure to load it is an error.
final autochessIndexOfProvider =
    FutureProvider.family<AutochessIndex?, RegionCode>((ref, region) {
  ref.watch(dataRevisionProvider);
  final service = ref.watch(packServiceProvider);
  return retriedOnReturn(
    ref,
    region,
    () async =>
        (await _shard(service, region, AutochessData.indexShard))?.index,
  );
});

/// [autochessIndexOfProvider] of the selected region.
final autochessIndexProvider = ofSelectedRegion(autochessIndexOfProvider);

/// One season, by its id. Null while the pack is not published and for a
/// season the region does not have.
final autochessSeasonOfProvider =
    FutureProvider.family<AutochessSeason?, (RegionCode, String)>((ref, key) {
  final (region, seasonId) = key;
  ref.watch(dataRevisionProvider);
  final service = ref.watch(packServiceProvider);
  return retriedOnReturn(
    ref,
    region,
    () async => (await _shard(service, region, seasonId))?.season,
  );
});

/// [autochessSeasonOfProvider] of the selected region, by season id.
final autochessSeasonProvider =
    ofSelectedRegionFamily(autochessSeasonOfProvider);

Future<AutochessData?> _shard(
  PackService service,
  RegionCode region,
  String shard,
) async {
  try {
    return await service.load(region, autochessPack, shard: shard);
  } on PackUnavailableFailure catch (failure) {
    if (failure.reason == PackUnavailableReason.notPublished) {
      return null;
    }
    rethrow;
  }
}
