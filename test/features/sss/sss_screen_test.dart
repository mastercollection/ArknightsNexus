import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/features/sss/sss_tool.dart';
import 'package:arknight_nexus/features/sss/sss_widgets.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/tool_test_support.dart';
import 'sss_test_support.dart';

void main() {
  String t(String key, [Map<String, Object> values = const {}]) =>
      sssTestI18n.t(key, values);

  Finder tower(String id) => find.byKey(ValueKey('sss-tower-$id'));

  test('the tool is available', () {
    expect(sssTool.available, isTrue);
    expect(sssTowerPath('tower_n_09'), '/tools/sss/tower_n_09');
  });

  for (final (name, size) in [('phone', sssPhone), ('PC', sssDesktop)]) {
    group('on a $name', () {
      testWidgets('shows the running season', (tester) async {
        await pumpSss(tester, size: size);

        expect(find.text('추억 보안 파견'), findsOneWidget);
        expect(find.text(t('sss.season.number', {'n': 11})), findsOneWidget);
        expect(find.textContaining('10일'), findsOneWidget);
        expect(tower('tower_n_09'), findsOneWidget);
        expect(tower('tower_n_11'), findsOneWidget);
        expect(find.text(t('sss.area.returning')), findsNWidgets(2));
        expect(find.text('경기 기록 분석기'), findsOneWidget);
        expect(find.text('충전식 독전용 스피커'), findsOneWidget);
        expect(find.textContaining('아케톤 팩'), findsOneWidget);
        expect(find.text(t('sss.caps.title')), findsOneWidget);
        expect(find.textContaining('×60'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('groups the areas', (tester) async {
        await pumpSss(tester, size: size);
        await openSssTab(tester, 'areas');

        for (final key in [
          'sss.season.areas',
          'sss.areas.others',
          'sss.areas.unreleased',
          'sss.areas.training',
          'sss.areas.retired',
        ]) {
          expect(find.text(t(key)), findsOneWidget, reason: key);
        }
        expect(tower('tower_n_21'), findsOneWidget);
        expect(find.text('日达诺夫园区'), findsOneWidget);
        expect(find.byType(SssUnreleasedBadge), findsOneWidget);
        expect(
          find.text(t('sss.retired.name', {'n': 1})),
          findsOneWidget,
        );
        expect(find.text(t('sss.areas.stageCount', {'count': 2})), findsOne);
        expect(tester.takeException(), isNull);
      });

      testWidgets('shows the equipment and the season cards', (tester) async {
        await pumpSss(tester, size: size);
        await openSssTab(tester, 'cards');

        expect(find.text(t('sss.equipment.title')), findsOneWidget);
        expect(find.text('뱅가드'), findsOneWidget);
        expect(find.text('A'), findsNWidgets(8));
        expect(find.text('B'), findsNWidgets(8));
        expect(find.text('에기르 오실로스코프'), findsOneWidget);
        expect(find.text('강습 회로 칩'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('lists the other seasons, newest first', (tester) async {
        await pumpSss(tester, size: size);
        await openSssTab(tester, 'history');

        expect(find.byKey(const ValueKey('sss-season-11')), findsNothing);
        final newest = find.byKey(const ValueKey('sss-season-12'));
        expect(newest, findsOneWidget);
        // The dates are those of the region the season comes from.
        expect(
          find.descendant(
            of: newest,
            matching: find.textContaining('CN 서버 일정'),
          ),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('sss-season-3')), findsOneWidget);
        expect(find.byKey(const ValueKey('sss-season-1')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('hides unreleased areas and seasons when asked to',
      (tester) async {
    await pumpSss(tester, includeUnreleased: false);
    await openSssTab(tester, 'areas');
    expect(tower('tower_n_21'), findsNothing);
    expect(find.text(t('sss.areas.unreleased')), findsNothing);

    await openSssTab(tester, 'history');
    expect(find.byKey(const ValueKey('sss-season-12')), findsNothing);
    expect(find.byKey(const ValueKey('sss-season-3')), findsOneWidget);
  });

  testWidgets('opens an area', (tester) async {
    await pumpSss(tester, size: sssPhone);
    await tapSss(tester, tower('tower_n_09'));

    expect(toolTopLocation(tester), '/tools/sss/tower_n_09');
  });

  testWidgets('a past season opens its missions and cards', (tester) async {
    await pumpSss(tester, size: sssPhone);
    await openSssTab(tester, 'history');
    final season = find.byKey(const ValueKey('sss-season-1'));

    await tapSss(
      tester,
      find.descendant(of: season, matching: find.byType(RdButton)),
    );
    expect(find.byType(RdSheetFrame), findsOneWidget);
    expect(find.textContaining('어비설 헌터스 오퍼레이터 보유'), findsOneWidget);

    Navigator.of(tester.element(find.byType(RdSheetFrame))).pop();
    await tester.pumpAndSettle();
    await tapSss(
      tester,
      find.descendant(of: season, matching: find.text('에기르 오실로스코프')),
    );
    expect(find.text('강습 회로 칩'), findsOneWidget);
  });

  testWidgets('a reward in the missions sheet closes it and opens the item',
      (tester) async {
    await pumpSss(tester, size: sssPhone);
    await openSssTab(tester, 'history');
    await tapSss(
      tester,
      find.descendant(
        of: find.byKey(const ValueKey('sss-season-1')),
        matching: find.byType(RdButton),
      ),
    );
    await tapSss(tester, find.byType(SssRewardChip).last);

    expect(find.byType(RdSheetFrame), findsNothing);
    expect(toolTopLocation(tester), startsWith('/items/'));
  });

  testWidgets('counts down to the next season between two', (tester) async {
    await pumpSss(tester, nowSeconds: 1792090800 - 2 * 86400 - 60);

    expect(find.text(t('sss.season.none')), findsOneWidget);
    expect(find.text('추억 보안 파견'), findsOneWidget);
    expect(
      find.textContaining(t('sss.season.startsIn')),
      findsOneWidget,
    );
  });

  testWidgets('says so when no season is known', (tester) async {
    await pumpSss(tester, nowSeconds: 1802717999 + 1);

    expect(find.text(t('sss.season.none')), findsOneWidget);
    expect(find.text(t('sss.season.none.message')), findsOneWidget);
  });

  testWidgets('shows a pack that cannot be loaded', (tester) async {
    await pumpSss(
      tester,
      packs: FakePackService()
        ..fail(RegionCode.kr, 'tower', PackUnavailableReason.notPublished),
    );

    expect(find.byType(ToolFailureView), findsOneWidget);
  });
}
