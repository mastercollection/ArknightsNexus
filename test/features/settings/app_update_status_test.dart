import 'dart:async';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/platform/app_update.dart';
import 'package:arknight_nexus/features/settings/app_update_status.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/noop_app_logger.dart';
import 'settings_test_support.dart';

void main() {
  test('reads the build of the published file and nothing else', () {
    expect(AppUpdate.parseBuild('{"build":"b19efee"}\n'), 'b19efee');
    expect(AppUpdate.parseBuild('{"build":""}'), isNull);
    expect(AppUpdate.parseBuild('{"build":7}'), isNull);
    expect(AppUpdate.parseBuild('["b19efee"]'), isNull);
    expect(AppUpdate.parseBuild('<!DOCTYPE html>'), isNull);
    expect(AppUpdate.parseBuild(''), isNull);
  });

  test('a build without the define has no id', () {
    expect(AppUpdate.build, isEmpty);
  });

  test('a reload refreshes what keeps its name from build to build', () {
    const site = 'https://example.test/ArknightsNexus/';
    final files = AppUpdate.filesToRefresh(Uri.parse(site), [
      '${site}flutter_bootstrap.js',
      '${site}canvaskit/chromium/canvaskit.js',
      '${site}canvaskit/chromium/canvaskit.wasm',
      '${site}assets/fonts/MaterialIcons-Regular.otf',
      '${site}assets/assets/icons/app/logo.png',
      '${site}data/v10/kr/snapshot.json',
      '${site}app_build.json?t=1',
      'https://example.test/canvaskit/canvaskit.wasm',
      'https://images.example/assets/char_002_amiya.png',
    ]).map((file) => '$file').toSet();
    expect(files, {
      '${site}flutter_bootstrap.js',
      '${site}main.dart.js',
      '${site}assets/AssetManifest.bin.json',
      '${site}assets/FontManifest.json',
      '${site}assets/fonts/MaterialIcons-Regular.otf',
      '${site}assets/assets/changelog/changelog.json',
      '${site}canvaskit/chromium/canvaskit.js',
      '${site}canvaskit/chromium/canvaskit.wasm',
      '${site}assets/assets/icons/app/logo.png',
    });
  });

  test('the icon font is refreshed when the page does not list it', () {
    final base = Uri.parse('http://localhost:8080/');
    expect(
      AppUpdate.filesToRefresh(base, const []),
      contains(base.resolve('assets/fonts/MaterialIcons-Regular.otf')),
    );
  });

  group('update checks', () {
    late FakeAppUpdateSource source;
    late FakeClock clock;

    setUp(() {
      source = FakeAppUpdateSource('aaa');
      clock = FakeClock();
    });

    Future<ProviderContainer> start(
      WidgetTester tester, {
      String build = 'aaa',
    }) async {
      final container = ProviderContainer(
        overrides: [
          appLoggerProvider.overrideWithValue(NoopAppLogger()),
          ...updateOverrides(source, build: build, clock: clock),
        ],
      );
      addTearDown(container.dispose);
      container.read(appUpdateProvider);
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets('a local build never asks', (tester) async {
      source.published = 'bbb';
      final container = await start(tester, build: '');
      await refocusWindow(tester);
      expect(source.checks, 0);
      expect(container.read(appUpdateProvider).available, isFalse);
    });

    testWidgets('asks at start and then at most every 30 minutes on focus',
        (tester) async {
      final container = await start(tester);
      expect(source.checks, 1);
      expect(container.read(appUpdateProvider).available, isFalse);

      source.published = 'bbb';
      clock.advance(const Duration(minutes: 29));
      await refocusWindow(tester);
      expect(source.checks, 1);

      clock.advance(const Duration(minutes: 1));
      await refocusWindow(tester);
      expect(source.checks, 2);
      expect(container.read(appUpdateProvider).newBuild, 'bbb');
    });

    testWidgets('a closed message returns only for another build',
        (tester) async {
      source.published = 'bbb';
      final container = await start(tester);
      container.read(appUpdateProvider.notifier).dismiss();

      clock.advance(const Duration(hours: 1));
      await refocusWindow(tester);
      expect(container.read(appUpdateProvider).available, isTrue);
      expect(container.read(appUpdateProvider).dismissed, isTrue);

      source.published = 'ccc';
      clock.advance(const Duration(hours: 1));
      await refocusWindow(tester);
      expect(container.read(appUpdateProvider).newBuild, 'ccc');
      expect(container.read(appUpdateProvider).dismissed, isFalse);

      // The deploy was taken back.
      source.published = 'aaa';
      clock.advance(const Duration(hours: 1));
      await refocusWindow(tester);
      expect(container.read(appUpdateProvider).available, isFalse);
    });

    testWidgets('a failed or empty answer changes nothing', (tester) async {
      source.error = StateError('offline');
      final container = await start(tester);
      expect(container.read(appUpdateProvider).available, isFalse);

      source
        ..error = null
        ..published = null;
      clock.advance(const Duration(hours: 1));
      await refocusWindow(tester);
      expect(source.checks, 2);
      expect(container.read(appUpdateProvider).available, isFalse);
    });

    testWidgets('reloads only when asked, once, and recovers from a failure',
        (tester) async {
      source.published = 'bbb';
      final container = await start(tester);
      expect(source.reloads, 0);

      final gate = Completer<void>();
      source.onReload = () => gate.future;
      final notifier = container.read(appUpdateProvider.notifier);
      unawaited(notifier.reload());
      unawaited(notifier.reload());
      expect(source.reloads, 1);
      expect(container.read(appUpdateProvider).reloading, isTrue);

      gate.completeError(StateError('blocked'));
      await tester.pumpAndSettle();
      expect(container.read(appUpdateProvider).reloading, isFalse);
      expect(container.read(appUpdateProvider).newBuild, 'bbb');
    });
  });
}
