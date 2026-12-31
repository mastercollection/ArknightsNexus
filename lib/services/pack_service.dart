import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

import '../core/concurrency/background.dart';
import '../core/errors/app_failure.dart';
import '../core/http/http_client.dart';
import '../core/logging/app_logger.dart';
import '../data_sources/published_data.dart';
import '../data_sources/region_code.dart';
import '../domain/packs/pack_envelope.dart';
import '../domain/packs/pack_spec.dart';
import '../repositories/blob_store.dart';
import 'published_manifest_source.dart';

/// Loads data packs: feature data the site publishes per region next to the
/// snapshot (see [PackSpec]).
///
/// A pack may be newer or older than the cached snapshot, since the two are
/// downloaded separately. Callers must cope with ids the snapshot does not
/// have (show the raw id or skip the row) and with ids the pack lacks.
abstract interface class PackService {
  /// The pack's data for [region]. Throws [PackUnavailableFailure].
  Future<T> load<T>(RegionCode region, PackSpec<T> spec, {String shard = ''});

  /// Shard names the site publishes for this pack in the spec's format; empty
  /// when it publishes none or the manifest cannot be read.
  Future<List<String>> shards(RegionCode region, PackSpec<Object?> spec);
}

/// [PackService] over the published site, with two caches in front of it:
/// what this session already decoded, and the downloaded files in a
/// [BlobStore] (on disk on native builds), both recognized by the SHA-256
/// the manifest lists. There is no other source: without the published site
/// and without a stored copy a pack is unavailable.
///
/// The manifest is the one the snapshot sync saw last
/// ([PublishedManifestSource.current]); it is downloaded again only when a
/// file turns out not to be the one it lists.
class CachedPackService implements PackService {
  CachedPackService({
    required NexusHttpClient httpClient,
    required PublishedManifestSource manifest,
    required BlobStore store,
    required AppLogger logger,
    int maxSessionBytes = 16 * 1024 * 1024,
  })  : _httpClient = httpClient,
        _manifest = manifest,
        _store = store,
        _logger = logger,
        _maxSessionBytes = maxSessionBytes;

  final NexusHttpClient _httpClient;
  final PublishedManifestSource _manifest;
  final BlobStore _store;
  final AppLogger _logger;
  final int _maxSessionBytes;

  /// Running loads by `region|pack|shard`, so concurrent callers share one.
  final _inFlight = <String, Future<Object?>>{};

  /// Decoded data by the file's SHA-256, least recently used first, weighing
  /// what the manifest says the file weighs.
  final _session = <String, _SessionEntry>{};
  int _sessionBytes = 0;

  /// SHA-256 of the file each `region|pack|shard` was last served from: what
  /// to serve again while the manifest cannot be read.
  final _served = <String, String>{};

  @override
  Future<T> load<T>(RegionCode region, PackSpec<T> spec, {String shard = ''}) {
    if (!spec.enabled || !isValidPackShard(shard)) {
      return Future.error(
        _notPublished(region, spec, shard),
        StackTrace.current,
      );
    }
    final key = '${region.value}|${spec.id}|$shard';
    // Stored as Future<Object?>: specs come out of a List<PackSpec<Object?>>
    // as often as out of a typed constant, and both must share one load.
    final stored =
        _inFlight[key] ??= _load(region, spec, shard, key).whenComplete(() {
      // A block, not `=>`: whenComplete would wait for the future that
      // remove returns, which is this very one.
      _inFlight.remove(key);
    });
    return stored.then((value) => value as T);
  }

  @override
  Future<List<String>> shards(
    RegionCode region,
    PackSpec<Object?> spec,
  ) async {
    if (!spec.enabled) {
      return const [];
    }
    try {
      final manifest = await _manifest.current();
      final pack = manifest.packs[region]?[spec.id];
      if (pack == null || pack.formatVersion != spec.formatVersion) {
        return const [];
      }
      return pack.files.keys.toList()..sort();
    } catch (_) {
      return const [];
    }
  }

