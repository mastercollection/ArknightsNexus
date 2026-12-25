import 'dart:typed_data';

import '../core/storage/app_directories.dart';
import 'blob_store.dart';

/// [BlobStore] backed by files under `<cacheRoot>/blobs/`, one per key.
class FileBlobStore implements BlobStore {
  FileBlobStore(this._directories);

  // ignore: unused_field
  final AppDirectories _directories;

  @override
  Future<Uint8List?> read(String key) => throw UnimplementedError();

  @override
  Future<void> write(String key, List<int> bytes) => throw UnimplementedError();

  @override
  Future<void> delete(String key) => throw UnimplementedError();
}
