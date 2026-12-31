import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/features/ra/ra_tool.dart';
import 'package:arknight_nexus/features/ra/sand/ra_sand_routes.dart';
import 'package:arknight_nexus/features/ra/sand/ra_sand_season.dart';
import 'package:arknight_nexus/features/ra/sand/ra_sand_widgets.dart';
import 'package:arknight_nexus/services/normalizers/packs/ra_sand_pack.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_pack_service.dart';
import '../../../support/fixtures/packs/ra_sand/ra_sand_fixture.dart';
import '../../../support/tool_test_support.dart';
import 'ra_sand_test_support.dart';

void main() {
  test('the season is on', () {
    expect(raSandSeason.available, isTrue);
    expect(raTool.available, isTrue);
  });

  for (final (label, size) in raSandSizes) {
    for (final (tab, texts) in [
      (RaSandTab.items, ['목재', '석재']),
      (RaSandTab.dishes, ['기묘한 혼합물', '크랩살 비빔밥']),
      (RaSandTab.crafts, ['재배키트']),
      (RaSandTab.sites, ['우거진 숲']),
      (RaSandTab.enemies, ['크랙핀서']),
      (RaSandTab.raids, ['아미르군 1', '광기의 롯체이서']),
      (RaSandTab.challenges, ['안갯속 순찰']),
      (RaSandTab.weather, ['성수기']),
      (RaSandTab.encounters, ['사라진 맷돌']),
      (RaSandTab.races, ['돌격 원석충']),
      (RaSandTab.logistics, ['뱅가드', '가드']),
      (RaSandTab.techs, ['시설 재료 기술']),
      (RaSandTab.merits, ['계획 변동']),
      (RaSandTab.rift, ['백변 낯선 지역']),
      (RaSandTab.shop, ['목재']),
    ]) {
      testWidgets('$label shows ${tab.name}', (tester) async {
        await pumpRaSand(tester, raSandPath(tab), size: size);
        for (final text in texts) {
          expect(find.text(text), findsWidgets, reason: text);
        }
        expect(tester.takeException(), isNull);
        // To the end of the list, over every kind of card.
        final list = find.byType(ListView).last;
        for (var step = 0; step < 12; step++) {
          await tester.drag(list, const Offset(0, -600));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      });
    }

    testWidgets('$label puts the racer with the most first', (tester) async {
      await pumpRaSand(tester, raSandPath(RaSandTab.races), size: size);
      List<String> names() => [
            for (final card in tester.widgetList<RaSandCard>(
              find.byWidgetPredicate(
                (widget) =>
                    widget is RaSandCard &&
                    '${widget.key}'.contains('ra-sand-racer-'),
              ),
            ))
              '${card.key}',
          ];
      expect(names().first, contains('insect_19'));
      // Acceleration: 70, before 60, 25 and 15.
      await tester.tap(raSandKey('ra-sand-race-order-1'));
      await tester.pumpAndSettle();
      expect(names().first, contains('insect_11'));
      expect(names()[1], contains('insect_1\''));

      // Again: back to the order of the game.
      await tester.tap(raSandKey('ra-sand-race-order-1'));
      await tester.pumpAndSettle();
      expect(names().first, contains('insect_19'));
      await tester.tap(raSandKey('ra-sand-racer-sandbox_1_insect_19'));
      await tester.pumpAndSettle();
      expect(toolTopLocation(tester), raSandItemPath('sandbox_1_insect_19'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('$label fills in the logistics of the level', (tester) async {
      await pumpRaSand(tester, raSandPath(RaSandTab.logistics), size: size);
      expect(find.textContaining('코스트 +1', findRichText: true), findsWidgets);
      final level = raSandKey('ra-sand-logistics-level-6');
      // The chips scroll on a phone.
      await Scrollable.ensureVisible(tester.element(level), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(level);
      await tester.pumpAndSettle();
      expect(find.textContaining('코스트 +6', findRichText: true), findsWidgets);
      expect(
        find.textContaining('코스트 +1', findRichText: true),
        findsNothing,
      );
      // A tap on the level that is on does not switch it off.
      await tester.tap(level);
      await tester.pumpAndSettle();
      expect(find.textContaining('코스트 +6', findRichText: true), findsWidgets);
      expect(find.textContaining('{0}', findRichText: true), findsNothing);
    });

    testWidgets('$label shows the rules and rewards of a challenge',
        (tester) async {
      await pumpRaSand(tester, raSandPath(RaSandTab.challenges), size: size);
      final second = raSandKey('ra-sand-challenge-sandbox_1_challenge_02');
      await tester.scrollUntilVisible(
        second,
        300,
        scrollable: find.descendant(
          of: find.byType(RaSandList),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      Finder inSecond(Finder matching) =>
          find.descendant(of: second, matching: matching);
      // The battle knows how much better the healing is; the first challenge
      // is only worded anew.
      expect(
        inSecond(find.text(raSandT('ra_sand.inBattleGuess'))),
        findsOneWidget,
      );
      expect(inSecond(find.textContaining('+20%')), findsOneWidget);
      expect(find.text(raSandT('ra_sand.inBattleGuess')), findsOneWidget);
      expect(inSecond(find.text('낙뢰')), findsOneWidget);
      expect(inSecond(find.text('용문폐')), findsOneWidget);
      expect(inSecond(find.text('×30,000')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('$label ends the search on the way to a weather',
        (tester) async {
      await pumpRaSand(tester, raSandPath(RaSandTab.challenges), size: size);
      await tester.enterText(
        find.byType(TextField),
        raSandFixtureRegions.challenges[1].name,
      );
      await tester.pumpAndSettle();
      final link = raSandKey('ra-sand-weather-of-sandbox_1_challenge_02');
      await tester.ensureVisible(link);
      await tester.pumpAndSettle();
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(toolLocation(tester), raSandPath(RaSandTab.weather));
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      await tester.scrollUntilVisible(
        find.text('낙뢰'),
        300,
        scrollable: find.descendant(
          of: find.byType(RaSandList),
          matching: find.byType(Scrollable),
        ),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('$label searches all tabs at once', (tester) async {
      await pumpRaSand(tester, raSandPath(RaSandTab.items), size: size);
      await tester.enterText(find.byType(TextField), '철광석');
      await tester.pumpAndSettle();
      expect(raSandKey('ra-sand-item-sandbox_1_iron'), findsOneWidget);
      expect(raSandKey('ra-sand-item-sandbox_1_wood'), findsNothing);
      expect(find.text('${raSandT('ra_sand.tab.items')} 2'), findsOneWidget);
      expect(find.text('${raSandT('ra_sand.tab.sites')} 2'), findsOneWidget);

      // The search goes along to the other tabs.
      await tester.tap(raSandKey('ra-sand-tab-dishes'));
      await tester.pumpAndSettle();
      expect(find.text(raSandT('ra.elsewhere')), findsOneWidget);
      await tester.tap(raSandKey('ra-sand-elsewhere-sites'));
      await tester.pumpAndSettle();
      expect(toolLocation(tester), raSandPath(RaSandTab.sites));
      expect(raSandKey('ra-sand-site-sandbox_1_03'), findsOneWidget);
      expect(raSandKey('ra-sand-site-sandbox_1_01'), findsNothing);

      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      expect(raSandKey('ra-sand-site-sandbox_1_01'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final (tab, query, text) in [
    (RaSandTab.sites, '초소', '초소'),
    (RaSandTab.sites, '아라키슈투', '아라키슈투 정글'),
    (RaSandTab.encounters, '셸비스트', '다음 날 스파인드 셸비스트 한 마리 등장'),
    (RaSandTab.enemies, '붉은 탑', '붉은 탑'),
  ]) {
    testWidgets('a search shows $text below the list of ${tab.name}',
        (tester) async {
      await pumpRaSand(tester, raSandPath(tab));
      await tester.enterText(find.byType(TextField), query);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(RaSandList),
          matching: find.text(text, findRichText: true),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a search without any match says so', (tester) async {
    await pumpRaSand(tester, raSandPath());
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text(raSandT('ra.empty')), findsOneWidget);
    expect(find.text(raSandT('ra.elsewhere')), findsNothing);
  });

  testWidgets('the type chips filter and stay while the tabs change',
      (tester) async {
    await pumpRaSand(tester, raSandPath());
    await tester.tap(raSandKey('ra-sand-type-currency'));
    await tester.pumpAndSettle();
    expect(find.byType(RaSandItemIcon), findsNWidgets(2));
    expect(raSandKey('ra-sand-item-sandbox_1_gold'), findsOneWidget);

    await tester.tap(raSandKey('ra-sand-tab-shop'));
    await tester.pumpAndSettle();
    await tester.tap(raSandKey('ra-sand-tab-items'));
    await tester.pumpAndSettle();
    expect(find.byType(RaSandItemIcon), findsNWidgets(2));
  });

  testWidgets('three ingredients name the dish', (tester) async {
    await pumpRaSand(tester, raSandPath(RaSandTab.dishes));
    for (final id in ['crab', 'wheat', 'crab']) {
      await tester.tap(raSandKey('ra-sand-pot-sandbox_1_$id'));
      await tester.pumpAndSettle();
    }
    Finder dish(String name) => find.descendant(
          of: raSandKey('ra-sand-pot-dish'),
          matching: find.text(name),
        );
    expect(dish('크랩살 비빔밥'), findsOneWidget);
    expect(raSandKey('ra-sand-dish-sandbox_1_food_1'), findsOneWidget);
    expect(raSandKey('ra-sand-dish-sandbox_1_food_2'), findsNothing);

    // Another third one: no recipe takes it.
    await tester.tap(raSandKey('ra-sand-picked-2'));
    await tester.pumpAndSettle();
    await tester.tap(raSandKey('ra-sand-pot-sandbox_1_wheat'));
    await tester.pumpAndSettle();
    expect(dish('기묘한 혼합물'), findsOneWidget);

    await tester.tap(raSandKey('ra-sand-pot-clear'));
    await tester.pumpAndSettle();
    expect(raSandKey('ra-sand-dish-sandbox_1_food_2'), findsOneWidget);
  });

  testWidgets('a technology opens with the way to it', (tester) async {
    await pumpRaSand(tester, raSandPath(RaSandTab.techs));
    await tester.tap(raSandKey('ra-sand-tech-sandbox_1_tech_11'));
    await tester.pumpAndSettle();
    expect(find.byType(RdSheetFrame), findsOneWidget);
    // 2 + 2 + 4 + 8.
    expect(find.textContaining('16', findRichText: true), findsOneWidget);
    expect(find.text('4. 전초 지연 기술 (8)'), findsOneWidget);
  });

  testWidgets('a pack that is not there says so and can be retried',
      (tester) async {
    final packs = FakePackService();
    await pumpRaSand(tester, raSandPath(), packs: packs, settle: false);
    await pumpToolFrames(tester);
    expect(find.byType(ToolFailureView), findsOneWidget);
    expect(raSandKey('ra-sand-tab-sites'), findsOneWidget);

    for (final entry in raSandFixtureParts.entries) {
      packs.put(RegionCode.kr, raSandPack, entry.value, shard: entry.key);
    }
    await tester.tap(find.text(raSandT('kit.retry')));
    await pumpToolFrames(tester);
    expect(find.text('목재'), findsOneWidget);
  });

  for (final tab in [
    RaSandTab.races,
    RaSandTab.logistics,
    RaSandTab.challenges,
  ]) {
    testWidgets('a pack from before ${tab.name} shows an empty tab',
        (tester) async {
      final packs = raSandFixturePacks();
      for (final (shard, parts) in [
        ('items', const ['races', 'logistics']),
        ('regions', const ['challenges', 'zoneEffects']),
      ]) {
        final json = raSandPack.encode(raSandFixtureParts[shard]!);
        packs.put(
          RegionCode.kr,
          raSandPack,
          raSandPack.decode({
            for (final MapEntry(:key, :value) in json.entries)
              if (!parts.contains(key)) key: value,
          }),
          shard: shard,
        );
      }
      await pumpRaSand(tester, raSandPath(tab), packs: packs);
      expect(find.text(raSandT('ra.empty')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a part that fails leaves the other tabs alone', (tester) async {
    final packs = FakePackService()
      ..put(
        RegionCode.kr,
        raSandPack,
        raSandFixtureParts['items']!,
        shard: 'items',
      );
    await pumpRaSand(
      tester,
      raSandPath(RaSandTab.sites),
      packs: packs,
      settle: false,
    );
    await pumpToolFrames(tester);
    expect(find.byType(ToolFailureView), findsOneWidget);
    await tester.tap(raSandKey('ra-sand-tab-items'));
    await pumpToolFrames(tester);
    expect(find.text('목재'), findsOneWidget);
  });
}
