import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../core/errors/app_failure.dart';
import '../core/storage/app_directories.dart';
import 'blob_store.dart';

/// [BlobStore] backed by files under `<cacheRoot>/blobs/`, one per key.
class FileBlobStore implements BlobStore {
  FileBlobStore(this._directories);

  final AppDirectories _directories;

  /// Last queued read or change per key. What is done to one blob runs one
  /// after another, in call order: Windows refuses to replace or delete a
  /// file that is open, and two renames racing onto one target fail there.
  final _pending = <String, Future<void>>{};
  int _tempCounter = 0;

  Future<File> _file(String key) async {
    checkBlobKey(key);
    final root = await _directories.cacheRoot();
    return File(p.joinAll([root.path, 'blobs', ...key.split('/')]));
  }

  @override
  Future<Uint8List?> read(String key) {
    return _queued(key, () async {
      final file = await _file(key);
      try {
        return await file.readAsBytes();
      } on FileSystemException {
        // Missing or unreadable: the same to a caller that can download
        // again.
        return null;
      }
    });
  }

  @override
  Future<void> write(String key, List<int> bytes) {
    return _queued(key, () async => _write(await _file(key), bytes));
  }

  @override
  Future<void> delete(String key) {
    return _queued(key, () async {
      final file = await _file(key);
      try {
        await _retried(file.delete);
      } on PathNotFoundException {
        // Already gone.
      }
    });
  }

  /// Writes to a temporary file and renames it over the target, so a reader
  /// (or a crash) never sees half a blob.
  Future<void> _write(File target, List<int> bytes) async {
    await target.parent.create(recursive: true);
    final temp = File(
      '${target.path}.${pid}_${DateTime.now().microsecondsSinceEpoch}_'
      '${_tempCounter++}.tmp',
    );
    try {
      await temp.writeAsBytes(bytes, flush: true);
      // The rename replaces an existing file on every supported platform.
      await _retried(() => temp.rename(target.path));
    } finally {
      try {
        if (await temp.exists()) {
          await temp.delete();
        }
      } on FileSystemException {
        // A leftover temporary file in the cache is harmless.
      }
    }
  }

  /// Runs [change], and again after a short wait while it fails. The queue
  /// keeps this store's own reads out of the way, but not another store over
  /// the same folder or a virus scanner, and Windows fails a rename or a
  /// delete while anyone has the file open.
  static Future<void> _retried(Future<Object?> Function() change) async {
    for (var attempt = 0;; attempt++) {
      try {
        await change();
        return;
      } on PathNotFoundException {
        // Nothing a wait would change.
        rethrow;
      } on FileSystemException {
        if (attempt == 4) {
          rethrow;
        }
        await Future<void>.delayed(Duration(milliseconds: 20 << attempt));
      }
    }
  }

  /// Runs [operation] after what was queued for [key] before it. Queued
  /// before anything is awaited, so reads and changes apply in call order.
  Future<T> _queued<T>(String key, Future<T> Function() operation) {
    try {
      checkBlobKey(key);
    } on InvalidInputFailure catch (error, stackTrace) {
      return Future.error(error, stackTrace);
    }
    final previous = _pending[key];
    final run =
        previous == null ? operation() : previous.then((_) => operation());
    final settled = run.then<void>((_) {}, onError: (Object _) {});
    _pending[key] = settled;
    settled.whenComplete(() {
      if (identical(_pending[key], settled)) {
        _pending.remove(key);
      }
    });
    return run;
  }
}
