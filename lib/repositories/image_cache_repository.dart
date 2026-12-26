/// File-system boundary for the image cache. All paths are relative to the app
/// cache root (for example `images/portraits/char.png`). Implementations own
/// the persistent file access; the service owns descriptor and network logic.
abstract interface class ImageCacheRepository {
  /// Resolves the absolute file path for a cache-relative path without
  /// performing any IO.
  Future<String> pathFor(String relativePath);

  /// Whether a file exists at the cache-relative path.
  Future<bool> exists(String relativePath);

  /// Ensures the parent directory for the cache-relative path exists.
  Future<void> ensureParent(String parentRelativePath);

  /// Writes bytes to a temporary `.part` file at the cache-relative path.
  Future<void> writePart(String partRelativePath, List<int> bytes);

  /// Atomically moves the `.part` file to its final path and returns the
  /// absolute path of the result.
  Future<String> promotePart(String partRelativePath, String relativePath);

  /// Removes the file or directory at the cache-relative path if present.
  Future<void> removeIfExists(String relativePath);

  /// Deletes the oldest files of [directories] (cache-relative, taken
  /// together) until the rest is at most [maxBytes], and returns the
  /// cache-relative paths that are gone. The file [keep] is never deleted,
  /// even when it is over the limit alone; `.part` files are left to the
  /// downloads that own them.
  Future<List<String>> trim(
    Iterable<String> directories, {
    required int maxBytes,
    required String keep,
  });
}
