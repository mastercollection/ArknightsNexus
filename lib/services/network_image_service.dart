import '../core/http/http_client.dart';
import '../core/logging/app_logger.dart';
import '../data_sources/image_source.dart';
import 'image_cache_service.dart';

/// [ImageCacheService] for the web build: downloads each image straight from
/// its remote URL (raw.githubusercontent.com allows cross-origin reads) and
/// keeps the bytes in memory, up to [maxResolvedBytes] of them. The browser's
/// HTTP cache makes later visits cheap; nothing is written to storage.
///
/// Like the file cache it tries the descriptor's candidate URLs in order and
/// reports [ResolvedImage.missing] when none answers, so widgets show their
/// fallback instead of a broken image.
class NetworkImageService implements ImageCacheService {
  NetworkImageService({
    required NexusHttpClient httpClient,
    AppLogger? logger,
    this.maxResolvedBytes = defaultMaxResolvedBytes,
  })  : _httpClient = httpClient,
        _logger = logger;

  /// 32 MiB: thousands of icons, some 160 map previews or 30 full arts.
  static const defaultMaxResolvedBytes = 32 * 1024 * 1024;

  /// Bytes of resolved images kept before the least recently used go.
  final int maxResolvedBytes;

  final NexusHttpClient _httpClient;
  final AppLogger? _logger;

  /// Completed and in-flight resolutions, least recently used first;
  /// concurrent requests share one download.
  final Map<String, _Resolution> _resolved = {};

  /// Bytes held by the completed entries of [_resolved].
  int _resolvedBytes = 0;

  @override
  Future<ResolvedImage> resolve(ImageRequest request) {
    final cacheKey = request.cacheKey;
    final cached = _resolved.remove(cacheKey);
    if (!request.forceRefresh && cached != null) {
      // Back in as the most recently used.
      _resolved[cacheKey] = cached;
      return cached.image;
    }
    _resolvedBytes -= cached?.bytes ?? 0;
    final loading = _Resolution(_download(request));
    _resolved[cacheKey] = loading;
    loading.image.then((result) {
      // A forced refresh replaced this download.
      if (!identical(_resolved[cacheKey], loading)) {
        return;
      }
      // A missing image is retried by the next request.
      if (!result.isReady) {
        _resolved.remove(cacheKey);
        return;
      }
      loading.bytes = result.bytes?.length ?? 0;
      _resolvedBytes += loading.bytes!;
      _evict(keep: loading);
    });
    return loading.image;
  }

  /// Drops the least recently used images until the bytes fit again. A
  /// download under way holds no bytes yet and is never dropped, nor is
  /// [keep], the image that was just asked for; a dropped image is simply
  /// downloaded again.
  void _evict({required _Resolution keep}) {
    if (_resolvedBytes <= maxResolvedBytes) {
      return;
    }
    for (final key in _resolved.keys.toList()) {
      final entry = _resolved[key]!;
      final bytes = entry.bytes;
      if (bytes == null || identical(entry, keep)) {
        continue;
      }
      _resolved.remove(key);
      _resolvedBytes -= bytes;
      if (_resolvedBytes <= maxResolvedBytes) {
        return;
      }
    }
  }

  Future<ResolvedImage> _download(ImageRequest request) async {
    final descriptor = buildImageDescriptor(request.kind, request.id);
    if (descriptor == null) {
      _logger?.warning(
        '[image-cache] invalid image descriptor '
        '{kind: ${request.kind.name}, id: ${request.id}}',
      );
      return const ResolvedImage.missing();
    }
    for (final url in descriptor.candidateUrls) {
      try {
        return ResolvedImage.bytes(await _httpClient.getBytes(Uri.parse(url)));
      } on Object catch (error) {
        _logger?.warning(
          '[image-cache] download failed '
          '{kind: ${request.kind.name}, id: ${request.id}, url: $url}',
          error,
        );
      }
    }
    return const ResolvedImage.missing();
  }

  @override
  Future<void> prefetch(List<ImageRequest> requests) async {
    await Future.wait(requests.map(resolve));
  }
}

/// One entry of the session cache.
class _Resolution {
  _Resolution(this.image);

  final Future<ResolvedImage> image;

  /// Size of the resolved image; null while the download is under way.
  int? bytes;
}
