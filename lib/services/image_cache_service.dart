import 'dart:typed_data';

import '../core/errors/app_failure.dart';
import '../core/http/http_client.dart';
import '../core/logging/app_logger.dart';
import '../data_sources/image_source.dart';
import '../repositories/image_cache_repository.dart';

/// Whether a resolved image is available locally.
enum ImageStatus { ready, missing }

/// Result of resolving an image request: a cached file on native builds,
/// the downloaded bytes on the web build (which has no file system).
/// Widgets turn it into an `ImageProvider` with `resolvedImageProvider`.
class ResolvedImage {
  const ResolvedImage.file(String this.filePath)
      : status = ImageStatus.ready,
        bytes = null;

  const ResolvedImage.bytes(Uint8List this.bytes)
      : status = ImageStatus.ready,
        filePath = null;

  const ResolvedImage.missing()
      : status = ImageStatus.missing,
        filePath = null,
        bytes = null;

  final ImageStatus status;

  /// Absolute path of the cached file.
  final String? filePath;

  /// The encoded image itself.
  final Uint8List? bytes;

  bool get isReady => status == ImageStatus.ready;
}

abstract interface class ImageCacheService {
  /// Resolves an image, downloading (and on native builds caching) it if
  /// needed.
  Future<ResolvedImage> resolve(ImageRequest request);

  /// Resolves multiple images concurrently, ignoring individual failures.
  Future<void> prefetch(List<ImageRequest> requests);
}

/// Dart port of the Tauri `resolveImageSource` flow. Downloads images to a
/// `.part` file and atomically promotes them, falling back across candidate
/// URLs and caching successful resolutions in memory.
///
/// The large images ([budgetedImageDirectories]) share [largeImageBytes] on
/// disk: once a new one is written, the oldest of them go until they fit.
class DartImageCacheService implements ImageCacheService {
  DartImageCacheService({
    required NexusHttpClient httpClient,
    required ImageCacheRepository repository,
    AppLogger? logger,
    this.largeImageBytes = defaultLargeImageBytes,
  })  : _httpClient = httpClient,
        _repository = repository,
        _logger = logger;

  /// 256 MiB: some 250 full arts, or 1,300 map previews.
  static const defaultLargeImageBytes = 256 * 1024 * 1024;

  /// Disk space the folders of [budgetedImageDirectories] may take together.
  final int largeImageBytes;

  final NexusHttpClient _httpClient;
  final ImageCacheRepository _repository;
  final AppLogger? _logger;

  /// Images found or downloaded this session, by cache-relative path: two
  /// ids can name one file (`..._summer#6` and `..._summer_6`).
  final Map<String, ResolvedImage> _resolved = {};

  /// Downloads under way, by cache-relative path. Two requests for one image (the
  /// same icon twice on a page) share one download: each would otherwise
  /// write and promote the same `.part` file and break the other's.
  final Map<String, Future<ResolvedImage>> _inFlight = {};

  @override
  Future<ResolvedImage> resolve(ImageRequest request) async {
    final descriptor = buildImageDescriptor(request.kind, request.id);
    if (descriptor == null) {
      _logger?.warning(
        '[image-cache] invalid image descriptor '
        '{kind: ${request.kind.name}, id: ${request.id}}',
      );
      return const ResolvedImage.missing();
    }

    final cacheKey = descriptor.relativePath;
    if (!request.forceRefresh && _resolved.containsKey(cacheKey)) {
      return _resolved[cacheKey]!;
    }

    final pending = _inFlight[cacheKey];
    if (pending != null) {
      return pending;
    }
    final download = _download(request, descriptor);
    _inFlight[cacheKey] = download;
    try {
      return await download;
    } finally {
      if (identical(_inFlight[cacheKey], download)) {
        _inFlight.remove(cacheKey);
      }
    }
  }

  Future<ResolvedImage> _download(
    ImageRequest request,
    ImageDescriptor descriptor,
  ) async {
    final cacheKey = descriptor.relativePath;
    if (!request.forceRefresh &&
        await _repository.exists(descriptor.relativePath)) {
      final path = await _repository.pathFor(descriptor.relativePath);
      final result = ResolvedImage.file(path);
      _resolved[cacheKey] = result;
      return result;
    }

    await _repository.ensureParent(descriptor.parentRelativePath);
    await _repository.removeIfExists(descriptor.partRelativePath);

    for (final url in descriptor.candidateUrls) {
      try {
        final bytes = await _httpClient.getBytes(Uri.parse(url));
        await _repository.writePart(descriptor.partRelativePath, bytes);
        final path = await _repository.promotePart(
          descriptor.partRelativePath,
          descriptor.relativePath,
        );
        final result = ResolvedImage.file(path);
        _resolved[cacheKey] = result;
        await _trimLargeImages(descriptor);
        return result;
      } on Object catch (error) {
        _logger?.severe(
          '[image-cache] download or rename failed '
          '{kind: ${request.kind.name}, id: ${request.id}, url: $url}',
          error,
        );
        await _repository.removeIfExists(descriptor.partRelativePath);
      }
    }

    _logger?.warning(
      '[image-cache] all image candidates failed '
      '{kind: ${request.kind.name}, id: ${request.id}}',
    );
    return const ResolvedImage.missing();
  }

  /// Makes room after the image of [written] was stored, when it is one of
  /// the large ones. A failure costs disk space, never the image.
  Future<void> _trimLargeImages(ImageDescriptor written) async {
    if (!budgetedImageDirectories.contains(written.parentRelativePath)) {
      return;
    }
    try {
      final removed = await _repository.trim(
        budgetedImageDirectories,
        maxBytes: largeImageBytes,
        keep: written.relativePath,
      );
      removed.forEach(_resolved.remove);
    } on Object catch (error) {
      _logger?.warning('[image-cache] trimming the large images failed', error);
    }
  }

  @override
  Future<void> prefetch(List<ImageRequest> requests) async {
    if (requests.isEmpty) {
      return;
    }

    await Future.wait(
      requests.map((request) async {
        try {
          await resolve(request);
        } on AppFailure {
          // Prefetch is best-effort; individual failures are already logged.
        }
      }),
    );
  }
}
