import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../core/errors/app_failure.dart';
import '../core/http/http_client.dart';
import '../core/http/package_http_client.dart';
import '../core/logging/app_logger.dart';
import '../data_sources/region_code.dart';
import '../domain/packs/stories.dart';
import '../domain/story_script.dart';
import '../repositories/blob_store.dart';
import 'normalizers/packs/stories_pack.dart';
import 'pack_service.dart';
import 'story_script_parser.dart';

/// The story archive of a region: its index (pack `stories`), and the
/// scripts and official synopses, which are files of the game data fetched
/// one at a time.
///
/// The index has the sets of the regions ahead as well
/// (`StorySet.unreleasedSource`). Their files are asked of the region they
/// come from, and are kept as that region's.
///
/// Scripts are kept in the [BlobStore], the [maxStoredScripts] read last;
/// synopses only for the session. A file that does not exist upstream is an
/// ordinary answer, null, not a failure.
class StoryService {
  StoryService({
    required PackService packs,
    required NexusHttpClient httpClient,
    required BlobStore store,
    required AppLogger logger,
    DateTime Function() clock = DateTime.now,
  })  : _packs = packs,
        _httpClient = httpClient,
        _store = store,
        _logger = logger,
        _clock = clock;

  /// Our own number: some 2 MB, a chapter and an event or two.
  static const maxStoredScripts = 60;

  /// Parsed scripts kept for the session: the one shown, those before and
  /// after it, and a few of the way back.
  static const maxSessionScripts = 8;

  /// Synopses asked for at a time.
  static const maxSynopsisRequests = 4;

  static const _indexKey = 'stories/index.json';

  final PackService _packs;
  final NexusHttpClient _httpClient;
  final BlobStore _store;
  final AppLogger _logger;
  final DateTime Function() _clock;

  /// Least recently used first; null for a script upstream does not have.
  final _scripts = <String, StoryScript?>{};
  final _loadingScripts = <String, Future<StoryScript?>>{};

  final _synopses = <String, String?>{};
  final _loadingSynopses = <String, Future<String?>>{};
  int _synopsisRequests = 0;
  final _waiting = Queue<Completer<void>>();

  /// When each stored script was last read (milliseconds since 1970), by
  /// its key; null until the index was read.
  Map<String, int>? _stored;

  /// The last change of the store. They run one after another.
  Future<void> _changes = Future.value();

  /// Throws `PackUnavailableFailure`.
  Future<StoriesData> load(RegionCode region) =>
      _packs.load(region, storiesPack);

  /// The script at [path] (`StoryEpisode.script`); null when upstream has
  /// none. Throws [NetworkFailure] when it is not stored and cannot be
  /// downloaded.
  Future<StoryScript?> script(RegionCode region, String path) {
    final key = 'stories/${region.value}/$path.txt';
    if (_scripts.containsKey(key)) {
      final script = _scripts.remove(key);
      _scripts[key] = script;
      return Future.value(script);
    }
    return _loadingScripts[key] ??= _loadScript(region, path, key)
        // A block: whenComplete would wait for the future that remove
        // returns, which is this one.
        .whenComplete(() {
      _loadingScripts.remove(key);
    });
  }

  /// The game's own summary of an episode ([StoryEpisode.info]); null when
  /// there is none.
  Future<String?> synopsis(RegionCode region, String infoPath) {
    if (infoPath.isEmpty) {
      return Future.value();
    }
    final key = '${region.value}|$infoPath';
    if (_synopses.containsKey(key)) {
      return Future.value(_synopses[key]);
    }
    return _loadingSynopses[key] ??=
        _loadSynopsis(region, infoPath, key).whenComplete(() {
      _loadingSynopses.remove(key);
    });
  }

  /// Completes when everything read so far is in the store; for tests.
  Future<void> get settled => _changes;

