import 'dart:io';

import 'package:path/path.dart' as p;

import '../core/storage/app_directories.dart';
import 'image_cache_repository.dart';

/// [ImageCacheRepository] backed by the app cache directory. Cache-relative
/// paths use forward slashes and are joined against the platform cache root.
class FileImageCacheRepository implements ImageCacheRepository {
  FileImageCacheRepository(this._directories);

  final AppDirectories _directories;

  Future<String> _absolute(String relativePath) async {
    final root = await _directories.cacheRoot();
    final segments = relativePath.split('/').where((s) => s.isNotEmpty);
    return p.joinAll([root.path, ...segments]);
  }

  @override
  Future<String> pathFor(String relativePath) => _absolute(relativePath);

  @override
  Future<bool> exists(String relativePath) async {
    return File(await _absolute(relativePath)).exists();
  }

  @override
  Future<void> ensureParent(String parentRelativePath) async {
    await Directory(await _absolute(parentRelativePath))
        .create(recursive: true);
  }

  @override
  Future<void> writePart(String partRelativePath, List<int> bytes) async {
    final file = File(await _absolute(partRelativePath));
    await file.writeAsBytes(bytes, flush: true);
  }

  @override
  Future<String> promotePart(
    String partRelativePath,
    String relativePath,
  ) async {
    final part = File(await _absolute(partRelativePath));
    final target = await _absolute(relativePath);
    return (await part.rename(target)).path;
  }

  @override
  Future<void> removeIfExists(String relativePath) async {
    final absolute = await _absolute(relativePath);
    final file = File(absolute);
    if (await file.exists()) {
      await file.delete();
      return;
    }

    final directory = Directory(absolute);
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  }

  @override
  Future<List<String>> trim(
    Iterable<String> directories, {
    required int maxBytes,
    required String keep,
  }) async {
    final files = <({File file, String path, FileStat stat})>[];
    var total = 0;
    for (final relative in directories) {
      final directory = Directory(await _absolute(relative));
      if (!await directory.exists()) {
        continue;
      }
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is! File || entity.path.endsWith('.part')) {
          continue;
        }
        final stat = await entity.stat();
        // Gone since the listing.
        if (stat.type != FileSystemEntityType.file) {
          continue;
        }
        total += stat.size;
        files.add(
          (
            file: entity,
            path: '$relative/${p.basename(entity.path)}',
            stat: stat,
          ),
        );
      }
    }
    if (total <= maxBytes) {
      return const [];
    }

    files.sort((a, b) => a.stat.modified.compareTo(b.stat.modified));
    final removed = <String>[];
    for (final (:file, :path, :stat) in files) {
      if (total <= maxBytes) {
        break;
      }
      if (path == keep) {
        continue;
      }
      try {
        await file.delete();
      } on FileSystemException {
        // Windows keeps a file that is being read; a parallel trim may have
        // deleted this one already.
        if (await file.exists()) {
          continue;
        }
      }
      total -= stat.size;
      removed.add(path);
    }
    return removed;
  }
}
