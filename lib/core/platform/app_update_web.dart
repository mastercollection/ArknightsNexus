import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'app_update.dart';

AppUpdateSource createAppUpdateSource() => const _WebAppUpdateSource();

class _WebAppUpdateSource implements AppUpdateSource {
  const _WebAppUpdateSource();

  /// Files a reload would take from the browser's cache. GitHub Pages lets
  /// it keep them for ten minutes, and a reload asks again only for the page
  /// itself, so the old app could start once more.
  static const _appFiles = [
    'flutter_bootstrap.js',
    'main.dart.js',
    'assets/AssetManifest.bin.json',
    'assets/FontManifest.json',
    'assets/assets/changelog/changelog.json',
  ];
  static const _refreshLimit = Duration(seconds: 30);

  Uri _uriOf(String file) => Uri.parse(web.document.baseURI).resolve(file);

  Future<web.Response> _fetch(Uri uri, String cache) => web.window
      .fetch(uri.toString().toJS, web.RequestInit(cache: cache))
      .toDart;

  @override
  Future<String?> publishedBuild() async {
    // The query is for the caches in between, which ignore `no-store`.
    final uri = _uriOf(AppUpdate.publishedFile).replace(
      queryParameters: {'t': '${DateTime.now().millisecondsSinceEpoch}'},
    );
    final response = await _fetch(uri, 'no-store');
    if (!response.ok) {
      return null;
    }
    return AppUpdate.parseBuild((await response.text().toDart).toDart);
  }

  @override
  Future<void> reload() async {
    try {
      await Future.wait(_appFiles.map(_refresh)).timeout(_refreshLimit);
    } catch (_) {
      // Reloading may still bring the new app, and is what was asked for.
    }
    web.window.location.reload();
  }

  /// Replaces the cached copy of [file]; the body has to be read for that.
  Future<void> _refresh(String file) async {
    final response = await _fetch(_uriOf(file), 'reload');
    await response.arrayBuffer().toDart;
  }
}
