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

  static AppUpdateSource createSource() => impl.createAppUpdateSource();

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
