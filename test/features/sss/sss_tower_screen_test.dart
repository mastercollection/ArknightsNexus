import 'package:arknight_nexus/features/sss/sss_providers.dart';
import 'package:arknight_nexus/features/sss/sss_widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/tool_test_support.dart';
import 'sss_test_support.dart';

void main() {
  String t(String key, [Map<String, Object> values = const {}]) =>
      sssTestI18n.t(key, values);

  Finder inFloor(int number, Finder matching) => find.descendant(
        of: find.byKey(ValueKey('sss-floor-$number')),
        matching: matching,
      );

  for (final (name, size) in [('phone', sssPhone), ('PC', sssDesktop)]) {
    group('on a $name', () {
      testWidgets('shows everything of an area', (tester) async {
        await pumpSss(tester, location: '/tools/sss/tower_n_09', size: size);

        // Again in the page on phones, whose header cuts a long name.
        expect(
          find.text('알스테리 디저트 제작 플랫폼'),
          findsNWidgets(size == sssPhone ? 2 : 1),
        );
        expect(
          find.text(t('sss.area.client', {'name': '알스테리 수도원'})),
          findsOneWidget,
        );
        expect(find.text(t('sss.area.current')), findsOneWidget);
        expect(
          find.text(t('sss.season.numbers', {'numbers': '3, 11'})),
          findsOneWidget,
        );
        // Danger, emergency, floors, rewards, card, curse card, medals.
        expect(find.textContaining('적의 HP, 공격력, 방어력 증가'), findsOneWidget);
        expect(find.textContaining('저지당하고 있지 않은 적의'), findsOneWidget);
        for (var floor = 1; floor <= 6; floor++) {
          expect(
            inFloor(
              floor,
              find.text(t('sss.floor.danger', {'level': floor - 1})),
            ),
            findsOneWidget,
          );
        }
        expect(inFloor(3, find.text(t('sss.floor.high'))), findsOneWidget);
        expect(inFloor(6, find.text(t('sss.floor.boss'))), findsOneWidget);
        expect(find.text('한 차례의 작전에서 6단계 달성'), findsOneWidget);
        expect(find.text(t('sss.floors.sum', {'count': 6})), findsOneWidget);
        expect(find.text('오버플로우 컨버터'), findsOneWidget);
        expect(find.text('과중 단열 시멘트'), findsOneWidget);
        expect(find.text('알스테리 보안 배지'), findsOneWidget);
        expect(find.text('알스테리 긴급 배지'), findsOneWidget);
        expect(find.text(t('sss.medal.hidden')), findsOneWidget);
        expect(find.text(t('sss.medal.perfect')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('switches to the emergency version', (tester) async {
        await pumpSss(tester, location: '/tools/sss/tower_n_09', size: size);
        expect(inFloor(2, find.text('×3')), findsOneWidget);

        await tapSss(tester, find.byKey(const ValueKey('sss-mode-emergency')));

        expect(
          inFloor(2, find.text(t('sss.floor.danger', {'level': 3}))),
          findsOneWidget,
        );
        expect(inFloor(2, find.text('×6')), findsOneWidget);
        expect(find.text('×40'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('shows what is left of a retired area', (tester) async {
        await pumpSss(tester, location: '/tools/sss/tower_n_01', size: size);

        expect(find.text(t('sss.retired.name', {'n': 1})), findsOneWidget);
        expect(find.text('5호 갱도'), findsOneWidget);
        // The medal's text is the game's, uncut.
        expect(find.text('[아이언 캐럿 광산] 완료'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('a floor opens its stage in the version shown', (tester) async {
    await pumpSss(tester, location: '/tools/sss/tower_n_09', size: sssPhone);
    await tapSss(tester, find.byKey(const ValueKey('sss-mode-emergency')));
    await tester.ensureVisible(find.byKey(const ValueKey('sss-floor-1')));
    await tester.tap(find.byKey(const ValueKey('sss-floor-1')));
    await pumpToolFrames(tester);

    expect(toolTopLocation(tester), contains('lt_09_01_ex'));
  });

  testWidgets('a floor the region\'s data lacks is no link', (tester) async {
    await pumpSss(tester, location: '/tools/sss/tower_n_09');
    await tapSss(tester, find.byKey(const ValueKey('sss-floor-2')));

    expect(toolTopLocation(tester), '/tools/sss/tower_n_09');
  });

  testWidgets('the boss opens its page', (tester) async {
    await pumpSss(tester, location: '/tools/sss/tower_n_09', size: sssPhone);
    await tester.tap(find.byType(SssTowerIcon));
    await pumpToolFrames(tester);

    expect(toolTopLocation(tester), '/tools/enemies/enemy_6015_ictruck');
  });

  testWidgets('the boss is no link without the enemy archive', (tester) async {
    await pumpSss(
      tester,
      location: '/tools/sss/tower_n_09',
      withEnemies: false,
    );
    await tester.tap(find.byType(SssTowerIcon));
    await tester.pumpAndSettle();

    expect(toolTopLocation(tester), '/tools/sss/tower_n_09');
  });

  testWidgets('a link opens an unreleased area although lists hide it',
      (tester) async {
    await pumpSss(
      tester,
      location: '/tools/sss/tower_n_21',
      includeUnreleased: false,
    );

    expect(find.text('日达诺夫园区'), findsOneWidget);
    expect(find.text('“枯槁者”维奇科'), findsOneWidget);
    expect(find.byType(SssUnreleasedBadge), findsWidgets);
  });

  testWidgets('a training ground has floors only', (tester) async {
    await pumpSss(tester, location: '/tools/sss/tower_tr_01');

    expect(find.byKey(const ValueKey('sss-floor-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('sss-mode-emergency')), findsNothing);
    expect(find.text(t('sss.effects.danger')), findsOneWidget);
    expect(find.text(t('sss.ladder.title')), findsNothing);
    expect(find.text(t('sss.medals.title')), findsNothing);
  });

  testWidgets('a retired area without region data keeps its medals',
      (tester) async {
    await pumpSss(
      tester,
      location: '/tools/sss/tower_n_01',
      lookup: SssLookup.empty,
    );

    expect(find.text(t('sss.retired.stages')), findsNothing);
    expect(find.text("'깡통 파티'"), findsOneWidget);
  });

  testWidgets('an unknown area leads back to the tool', (tester) async {
    await pumpSss(tester, location: '/tools/sss/nothing');
    expect(find.text(t('sss.missing.title')), findsOneWidget);

    await tester.tap(find.text(t('sss.missing.action')));
    await tester.pumpAndSettle();
    expect(toolLocation(tester), '/tools/sss');
  });
}
