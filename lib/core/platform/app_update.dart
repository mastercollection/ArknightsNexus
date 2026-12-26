import 'dart:convert';

import 'app_update_web.dart' if (dart.library.io) 'app_update_io.dart' as impl;

/// The build deployed on the site next to the running app.
abstract interface class AppUpdateSource {
  /// The id of the build the site serves now; null when it does not say.
  /// Throws when the site cannot be reached.
  Future<String?> publishedBuild();

  /// Starts the app again from the site. The page is gone when this
  /// succeeds, with everything that is not saved.
  Future<void> reload();
}

abstract final class AppUpdate {
  /// The build this app was made from: the commit, which the Pages workflow
  /// passes in. Empty in every other build, which then never looks for a
  /// newer one.
  static const build = String.fromEnvironment('NEXUS_BUILD');

  /// Written by the Pages workflow beside the app. Not `version.json`: that
  /// one is Flutter's own and says the version, which a deploy may not change.
  static const publishedFile = 'app_build.json';

  /// Files of every build that keep their name while a deploy changes what is
  /// in them. The icon font is one: each build keeps only the icons it uses.
  static const _appFiles = [
    'flutter_bootstrap.js',
    'main.dart.js',
    'assets/AssetManifest.bin.json',
    'assets/FontManifest.json',
    'assets/fonts/MaterialIcons-Regular.otf',
    'assets/assets/changelog/changelog.json',
  ];

  /// Where the rest of the app lies: the engine, of which each browser loads
  /// another variant, and the fonts and pictures in the bundle.
  static const _appFolders = ['canvaskit/', 'assets/'];

  static AppUpdateSource createSource() => impl.createAppUpdateSource();

  /// The files of the app at [base] that a reload may take from the browser's
  /// cache and that so have to be fetched again before it: the ones every
  /// build has, and what the page has [loaded] (absolute URLs) from the app's
  /// own folders. Region data is not among them; it has its own versions.
  static Set<Uri> filesToRefresh(Uri base, Iterable<String> loaded) {
    final folders = [
      for (final folder in _appFolders) base.resolve(folder).toString(),
    ];
    return {
      for (final file in _appFiles) base.resolve(file),
      for (final url in loaded)
        if (folders.any(url.startsWith)) Uri.parse(url),
    };
  }

  /// The build id in [content] of [publishedFile]; null when it has none (a
  /// fork's site may answer with a page of its own).
  static String? parseBuild(String content) {
    try {
      final json = jsonDecode(content);
      final build = json is Map ? json['build'] : null;
      return build is String && build.isNotEmpty ? build : null;
    } on FormatException {
      return null;
    }
  }
}