  Future<Object?> _load(
    RegionCode region,
    PackSpec<Object?> spec,
    String shard,
    String key,
  ) async {
    final PublishedManifest manifest;
    try {
      manifest = await _manifest.current();
    } catch (error, stackTrace) {
      return _loadWithoutSite(region, spec, shard, key, error, stackTrace);
    }

    var published = _published(manifest, region, spec, shard);
    var refreshed = false;
    while (true) {
      final file = published.file;
      final cached = _cached(file.sha256);
      if (cached != null) {
        _served[key] = file.sha256;
        return cached.value;
      }
      final stored = await _readStored(
        region,
        spec,
        shard,
        sha256: file.sha256,
      );
      if (stored != null) {
        return _remember(key, file.sha256, file.bytes, stored.value);
      }

      try {
        final value = await _download(region, spec, shard, published);
        return _remember(key, file.sha256, file.bytes, value);
      } on _PackFileRejected catch (error) {
        // The site was deployed again since the manifest was read: the file
        // is the new one. Anything else is a broken file.
        if (error.notTheListedFile && !refreshed) {
          refreshed = true;
          final next = await _refreshed(region, spec, shard, published);
          if (next != null) {
            published = next;
            continue;
          }
        }
        _logger.warning(
          'Pack ${_describe(region, spec, shard)} rejected: ${error.message}',
        );
        throw PackUnavailableFailure(
          'Pack ${_describe(region, spec, shard)} failed its check: '
          '${error.message}',
          packId: spec.id,
          reason: PackUnavailableReason.invalid,
        );
      } catch (error, stackTrace) {
        // A manifest that lists a file the site no longer has is stale too.
        if (error is NetworkFailure && error.statusCode == 404 && !refreshed) {
          refreshed = true;
          final next = await _refreshed(region, spec, shard, published);
          if (next != null) {
            published = next;
            continue;
          }
        }
        return _loadWithoutSite(region, spec, shard, key, error, stackTrace);
      }
    }
  }

  /// What is left when the manifest or the file cannot be downloaded: what
  /// this session served before, else the stored copy, whatever version it
  /// is, as long as this build reads its format.
  Future<Object?> _loadWithoutSite(
    RegionCode region,
    PackSpec<Object?> spec,
    String shard,
    String key,
    Object error,
    StackTrace stackTrace,
  ) async {
    final servedSha256 = _served[key];
    final cached = servedSha256 == null ? null : _cached(servedSha256);
    if (cached != null) {
      return cached.value;
    }
    final stored = await _readStored(region, spec, shard);
    if (stored != null) {
      _logger.warning(
        'Pack ${_describe(region, spec, shard)} served from the stored copy '
        '${stored.meta.versionControl}; the site is unreachable',
        error,
      );
      return _remember(key, stored.meta.sha256, stored.bytes, stored.value);
    }
    _logger.warning(
      'Pack ${_describe(region, spec, shard)} unavailable',
      error,
      stackTrace,
    );
    throw PackUnavailableFailure(
      'Pack ${_describe(region, spec, shard)} could not be downloaded: $error',
      packId: spec.id,
      reason: PackUnavailableReason.network,
    );
  }

  /// The manifest's file for the pack in the spec's format.
  _Published _published(
    PublishedManifest manifest,
    RegionCode region,
    PackSpec<Object?> spec,
    String shard,
  ) {
    final pack = manifest.packs[region]?[spec.id];
    if (pack == null) {
      throw _notPublished(region, spec, shard);
    }
    if (pack.formatVersion != spec.formatVersion) {
      throw PackUnavailableFailure(
        'Pack ${_describe(region, spec, shard)} is published in format '
        '${pack.formatVersion}; this app reads ${spec.formatVersion}',
        packId: spec.id,
        reason: PackUnavailableReason.formatMismatch,
      );
    }
    final file = pack.files[shard];
    if (file == null) {
      throw _notPublished(region, spec, shard);
    }
    return (pack: pack, file: file);
  }

  /// After a download that did not give the file [tried] lists: the file a
  /// freshly downloaded manifest lists, or null when that is the same one or
  /// the manifest cannot be downloaded. Throws when the site no longer has
  /// the pack in the spec's format.
  Future<_Published?> _refreshed(
    RegionCode region,
    PackSpec<Object?> spec,
    String shard,
    _Published tried,
  ) async {
    final PublishedManifest manifest;
    try {
      // Past any HTTP cache: a browser would answer with the manifest it
      // already gave, the very one the site has moved on from.
      manifest = await _manifest.fetch(bypassHttpCache: true);
    } catch (error, stackTrace) {
      _logger.warning(
        'Manifest refresh for pack ${_describe(region, spec, shard)} failed',
        error,
        stackTrace,
      );
      return null;
    }
    final next = _published(manifest, region, spec, shard);
    final unchanged = next.file.sha256 == tried.file.sha256 &&
        next.file.path == tried.file.path;
    return unchanged ? null : next;
  }

