import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'app_update.dart';

AppUpdateSource createAppUpdateSource() => const _WebAppUpdateSource();

class _WebAppUpdateSource implements AppUpdateSource {
  const _WebAppUpdateSource();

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

  /// GitHub Pages lets the browser keep every file for ten minutes, and a
  /// reload asks again only for the page itself. Without fetching the others
  /// first the old app could start once more, or the new one with the old
  /// build's icons or engine.
  @override
  Future<void> reload() async {
    try {
      final loaded = [
        for (final entry
            in web.window.performance.getEntriesByType('resource').toDart)
          entry.name,
      ];
      final files = AppUpdate.filesToRefresh(_uriOf(''), loaded);
      await Future.wait(files.map(_refresh)).timeout(_refreshLimit);
    } catch (_) {
      // Reloading may still bring the new app, and is what was asked for.
    }
    web.window.location.reload();
  }

  /// Replaces the cached copy of [file]; the body has to be read for that.
  Future<void> _refresh(Uri file) async {
    final response = await _fetch(file, 'reload');
    await response.arrayBuffer().toDart;
  }
}
