import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/penguin_matrix.dart';
import 'package:arknight_nexus/features/farm/farm_filter_panel.dart';
import 'package:arknight_nexus/features/farm/farm_providers.dart';
import 'package:arknight_nexus/features/farm/farm_sources_sheet.dart';
import 'package:arknight_nexus/features/farm/farm_tool.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/stages/stages_screen.dart';
import 'package:arknight_nexus/repositories/memory_region_cache_repository.dart';
import 'package:arknight_nexus/services/farming_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/fake_penguin_stats_service.dart';
import '../../support/tool_test_support.dart';
import '../home/home_test_support.dart';
import 'farm_test_support.dart';

const _phone = Size(390, 844);
const _desktop = Size(1440, 900);

/// The page on top: a pushed page keeps the router's own location below it.
String _shownLocation(WidgetTester tester) {
  final configuration = toolRouter(tester).routerDelegate.currentConfiguration;
  var last = configuration.matches.last;
  while (last is ShellRouteMatch) {
    last = last.matches.last;
  }
  return last is ImperativeRouteMatch
      ? last.matches.uri.toString()
      : configuration.uri.toString();
}

void main() {
  late MemoryRegionCacheRepository cache;
  late FakeFarmingService farming;

  setUp(() async {
    cache = MemoryRegionCacheRepository();
    await cache.writeSnapshot(loadFarmSnapshot());
    farming = FakeFarmingService({PenguinServer.kr: loadFarmMatrix()});
  });

  List<Override> overrides({
    List<ItemEntry> owned = const [],
    DateTime? now,
  }) =>
      [
        regionCacheRepositoryProvider.overrideWithValue(cache),
        farmingServiceProvider.overrideWithValue(farming),
        farmClockProvider.overrideWithValue(() => now ?? farmFixtureNow),
        if (owned.isNotEmpty)
          itemServiceProvider.overrideWithValue(
            HomeFakeItemService(items: owned),
          ),
      ];

  Future<void> open(
    WidgetTester tester, {
    Size size = _desktop,
    String? location,
    List<ItemEntry> owned = const [],
    DateTime? now,
  }) {
    return pumpTool(
      tester,
      tool: farmTool,
      location: location,
      size: size,
      overrides: overrides(owned: owned, now: now),
    );
  }

  Finder card(String itemId) => find.byKey(ValueKey('farm-card-$itemId'));

  Finder inCard(String itemId, Finder matching) =>
      find.descendant(of: card(itemId), matching: matching);

  /// A chip of the filter panel (a card may show the same word).
  Finder filterChip(String label) => find.descendant(
        of: find.byType(FarmFilterPanel),
        matching: find.text(label),
      );

  /// Scrolls the lazy list until the card of [itemId] is built and in view.
  Future<void> reveal(WidgetTester tester, String itemId) async {
    await tester.scrollUntilVisible(
      card(itemId),
      300,
      scrollable: find.descendant(
        of: find.byKey(const Key('farm-list')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final size in [_phone, _desktop]) {
    final name = size == _phone ? '390x844' : '1440x900';

    group('at $name', () {
      testWidgets('lists the growth materials with their best stage',
          (tester) async {
        await open(tester, size: size);

        expect(tester.takeException(), isNull);
        expect(find.text('파밍'), findsWidgets);
        expect(find.textContaining('재료 15종'), findsOneWidget);
        // The matrix was asked for once, for the region's own server.
        expect(farming.requests, [(PenguinServer.kr, false)]);
        // Estimates are called estimates, and the source is named above
        // the cards.
        expect(find.textContaining('추정치'), findsOneWidget);
        expect(
          find.textContaining('Penguin Statistics (penguin-stats.io)'),
          findsOneWidget,
        );
        expect(find.textContaining('KR 서버'), findsOneWidget);

        // LMD has no drop rows: its card shows the last supply stage.
        expect(card('4001'), findsOneWidget);
        expect(inCard('4001', find.text('CE-6')), findsOneWidget);
        expect(inCard('4001', find.text('오늘 닫힘')), findsOneWidget);

        // The check value of the plan: LS-6 gives an advanced record for 9.
        await reveal(tester, '2004');
        expect(inCard('2004', find.text('LS-6')), findsOneWidget);
        expect(inCard('2004', find.textContaining('9.0')), findsWidgets);
        expect(inCard('2004', find.text('LS-5')), findsNothing);
        // Tactical Drill opens every day: no word about today.
        expect(inCard('2004', find.text('오늘 개방')), findsNothing);
        await reveal(tester, '3303');
        expect(inCard('3303', find.text('CA-5')), findsOneWidget);
        expect(inCard('3303', find.text('오늘 개방')), findsOneWidget);

        await reveal(tester, '30013');
        expect(inCard('30013', find.text('RI-6')), findsOneWidget);
        expect(inCard('30013', find.textContaining('27.6')), findsWidgets);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a card opens to the other stages and its recipe',
          (tester) async {
        await open(tester, size: size);
        await reveal(tester, '30013');

        expect(inCard('30013', find.text('6-5')), findsNothing);
        await tester.ensureVisible(
          find.byKey(const ValueKey('farm-toggle-30013')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('farm-toggle-30013')));
        await tester.pumpAndSettle();

        expect(inCard('30013', find.text('6-5')), findsOneWidget);
        // The standard and the tough 10-6 are two rows; one has the badge.
        expect(inCard('30013', find.text('10-6')), findsNWidgets(2));
        expect(inCard('30013', find.text('어드버스')), findsOneWidget);
        expect(inCard('30013', find.textContaining('제작법')), findsWidgets);
        expect(inCard('30013', find.textContaining('200')), findsWidgets);
        expect(tester.takeException(), isNull);

        await tester.ensureVisible(
          find.byKey(const ValueKey('farm-toggle-30013')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('farm-toggle-30013')));
        await tester.pumpAndSettle();
        expect(inCard('30013', find.text('6-5')), findsNothing);
      });

      testWidgets('a stage code opens the stage page', (tester) async {
        await open(tester, size: size);
        await reveal(tester, '2004');

        await tester.ensureVisible(
          inCard('2004', find.byKey(const ValueKey('farm-stage-wk_kc_6'))),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          inCard('2004', find.byKey(const ValueKey('farm-stage-wk_kc_6'))),
        );
        await pumpToolFrames(tester);

        expect(_shownLocation(tester), StagesScreen.detailPath('wk_kc_6'));
      });

      testWidgets('the sources sheet shows owned, recipe and ranked stages',
          (tester) async {
        final snapshot = loadFarmSnapshot();
        final cube = snapshot.items
            .firstWhere((item) => item.itemId == '30012')
            .copyWith(ownedCount: 37);
        await open(tester, size: size, owned: [cube]);
        await reveal(tester, '30012');

        expect(inCard('30012', find.text('보유 37')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('farm-sources-30012')));
        await tester.pumpAndSettle();

        final sheet = find.byType(FarmSourcesSheet);
        expect(sheet, findsOneWidget);
        Finder inSheet(Finder matching) =>
            find.descendant(of: sheet, matching: matching);
        expect(inSheet(find.text('원암 큐브')), findsOneWidget);
        expect(inSheet(find.text('37')), findsOneWidget);
        // No need was passed: need and short are not shown.
        expect(inSheet(find.text('필요')), findsNothing);
        expect(inSheet(find.text('스테이지 순위 (4)')), findsOneWidget);
        expect(inSheet(find.text('1-7')), findsOneWidget);
        expect(inSheet(find.text('S2-12')), findsOneWidget);
        expect(
          inSheet(find.textContaining('Penguin Statistics')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        // A stage of the sheet closes it and opens the stage.
        await tester.tap(
          inSheet(find.byKey(const ValueKey('farm-stage-main_01-07'))),
        );
        await pumpToolFrames(tester);
        expect(find.byType(FarmSourcesSheet), findsNothing);
        expect(_shownLocation(tester), StagesScreen.detailPath('main_01-07'));
      });

      testWidgets('the item link opens the page on one material',
          (tester) async {
        await open(tester, size: size, location: farmItemPath('30013'));

        expect(card('30013'), findsOneWidget);
        expect(card('4001'), findsNothing);
        // The one material starts open.
        expect(inCard('30013', find.text('6-5')), findsOneWidget);
        expect(find.textContaining('Penguin Statistics'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const Key('farm-clear-focus')));
        await tester.pumpAndSettle();
        expect(card('4001'), findsOneWidget);
        expect(find.textContaining('재료 15종'), findsOneWidget);
      });

      testWidgets('a material without statistics lists the game\'s stages',
          (tester) async {
        await open(tester, size: size, location: farmItemPath('31113'));

        expect(find.text('게임 데이터상 드랍 스테이지'), findsOneWidget);
        expect(inCard('31113', find.text('17-11')), findsOneWidget);
        expect(inCard('31113', find.text('낮은 확률')), findsOneWidget);
        expect(find.text('드랍 통계가 없어 효율은 알 수 없습니다.'), findsOneWidget);
        expect(find.text('현재 드랍하는 스테이지가 없습니다.'), findsNothing);
        expect(tester.takeException(), isNull);

        await tester.tap(
          find.byKey(const ValueKey('farm-listed-main_17-10')),
        );
        await pumpToolFrames(tester);
        expect(_shownLocation(tester), StagesScreen.detailPath('main_17-10'));
      });

      testWidgets('an ingredient opens its own sources and back returns',
          (tester) async {
        await open(tester, size: size, location: farmItemPath('30013'));

        // The page was opened on the material: its recipe is in view.
        await tester.ensureVisible(
          find.byKey(const ValueKey('farm-ingredient-30012')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('farm-ingredient-30012')));
        await tester.pumpAndSettle();

        final sheet = find.byType(FarmSourcesSheet);
        Finder inSheet(Finder matching) =>
            find.descendant(of: sheet, matching: matching);
        expect(inSheet(find.text('원암 큐브')), findsOneWidget);
        expect(inSheet(find.text('1-7')), findsOneWidget);
        expect(
          inSheet(find.byKey(const Key('farm-sources-back'))),
          findsNothing,
        );

        // Its own ingredient, one step further.
        await tester.tap(
          inSheet(find.byKey(const ValueKey('farm-ingredient-30011'))),
        );
        await tester.pumpAndSettle();
        // Rock: its icon's placeholder is the same word.
        expect(inSheet(find.text('원암')), findsWidgets);
        expect(inSheet(find.text('0-9')), findsOneWidget);
        expect(
          inSheet(find.byKey(const Key('farm-sources-back'))),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await tester.tap(inSheet(find.byKey(const Key('farm-sources-back'))));
        await tester.pumpAndSettle();
        expect(inSheet(find.text('원암 큐브')), findsOneWidget);
        expect(inSheet(find.text('S2-12')), findsOneWidget);
        expect(
          inSheet(find.byKey(const Key('farm-sources-back'))),
          findsNothing,
        );
      });

      testWidgets('without drop statistics it keeps supply and recipes',
          (tester) async {
        farming.error = const NetworkFailure('offline');
        await open(tester, size: size);

        expect(find.byKey(const Key('farm-matrix-error')), findsOneWidget);
        expect(find.textContaining('offline'), findsOneWidget);
        expect(inCard('4001', find.text('CE-6')), findsOneWidget);
        expect(find.textContaining('Penguin Statistics'), findsNothing);
        expect(tester.takeException(), isNull);

        // Retry asks the service again.
        farming.error = null;
        await tester.tap(
          find.descendant(
            of: find.byKey(const Key('farm-matrix-error')),
            matching: find.byType(RdButton),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('farm-matrix-error')), findsNothing);
        expect(farming.requests.length, 2);
      });
    });
  }

  testWidgets('the search narrows the list by name', (tester) async {
    await open(tester, size: _phone);

    await tester.enterText(find.byType(TextField), '스킬개론');
    await tester.pumpAndSettle();

    expect(find.textContaining('재료 3종'), findsOneWidget);
    expect(card('3303'), findsOneWidget);
    expect(card('4001'), findsNothing);

    await tester.enterText(find.byType(TextField), '없는 재료');
    await tester.pumpAndSettle();
    expect(find.text('조건에 맞는 재료가 없습니다'), findsOneWidget);
  });

  testWidgets('the side filters narrow kinds and tiers on a wide window',
      (tester) async {
    await open(tester);

    // Wide windows keep the filters beside the list.
    expect(find.byKey(const Key('farm-filters')), findsNothing);
    await tester.tap(filterChip('칩'));
    await tester.pumpAndSettle();
    expect(find.textContaining('재료 3종'), findsOneWidget);
    expect(card('3253'), findsOneWidget);
    expect(card('30013'), findsNothing);

    await tester.tap(filterChip('T5'));
    await tester.pumpAndSettle();
    expect(find.textContaining('재료 1종'), findsOneWidget);
    expect(card('3253'), findsOneWidget);
    expect(card('3252'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('minimum samples and the order change the stages',
      (tester) async {
    await open(tester);
    await reveal(tester, '30013');
    final container = ProviderScope.containerOf(
      tester.element(find.byKey(const Key('farm-list'))),
    );

    // RI-6 has 105 reports: 500 and up drops it for the next best stage.
    expect(inCard('30013', find.text('RI-6')), findsOneWidget);
    await tester.tap(filterChip('500회 이상'));
    await tester.pumpAndSettle();
    expect(container.read(farmFiltersProvider).minSamples, 500);
    expect(inCard('30013', find.text('RI-6')), findsNothing);
    expect(inCard('30013', find.text('10-6')), findsOneWidget);
    expect(inCard('30013', find.text('어드버스')), findsOneWidget);

    await tester.tap(filterChip('드랍률순'));
    await tester.pumpAndSettle();
    expect(container.read(farmFiltersProvider).sort.name, 'dropRate');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the filter sheet of a phone changes the same filters',
      (tester) async {
    await open(tester, size: _phone);

    await tester.tap(find.byKey(const Key('farm-filters')));
    await tester.pumpAndSettle();
    await tester.tap(filterChip('작전기록'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final container = ProviderScope.containerOf(
      tester.element(find.byKey(const Key('farm-list'))),
    );
    expect(container.read(farmFiltersProvider).kinds.single.name, 'exp');
    expect(find.textContaining('재료 2종'), findsOneWidget);
  });

  testWidgets('another statistics server is stored and downloaded',
      (tester) async {
    farming.matrices[PenguinServer.cn] = PenguinMatrix(
      server: PenguinServer.cn,
      fetchedAt: farmFixtureFetchedAt,
      rows: loadFarmMatrix().rows,
    );
    await open(tester);

    await tester.ensureVisible(filterChip('CN'));
    await tester.pumpAndSettle();
    await tester.tap(filterChip('CN'));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byKey(const Key('farm-list'))),
    );
    expect(container.read(penguinServerProvider), PenguinServer.cn);
    expect(farming.requests.last, (PenguinServer.cn, false));
    expect(find.textContaining('CN 서버'), findsOneWidget);
  });

  testWidgets('refresh downloads the matrix again', (tester) async {
    await open(tester);

    await tester.tap(find.byKey(const Key('farm-refresh')));
    await tester.pumpAndSettle();

    expect(farming.requests, contains((PenguinServer.kr, true)));
    expect(find.text('드랍 통계를 새로 받았습니다.'), findsOneWidget);
    // Let the message go before the test ends.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  testWidgets('the help sheet explains the numbers', (tester) async {
    await open(tester, size: _phone);

    await tester.tap(find.byKey(const Key('farm-help')));
    await tester.pumpAndSettle();

    expect(find.text('이성 효율 (이성/개)'), findsOneWidget);
    expect(find.text('데이터 출처'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a material with no source shows the obtain text',
      (tester) async {
    await open(tester, location: farmItemPath('mod_unlock_token'));

    expect(find.text('현재 드랍하는 스테이지가 없습니다.'), findsOneWidget);
    expect(find.text('획득처: 구매센터, 주간 보상, 이벤트 획득'), findsOneWidget);
  });

  testWidgets('module upgrade items name the security service', (tester) async {
    await open(tester, size: _phone);
    await reveal(tester, 'mod_update_token_1');

    expect(
      inCard(
        'mod_update_token_1',
        find.text('보안 파견 스테이지 1곳의 보상입니다.'),
      ),
      findsOneWidget,
    );
    expect(
      inCard('mod_update_token_1', find.text('현재 드랍하는 스테이지가 없습니다.')),
      findsNothing,
    );
  });

  testWidgets('a running event stage is marked and can be hidden',
      (tester) async {
    // 14-3 counted Rock drops in a period that ran until 2024-11-13.
    await open(
      tester,
      location: farmItemPath('30011'),
      now: DateTime.utc(2024, 11, 10),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byKey(const Key('farm-list'))),
    );

    // Four reported clears: hidden until the sample filter is lifted.
    expect(inCard('30011', find.text('14-3')), findsNothing);
    await tester.tap(filterChip('제한 없음'));
    await tester.pumpAndSettle();
    expect(container.read(farmFiltersProvider).minSamples, 0);
    expect(inCard('30011', find.text('14-3')), findsOneWidget);
    expect(inCard('30011', find.text('기간 한정')), findsOneWidget);

    await tester.tap(filterChip('상시 스테이지만'));
    await tester.pumpAndSettle();
    expect(container.read(farmFiltersProvider).permanentOnly, isTrue);
    expect(inCard('30011', find.text('14-3')), findsNothing);
    expect(inCard('30011', find.text('기간 한정')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('filters that hide every stage say so', (tester) async {
    await open(tester, location: farmItemPath('30013'));

    await tester.tap(filterChip('1,000회 이상'));
    await tester.pumpAndSettle();
    // 10-6 has thousands of reports on both difficulties.
    expect(inCard('30013', find.text('10-6')), findsNWidgets(2));

    final container = ProviderScope.containerOf(
      tester.element(find.byKey(const Key('farm-list'))),
    );
    container.read(farmFiltersProvider.notifier).state =
        const FarmFilters(minSamples: 1000000);
    await tester.pumpAndSettle();
    expect(
      inCard('30013', find.textContaining('현재 필터에 가려져')),
      findsOneWidget,
    );
    expect(inCard('30013', find.text('10-6')), findsNothing);
  });

  testWidgets('a region without data offers a retry', (tester) async {
    await pumpTool(
      tester,
      tool: farmTool,
      overrides: [
        farmingServiceProvider.overrideWithValue(farming),
        farmClockProvider.overrideWithValue(() => farmFixtureNow),
      ],
    );

    expect(find.text('지역 데이터가 없습니다'), findsOneWidget);
    expect(farming.requests, isEmpty);
  });

  testWidgets('showFarmSourcesSheet shows need, owned and short',
      (tester) async {
    final snapshot = loadFarmSnapshot();
    final cube = snapshot.items
        .firstWhere((item) => item.itemId == '30013')
        .copyWith(ownedCount: 12);
    await open(tester, size: _phone, owned: [cube]);

    final context = tester.element(find.byKey(const Key('farm-list')));
    showFarmSourcesSheet(context, itemId: '30013', need: 40);
    await tester.pumpAndSettle();

    final sheet = find.byType(FarmSourcesSheet);
    Finder inSheet(Finder matching) =>
        find.descendant(of: sheet, matching: matching);
    expect(inSheet(find.text('필요')), findsOneWidget);
    expect(inSheet(find.text('40')), findsOneWidget);
    expect(inSheet(find.text('12')), findsOneWidget);
    expect(inSheet(find.text('부족')), findsOneWidget);
    expect(inSheet(find.text('28')), findsOneWidget);
    expect(inSheet(find.text('RI-6')), findsOneWidget);
    expect(inSheet(find.textContaining('가공소')), findsWidgets);
    expect(tester.takeException(), isNull);

    // The link at the end closes the sheet and opens the item page.
    final link = find.byKey(const Key('farm-sources-item-page'));
    await tester.ensureVisible(link);
    await tester.pumpAndSettle();
    await tester.tap(link);
    await pumpToolFrames(tester);
    expect(find.byType(FarmSourcesSheet), findsNothing);
    expect(_shownLocation(tester), '/items/30013');
  });
}
