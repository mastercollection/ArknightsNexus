import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../services/diagnostics_service.dart';

const changelogAsset = 'assets/changelog/changelog.json';

/// Key of the last version whose news the user has seen, in
/// `UserData.toolState`.
const changelogStateId = 'changelog';

/// What one version of the app changed for the user, written by us.
class ChangelogEntry {
  const ChangelogEntry({
    required this.version,
    required this.date,
    required this.lines,
  });

  /// `major.minor.patch`, as in `pubspec.yaml` without the build number.
  final String version;

  /// `yyyy-MM-dd`.
  final String date;

  /// The changes by locale (`kr`, `cn`, `jp`, `tw`, `en`).
  final Map<String, List<String>> lines;

  List<String> linesFor(String locale) =>
      lines[locale] ?? lines['en'] ?? const [];
}

/// The entries of the changelog file, newest first as written there. An
/// entry without a version is left out.
List<ChangelogEntry> parseChangelog(String content) {
  final json = jsonDecode(content);
  if (json is! List) {
    throw const FormatException('The changelog is not a list');
  }
  return [
    for (final entry in json)
      if (entry is Map && entry['version'] is String)
        ChangelogEntry(
          version: entry['version'] as String,
          date: entry['date'] is String ? entry['date'] as String : '',
          lines: {
            if (entry['entries'] case final Map<dynamic, dynamic> locales)
              for (final MapEntry(:key, :value) in locales.entries)
                if (key is String && value is List)
                  key: value.whereType<String>().toList(),
          },
        ),
  ];
}

/// Orders `major.minor.patch` versions by their numbers; missing or odd
/// parts count as 0, and a build number (`+4`) does not count.
int compareAppVersions(String a, String b) {
  List<int> parts(String version) => [
        for (final part in version.split('+').first.split('.'))
          int.tryParse(part.trim()) ?? 0,
      ];
  final left = parts(a);
  final right = parts(b);
  for (var i = 0; i < left.length || i < right.length; i++) {
    final order = (i < left.length ? left[i] : 0)
        .compareTo(i < right.length ? right[i] : 0);
    if (order != 0) {
      return order;
    }
  }
  return 0;
}

final changelogProvider = FutureProvider<List<ChangelogEntry>>((ref) async {
  try {
    return parseChangelog(await rootBundle.loadString(changelogAsset));
  } catch (error, stackTrace) {
    // The app works without its news.
    ref
        .read(appLoggerProvider)
        .warning('Changelog could not be read', error, stackTrace);
    return const [];
  }
});

/// The running version without its build number; null when the platform does
/// not tell.
final appVersionProvider = FutureProvider<String?>((ref) async {
  try {
    final version = await packageInfoVersion();
    return version.isEmpty ? null : version;
  } catch (_) {
    return null;
  }
});

/// The versions whose news the user has not seen; empty when there are none.
class WhatsNew {
  const WhatsNew({this.version, this.unseen = const {}});

  /// The running version; null while it is not known.
  final String? version;
  final Set<String> unseen;

  bool get hasNews => unseen.isNotEmpty;
}

final whatsNewProvider =
    AsyncNotifierProvider<WhatsNewNotifier, WhatsNew>(WhatsNewNotifier.new);

/// Remembers the version whose news were seen last. The first start has
/// nothing to announce and only stores the version; after an update the
/// entries between the two versions are news until [markSeen]. A version
/// without an entry announces nothing.
class WhatsNewNotifier extends AsyncNotifier<WhatsNew> {
  @override
  Future<WhatsNew> build() async {
    // An imported user file brings its own mark.
    ref.watch(dataRevisionProvider);
    final versionFuture = ref.watch(appVersionProvider.future);
    final changelogFuture = ref.watch(changelogProvider.future);
    final userData = ref.watch(userDataServiceProvider);

    final version = await versionFuture;
    if (version == null) {
      return const WhatsNew();
    }
    try {
      final seen = (await userData.readToolState(changelogStateId))?['seen'];
      if (seen is! String) {
        await userData.writeToolState(changelogStateId, {'seen': version});
        return WhatsNew(version: version);
      }
      return WhatsNew(
        version: version,
        unseen: {
          for (final entry in await changelogFuture)
            if (compareAppVersions(entry.version, seen) > 0 &&
                compareAppVersions(entry.version, version) <= 0)
              entry.version,
        },
      );
    } catch (error, stackTrace) {
      _warn(error, stackTrace);
      return WhatsNew(version: version);
    }
  }

  Future<void> markSeen() async {
    final current = state.valueOrNull;
    final version = current?.version;
    if (version == null || !current!.hasNews) {
      return;
    }
    // Gone at once, also when the mark cannot be stored.
    state = AsyncData(WhatsNew(version: version));
    try {
      await ref
          .read(userDataServiceProvider)
          .writeToolState(changelogStateId, {'seen': version});
    } catch (error, stackTrace) {
      _warn(error, stackTrace);
    }
  }

  void _warn(Object error, StackTrace stackTrace) => ref
      .read(appLoggerProvider)
      .warning('Changelog mark could not be read or stored', error, stackTrace);
}
