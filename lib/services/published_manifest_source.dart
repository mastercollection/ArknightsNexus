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
  Future<PublishedManifest>? _shared;
  int _started = 0;
  int _remembered = 0;

  /// Downloads the manifest and remembers it. A failed download throws and
  /// leaves the last good manifest in place.
  ///
  /// Every call is one request, and errors are the HTTP client's and the
  /// parser's own: the snapshot sync relies on both.
  Future<PublishedManifest> fetch() async {
    final started = ++_started;
    final body = await _httpClient.getText(PublishedData.manifestUri(baseUri));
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

  /// The remembered manifest, or [fetch] when there is none. Concurrent
  /// callers share one download.
  Future<PublishedManifest> current() {
    final manifest = _manifest;
    if (manifest != null) {
      return Future.value(manifest);
    }
    return _shared ??= fetch().whenComplete(() => _shared = null);
  }
}
