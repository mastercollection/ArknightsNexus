import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/domain/packs/preview.dart';
import 'package:arknight_nexus/domain/penguin_matrix.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/events/events_providers.dart';
import 'package:arknight_nexus/features/events/events_tool.dart';
import 'package:arknight_nexus/features/farm/farm_export_sheet.dart';
import 'package:arknight_nexus/features/farm/farm_filter_panel.dart';
import 'package:arknight_nexus/features/farm/farm_providers.dart';
import 'package:arknight_nexus/features/farm/farm_sources_sheet.dart';
import 'package:arknight_nexus/features/farm/farm_tool.dart';
import 'package:arknight_nexus/features/plan/plan_shortage.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/repositories/memory_region_cache_repository.dart';
import 'package:arknight_nexus/services/farming_service.dart';
import 'package:arknight_nexus/services/normalizers/packs/events_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/preview_pack.dart';
import 'package:arknight_nexus/services/plan_cost_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_image_export_service.dart';
import '../../support/fake_pack_service.dart';
import '../../support/fake_penguin_stats_service.dart';
import '../../support/tool_test_support.dart';
import 'farm_test_support.dart';

const _phone = Size(390, 844);
const _desktop = Size(1440, 900);

/// The plan lacks 28 Orirock Clusters and 5,000 EXP.
const _shortage = PlanShortage(
  entries: {
    '30013': PlanShortageEntry(itemId: '30013', need: 40, owned: 12),
    '30012': PlanShortageEntry(itemId: '30012', need: 5, owned: 9),
  },
  exp: PlanExpRecords(need: 9000, ownedExp: 4000),
);

