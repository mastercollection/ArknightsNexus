import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../data_sources/region_code.dart';
import '../domain/packs/ra_sand.dart';
import 'normalizers/packs/ra_sand_pack.dart';
import 'pack_service.dart';

/// Tales Within the Sand of a region, from its published pack.
///
/// Every method throws `PackUnavailableFailure` when its shard cannot be
/// loaded; `ToolFailureView` shows it. `PackService` keeps the decoded
/// shards, so calling these again costs nothing.
class RaSandService {
  const RaSandService(this._packs);

  final PackService _packs;

  /// Items, crafting, dishes, prices, techs and merits. Every other part
  /// names its items through this one.
  Future<RaSandCatalogue> catalogue(RegionCode region) =>
      _part(region, RaSandShard.items);

  Future<RaSandRegions> regions(RegionCode region) =>
      _part(region, RaSandShard.regions);

  Future<RaSandEvents> events(RegionCode region) =>
      _part(region, RaSandShard.events);

  Future<RaSandRift> rift(RegionCode region) => _part(region, RaSandShard.rift);

  Future<T> _part<T extends RaSandPart>(
    RegionCode region,
    RaSandShard shard,
  ) async =>
      await _packs.load(region, raSandPack, shard: shard.name) as T;
}

final raSandServiceProvider = Provider<RaSandService>((ref) {
  return RaSandService(ref.watch(packServiceProvider));
});
