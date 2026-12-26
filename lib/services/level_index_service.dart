import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../core/errors/app_failure.dart';
import '../data_sources/region_code.dart';
import '../domain/packs/level_index.dart';
import 'normalizers/packs/level_index_pack.dart';
import 'pack_service.dart';

/// Reads the level index: per level file of a region, the enemies it names
/// and how many of each its waves spawn (pack `level_index`).
///
/// The pack exists only on the published site (it is built from every level
/// file of the region), so every method throws [PackUnavailableFailure]
/// where the site, or a stored copy of what it served, cannot be had; show
/// it with `ToolFailureView`. And it may be older or newer than the
/// snapshot: expect enemy ids the snapshot lacks and levels the index lacks.
class LevelIndexService {
  LevelIndexService(this._packs);

  final PackService _packs;

  /// The last index put together per region, with the shards it is made of.
  final _indexes = <RegionCode, _Assembled>{};

  /// The entry of the level [levelId] (`StageSummary.levelId`, any casing);
  /// null when the index lacks it. Loads only the level's shard.
  Future<LevelIndexEntry?> level(RegionCode region, String levelId) async {
    final found = await levels(region, [levelId]);
    return found[levelIndexKey(levelId)];
  }

  /// The entries of [levelIds] by [levelIndexKey], without the levels the
  /// index lacks. Loads each shard they are in once.
  Future<Map<String, LevelIndexEntry>> levels(
    RegionCode region,
    Iterable<String> levelIds,
  ) async {
    final keys = {for (final id in levelIds) levelIndexKey(id)};
    final wanted = {for (final key in keys) levelIndexShardOf(key)};
    final published = await _packs.shards(region, levelIndexPack);
    // A shard the site does not list has no level. An empty list says
    // nothing (no pack, or no manifest): the load below then tells which.
    final shards = [
      for (final shard in wanted)
        if (published.isEmpty || published.contains(shard)) shard,
    ];
    final loaded = await Future.wait([
      for (final shard in shards)
        _packs.load(region, levelIndexPack, shard: shard),
    ]);
    final found = <String, LevelIndexEntry>{};
    for (final shard in loaded) {
      for (final key in keys) {
        if (shard.levels[key] case final entry?) {
          found[key] = entry;
        }
      }
    }
    return found;
  }

  /// Every level of [region], with the lookup by enemy: loads every shard,
  /// some fifteen files.
  Future<LevelIndex> index(RegionCode region) async {
    final shards = await _packs.shards(region, levelIndexPack);
    if (shards.isEmpty) {
      // No pack, another format, or no manifest. One load tells which.
      await _packs.load(region, levelIndexPack, shard: _probeShard);
      // It was served, so from a copy stored on the device while the
      // manifest cannot be read: the other shards may be stored too, but
      // nothing lists them.
      throw PackUnavailableFailure(
        'The shards of ${levelIndexPack.id} for ${region.value} are not '
        'known without the published manifest',
        packId: levelIndexPack.id,
        reason: PackUnavailableReason.network,
      );
    }

    final parts = await Future.wait([
      for (final shard in shards)
        _packs.load(region, levelIndexPack, shard: shard),
    ]);
    // The pack service hands out the same decoded shard until the site
    // publishes another, so the lookup by enemy is built once per content.
    final last = _indexes[region];
    if (last != null && last.isMadeOf(parts)) {
      return last.index;
    }
    final index = LevelIndex(parts);
    _indexes[region] = _Assembled(parts, index);
    return index;
  }

  /// A shard every region has: the main story.
  static const _probeShard = 'obt_main';
}

class _Assembled {
  const _Assembled(this.parts, this.index);

  final List<LevelIndexShard> parts;
  final LevelIndex index;

  bool isMadeOf(List<LevelIndexShard> other) {
    if (other.length != parts.length) {
      return false;
    }
    for (var i = 0; i < parts.length; i++) {
      if (!identical(parts[i], other[i])) {
        return false;
      }
    }
    return true;
  }
}

final levelIndexServiceProvider = Provider<LevelIndexService>((ref) {
  return LevelIndexService(ref.watch(packServiceProvider));
});
