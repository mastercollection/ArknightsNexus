import 'package:arknight_nexus/core/platform/app_update.dart';
import 'package:arknight_nexus/features/settings/app_update_status.dart';
import 'package:arknight_nexus/features/settings/changelog.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// A deployed site whose build the test chooses.
class FakeAppUpdateSource implements AppUpdateSource {
  FakeAppUpdateSource(this.published);

  String? published;
  Object? error;
  int checks = 0;
  int reloads = 0;
  Future<void> Function()? onReload;

  @override
  Future<String?> publishedBuild() async {
    checks += 1;
    if (error != null) {
      throw error!;
    }
    return published;
  }

  @override
  Future<void> reload() async {
    reloads += 1;
    await onReload?.call();
  }
}

/// A clock the test moves.
class FakeClock {
  DateTime now = DateTime.utc(2026, 12, 26, 12);

  void advance(Duration duration) => now = now.add(duration);
}

List<Override> updateOverrides(
  FakeAppUpdateSource source, {
  String build = 'aaa',
  FakeClock? clock,
}) {
  final time = clock ?? FakeClock();
  return [
    appBuildProvider.overrideWithValue(build),
    appUpdateSourceProvider.overrideWithValue(source),
    appUpdateClockProvider.overrideWithValue(() => time.now),
  ];
}

List<Override> newsOverrides({
  required String? version,
  List<ChangelogEntry> entries = sampleChangelog,
}) =>
    [
      appVersionProvider.overrideWith((ref) async => version),
      changelogProvider.overrideWith((ref) async => entries),
    ];

const sampleChangelog = [
  ChangelogEntry(
    version: '0.3.0',
    date: '2026-12-26',
    lines: {
      'kr': ['설정 새 항목', '두 번째 변경'],
      'cn': ['cn 0.3.0'],
      'jp': ['jp 0.3.0'],
      'tw': ['tw 0.3.0'],
      'en': ['A new setting'],
    },
  ),
  ChangelogEntry(
    version: '0.2.0',
    date: '2026-11-02',
    lines: {
      'kr': ['적 도감'],
      'en': ['Enemy codex'],
    },
  ),
  ChangelogEntry(
    version: '0.1.0',
    date: '2026-10-17',
    lines: {
      'kr': ['첫 버전'],
      'en': ['First version'],
    },
  ),
];

/// The window loses and gets the focus back.
Future<void> refocusWindow(WidgetTester tester) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpAndSettle();
}
