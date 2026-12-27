import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../data_sources/region_code.dart';
import '../domain/packs/crisis_history.dart';
import '../domain/packs/level_index.dart';
import 'normalizers/packs/crisis_history_pack.dart';
import 'normalizers/packs/level_index_pack.dart';
import 'pack_service.dart';

/// The seasons of the Contingency Contract in a region, from its published
/// `crisis_history` pack. Throws `PackUnavailableFailure` when a pack cannot
/// be loaded.
class CrisisHistoryService {
  const CrisisHistoryService(this._packs);

  final PackService _packs;

  Future<CrisisHistoryData> load(RegionCode region) =>
      _packs.load(region, crisisHistoryPack);

  /// Where the maps of the two kinds of seasons lie.
  static const _folders = ['obt/rune/', 'obt/crisis/v2/'];

  /// The maps the region has a level of but no season of [history] names,
  /// from the level index. A map that only comes back in a season
  /// (`level_crisis_v2_01-04_b`) is named.
  Future<List<ContractMap>> mapsWithoutSeason(
    RegionCode region,
    CrisisHistoryData history,
  ) async {
    final named = {
      for (final season in history.seasons)
        for (final map in season.maps) map.fileName.toLowerCase(),
    };
    final shards = await Future.wait([
      for (final folder in _folders)
        _packs.load(region, levelIndexPack, shard: levelIndexShardOf(folder)),
    ]);
    return [
      for (final (index, folder) in _folders.indexed)
        for (final key in shards[index].levels.keys)
          if (key.startsWith(folder))
            if (key.substring(folder.length) case final name
                when !named.contains(name))
              ContractMap(id: name),
    ];
  }
}

final crisisHistoryServiceProvider = Provider<CrisisHistoryService>(
  (ref) => CrisisHistoryService(ref.watch(packServiceProvider)),
);