  Future<StoryScript?> _loadScript(
    RegionCode region,
    String path,
    String key,
  ) async {
    final stored = await _readStored(key);
    final downloaded = stored == null
        ? await _download(region.descriptor.storyUri(path))
        : null;
    final source = stored ?? downloaded;
    final script = source == null
        ? null
        // One bad byte is no reason to withhold an episode.
        : parseStoryScript(utf8.decode(source, allowMalformed: true));
    _scripts[key] = script;
    while (_scripts.length > maxSessionScripts) {
      _scripts.remove(_scripts.keys.first);
    }
    if (source != null) {
      unawaited(_used(key, downloaded));
    }
    return script;
  }

  Future<String?> _loadSynopsis(
    RegionCode region,
    String infoPath,
    String key,
  ) async {
    if (_synopsisRequests >= maxSynopsisRequests) {
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    } else {
      _synopsisRequests++;
    }
    try {
      final bytes =
          await _download(region.descriptor.storyUri('[uc]$infoPath'));
      final text = bytes == null
          ? ''
          : utf8
              .decode(bytes, allowMalformed: true)
              .replaceAll('\uFEFF', '')
              .replaceAll(r'\n', '\n')
              .replaceAll('\r', '')
              .trim();
      return _synopses[key] = text.isEmpty ? null : text;
    } finally {
      // The next one takes over this place.
      if (_waiting.isEmpty) {
        _synopsisRequests--;
      } else {
        _waiting.removeFirst().complete();
      }
    }
  }

  /// Null when there is no such file.
  Future<Uint8List?> _download(Uri uri) async {
    try {
      return await _httpClient.getBytes(uri);
    } on NetworkFailure catch (failure) {
      if (failure.statusCode == 404) {
        return null;
      }
      rethrow;
    }
  }

  // -------------------------------------------------------------------------
  // The store
  // -------------------------------------------------------------------------

  Future<Uint8List?> _readStored(String key) async {
    try {
      return await _store.read(key);
    } catch (error, stackTrace) {
      _logger.warning('Stored script $key unreadable', error, stackTrace);
      return null;
    }
  }

  /// Notes that the script [key] was read now and stores it when it was
  /// downloaded ([bytes]). A store that cannot write costs a later session a
  /// download, nothing else.
  Future<void> _used(String key, Uint8List? bytes) {
    final now = _clock().millisecondsSinceEpoch;
    return _changes = _changes.then((_) async {
      try {
        final stored = _stored ??= await _readIndex();
        if (bytes != null) {
          await _store.write(key, bytes);
        }
        stored
          ..remove(key)
          ..[key] = now;
        while (stored.length > maxStoredScripts) {
          final oldest = stored.keys.first;
          await _store.delete(oldest);
          stored.remove(oldest);
        }
        await _store.write(_indexKey, utf8.encode(jsonEncode(stored)));
      } catch (error, stackTrace) {
        _logger.warning('Script $key not stored', error, stackTrace);
      }
    });
  }

  /// The store can neither list its keys nor tell their age, so this blob
  /// does. Without a usable one the list starts again empty: a script that
  /// is still stored comes back to it when it is read.
  ///
  /// Oldest first.
  Future<Map<String, int>> _readIndex() async {
    try {
      final bytes = await _store.read(_indexKey);
      if (bytes == null) {
        return {};
      }
      final json = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
      final entries = [
        for (final MapEntry(:key, :value) in json.entries)
          if (value is int && key.startsWith('stories/')) (key, value),
      ]..sort((a, b) => a.$2.compareTo(b.$2));
      return {for (final (key, time) in entries) key: time};
    } catch (error, stackTrace) {
      _logger.warning('List of stored scripts lost', error, stackTrace);
      return {};
    }
  }
}

final storyServiceProvider = Provider<StoryService>((ref) {
  final httpClient = PackageHttpClient();
  ref.onDispose(httpClient.close);
  return StoryService(
    packs: ref.watch(packServiceProvider),
    httpClient: httpClient,
    store: ref.watch(blobStoreProvider),
    logger: ref.watch(appLoggerProvider),
  );
});
