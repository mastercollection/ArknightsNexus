import 'dart:typed_data';

/// Named byte blobs that outlive the session where the platform has a disk
/// (`FileBlobStore`) and live in memory where it has none (the web build,
/// [MemoryBlobStore]). For data that can be downloaded again: a store may
/// drop any blob at any time.
///
/// Keys match `[a-z0-9_][a-z0-9_./-]*`, contain no `..` and no empty path
/// segment (`penguin/kr.json`); anything else throws `InvalidInputFailure`.
abstract interface class BlobStore {
  /// The blob, or null when there is none.
  Future<Uint8List?> read(String key);

  Future<void> write(String key, List<int> bytes);

  /// Does nothing when there is no such blob.
  Future<void> delete(String key);
}

/// Throws `InvalidInputFailure` unless [key] is a valid [BlobStore] key.
void checkBlobKey(String key) {
  throw UnimplementedError();
}

/// A [BlobStore] that lasts as long as the app, holding at most [maxBytes]:
/// the least recently used blobs are dropped first.
class MemoryBlobStore implements BlobStore {
  MemoryBlobStore({int maxBytes = 32 * 1024 * 1024}) : _maxBytes = maxBytes;

  // ignore: unused_field
  final int _maxBytes;

  @override
  Future<Uint8List?> read(String key) => throw UnimplementedError();

  @override
  Future<void> write(String key, List<int> bytes) => throw UnimplementedError();

  @override
  Future<void> delete(String key) => throw UnimplementedError();
}
