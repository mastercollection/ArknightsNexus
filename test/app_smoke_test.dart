import 'package:arknight_nexus/app/app.dart';
import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/sync_status.dart';
import 'package:arknight_nexus/features/search/search_entry.dart';
import 'package:arknight_nexus/features/settings/settings_screen.dart';
import 'package:arknight_nexus/services/operator_service.dart';
import 'package:arknight_nexus/services/region_sync_service.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_pack_service.dart';

void main() {
  testWidgets('starts on the Korean home hub', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          operatorServiceProvider.overrideWithValue(_EmptyOperatorService()),
          regionSyncServiceProvider.overrideWithValue(_NoopRegionSyncService()),
          packServiceProvider.overrideWithValue(FakePackService()),
          searchEnabledProvider.overrideWithValue(false),
        ],
        child: const ArknightNexusApp(),
      ),
    );
    await tester.pumpAndSettle();

    // The default 800x600 view is the medium layout: icon rail + the home
    // page, whose data card carries the region select (the brand lives in
    // the PC sidebar and the phone header).
    expect(find.text('KR · 한국어'), findsOneWidget);
    for (final section in ['home', 'operators', 'plan', 'items', 'settings']) {
      expect(find.byKey(Key('rail-$section')), findsOneWidget);
    }
    expect(find.byKey(const Key('home-search-field')), findsOneWidget);
    expect(find.byKey(const Key('home-sync-button')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('home-rights-notice')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('비공식 팬 앱'), findsOneWidget);
  });

  testWidgets('navigates from dashboard to operators', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          operatorServiceProvider.overrideWithValue(_EmptyOperatorService()),
          regionSyncServiceProvider.overrideWithValue(_NoopRegionSyncService()),
          packServiceProvider.overrideWithValue(FakePackService()),
          searchEnabledProvider.overrideWithValue(false),
        ],
        child: const ArknightNexusApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('home-search-button')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();

    expect(find.byKey(const Key('home-search-field')), findsNothing);
  });

  group('search palette in the real app', () {
    final field = find.byKey(const Key('search-field'));
    final settings = find.byType(SettingsScreen);

    /// Long enough for a page or dialog to come or go. The settings page may
    /// show a spinner, so settling could wait forever.
    Future<void> frames(WidgetTester tester) async {
      for (var frame = 0; frame < 6; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    /// Pumps the app with the palette on and goes to the settings page.
    Future<void> pumpSettings(WidgetTester tester, {bool search = true}) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            operatorServiceProvider.overrideWithValue(_EmptyOperatorService()),
            regionSyncServiceProvider
                .overrideWithValue(_NoopRegionSyncService()),
            packServiceProvider.overrideWithValue(FakePackService()),
            searchEnabledProvider.overrideWithValue(search),
          ],
          child: const ArknightNexusApp(),
        ),
      );
      await frames(tester);
      await tester.tap(find.byKey(const Key('rail-settings')));
      await frames(tester);
      expect(settings, findsOneWidget);
    }

    Future<void> press(
      WidgetTester tester,
      LogicalKeyboardKey modifier,
    ) async {
      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(modifier);
      await frames(tester);
    }

    for (final (name, modifier) in [
      ('Ctrl+K', LogicalKeyboardKey.controlLeft),
      ('Cmd+K', LogicalKeyboardKey.metaLeft),
    ]) {
      testWidgets('$name opens it once, Esc closes only the palette', (
        tester,
      ) async {
        await pumpSettings(tester);
        await press(tester, modifier);
        expect(field, findsOneWidget);
        // Again while it is open: nothing.
        await press(tester, modifier);
        expect(field, findsOneWidget);

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await frames(tester);
        expect(field, findsNothing);
        expect(settings, findsOneWidget);

        // It opens again, and only the next Esc leaves the page.
        await press(tester, modifier);
        expect(field, findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await frames(tester);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await frames(tester);
        expect(settings, findsNothing);
      });
    }

    testWidgets('the mouse back button closes it and leaves the page', (
      tester,
    ) async {
      await pumpSettings(tester);
      await tester.tap(find.byKey(const Key('rail-search')));
      await frames(tester);
      expect(field, findsOneWidget);

      final mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kBackMouseButton,
      );
      await mouse.down(tester.getCenter(field));
      await mouse.up();
      await frames(tester);
      expect(field, findsNothing);
      expect(settings, findsOneWidget);
    });

    testWidgets('Ctrl+K does nothing over another dialog', (tester) async {
      await pumpSettings(tester);
      showDialog<void>(
        context: tester.element(settings),
        builder: (_) => const Text('another dialog'),
      );
      await frames(tester);
      await press(tester, LogicalKeyboardKey.controlLeft);
      expect(field, findsNothing);
      expect(find.text('another dialog'), findsOneWidget);
    });

    testWidgets('Ctrl+K does nothing without a palette', (tester) async {
      await pumpSettings(tester, search: false);
      await press(tester, LogicalKeyboardKey.controlLeft);
      expect(field, findsNothing);
      expect(find.byKey(const Key('rail-search')), findsNothing);
    });
  });
}

class _NoopRegionSyncService implements RegionSyncService {
  @override
  Future<SyncResult> ensureRegionFresh(RegionCode region) async {
    return const SyncResult(
      region: RegionCode.kr,
      sourceRevision: 'test',
      sourceVersion: 'test',
      updatedAt: '2026-05-17T00:00:00Z',
      operatorCount: 0,
      status: 'ready',
    );
  }

  @override
  Future<RegionSyncStatus?> getRegionSyncStatus(RegionCode region) async {
    return null;
  }

  @override
  Future<Map<String, String>> getRegionStageCodes(RegionCode region) async {
    return const {};
  }

  @override
  Future<Map<String, String>> getRegionTerms(RegionCode region) async {
    return const {};
  }

  @override
  Stream<SyncStatus> syncRegion(RegionCode region) async* {}
}

class _EmptyOperatorService implements OperatorService {
  @override
  Future<OperatorDetail?> getOperatorDetail(
    RegionCode region,
    String operatorId,
  ) async {
    return null;
  }

  @override
  Future<List<OperatorSummary>> listOperators(OperatorQuery query) async {
    return const [];
  }
}
