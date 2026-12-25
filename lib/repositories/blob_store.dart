import 'dart:typed_data';

import '../core/errors/app_failure.dart';

/// Named byte blobs that outlive the session where the platform has a disk
/// (`FileBlobStore`) and live in memory where it has none (the web build,
/// [MemoryBlobStore]). For data that can be downloaded again: a store may
/// lose any blob at any time.
///
/// Keys match `[a-z0-9_][a-z0-9_./-]*` and contain no `..`
/// (`penguin/kr.json`); anything else throws [InvalidInputFailure]. They
/// become file paths on native builds, which rules out a few more: an empty
/// path segment, a segment that ends in a dot, and a segment Windows reads as
/// a device (`nul`, `con.json`). A key must not also be the folder of another
/// key (`a` next to `a/b`).
///
/// Keys are lower case because a file system that ignores case would make
/// one file of two keys. Lower-case an id before it goes into a key: an enum
/// value's `name`, not an upper-case code such as `PenguinServer.value`
/// ('CN').
abstract interface class BlobStore {
  /// The blob, or null when there is none. Do not modify the returned list.
  Future<Uint8List?> read(String key);

  /// [bytes] must not change before the returned future completes.
  Future<void> write(String key, List<int> bytes);

  /// Does nothing when there is no such blob.
  Future<void> delete(String key);
}

final _blobKeyPattern = RegExp(r'^[a-z0-9_][a-z0-9_./-]*$');

/// The names Windows keeps for devices, whatever extension follows.
final _deviceName = RegExp(r'^(?:con|prn|aux|nul|com[0-9]|lpt[0-9])(?:\.|$)');

/// Throws [InvalidInputFailure] unless [key] is a valid [BlobStore] key.
///
/// Keys become file paths on native builds, so nothing may reach outside the
/// store's folder, and both stores accept exactly the same keys: what would
/// not name a file of its own on one platform is refused on all.
void checkBlobKey(String key) {
  if (!_blobKeyPattern.hasMatch(key) ||
      key.contains('..') ||
      key.split('/').any(_isNoFileName)) {
    throw InvalidInputFailure('Invalid blob key: $key');
  }
}

/// Windows drops a trailing dot, so `a.` and `a` would be one file, and
/// opens a device instead of a file for a device name.
bool _isNoFileName(String segment) =>
    segment.isEmpty || segment.endsWith('.') || _deviceName.hasMatch(segment);

/// A [BlobStore] that lasts as long as the app, holding at most [maxBytes]:
/// the least recently used blobs are dropped first.
class MemoryBlobStore implements BlobStore {
  MemoryBlobStore({int maxBytes = 32 * 1024 * 1024}) : _maxBytes = maxBytes;

  final int _maxBytes;

  /// In use order, least recently used first.
  final _blobs = <String, Uint8List>{};
  int _bytes = 0;

  @override
  Future<Uint8List?> read(String key) async {
    checkBlobKey(key);
    final blob = _blobs.remove(key);
    if (blob == null) {
      return null;
    }
    _blobs[key] = blob;
    return blob.asUnmodifiableView();
  }

  @override
  Future<void> write(String key, List<int> bytes) async {
    checkBlobKey(key);
    _remove(key);
    _blobs[key] = Uint8List.fromList(bytes);
    _bytes += bytes.length;
    // A blob over the limit by itself goes too: the limit is the promise.
    while (_bytes > _maxBytes && _blobs.isNotEmpty) {
      _remove(_blobs.keys.first);
    }
  }

  @override
  Future<void> delete(String key) async {
    checkBlobKey(key);
    _remove(key);
  }

  void _remove(String key) {
    final removed = _blobs.remove(key);
    if (removed != null) {
      _bytes -= removed.length;
    }
  }
}
