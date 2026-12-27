import 'dart:async';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/crisis_history.dart';
import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/crisis/crisis_tool.dart';
import 'package:arknight_nexus/features/events/events_format.dart';
import 'package:arknight_nexus/features/events/events_providers.dart';
import 'package:arknight_nexus/features/events/events_tool.dart';
import 'package:arknight_nexus/features/ra/ra_tool.dart';
import 'package:arknight_nexus/features/rogue/rogue_tool.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/features/tools/tool_registry.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/normalizers/packs/crisis_history_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/events_pack.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/fake_pack_service.dart';
import '../../support/fixtures/packs/events/events_fixture.dart';
import '../../support/tool_test_support.dart' show fakeTool;
import 'home_test_support.dart';

DateTime _time(int epochSeconds) =>
    DateTime.fromMillisecondsSinceEpoch(epochSeconds * 1000);

void main() {
  final fixture = eventsFixtureData();
  final contract =
      fixture.modeWindows.singleWhere((w) => w.id == 'dis_crisisc_v2_5');
  final season = fixture.modeWindows.singleWhere((w) => w.id == 'dis_rogue_6');

  Finder tile(String id) => find.byKey(Key('home-event-$id'));
  Finder inTile(String id, String text) =>
      find.descendant(of: tile(id), matching: find.text(text));

  Future<GoRouter> pump(
    WidgetTester tester, {
    required DateTime Function() clock,
    Size size = desktopSize,
    EventsData? data,
    FakePackService? packs,
    List<NexusTool>? tools,
    UserData userData = const UserData(),
    bool settle = true,
  }) {
    return pumpHomeArea(
      tester,
      size: size,
      settle: settle,
      userData: HomeMemoryUserDataRepository(userData),
      overrides: [
        packServiceProvider.overrideWithValue(
          packs ??
              (FakePackService()
                ..put(RegionCode.kr, eventsPack, data ?? fixture)),
        ),
        eventsClockProvider.overrideWithValue(clock),
        nexusToolsProvider.overrideWithValue(
          tools ?? [fakeTool(eventsTool.id), fakeTool(rogueTool.id)],
        ),
      ],
    );
  }

  for (final size in [phoneSize, desktopSize]) {
    testWidgets('a season with its notice and the next one, at $size',
        (tester) async {
      final now = _time(contract.nodes[1].at);
      await pump(tester, size: size, clock: () => now);
      expectNoErrors(tester);

      expect(find.text('이벤트 일정'), findsOneWidget);
      final id = contract.id;
      expect(inTile(id, '위기 협약'), findsOneWidget);
      expect(inTile(id, '위기 협약 <적묵 작전> 이벤트 개방 중'), findsOneWidget);
      expect(inTile(id, '신규 로테이션 실험 장소 개방 중'), findsOneWidget);
      // 2026-12-14 04:00 to 12-24 03:59:59 KST.
      expect(inTile(id, '종료까지 10일 0시간'), findsOneWidget);

      expect(inTile(season.id, '통합 전략'), findsOneWidget);
      expect(inTile(season.id, '예정'), findsOneWidget);
      expect(find.textContaining('시작까지'), findsOneWidget);
      // On the first screen, above the plan.
      expect(
        tester.getBottomLeft(tile(id)).dy,
        lessThan(tester.getTopLeft(find.text('육성 계획 요약')).dy),
      );
    });

    testWidgets('an event left to claim, then its page, at $size',
        (tester) async {
      final event = fixture.event('act19mini')!;
      final now = _time(event.endTime + 1);
      final router = await pump(tester, size: size, clock: () => now);
      expectNoErrors(tester);

      expect(inTile('act19mini', '경중집'), findsOneWidget);
      expect(inTile('act19mini', '보상 수령 가능'), findsOneWidget);
      expect(inTile('act19mini', '수령 마감까지 3일 0시간'), findsOneWidget);

      await tester.tap(tile('act19mini'));
      await tester.pumpAndSettle();
      expect(find.text('stub tool:events/act19mini'), findsOneWidget);
      expect(router.canPop(), isTrue);
    });
  }

  for (final size in [phoneSize, desktopSize]) {
    testWidgets('large text fits the tiles at $size', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final event = fixture.event('act19mini')!;
      await pump(
        tester,
        size: size,
        clock: () => _time(event.endTime + 1),
      );
      expect(tile('act19mini'), findsOneWidget);
      expectNoErrors(tester);
    });
  }

  testWidgets('dates are in the local time zone', (tester) async {
    await pump(tester, clock: () => _time(season.start));
    String two(int value) => value.toString().padLeft(2, '0');
    String text(int seconds) {
      final time = _time(seconds);
      return '${two(time.month)}-${two(time.day)} '
          '${two(time.hour)}:${two(time.minute)}';
    }

    expect(
      inTile(season.id, '${text(season.start)} – ${text(season.end)}'),
      findsOneWidget,
    );
  });

  testWidgets('a season opens its guide once the guide exists', (tester) async {
    await pump(tester, clock: () => _time(season.start));
    await tester.tap(tile(season.id));
    await tester.pumpAndSettle();
    expect(find.text('stub tool:rogue/rogue_6'), findsOneWidget);
  });

  testWidgets('without the pages the tiles are no links', (tester) async {
    await pump(
      tester,
      clock: () => _time(season.start),
      tools: [
        fakeTool(eventsTool.id, available: false),
        fakeTool(rogueTool.id, available: false),
      ],
    );
    expect(find.byKey(const Key('home-events-all')), findsNothing);
    for (final id in [season.id, 'act53side']) {
      await tester.tap(tile(id));
      await tester.pumpAndSettle();
      expect(find.textContaining('stub'), findsNothing);
    }
  });

  group('a contract', () {
    final tools = [fakeTool(eventsTool.id), fakeTool(crisisTool.id)];
    ContractSeason of(int start) => ContractSeason(
          id: 'crisis_v2_season_$start',
          kind: ContractSeriesKind.scored,
          number: 5,
          name: '적묵 작전',
          start: start,
          end: start + 1,
        );
    FakePackService packs(List<ContractSeason> seasons) => FakePackService()
      ..put(RegionCode.kr, eventsPack, fixture)
      ..put(RegionCode.kr, crisisHistoryPack,
          CrisisHistoryData(seasons: seasons));

    testWidgets('opens its season', (tester) async {
      await pump(
        tester,
        clock: () => _time(contract.start),
        tools: tools,
        packs: packs([of(1), of(contract.start)]),
      );
      await tester.tap(tile(contract.id));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'stub tool:crisis/history/crisis_v2_season_${contract.start}',
        ),
        findsOneWidget,
      );
    });

    testWidgets('opens the list when no season starts with it', (tester) async {
      await pump(
        tester,
        clock: () => _time(contract.start),
        tools: tools,
        packs: packs([of(1)]),
      );
      await tester.tap(tile(contract.id));
      await tester.pumpAndSettle();
      expect(find.text('stub tool:crisis/history'), findsOneWidget);
    });

    testWidgets('has no page without the tool', (tester) async {
      final asked = packs([of(contract.start)]);
      await pump(tester, clock: () => _time(contract.start), packs: asked);
      await tester.tap(tile(contract.id));
      await tester.pumpAndSettle();
      expect(find.textContaining('stub'), findsNothing);
      expect(asked.loads, isNot(contains('kr|crisis_history|')));
    });
  });

  testWidgets('Reclamation Algorithm opens the season of its banner',
      (tester) async {
    final window =
        fixture.modeWindows.singleWhere((w) => w.id == 'dis_perm_sandbox_2');
    await pump(
      tester,
      clock: () => _time(window.start),
      tools: [fakeTool(eventsTool.id), fakeTool(raTool.id)],
    );
    await tester.tap(tile(window.id));
    await tester.pumpAndSettle();
    expect(find.text('stub tool:ra/anchor'), findsOneWidget);
  });

  testWidgets('the header leads to the event list', (tester) async {
    await pump(tester, clock: () => _time(contract.start));
    await tester.tap(find.byKey(const Key('home-events-all')));
    await tester.pumpAndSettle();
    expect(find.text('stub tool:events'), findsOneWidget);
  });

  group('the next event of a region ahead', () {
    testWidgets('keeps its source name, the badge and a month only',
        (tester) async {
      await pump(tester, clock: () => _time(season.start));
      final estimate = fixture.upcomingEvent('act53side')!.estimatedStartTime!;
      final month = formatEventMonth(const NexusI18n(RegionCode.kr), estimate);

      expect(inTile('act53side', '直到大地变成一颗酸橙'), findsOneWidget);
      expect(inTile('act53side', '미실장 · CN'), findsOneWidget);
      expect(inTile('act53side', '$month 예상 (추정)'), findsOneWidget);
      expect(find.textContaining('시작까지'), findsNothing);
    });

    testWidgets('is hidden with the other unreleased content', (tester) async {
      await pump(
        tester,
        clock: () => _time(season.start),
        userData: const UserData(prefs: UserPrefs(includeUnreleased: false)),
      );
      expect(tile(season.id), findsOneWidget);
      expect(tile('act53side'), findsNothing);
    });
  });

  testWidgets('the strip moves on while the page stays open', (tester) async {
    var now = _time(season.start).subtract(const Duration(seconds: 20));
    await pump(tester, clock: () => now);
    expect(inTile(season.id, '예정'), findsOneWidget);

    // Sooner than the next minute: at the very second it opens.
    now = _time(season.start);
    await tester.pump(const Duration(seconds: 20));
    expect(inTile(season.id, '예정'), findsNothing);
    expect(
      find.descendant(
        of: tile(season.id),
        matching: find.textContaining('종료까지'),
      ),
      findsOneWidget,
    );
  });

  group('no strip and no error', () {
    void expectNoStrip(WidgetTester tester) {
      expectNoErrors(tester);
      expect(find.byKey(const Key('home-events')), findsNothing);
      expect(find.text('육성 계획 요약'), findsOneWidget);
    }

    testWidgets('when the pack is not available', (tester) async {
      await pump(
        tester,
        clock: () => _time(season.start),
        packs: FakePackService()
          ..fail(RegionCode.kr, 'events', PackUnavailableReason.network),
      );
      expectNoStrip(tester);
    });

    testWidgets('when nothing runs and nothing is announced', (tester) async {
      await pump(
        tester,
        clock: () => _time(season.start),
        data: EventsData(),
      );
      expectNoStrip(tester);
    });

    testWidgets('of the old region after a switch to one without the pack',
        (tester) async {
      await pump(tester, clock: () => _time(season.start));
      expect(tile(season.id), findsOneWidget);

      ProviderScope.containerOf(tester.element(tile(season.id)))
          .read(regionProvider.notifier)
          .state = RegionCode.jp;
      // Not for a frame while the other region loads, nor afterwards.
      await tester.pump();
      expect(tile(season.id), findsNothing);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-events')), findsNothing);
      expectNoErrors(tester);
    });
  });

  testWidgets('stays up while a sync loads the pack again', (tester) async {
    final gate = Completer<void>();
    var loads = 0;
    await pumpHomeArea(
      tester,
      size: desktopSize,
      overrides: [
        eventsClockProvider.overrideWithValue(() => _time(season.start)),
        eventsDataOfProvider.overrideWith((ref, _) async {
          ref.watch(dataRevisionProvider);
          if (loads++ > 0) {
            await gate.future;
          }
          return fixture;
        }),
      ],
    );
    expect(tile(season.id), findsOneWidget);
    await tester.tap(find.byKey(const Key('home-sync-button')));
    await tester.pump();
    await tester.pump();
    expect(loads, 2);
    expect(tile(season.id), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();
    expect(tile(season.id), findsOneWidget);
  });
}
