import 'dart:convert';

import '../core/http/http_client.dart';
import '../data_sources/published_data.dart';

/// The published site's `manifest.json`, downloaded once and shared: the
/// snapshot sync refreshes it on every check ([fetch]), and the data packs
/// read whatever it saw last ([current]) instead of downloading it again.
class PublishedManifestSource {
  PublishedManifestSource({required NexusHttpClient httpClient, Uri? baseUri})
      : _httpClient = httpClient,
        baseUri = baseUri ?? PublishedData.baseUri;

  final NexusHttpClient _httpClient;

  /// The published `data/` directory the manifest's paths are relative to.
  final Uri baseUri;

  PublishedManifest? _manifest;

  /// The download that started last, while it runs.
  Future<PublishedManifest>? _inFlight;
  int _started = 0;
  int _remembered = 0;

  /// Downloads the manifest and remembers it. A failed download throws and
  /// leaves the last good manifest in place.
  ///
  /// Every call is one request, and errors are the HTTP client's and the
  /// parser's own: the snapshot sync relies on both.
  ///
  /// With [bypassHttpCache] the request carries a query no HTTP cache has
  /// seen. A browser otherwise answers from its own cache for as long as the
  /// site allows (ten minutes on GitHub Pages), which is no help to a caller
  /// that has just found the site newer than the manifest it holds.
  Future<PublishedManifest> fetch({bool bypassHttpCache = false}) {
    final download = _download(++_started, bypassHttpCache: bypassHttpCache);
    _inFlight = download;
    // A second listener, so the error stays the caller's alone.
    download.then<void>((_) {}, onError: (Object _) {}).whenComplete(() {
      if (identical(_inFlight, download)) {
        _inFlight = null;
      }
    });
    return download;
  }

  /// The remembered manifest, or the one on its way, or [fetch] when there
  /// is neither. Concurrent callers share one download.
  Future<PublishedManifest> current() {
    final manifest = _manifest;
    if (manifest != null) {
      return Future.value(manifest);
    }
    return _inFlight ?? fetch();
  }

  Future<PublishedManifest> _download(
    int started, {
    required bool bypassHttpCache,
  }) async {
    var uri = PublishedData.manifestUri(baseUri);
    if (bypassHttpCache) {
      // Pages ignores the query; the time makes the URL one of its own.
      uri = uri.replace(query: 't=${DateTime.now().millisecondsSinceEpoch}');
    }
    final body = await _httpClient.getText(uri);
    final manifest = PublishedManifest.fromJson(
      jsonDecode(body) as Map<String, Object?>,
    );
    // Of two overlapping downloads, the one that started later wins, even
    // when the earlier one answers last.
    if (started > _remembered) {
      _remembered = started;
      _manifest = manifest;
    }
    return manifest;
  }
}