void main() {
  late MemoryRegionCacheRepository cache;
  late FakeFarmingService farming;
  late FakePackService packs;

  setUp(() async {
    cache = MemoryRegionCacheRepository();
    await cache.writeSnapshot(loadFarmSnapshot());
    farming = FakeFarmingService({PenguinServer.kr: loadFarmMatrix()})
      ..closedMatrices[PenguinServer.cn] = farmAheadMatrix();
    packs = FakePackService()..put(RegionCode.kr, eventsPack, farmEvents());
  });

  Future<void> open(
    WidgetTester tester, {
    Size size = _desktop,
    String? location,
    PlanShortage shortage = const PlanShortage(),
    bool includeUnreleased = true,
    List<NexusTool> otherTools = const [eventsTool],
    RegionCode? locale,
    FakeImageExportService? export,
  }) =>
      pumpTool(
        tester,
        tool: farmTool,
        otherTools: otherTools,
        location: location ?? farmEventsPath,
        size: size,
        overrides: [
          regionCacheRepositoryProvider.overrideWithValue(cache),
          farmingServiceProvider.overrideWithValue(farming),
          packServiceProvider.overrideWithValue(packs),
          farmClockProvider.overrideWithValue(() => farmFixtureNow),
          eventsClockProvider.overrideWithValue(() => farmFixtureNow),
          planShortageOfProvider.overrideWith((ref, _) async => shortage),
          if (!includeUnreleased)
            includeUnreleasedProvider.overrideWithValue(false),
          if (locale != null) i18nProvider.overrideWithValue(NexusI18n(locale)),
          if (export != null)
            imageExportServiceProvider.overrideWithValue(export),
        ],
      );

  Finder eventCard(String id) => find.byKey(ValueKey('farm-event-$id'));

  Finder inEvent(String id, Finder matching) =>
      find.descendant(of: eventCard(id), matching: matching);

  Future<void> reveal(WidgetTester tester, Finder target) async {
    await tester.scrollUntilVisible(
      target,
      200,
      scrollable: find.descendant(
        of: find.byKey(const Key('farm-events-list')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final size in [_phone, _desktop]) {
    group('at ${size.width.toInt()}x${size.height.toInt()}', () {
      testWidgets('lists running, announced and upcoming events',
          (tester) async {
        await open(tester, size: size);

        // The running event, with its end and the CN rates of its stage.
        expect(find.text('진행 중'), findsOneWidget);
        expect(inEvent('act12d0', find.text('RI-6')), findsOneWidget);
        expect(inEvent('act12d0', find.text('원암 큐브 번들')), findsOneWidget);
        expect(inEvent('act12d0', find.text('이성 15 · 보통 확률')), findsOneWidget);
        expect(inEvent('act12d0', find.text('CN 통계 · 추정')), findsOneWidget);
        expect(
          inEvent('act12d0', find.textContaining('종료까지 5일')),
          findsOneWidget,
        );
        // Both sources are named, and that the figures are estimates.
        expect(
          find.textContaining('Penguin Statistics (penguin-stats.io)'),
          findsNWidgets(2),
        );
        expect(find.textContaining('추정치입니다'), findsWidgets);
        expect(farming.closedRequests, [(PenguinServer.cn, false)]);

        await reveal(tester, find.text('예정'));
        await reveal(tester, eventCard('act4mainss'));
        expect(
          inEvent('act4mainss', find.textContaining('시작까지 3일')),
          findsOneWidget,
        );

        await reveal(tester, find.text('출시 예정 (추정)'));
        await reveal(tester, eventCard('act44sre'));
        // The official name of the source region, a month and no day.
        expect(inEvent('act44sre', find.text('墟·复刻')), findsOneWidget);
        expect(inEvent('act44sre', find.text('첫 개방: 폐허')), findsOneWidget);
        expect(inEvent('act44sre', find.text('미실장 · CN')), findsOneWidget);
        expect(
          inEvent('act44sre', find.text('2027년 1월 예상 (추정)')),
          findsOneWidget,
        );
        expect(
          inEvent('act44sre', find.text('상시 최고 효율 RI-6보다 이성 31% 절약')),
          findsOneWidget,
        );
        // Not a stage of this region yet: no link.
        expect(
          find.byKey(const ValueKey('farm-event-stage-act44side_06')),
          findsNothing,
        );

        await reveal(tester, eventCard('act55side'));
        expect(
          inEvent('act55side', find.textContaining('상시 최고')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      });

      for (final shown in [true, false]) {
        testWidgets('a stage of a region ahead leads to its page: $shown',
            (tester) async {
          packs.put(
            RegionCode.kr,
            previewPack,
            const PreviewData(
              bySource: {
                'cn': PreviewContent(
                  stages: [
                    StageSummary(
                      stageId: 'act55side_09',
                      code: 'TL-9',
                      name: '',
                      zoneId: 'act55side_zone1',
                      stageType: 'ACTIVITY',
                      difficulty: 'NORMAL',
                      diffGroup: 'NONE',
                      apCost: 21,
                      levelId: 'activities/act55side/level_act55side_09',
                    ),
                  ],
                ),
              },
            ),
            shard: PreviewShard.stages,
          );
          final link =
              find.byKey(const ValueKey('farm-event-stage-act55side_09'));
          await open(tester, size: size, includeUnreleased: shown);
          if (shown) {
            await reveal(tester, eventCard('act55side'));
            expect(link, findsOneWidget);
          } else {
            expect(link, findsNothing);
          }
          expect(
            packs.loads.where((load) => load.contains(PreviewShard.stages)),
            shown ? hasLength(1) : isEmpty,
          );
        });
      }

      testWidgets('the switch leads from one view to the other',
          (tester) async {
        await open(tester, size: size, location: '/tools/farm');

        // Nothing of the events is downloaded before they are asked for.
        expect(farming.closedRequests, isEmpty);
        expect(find.byKey(const Key('farm-list')), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('farm-view-events')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('farm-events-list')), findsOneWidget);
        expect(find.byType(FarmFilterPanel), findsNothing);
        expect(find.byKey(const Key('farm-filters')), findsNothing);
        expect(find.byKey(const Key('farm-export')), findsNothing);
        expect(farming.closedRequests, hasLength(1));

        await tester.tap(find.byKey(const ValueKey('farm-view-materials')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('farm-list')), findsOneWidget);
        expect(find.byKey(const Key('farm-export')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('marks what the plan lacks and lists only that',
          (tester) async {
        await open(
          tester,
          size: size,
          location: '/tools/farm',
          shortage: _shortage,
        );
        expect(find.textContaining('재료 15종'), findsOneWidget);

        await tester.tap(find.byKey(const Key('farm-needed-only')));
        await tester.pumpAndSettle();

        // The cluster, and both battle records for the EXP.
        expect(find.textContaining('재료 3종'), findsOneWidget);
        expect(find.text('경험치 5,000 부족'), findsWidgets);
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('farm-card-30013')),
          200,
          scrollable: find.descendant(
            of: find.byKey(const Key('farm-list')),
            matching: find.byType(Scrollable),
          ),
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('farm-card-30013')),
            matching: find.text('28개 부족'),
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('farm-card-30012')),
          findsNothing,
          reason: 'the plan needs five and nine are owned',
        );

        // The switch holds for the events too.
        await tester.tap(find.byKey(const ValueKey('farm-view-events')));
        await tester.pumpAndSettle();
        expect(inEvent('act12d0', find.text('28개 부족')), findsOneWidget);
        expect(eventCard('act4mainss'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('saves the filtered table as a picture', (tester) async {
        final export = FakeImageExportService();
        await open(
          tester,
          size: size,
          location: '/tools/farm',
          shortage: _shortage,
          export: export,
        );
        await tester.tap(find.byKey(const Key('farm-needed-only')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('farm-export')));
        await tester.pumpAndSettle();

        final picture = find.byType(FarmTablePicture);
        Finder inPicture(Finder matching) =>
            find.descendant(of: picture, matching: matching);
        expect(tester.widget<FarmTablePicture>(picture).materials.length, 3);
        expect(inPicture(find.text('파밍 · KR')), findsOneWidget);
        expect(
          inPicture(
            find.text('재료 3종 · 부족한 재료만 · 100회 이상 · 정렬: 이성 효율순'),
          ),
          findsOneWidget,
        );
        expect(inPicture(find.text('28개 부족')), findsOneWidget);
        expect(inPicture(find.text('RI-6')), findsOneWidget);
        // The source of the numbers is part of the picture.
        expect(
          inPicture(find.textContaining('Penguin Statistics')),
          findsOneWidget,
        );
        expect(inPicture(find.textContaining('추정치')), findsOneWidget);

        await tester.tap(find.byKey(const Key('farm-export-save')));
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 500)),
        );
        await tester.pumpAndSettle();
        expect(export.saved.single.fileName, 'farming-kr-20261225.png');
        expect(export.saved.single.bytes.take(4), [0x89, 0x50, 0x4e, 0x47]);
        expect(find.text('이미지를 저장했습니다.'), findsOneWidget);
        expect(find.byType(FarmExportSheet), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(seconds: 10));
        await tester.pumpAndSettle();
      });
    });
  }

  testWidgets('an event opens its page in the event guide', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('farm-event-open-act12d0')));
    await pumpToolFrames(tester);
    expect(toolTopLocation(tester), eventPath('act12d0'));
  });

  testWidgets('without the event guide an event has no link', (tester) async {
    await open(tester, otherTools: const []);
    expect(eventCard('act12d0'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('farm-event-open-act12d0')),
      findsNothing,
    );
  });

  testWidgets('a drop opens the sources, its stage code the stage',
      (tester) async {
    await open(tester, shortage: _shortage);
    await tester.tap(inEvent('act12d0', find.text('원암 큐브 번들')));
    await tester.pumpAndSettle();
    final sheet = find.byType(FarmSourcesSheet);
    expect(sheet, findsOneWidget);
    // What the plan needs of it comes along.
    expect(find.descendant(of: sheet, matching: find.text('40')), findsWidgets);
    toolRouter(tester).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('farm-event-stage-act12d0_06')));
    await pumpToolFrames(tester);
    expect(toolTopLocation(tester), contains('act12d0_06'));
  });

  testWidgets('hides upcoming events with the other unreleased content',
      (tester) async {
    await open(tester, includeUnreleased: false);
    expect(eventCard('act12d0'), findsOneWidget);
    expect(eventCard('act44sre'), findsNothing);
    expect(find.text('출시 예정 (추정)'), findsNothing);
  });

  testWidgets('without the CN rates the game\'s words are left',
      (tester) async {
    farming.closedMatrices.clear();
    await open(tester);

    expect(find.byKey(const Key('farm-ahead-error')), findsOneWidget);
    expect(inEvent('act12d0', find.text('이성 15 · 보통 확률')), findsOneWidget);
    expect(inEvent('act12d0', find.text('드랍 통계 없음')), findsOneWidget);
    expect(inEvent('act12d0', find.textContaining('%')), findsNothing);
    expect(find.text('CN 통계 · 추정'), findsNothing);

    // A retry brings them.
    farming.closedMatrices[PenguinServer.cn] = farmAheadMatrix();
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('farm-ahead-error')), findsNothing);
    expect(inEvent('act12d0', find.text('CN 통계 · 추정')), findsOneWidget);
  });

  testWidgets('a missing events pack is a failure with a retry',
      (tester) async {
    packs.fail(
      RegionCode.kr,
      eventsPack.id,
      PackUnavailableReason.notPublished,
    );
    await open(tester);
    expect(find.byType(ToolFailureView), findsOneWidget);
    expect(find.byKey(const Key('farm-events-list')), findsNothing);

    // The materials do without it.
    await tester.tap(find.byKey(const ValueKey('farm-view-materials')));
    await tester.pumpAndSettle();
    expect(find.textContaining('재료 15종'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('says so when no event is worth farming', (tester) async {
    packs.put(
      RegionCode.kr,
      eventsPack,
      farmEvents(own: false, upcoming: false),
    );
    await open(tester);
    expect(find.text('표시할 이벤트가 없습니다'), findsOneWidget);
    expect(find.textContaining('T3 이상 재료를 드랍하는'), findsOneWidget);
  });

  testWidgets('the search finds events, stages and materials', (tester) async {
    await open(tester);

    Future<void> search(String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.pumpAndSettle();
    }

    await search('폐허');
    expect(eventCard('act44sre'), findsOneWidget);
    expect(eventCard('act12d0'), findsNothing);
    await search('tl-9');
    expect(eventCard('act55side'), findsOneWidget);
    expect(eventCard('act44sre'), findsNothing);
    await search('원암 큐브 번들');
    expect(eventCard('act12d0'), findsOneWidget);
    expect(eventCard('act44sre'), findsOneWidget);
    expect(eventCard('act55side'), findsNothing);
    await search('없는 이름');
    expect(find.byKey(const Key('farm-events-empty')), findsOneWidget);
    await tester.tap(find.text('초기화'));
    await tester.pumpAndSettle();
    expect(eventCard('act12d0'), findsOneWidget);
  });

  testWidgets('refresh downloads both matrices', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('farm-refresh')));
    await tester.pumpAndSettle();
    expect(farming.requests, contains((PenguinServer.kr, true)));
    expect(farming.closedRequests, contains((PenguinServer.cn, true)));
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  });

  testWidgets('a failed download does not hide what the other brought',
      (tester) async {
    Future<void> refresh() async {
      await tester.tap(find.byKey(const Key('farm-refresh')));
      await tester.pumpAndSettle();
    }

    Future<void> clearMessage() async {
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
    }

    await open(tester);
    expect(inEvent('act12d0', find.text('CN 통계 · 추정')), findsOneWidget);

    // The CN download fails; the user's server now has counts of its own.
    final ahead = farming.closedMatrices.remove(PenguinServer.cn)!;
    farming.matrices[PenguinServer.kr] =
        farmMatrixWithEvent(times: 200, quantity: 150);
    await refresh();
    expect(find.textContaining('CN: 인터넷에 연결되어 있지 않습니다.'), findsOneWidget);
    expect(inEvent('act12d0', find.textContaining('표본 200')), findsOneWidget);
    expect(inEvent('act12d0', find.text('CN 통계 · 추정')), findsNothing);
    await clearMessage();

    // And the other way round.
    farming.closedMatrices[PenguinServer.cn] = PenguinMatrix(
      server: ahead.server,
      fetchedAt: ahead.fetchedAt,
      rows: [
        for (final row in ahead.rows)
          if (row.stageId == 'act55side_09')
            PenguinMatrixEntry(
              stageId: row.stageId,
              itemId: row.itemId,
              times: 777,
              quantity: 555,
              dropRate: 555 / 777,
            )
          else
            row,
      ],
    );
    farming.matrices.remove(PenguinServer.kr);
    await refresh();
    expect(find.textContaining('KR: 인터넷에 연결되어 있지 않습니다.'), findsOneWidget);
    await reveal(tester, eventCard('act55side'));
    expect(
      inEvent('act55side', find.textContaining('표본 777')),
      findsOneWidget,
    );
    await clearMessage();
  });

  testWidgets('a running event is compared with what stays, not with itself',
      (tester) async {
    farming.matrices[PenguinServer.kr] =
        farmMatrixWithEvent(times: 1000, quantity: 1500);
    await open(tester);

    // 10 sanity here, 27.6 on the copy of RI-6 that stays.
    expect(
      inEvent('act12d0', find.text('상시 최고 효율 RI-6보다 이성 64% 절약')),
      findsOneWidget,
    );
    expect(find.text('상시 스테이지 중 최고 효율'), findsNothing);
  });

  testWidgets('an Adverse stage is named as one in the comparison',
      (tester) async {
    final matrix = loadFarmMatrix();
    farming.matrices[PenguinServer.kr] = PenguinMatrix(
      server: matrix.server,
      fetchedAt: matrix.fetchedAt,
      rows: [
        for (final row in matrix.rows)
          if (row.stageId != 'act12d0_06_perm') row,
      ],
    );
    await open(tester);
    expect(
      inEvent('act12d0', find.textContaining('상시 최고 효율 10-6 고난보다')),
      findsOneWidget,
    );
  });

  testWidgets('a long list of drops is folded', (tester) async {
    final ids = ['main_17-10', 'main_06-05', 'main_10-05', 'main_01-07'];
    packs.put(
      RegionCode.kr,
      eventsPack,
      EventsData(
        events: [
          EventEntry(
            id: 'long',
            name: 'long',
            kind: EventKind.mainStory,
            type: 'TYPE_MAINSS',
            startTime: farmFixtureNow.millisecondsSinceEpoch ~/ 1000 - 10,
            endTime: farmFixtureNow.millisecondsSinceEpoch ~/ 1000 + 90000,
            zones: [
              EventZone(
                zoneId: 'z',
                stages: [
                  for (final id in ids) EventStage(stageId: id, code: id),
                ],
              ),
            ],
            drops: [
              EventDrop(itemId: '30013', stageIds: ids),
              EventDrop(itemId: '30012', stageIds: ids),
            ],
          ),
        ],
      ),
    );
    await open(tester);
    expect(find.text('2개 더 보기'), findsOneWidget);
    expect(inEvent('long', find.text('main_01-07')), findsNothing);
    await reveal(tester, find.text('2개 더 보기'));
    await tester.tap(find.text('2개 더 보기'));
    await tester.pumpAndSettle();
    expect(inEvent('long', find.text('main_01-07')), findsNWidgets(2));
    // An episode stays: its stage can be the best permanent one itself.
    expect(inEvent('long', find.text('상시 스테이지 중 최고 효율')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no switch for needed materials without a shortage',
      (tester) async {
    await open(tester, location: '/tools/farm');
    expect(find.byKey(const Key('farm-needed-only')), findsNothing);
    expect(find.textContaining('부족'), findsNothing);
  });

  testWidgets('record costs of the pack reach the table', (tester) async {
    packs.put(
      RegionCode.kr,
      eventsPack,
      farmEvents(recordCosts: const {'a003_f03': 15}),
    );
    await open(tester, location: farmItemPath('30012'));
    final container = ProviderScope.containerOf(
      tester.element(find.byKey(const Key('farm-list'))),
    );
    container
        .read(farmFiltersProvider.notifier)
        .update((filters) => filters.copyWith(minSamples: 0));
    await tester.pumpAndSettle();

    final copy = find.byKey(const ValueKey('farm-stage-a003_f03_perm'));
    expect(
      find.descendant(of: copy, matching: find.textContaining('이성 15')),
      findsOneWidget,
    );
    expect(find.textContaining('이벤트 기준'), findsNothing);
    // The pack arrives after the table and does not download again.
    expect(farming.requests, everyElement((PenguinServer.kr, false)));
  });

  testWidgets('the picture button waits for the statistics', (tester) async {
    farming.error = const NetworkFailure('offline');
    await open(tester, location: '/tools/farm');
    expect(
      tester
          .widget<RdIconButton>(find.byKey(const Key('farm-export')))
          .onPressed,
      isNull,
    );
  });

  testWidgets('a picture that cannot be written says so', (tester) async {
    await open(
      tester,
      location: '/tools/farm',
      export: FakeImageExportService(error: StateError('disk full')),
    );
    await tester.tap(find.byKey(const Key('farm-export')));
    await tester.pumpAndSettle();
    // Everything the page lists, weekly stage and recipe rows included.
    expect(
      tester
          .widget<FarmTablePicture>(find.byType(FarmTablePicture))
          .materials
          .length,
      15,
    );
    await tester.tap(find.byKey(const Key('farm-export-save')));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pumpAndSettle();
    expect(find.text('이미지를 저장하지 못했습니다.'), findsOneWidget);
    expect(find.byType(FarmExportSheet), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  });

  testWidgets('help explains the comparison and what counts as short',
      (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('farm-help')));
    await tester.pumpAndSettle();
    expect(find.textContaining('이 앱이 정한 규칙'), findsOneWidget);
    expect(find.textContaining('표본이 100회 이상'), findsOneWidget);
    expect(find.text('계획에 부족한 재료'), findsOneWidget);
    expect(find.textContaining('{samples}'), findsNothing);
  });

  for (final locale in RegionCode.values) {
    testWidgets('fits a phone in ${locale.value}', (tester) async {
      await open(tester, size: _phone, locale: locale, shortage: _shortage);
      expect(find.textContaining('farm.'), findsNothing);
      await reveal(tester, eventCard('act44sre'));
      expect(find.textContaining('farm.'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('farm-view-materials')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('farm-export')));
      await tester.pumpAndSettle();
      expect(find.byType(FarmTablePicture), findsOneWidget);
      expect(find.textContaining('farm.'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
