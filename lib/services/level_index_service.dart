import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../core/errors/app_failure.dart';
import '../core/logging/app_logger.dart';
import '../data_sources/region_code.dart';
import '../domain/packs/level_index.dart';
import '../domain/packs/pack_spec.dart';
import '../repositories/blob_store.dart';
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
  /// [store] keeps the shard names of each region, which only the manifest
  /// lists, for a session that cannot read it; without one the whole index
  /// ([index]) needs the manifest.
  LevelIndexService(this._packs, {BlobStore? store, AppLogger? logger})
      : _store = store,
        _logger = logger;

  final PackService _packs;
  final BlobStore? _store;
  final AppLogger? _logger;

  /// The last index put together per region, with the shards it is made of.
  final _indexes = <RegionCode, _Assembled>{};

  /// What [_store] holds per region as far as this session wrote it, so a
  /// list is written once and again only when the site lists other shards.
  final _storedShards = <RegionCode, String>{};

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
    final published = await _publishedShards(region);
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
  ///
  /// While the manifest cannot be read (offline after a restart), the
  /// shards are the ones it listed last, each from the copy stored on the
  /// device, whatever version that is. The index is never put together of
  /// fewer: where one of them is not stored the failure's reason is
  /// `network`.
  Future<LevelIndex> index(RegionCode region) async {
    var shards = await _publishedShards(region);
    if (shards.isEmpty) {
      // No pack, another format, or no manifest. One load tells which.
      await _packs.load(region, levelIndexPack, shard: _probeShard);
      // It was served, so from a copy stored on the device while the
      // manifest cannot be read. The other shards may be stored too; their
      // names are the ones remembered from the last manifest.
      shards = await _rememberedShards(region);
      if (shards.isEmpty) {
        throw PackUnavailableFailure(
          'The shards of ${levelIndexPack.id} for ${region.value} are not '
          'known without the published manifest',
          packId: levelIndexPack.id,
          reason: PackUnavailableReason.network,
        );
      }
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

  /// The shards the site lists for [region], remembered for a session that
  /// cannot ask; empty as `PackService.shards` is.
  Future<List<String>> _publishedShards(RegionCode region) async {
    final shards = await _packs.shards(region, levelIndexPack);
    final store = _store;
    if (shards.isEmpty || store == null) {
      return shards;
    }
    final text = jsonEncode({
      _formatKey: levelIndexPack.formatVersion,
      _shardsKey: shards,
    });
    if (_storedShards[region] != text) {
      // Before the write, so that concurrent callers make one.
      _storedShards[region] = text;
      try {
        await store.write(_blobKey(region), utf8.encode(text));
      } catch (error, stackTrace) {
        // Costs a later session without the manifest the whole index, not
        // this call.
        _storedShards.remove(region);
        _logger?.warning(
          'Shard names of ${levelIndexPack.id} (${region.value}) not stored',
          error,
          stackTrace,
        );
      }
    }
    return shards;
  }

  /// The shard names [_publishedShards] stored for [region] in the spec's
  /// format; empty when there are none or they do not read as shard names.
  Future<List<String>> _rememberedShards(RegionCode region) async {
    final store = _store;
    if (store == null) {
      return const [];
    }
    try {
      final bytes = await store.read(_blobKey(region));
      final json = bytes == null ? null : jsonDecode(utf8.decode(bytes));
      if (json
          case {
            _formatKey: final int format,
            _shardsKey: final List<Object?> shards,
          }
          when format == levelIndexPack.formatVersion &&
              shards.every(_isShardName)) {
        return shards.cast<String>();
      }
    } catch (error, stackTrace) {
      _logger?.warning(
        'Shard names of ${levelIndexPack.id} (${region.value}) unreadable',
        error,
        stackTrace,
      );
    }
    return const [];
  }

  static bool _isShardName(Object? value) =>
      value is String && value.isNotEmpty && isValidPackShard(value);

  /// Outside `packs/`, where the pack service keeps the files themselves
  /// under names a shard could have.
  static String _blobKey(RegionCode region) =>
      '${levelIndexPack.id}/${region.value}/shards.json';

  static const _formatKey = 'formatVersion';
  static const _shardsKey = 'shards';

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
  return LevelIndexService(
    ref.watch(packServiceProvider),
    store: ref.watch(blobStoreProvider),
    logger: ref.watch(appLoggerProvider),
  );
});
