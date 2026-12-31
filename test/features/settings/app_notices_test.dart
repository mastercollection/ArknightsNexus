import 'dart:async';

import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/settings/app_notices.dart';
import 'package:arknight_nexus/features/settings/changelog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../home/home_test_support.dart';
import 'settings_test_support.dart';

const _updateBar = Key('app-notice-update');
const _newsBar = Key('app-notice-news');
const _action = Key('app-notice-action');
const _close = Key('app-notice-close');
const _settingsReload = Key('settings-reload-button');
const _whatsNewRow = Key('settings-whats-new');

HomeMemoryUserDataRepository _seen(String version) =>
    HomeMemoryUserDataRepository(
      UserData(
        toolState: {
          changelogStateId: {'seen': version},
        },
      ),
    );

void main() {
  testWidgets('without a build id and a version there is only the page',
      (tester) async {
    await pumpHomeArea(tester, size: phoneSize, initialLocation: '/settings');
    expect(find.byKey(_updateBar), findsNothing);
    expect(find.byKey(_newsBar), findsNothing);
    expect(find.byKey(const Key('settings-update-notice')), findsNothing);
  });

  testWidgets('a notice keeps the state of the page', (tester) async {
    final source = FakeAppUpdateSource('bbb');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...updateOverrides(source),
          ...newsOverrides(version: null),
        ],
        child: const MaterialApp(home: AppNotices(child: _Counter())),
      ),
    );
    await tester.tap(find.text('count 0'));
    await tester.pumpAndSettle();
    expect(find.byKey(_updateBar), findsOneWidget);
    expect(find.text('count 1'), findsOneWidget);
    await tester.tap(find.byKey(_close));
    await tester.pumpAndSettle();
    expect(find.byKey(_updateBar), findsNothing);
    expect(find.text('count 1'), findsOneWidget);
  });

  for (final (name, size) in [('phone', phoneSize), ('desktop', desktopSize)]) {
    group(name, () {
      testWidgets('a new deploy is announced once and stays in the settings',
          (tester) async {
        final source = FakeAppUpdateSource('bbb');
        await pumpHomeArea(
          tester,
          size: size,
          initialLocation: '/settings',
          overrides: [
            ...updateOverrides(source),
            ...newsOverrides(version: null),
          ],
        );
        expectNoErrors(tester);
        expect(find.byKey(_updateBar), findsOneWidget);
        expect(source.reloads, 0);
        expect(
          tester.getSize(find.byKey(_action)).height,
          greaterThanOrEqualTo(size == phoneSize ? 44 : 40),
        );
        // Below the page, above the phone's tabs.
        if (size == phoneSize) {
          expect(
            tester.getBottomLeft(find.byKey(_updateBar)).dy,
            lessThanOrEqualTo(
              tester.getTopLeft(find.byKey(const Key('tab-settings'))).dy,
            ),
          );
        }

        await tester.tap(find.byKey(_close));
        await tester.pumpAndSettle();
        expect(find.byKey(_updateBar), findsNothing);

        final gate = Completer<void>();
        source.onReload = () => gate.future;
        await tester.ensureVisible(find.byKey(_settingsReload));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(_settingsReload));
        await tester.pump();
        await tester.tap(find.byKey(_settingsReload));
        await tester.pump();
        expect(source.reloads, 1);
        gate.complete();
        await tester.pump();
        expectNoErrors(tester);
      });

      testWidgets('after an update the news open from the message',
          (tester) async {
        final userData = _seen('0.1.0');
        await pumpHomeArea(
          tester,
          size: size,
          userData: userData,
          overrides: newsOverrides(version: '0.3.0'),
        );
        expect(find.byKey(_newsBar), findsOneWidget);
        expect(find.text('0.3.0 버전으로 업데이트되었습니다.'), findsOneWidget);

        await tester.tap(find.byKey(_action));
        await tester.pumpAndSettle();
        expectNoErrors(tester);
        expect(find.text('설정 새 항목'), findsOneWidget);
        expect(find.text('첫 버전'), findsOneWidget);
        // The two versions since the last visit are marked.
        expect(find.text('NEW'), findsNWidgets(2));
        expect(
          userData.data.toolState[changelogStateId],
          {'seen': '0.3.0'},
        );

        await tester.tap(find.byKey(const Key('changelog-close')));
        await tester.pumpAndSettle();
        expect(find.byKey(_newsBar), findsNothing);
      });

      testWidgets('the settings row has the badge until it is opened',
          (tester) async {
        final userData = _seen('0.2.0');
        await pumpHomeArea(
          tester,
          size: size,
          userData: userData,
          initialLocation: '/settings',
          overrides: newsOverrides(version: '0.3.0'),
        );
        final row = find.byKey(_whatsNewRow);
        final badge = find.descendant(of: row, matching: find.text('NEW'));
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();
        expect(badge, findsOneWidget);

        await tester.tap(row);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('changelog-close')));
        await tester.pumpAndSettle();
        expect(badge, findsNothing);
        expect(row, findsOneWidget);
        expect(find.byKey(_newsBar), findsNothing);
        expectNoErrors(tester);
      });
    });
  }

  testWidgets('a first start announces nothing; an empty changelog has no row',
      (tester) async {
    final userData = HomeMemoryUserDataRepository();
    await pumpHomeArea(
      tester,
      size: phoneSize,
      userData: userData,
      initialLocation: '/settings',
      overrides: newsOverrides(version: '0.3.0', entries: const []),
    );
    expect(find.byKey(_newsBar), findsNothing);
    expect(find.byKey(_whatsNewRow), findsNothing);
    expect(userData.data.toolState[changelogStateId], {'seen': '0.3.0'});
  });

  testWidgets('a deploy comes before the news', (tester) async {
    await pumpHomeArea(
      tester,
      size: phoneSize,
      userData: _seen('0.1.0'),
      overrides: [
        ...updateOverrides(FakeAppUpdateSource('bbb')),
        ...newsOverrides(version: '0.3.0'),
      ],
    );
    expect(find.byKey(_updateBar), findsOneWidget);
    expect(find.byKey(_newsBar), findsNothing);
    await tester.tap(find.byKey(_close));
    await tester.pumpAndSettle();
    expect(find.byKey(_newsBar), findsOneWidget);
    await tester.tap(find.byKey(_close));
    await tester.pumpAndSettle();
    expect(find.byKey(_newsBar), findsNothing);
  });
}

class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int _count = 0;

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: () => setState(() => _count += 1),
        child: Text('count $_count'),
      );
}