  Future<Object?> _download(
    RegionCode region,
    PackSpec<Object?> spec,
    String shard,
    _Published published,
  ) async {
    final file = published.file;
    final bytes = await _httpClient.getBytes(
      PublishedData.packFileUri(_manifest.baseUri, file),
    );
    if (bytes.length != file.bytes) {
      throw _PackFileRejected(
        'the file is ${bytes.length} bytes; the manifest says ${file.bytes}',
        notTheListedFile: true,
      );
    }
    final value = await _decodeInBackground(
      spec,
      region,
      shard,
      bytes,
      file.sha256,
    );
    _logger.info(
      'Downloaded pack ${_describe(region, spec, shard)} '
      '${published.pack.versionControl} (${file.bytes} bytes)',
    );
    await _writeStored(
      _blobKey(region, spec.id, shard),
      bytes,
      _StoredMeta(
        sha256: file.sha256,
        formatVersion: published.pack.formatVersion,
        versionControl: published.pack.versionControl,
      ),
    );
    return value;
  }

  /// The decoded [BlobStore] copy in the spec's format; with [sha256], only
  /// the copy of that file. Null when there is none. A copy that does not
  /// decode is deleted.
  Future<_Stored?> _readStored(
    RegionCode region,
    PackSpec<Object?> spec,
    String shard, {
    String? sha256,
  }) async {
    final key = _blobKey(region, spec.id, shard);
    final Uint8List bytes;
    final _StoredMeta meta;
    try {
      final metaBytes = await _store.read('$key.meta');
      final parsed = metaBytes == null ? null : _StoredMeta.tryParse(metaBytes);
      if (parsed == null ||
          parsed.formatVersion != spec.formatVersion ||
          (sha256 != null && parsed.sha256 != sha256)) {
        return null;
      }
      final stored = await _store.read(key);
      if (stored == null) {
        return null;
      }
      meta = parsed;
      bytes = stored;
    } catch (error, stackTrace) {
      _logger.warning(
        'Stored copy of pack ${_describe(region, spec, shard)} unreadable',
        error,
        stackTrace,
      );
      return null;
    }
    try {
      final value = await _decodeInBackground(
        spec,
        region,
        shard,
        bytes,
        meta.sha256,
      );
      return _Stored(value: value, meta: meta, bytes: bytes.length);
    } catch (error) {
      _logger.warning(
        'Stored copy of pack ${_describe(region, spec, shard)} dropped',
        error,
      );
      await _deleteStored(key);
      return null;
    }
  }

  /// The meta blob goes first and comes back last, so it never describes
  /// bytes that are not there yet. A store that cannot write costs the next
  /// session a download, not this load.
  Future<void> _writeStored(
    String key,
    Uint8List bytes,
    _StoredMeta meta,
  ) async {
    try {
      await _store.delete('$key.meta');
      await _store.write(key, bytes);
      await _store.write('$key.meta', utf8.encode(jsonEncode(meta.toJson())));
    } catch (error, stackTrace) {
      _logger.warning('Pack copy $key not stored', error, stackTrace);
    }
  }

  Future<void> _deleteStored(String key) async {
    try {
      await _store.delete('$key.meta');
      await _store.delete(key);
    } catch (error, stackTrace) {
      _logger.warning('Pack copy $key not deleted', error, stackTrace);
    }
  }

  _SessionEntry? _cached(String sha256) {
    final entry = _session.remove(sha256);
    if (entry != null) {
      _session[sha256] = entry;
    }
    return entry;
  }

  Object? _remember(String key, String sha256, int bytes, Object? value) {
    _served[key] = sha256;
    final previous = _session.remove(sha256);
    if (previous != null) {
      _sessionBytes -= previous.bytes;
    }
    _session[sha256] = _SessionEntry(value, bytes);
    _sessionBytes += bytes;
    while (_sessionBytes > _maxSessionBytes && _session.isNotEmpty) {
      _sessionBytes -= _session.remove(_session.keys.first)!.bytes;
    }
    return value;
  }

