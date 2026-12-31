import 'dart:async';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/penguin_matrix.dart';
import 'package:arknight_nexus/features/farm/farm_filter_panel.dart';
import 'package:arknight_nexus/features/farm/farm_providers.dart';
import 'package:arknight_nexus/features/farm/farm_sources_sheet.dart';
import 'package:arknight_nexus/features/farm/farm_tool.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/stages/stages_screen.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/repositories/memory_region_cache_repository.dart';
import 'package:arknight_nexus/services/farming_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
    DateTime Function()? clock,
    RegionCode? locale,
  }) =>
      [
        regionCacheRepositoryProvider.overrideWithValue(cache),
        farmingServiceProvider.overrideWithValue(farming),
        farmClockProvider.overrideWithValue(
          clock ?? () => now ?? farmFixtureNow,
        ),
        if (locale != null) i18nProvider.overrideWithValue(NexusI18n(locale)),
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
    DateTime Function()? clock,
    RegionCode? locale,
    bool settle = true,
  }) {
    return pumpTool(
      tester,
      tool: farmTool,
      location: location,
      size: size,
      settle: settle,
      overrides: overrides(
        owned: owned,
        now: now,
        clock: clock,
        locale: locale,
      ),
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
        expect(inCard('30013', find.text('고난')), findsOneWidget);
        expect(inCard('30013', find.textContaining('제작법')), findsWidgets);
        expect(inCard('30013', find.textContaining('200')), findsWidgets);
        // A zone name that does not fit is left out, not cut.
        for (final text in tester.renderObjectList<RenderParagraph>(
          find.descendant(
            of: find.byWidgetPredicate(
              (widget) => switch (widget.key) {
                ValueKey(:final String value) =>
                  value.startsWith('farm-stage-'),
                _ => false,
              },
            ),
            matching: find.byType(RichText),
          ),
        )) {
          expect(text.didExceedMaxLines, isFalse, reason: '${text.text}');
        }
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
        expect(find.textContaining('인터넷에 연결되어 있지 않습니다.'), findsOneWidget);
        expect(find.textContaining('offline'), findsNothing);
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
    await tester.tap(filterChip('500+'));
    await tester.pumpAndSettle();
    expect(container.read(farmFiltersProvider).minSamples, 500);
    expect(inCard('30013', find.text('RI-6')), findsNothing);
    expect(inCard('30013', find.text('10-6')), findsOneWidget);
    expect(inCard('30013', find.text('고난')), findsOneWidget);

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

    await tester.tap(filterChip('1,000+'));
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

  /// A clock that reads [start] now and runs with the test's own time.
  DateTime Function() clockFrom(WidgetTester tester, DateTime start) {
    final opened = tester.binding.clock.now();
    return () => start.add(tester.binding.clock.now().difference(opened));
  }

  group('while the page stays open', () {
    testWidgets('a new game day opens and closes the weekly stages',
        (tester) async {
      farming.matrices[PenguinServer.kr] =
          loadFarmMatrix(fetchedAt: DateTime.utc(2026, 12, 25, 18, 40));
      // Saturday 03:50 in Korea: still Friday's game day.
      await open(
        tester,
        clock: clockFrom(tester, DateTime.utc(2026, 12, 25, 18, 50)),
      );
      expect(inCard('4001', find.text('오늘 닫힘')), findsOneWidget);
      expect(inCard('3303', find.text('오늘 개방')), findsOneWidget);

      await tester.pump(const Duration(minutes: 9));
      await tester.pumpAndSettle();
      expect(inCard('4001', find.text('오늘 닫힘')), findsOneWidget);

      await tester.pump(const Duration(minutes: 2));
      await tester.pumpAndSettle();
      expect(inCard('4001', find.text('오늘 개방')), findsOneWidget);
      expect(inCard('3303', find.text('오늘 닫힘')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the matrix is asked for again at the end of its age',
        (tester) async {
      // Fetched half an hour before the page opens.
      await open(tester, clock: clockFrom(tester, farmFixtureNow));
      await tester.pump(const Duration(hours: 3, minutes: 29));
      await tester.pumpAndSettle();
      expect(farming.requests, hasLength(1));

      farming.matrices[PenguinServer.kr] =
          loadFarmMatrix(fetchedAt: DateTime.utc(2026, 12, 25, 15, 30));
      await tester.pump(const Duration(minutes: 2));
      await tester.pumpAndSettle();
      // Not a forced refresh: the service decides by the copy's age.
      expect(
        farming.requests,
        [(PenguinServer.kr, false), (PenguinServer.kr, false)],
      );
      expect(card('4001'), findsOneWidget);

      // The new copy is good for hours again.
      await tester.pump(const Duration(hours: 1));
      await tester.pumpAndSettle();
      expect(farming.requests, hasLength(2));
    });

    testWidgets('a failed download is tried again after a while',
        (tester) async {
      farming.error = const NetworkFailure('offline');
      await open(tester, clock: clockFrom(tester, farmFixtureNow));
      expect(find.byKey(const Key('farm-matrix-error')), findsOneWidget);

      farming.error = null;
      await tester.pump(farmMatrixRetry + const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(farming.requests, hasLength(2));
      expect(find.byKey(const Key('farm-matrix-error')), findsNothing);
    });

    testWidgets('a device that slept over the change of day catches up',
        (tester) async {
      var now = farmFixtureNow;
      await open(tester, clock: () => now);
      expect(inCard('4001', find.text('오늘 닫힘')), findsOneWidget);

      // The clock moved on, the timers did not.
      void go(AppLifecycleState state) =>
          tester.binding.handleAppLifecycleStateChanged(state);
      go(AppLifecycleState.inactive);
      now = farmFixtureNow.add(const Duration(minutes: 1));
      go(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      // Nothing ran out in a minute.
      expect(farming.requests, hasLength(1));

      go(AppLifecycleState.inactive);
      now = farmFixtureNow.add(const Duration(hours: 24));
      go(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(farming.requests, hasLength(2));
      expect(inCard('4001', find.text('오늘 개방')), findsOneWidget);
    });
  });

  testWidgets('a page opened again starts from the time it is then',
      (tester) async {
    var now = farmFixtureNow;
    await open(tester, clock: () => now);
    expect(inCard('4001', find.text('오늘 닫힘')), findsOneWidget);

    toolRouter(tester).go('/tools');
    await tester.pumpAndSettle();
    expect(card('4001'), findsNothing);
    now = farmFixtureNow.add(const Duration(hours: 30));
    toolRouter(tester).go(farmTool.path);
    await tester.pumpAndSettle();

    expect(inCard('4001', find.text('오늘 개방')), findsOneWidget);
    expect(farming.requests, hasLength(2));
  });

  testWidgets('a page closed during the download leaves nothing running',
      (tester) async {
    final gate = farming.gate = Completer<void>();
    await open(tester, settle: false);
    await pumpToolFrames(tester);
    expect(farming.requests, hasLength(1));
    expect(card('4001'), findsNothing);

    toolRouter(tester).go('/tools');
    await tester.pumpAndSettle();
    gate.complete();
    await tester.pumpAndSettle();
    // A timer set by the build that is over would still be pending when the
    // test ends, which fails it.
    expect(farming.requests, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  for (final (locale, samples) in [
    (RegionCode.en, 'Samples 19,247'),
    (RegionCode.jp, 'サンプル 19,247'),
  ]) {
    testWidgets('a phone shows the sample count whole in ${locale.value}',
        (tester) async {
      await open(
        tester,
        size: _phone,
        location: farmItemPath('30013'),
        locale: locale,
      );

      final line = inCard('30013', find.textContaining(samples));
      expect(line, findsOneWidget);
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: line, matching: find.byType(RichText)),
      );
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(tester.getRect(line).right, lessThanOrEqualTo(_phone.width));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('permanent copies name the cost their figure rests on',
      (tester) async {
    await open(
      tester,
      location: farmItemPath('30012'),
      now: farmFixtureNow,
    );
    await tester.tap(filterChip('50+'));
    await tester.pumpAndSettle();

    // OF-F3 took tickets in the event; its copy does cost sanity.
    final copy = find.byKey(const ValueKey('farm-stage-a003_f03_perm'));
    Finder inCopy(Finder matching) =>
        find.descendant(of: copy, matching: matching);
    expect(inCopy(find.textContaining('이성 소모량 알 수 없음')), findsOneWidget);
    expect(inCopy(find.textContaining('이성 소모 없음')), findsNothing);

    await tester.tap(filterChip('제한 없음'));
    await tester.pumpAndSettle();
    final event = find.byKey(const ValueKey('farm-stage-a001_01_perm'));
    expect(
      find.descendant(
        of: event,
        matching: find.textContaining('이성 9 (이벤트 기준)'),
      ),
      findsOneWidget,
    );
    final mainline = find.byKey(const ValueKey('farm-stage-main_01-07'));
    expect(
      find.descendant(of: mainline, matching: find.textContaining('이벤트 기준')),
      findsNothing,
    );
  });

  testWidgets('a weekly stage below the best one shows its week',
      (tester) async {
    PenguinMatrixEntry row(String stageId, int times) => PenguinMatrixEntry(
          stageId: stageId,
          itemId: '3303',
          quantity: 1000,
          times: times,
          dropRate: 1000 / times,
        );
    farming.matrices[PenguinServer.kr] = PenguinMatrix(
      server: PenguinServer.kr,
      fetchedAt: farmFixtureFetchedAt,
      rows: [
        row('main_01-07', 1000),
        row('wk_fly_5', 1000),
        row('wk_fly_4', 5000),
      ],
    );
    await open(tester, size: _phone, location: farmItemPath('3303'));

    Finder stage(String id) => find.byKey(ValueKey('farm-stage-$id'));
    void expectOneWeek() {
      // Once for the zone, right under its first stage.
      final week = find.byKey(const ValueKey('farm-week-weekly_6')).last;
      final top = tester.getTopLeft(week).dy;
      expect(top, greaterThan(tester.getTopLeft(stage('wk_fly_5').last).dy));
      expect(top, lessThan(tester.getTopLeft(stage('wk_fly_4').last).dy));
    }

    expect(find.byKey(const ValueKey('farm-week-weekly_6')), findsOneWidget);
    expectOneWeek();

    await tester.tap(find.byKey(const ValueKey('farm-sources-3303')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(FarmSourcesSheet),
        matching: find.byKey(const ValueKey('farm-week-weekly_6')),
      ),
      findsOneWidget,
    );
    expectOneWeek();
    expect(tester.takeException(), isNull);
  });

  testWidgets('the statistics server stands right under the order',
      (tester) async {
    await open(tester);

    final server = tester.getTopLeft(filterChip('KR')).dy;
    expect(server, greaterThan(tester.getTopLeft(filterChip('드랍률순')).dy));
    expect(server, lessThan(tester.getTopLeft(filterChip('육성 재료')).dy));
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

    expect(find.text('서버 데이터가 없습니다'), findsOneWidget);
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
