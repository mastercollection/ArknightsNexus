import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/penguin_matrix.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/settings/settings_screen.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/i18n/extra/settings.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../home/home_test_support.dart';

const _switch = Key('settings-include-unreleased');
const _server = Key('settings-penguin-server');

void main() {
  ProviderContainer containerOf(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(SettingsScreen)));

  Future<void> choose(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.byKey(_server));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_server));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  for (final (name, size) in [('phone', phoneSize), ('desktop', desktopSize)]) {
    testWidgets('$name: the switch stores the app-wide preference',
        (tester) async {
      final userData = HomeMemoryUserDataRepository();
      await pumpHomeArea(
        tester,
        size: size,
        userData: userData,
        initialLocation: '/settings',
      );
      final container = containerOf(tester);
      final row = find.byKey(_switch);
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      expect(container.read(includeUnreleasedProvider), isTrue);
      expect(tester.getSemantics(row), isSemantics(isToggled: true));
      expect(tester.getSize(row).height, greaterThanOrEqualTo(48));

      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(container.read(includeUnreleasedProvider), isFalse);
      expect(userData.data.prefs.includeUnreleased, isFalse);
      expect(tester.getSemantics(row), isSemantics(isToggled: false));

      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(userData.data.prefs.includeUnreleased, isTrue);
      expectNoErrors(tester);
    });

    testWidgets('$name: a server of its own, or the region\'s', (tester) async {
      final userData = HomeMemoryUserDataRepository();
      await pumpHomeArea(
        tester,
        size: size,
        userData: userData,
        initialLocation: '/settings',
      );
      final container = containerOf(tester);
      expect(find.text('데이터 지역에 맞춤 · KR (한국)'), findsOneWidget);
      expect(container.read(penguinServerProvider), PenguinServer.kr);

      await choose(tester, 'US (글로벌)');
      expect(userData.data.prefs.penguinServer, PenguinServer.us);
      expect(container.read(penguinServerProvider), PenguinServer.us);

      await choose(tester, '데이터 지역에 맞춤 · KR (한국)');
      expect(userData.data.prefs.penguinServer, isNull);
      expect(container.read(penguinServerProvider), PenguinServer.kr);
      expectNoErrors(tester);
    });
  }

  testWidgets('Taiwan says whose statistics it follows', (tester) async {
    await pumpHomeArea(tester, size: phoneSize, initialLocation: '/settings');
    expect(find.textContaining('대만 서버'), findsNothing);
    containerOf(tester).read(regionProvider.notifier).state = RegionCode.tw;
    await tester.pumpAndSettle();
    expect(find.text('跟隨資料地區 · CN（中國大陸）'), findsOneWidget);
    expect(find.textContaining('台服沒有獨立的統計'), findsOneWidget);

    // Not while another server is chosen.
    await choose(tester, 'JP（日本）');
    expect(
      containerOf(tester).read(penguinServerProvider),
      PenguinServer.jp,
    );
    expect(find.textContaining('台服沒有獨立的統計'), findsNothing);

    await choose(tester, '跟隨資料地區 · CN（中國大陸）');
    expect(find.textContaining('台服沒有獨立的統計'), findsOneWidget);
  });

  testWidgets('a preference that cannot be stored is said', (tester) async {
    await pumpHomeArea(
      tester,
      size: desktopSize,
      userData: _ReadOnlyRepository(),
      initialLocation: '/settings',
    );
    await tester.tap(find.byKey(_switch));
    await tester.pumpAndSettle();
    expect(find.textContaining('disk full'), findsOneWidget);
    expect(containerOf(tester).read(includeUnreleasedProvider), isTrue);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });

  test('every settings string is there in five locales', () {
    final keys = settingsExtraMessages['en']!.keys.toSet();
    for (final region in regionOptions) {
      expect(
        settingsExtraMessages[region.value]!.keys.toSet(),
        keys,
        reason: region.value,
      );
    }
    for (final server in PenguinServer.values) {
      expect(keys, contains('rd.settings.server.${server.name}'));
    }
  });
}

class _ReadOnlyRepository extends HomeMemoryUserDataRepository {
  @override
  Future<void> write(UserData data) async => throw StateError('disk full');
}