  /// `_` stands for the unsharded pack, whose shard name is empty.
  static String _blobKey(RegionCode region, String packId, String shard) =>
      'packs/${region.value}/$packId/${shard.isEmpty ? '_' : shard}.json';

  static String _describe(
    RegionCode region,
    PackSpec<Object?> spec,
    String shard,
  ) =>
      '${spec.id}${shard.isEmpty ? '' : '/$shard'} (${region.value})';

  static PackUnavailableFailure _notPublished(
    RegionCode region,
    PackSpec<Object?> spec,
    String shard,
  ) {
    return PackUnavailableFailure(
      'Pack ${_describe(region, spec, shard)} is not published',
      packId: spec.id,
      reason: PackUnavailableReason.notPublished,
    );
  }
}

typedef _Published = ({PublishedPack pack, PublishedFile file});

class _SessionEntry {
  const _SessionEntry(this.value, this.bytes);

  final Object? value;
  final int bytes;
}

class _Stored {
  const _Stored({required this.value, required this.meta, required this.bytes});

  final Object? value;
  final _StoredMeta meta;
  final int bytes;
}

/// What the `.meta` blob next to a stored pack file says about it.
class _StoredMeta {
  const _StoredMeta({
    required this.sha256,
    required this.formatVersion,
    required this.versionControl,
  });

  final String sha256;
  final int formatVersion;
  final String versionControl;

  static _StoredMeta? tryParse(Uint8List bytes) {
    try {
      final json = jsonDecode(utf8.decode(bytes));
      if (json
          case {
            'sha256': final String sha256,
            'formatVersion': final int formatVersion,
            'versionControl': final String versionControl,
          }) {
        return _StoredMeta(
          sha256: sha256,
          formatVersion: formatVersion,
          versionControl: versionControl,
        );
      }
    } on FormatException {
      // Not JSON: no usable copy.
    }
    return null;
  }

  Map<String, Object?> toJson() => {
        'sha256': sha256,
        'formatVersion': formatVersion,
        'versionControl': versionControl,
      };
}

/// A pack file that cannot be used. Holds only text, so it crosses back from
/// the background isolate whatever the cause was.
class _PackFileRejected implements Exception {
  const _PackFileRejected(this.message, {this.notTheListedFile = false});

  final String message;

  /// The bytes are not the file the manifest lists (size or SHA-256), as
  /// opposed to that file being unusable.
  final bool notTheListedFile;

  @override
  String toString() => message;
}

/// Hashes, parses and decodes on a background isolate: a pack is up to a few
/// megabytes of JSON. Declared at the top level so the closure captures only
/// the spec and the bytes.
Future<Object?> _decodeInBackground(
  PackSpec<Object?> spec,
  RegionCode region,
  String shard,
  Uint8List bytes,
  String sha256,
) {
  return runInBackground(
    () => _decodePackFile(spec, region, shard, bytes, sha256),
  );
}

/// Checks [bytes] against [sha256] and the envelope against what was asked
/// for, then decodes the data with [spec]. Throws [_PackFileRejected].
Object? _decodePackFile(
  PackSpec<Object?> spec,
  RegionCode region,
  String shard,
  Uint8List bytes,
  String sha256,
) {
  final actual = crypto.sha256.convert(bytes).toString();
  if (actual != sha256) {
    throw _PackFileRejected(
      'SHA-256 $actual does not match $sha256',
      notTheListedFile: true,
    );
  }
  final PackEnvelope envelope;
  try {
    envelope = PackEnvelope.fromJson(
      jsonDecode(utf8.decode(bytes)) as Map<String, Object?>,
    );
  } catch (error) {
    throw _PackFileRejected('unreadable envelope: $error');
  }
  if (envelope.pack != spec.id ||
      envelope.shard != shard ||
      envelope.region != region ||
      envelope.formatVersion != spec.formatVersion) {
    throw _PackFileRejected(
      'the file is ${envelope.pack}/${envelope.shard} for '
      '${envelope.region.value} in format ${envelope.formatVersion}',
    );
  }
  try {
    return spec.decode(envelope.data);
  } catch (error) {
    throw _PackFileRejected('the data does not decode: $error');
  }
}
