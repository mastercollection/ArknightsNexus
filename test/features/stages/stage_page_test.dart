import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/app/theme.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/building_formula.dart';
import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/level_ref.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/domain/packs/stories.dart';
import 'package:arknight_nexus/domain/region_reference.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/events/events_providers.dart';
import 'package:arknight_nexus/features/events/events_tool.dart';
import 'package:arknight_nexus/features/farm/farm_providers.dart';
import 'package:arknight_nexus/features/farm/farm_sources_sheet.dart';
import 'package:arknight_nexus/features/farm/farm_widgets.dart';
import 'package:arknight_nexus/features/modules/modules_data.dart';
import 'package:arknight_nexus/features/modules/modules_providers.dart';
import 'package:arknight_nexus/features/modules/modules_tool.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/features/sim/sim_tool.dart';
import 'package:arknight_nexus/features/stages/stage_detail_screen.dart';
import 'package:arknight_nexus/features/stages/stage_rewards_card.dart';
import 'package:arknight_nexus/features/stories/stories_providers.dart';
import 'package:arknight_nexus/features/stories/stories_tool.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/features/tools/tool_registry.dart';
import 'package:arknight_nexus/i18n/extra/stages.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/item_service.dart';
import 'package:arknight_nexus/services/normalizers/packs/events_pack.dart';
import 'package:arknight_nexus/services/operator_service.dart';
import 'package:arknight_nexus/services/plan_cost_service.dart';
import 'package:arknight_nexus/services/stage_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/fake_image_cache_service.dart';
import '../../support/fake_pack_service.dart';
import '../../support/noop_app_logger.dart';
import 'stage_lists_fixture.dart';
import 'stage_page_fakes.dart';

const _i18n = NexusI18n(RegionCode.kr);

const _sizes = {
  '390x844': Size(390, 844),
  '1440x900': Size(1440, 900),
};

/// The parts of the stage page that come from the stage table, the events
/// pack and the drop matrix, on stages whose level is not there.
void main() {
  final fixture = StageListsFixture.read();
  final farm = FarmData(
    table: fixture.table(),
    validUntil: StageListsFixture.now.add(const Duration(days: 1)),
  );

  for (final MapEntry(key: label, value: size) in _sizes.entries) {
    group(label, () {
      Future<GoRouter> pump(
        WidgetTester tester,
        String stageId, {
        FarmData? farm,
        PlanShortage shortage = const PlanShortage(),
        FakePackService? packs,
        List<NexusTool> tools = const [eventsTool],
        FakeImageCacheService? images,
        AppFailure levelFailure = const MissingLevelFailure('no level'),
        List<Override> overrides = const [],
        StageListsFixture? from,
      }) =>
          _pump(
            tester,
            size,
            from ?? fixture,
            stageId,
            tools: tools,
            images: images,
            levelFailure: levelFailure,
            fakes: [
              ...stagePageFakes(
                events: packs == null ? (from ?? fixture).events : null,
                packs: packs,
                farm: farm,
                shortage: shortage,
              ),
              ...overrides,
            ],
          );

      testWidgets('groups the rewards and measures the drops', (tester) async {
        final router = await pump(tester, 'main_01-07', farm: farm);
        await _show(tester, find.text(_i18n.t('stages.rewards')));

        for (final key in ['first', 'regular', 'extra']) {
          expect(find.text(_i18n.t('stages.rewards.$key')), findsOneWidget);
        }
        expect(find.text(_i18n.t('stages.rewards.special')), findsNothing);
        // 4,250,551 cubes in 3,413,318 clears of 6 sanity.
        expect(find.text('125%'), findsOneWidget);
        expect(find.text('개당 이성 4.82'), findsOneWidget);
        expect(find.text('표본 3,413,318'), findsOneWidget);
        expect(find.textContaining('1위 / '), findsAtLeastNWidgets(1));
        // The source is named wherever a rate shows, and whose ranking it is.
        expect(find.byType(FarmAttribution), findsOneWidget);
        expect(
          find.text(_i18n.t('stages.rewards.rankNote', {'count': 100})),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await _show(tester, find.text('원암 큐브'));
        await tester.tap(find.text('원암 큐브'));
        await tester.pumpAndSettle();
        expect(find.text('ITEM 30012'), findsOneWidget);
        router.pop();
        await tester.pumpAndSettle();

        // The rank opens every source of the material.
        await tester.tap(find.byType(RdChip).last);
        await tester.pumpAndSettle();
        expect(find.byType(FarmSourcesSheet), findsOneWidget);
      });

      testWidgets('without a rate the game\'s own word stands', (tester) async {
        await pump(tester, 'main_01-07');
        await _show(tester, find.text(_i18n.t('stages.rewards')));

        expect(find.text(_i18n.t('stages.occ.ALWAYS')), findsAtLeast(1));
        expect(find.text(_i18n.t('stages.occ.SOMETIMES')), findsAtLeast(1));
        expect(find.textContaining('%'), findsNothing);
        expect(find.byType(FarmAttribution), findsNothing);

        await pump(
          tester,
          'main_01-07',
          farm: FarmData(
            table: fixture.table(withMatrix: false),
            validUntil: farm.validUntil,
            matrixError: const NetworkFailure('down'),
          ),
        );
        expect(find.text(_i18n.t('stages.rewards.noRates')), findsOneWidget);
        expect(find.byType(FarmAttribution), findsNothing);
      });

      testWidgets('a material the plan lacks says how many', (tester) async {
        await pump(
          tester,
          'main_01-07',
          farm: farm,
          shortage: const PlanShortage(
            entries: {
              '30012': PlanShortageEntry(itemId: '30012', need: 60, owned: 18),
              '30011': PlanShortageEntry(itemId: '30011', need: 5, owned: 9),
            },
          ),
        );
        expect(
          find.text(_i18n.t('stages.rewards.short', {'count': 42})),
          findsOneWidget,
        );
        expect(find.textContaining('부족'), findsNWidgets(2));
        expect(find.text(_i18n.t('stages.rewards.shortNote')), findsOneWidget);
      });

      testWidgets('a permanent record says what is the event\'s',
          (tester) async {
        await pump(tester, 'act16d5_08', farm: farm);

        // Its sanity cost, in the header.
        expect(
          find.text(_i18n.t('farm.row.apEvent', {'ap': 15})),
          findsOneWidget,
        );
        expect(find.text(_i18n.t('stages.ap', {'ap': 15})), findsNothing);
        // The reward list, the rates of another stage, and the cost that
        // the sanity per item and the rank rest on.
        for (final key in ['recordLists', 'recordRates', 'recordCost']) {
          expect(
            find.textContaining(_i18n.t('stages.rewards.$key')),
            findsOneWidget,
          );
        }
        // The token is certain in the event; nothing says the record has it.
        expect(find.text(_i18n.t('stages.occ.ALWAYS')), findsNothing);
        expect(
          find.text(
            _i18n.t(
              'stages.rewards.eventWord',
              {'word': _i18n.t('stages.occ.ALWAYS')},
            ),
          ),
          findsOneWidget,
        );
        // 92 alloys in 228 clears, and the drops only the record lists.
        expect(find.text('40.4%'), findsOneWidget);
        expect(
          find.text(_i18n.t('stages.rewards.recordDrops')),
          findsOneWidget,
        );
        expect(find.byType(FarmAttribution), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      group('with what the record costs and gives', () {
        final records = StageListsFixture.records();
        final recordFarm = FarmData(
          table: records.table(),
          validUntil: farm.validUntil,
        );
        final notes = [
          for (final key in ['recordLists', 'recordCost'])
            _i18n.t('stages.rewards.$key'),
        ];

        testWidgets('lists those instead of the event\'s', (tester) async {
          await pump(tester, 'act9d0_01', from: records);

          // The event gave sugar and rock for certain, and its own token.
          expect(find.text('이름 없는 군번줄'), findsNothing);
          for (final name in [
            '폴리에스테르',
            '원암',
            '대체당',
            '에스테르 원료',
            '이철 조각',
            '디케톤',
            '파손된 장치',
            '순금',
            '기초작전기록',
          ]) {
            expect(find.text(name), findsAtLeast(1), reason: name);
          }
          expect(find.text(_i18n.t('stages.occ.ALMOST')), findsOneWidget);
          expect(find.text(_i18n.t('stages.occ.SOMETIMES')), findsNWidgets(7));
          expect(
            find.text(_i18n.t('stages.rewards.recordOwn')),
            findsOneWidget,
          );
          expect(find.textContaining('(이벤트'), findsNothing);
          for (final note in notes) {
            expect(find.textContaining(note), findsNothing);
          }
          // Its cost is the same in both: nothing to say.
          expect(
            find.text(_i18n.t('stages.ap', {'ap': 9})),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        });

        testWidgets('notes the event\'s cost only where a rate rests on it',
            (tester) async {
          // The matrix has clears of the record, whose cost is known.
          final note = _i18n.t('stages.rewards.recordCost');
          for (final (events, matcher) in [
            (records.events, findsNothing),
            (
              EventsData(
                events: records.events.events,
                retros: records.events.retros,
                recordRewards: records.events.recordRewards,
              ),
              findsOneWidget,
            ),
          ]) {
            await pump(
              tester,
              'act9d0_01',
              from: records,
              farm: FarmData(
                table: records.table(events: events),
                validUntil: farm.validUntil,
              ),
              packs: FakePackService()..put(RegionCode.kr, eventsPack, events),
            );
            expect(find.textContaining(note), matcher);
          }
        });

        testWidgets('measures the drops of the record', (tester) async {
          await pump(tester, 'act9d0_01', from: records, farm: recordFarm);

          expect(find.text('60.0%'), findsOneWidget);
          expect(
            find.textContaining(_i18n.t('stages.rewards.recordRates')),
            findsOneWidget,
          );
          for (final note in notes) {
            expect(find.textContaining(note), findsNothing);
          }
          // Every measured drop is on the list.
          expect(
            find.text(_i18n.t('stages.rewards.recordDrops')),
            findsNothing,
          );
          expect(tester.takeException(), isNull);
        });

        testWidgets('says what the record costs', (tester) async {
          await pump(tester, 'act25side_06', from: records);
          expect(
            find.text(_i18n.t('stages.apRecord', {'ap': 12})),
            findsOneWidget,
          );
          expect(find.text(_i18n.t('stages.ap', {'ap': 15})), findsNothing);
          // EXP and LMD go with the cost: the event's are not the record's,
          // and what the record gives is worked out from its cost.
          final gains = find.textContaining('용문폐');
          expect(find.text('명성 120 (★3 144) · 추정'), findsOneWidget);
          expect(find.text('용문폐 120 (★3 144) · 추정'), findsOneWidget);
          expect(
            find.byTooltip(_i18n.t('stages.gainEstimateNote')),
            findsNWidgets(2),
          );
          expect(find.textContaining('150'), findsNothing);

          // The same event, a stage that costs the same in both.
          await pump(tester, 'act25side_05', from: records);
          expect(find.textContaining('(기록 복원)'), findsNothing);
          expect(find.textContaining('(이벤트 기준)'), findsNothing);
          expect(find.textContaining('이성 '), findsOneWidget);
          expect(gains, findsOneWidget);
          expect(find.textContaining('추정'), findsNothing);

          // Free in the record.
          await pump(tester, 'a003_01', from: records);
          expect(
            find.text(_i18n.t('stages.apRecord', {'ap': 0})),
            findsOneWidget,
          );
          expect(gains, findsNothing);
          expect(tester.takeException(), isNull);
        });

        testWidgets('does so for a main story episode', (tester) async {
          await pump(tester, 'main_15-02', from: records);

          expect(find.text('\'용기\'의 배지'), findsNothing);
          expect(find.text('액화 고에너지 가스'), findsOneWidget);
          expect(
            find.text(_i18n.t('stages.rewards.recordOwn')),
            findsOneWidget,
          );
          for (final note in notes) {
            expect(find.textContaining(note), findsNothing);
          }
          expect(find.text(_i18n.t('stages.ap', {'ap': 21})), findsOneWidget);
          // It is no event stage for that.
          expect(find.text(_i18n.t('stages.event.permanent')), findsNothing);
          expect(tester.takeException(), isNull);

          // While the event ran it gave the token, and no gas.
          final running = DateTime.fromMillisecondsSinceEpoch(1759000000000);
          await pump(
            tester,
            'main_15-02',
            from: records,
            overrides: [eventsClockProvider.overrideWithValue(() => running)],
          );
          expect(find.text('\'용기\'의 배지'), findsOneWidget);
          expect(find.text('액화 고에너지 가스'), findsNothing);
          expect(
            find.text(_i18n.t('stages.rewards.recordOwn')),
            findsNothing,
          );
        });

        testWidgets('warns on a main story episode without the lists',
            (tester) async {
          final events = records.events;
          await pump(
            tester,
            'main_15-02',
            from: records,
            packs: FakePackService()
              ..put(
                RegionCode.kr,
                eventsPack,
                EventsData(events: events.events, retros: events.retros),
              ),
          );
          expect(find.text('\'용기\'의 배지'), findsOneWidget);
          expect(
            find.text(_i18n.t('stages.rewards.recordLists')),
            findsOneWidget,
          );
          expect(
            find.text(_i18n.t('farm.row.apEvent', {'ap': 21})),
            findsOneWidget,
          );
        });

        testWidgets('shows the event\'s while it runs', (tester) async {
          final running = DateTime.fromMillisecondsSinceEpoch(1631000000000);
          final events = records.events;
          // The record opened during the run.
          final packs = FakePackService()
            ..put(
              RegionCode.kr,
              eventsPack,
              EventsData(
                events: events.events,
                retros: {
                  for (final MapEntry(:key, :value) in events.retros.entries)
                    key: EventRetro(
                      retroId: value.retroId,
                      name: value.name,
                      startTime: 1630990800,
                    ),
                },
                recordCosts: events.recordCosts,
                recordRewards: events.recordRewards,
              ),
            );
          await pump(
            tester,
            'act9d0_01',
            from: records,
            packs: packs,
            overrides: [eventsClockProvider.overrideWithValue(() => running)],
          );
          expect(
            find.text(_i18n.t('stages.rewards.recordOwn')),
            findsNothing,
          );
          expect(
            find.text(_i18n.t('stages.rewards.recordLists')),
            findsOneWidget,
          );
          expect(find.text(_i18n.t('stages.occ.SOMETIMES')), findsNothing);
        });
      });

      testWidgets('without rates the record note is about the list only',
          (tester) async {
        await pump(tester, 'act16d5_08');
        expect(
          find.text(_i18n.t('stages.rewards.recordLists')),
          findsOneWidget,
        );
        expect(find.text(_i18n.t('stages.occ.ALWAYS')), findsNothing);
      });

      testWidgets('without the pack the measured copy tells the record',
          (tester) async {
        await pump(
          tester,
          'act16d5_08',
          farm: farm,
          packs: FakePackService(),
        );
        expect(
          find.textContaining(_i18n.t('stages.rewards.recordCost')),
          findsOneWidget,
        );
        expect(find.text(_i18n.t('stages.occ.ALWAYS')), findsNothing);
      });

      testWidgets('an event whose record is not open has no such note',
          (tester) async {
        await pump(tester, 'act43side_04', farm: farm);
        expect(find.text(_i18n.t('stages.ap', {'ap': 12})), findsOneWidget);
        expect(
          find.textContaining(_i18n.t('stages.rewards.recordLists')),
          findsNothing,
        );
        expect(find.text(_i18n.t('stages.occ.ALWAYS')), findsAtLeast(1));
      });

      testWidgets('an Annihilation operation shows its reward ladder',
          (tester) async {
        await pump(tester, 'camp_01');

        expect(find.text(_i18n.t('stages.annihilation.rewards')), findsOne);
        for (final kills in [100, 200, 250, 300, 325, 350, 375, 400]) {
          expect(
            find.text(_i18n.t('stages.annihilation.kills', {'count': kills})),
            findsOneWidget,
          );
        }
        // Its code is its region, which is not said twice.
        expect(find.text('우르수스'), findsOneWidget);
        expect(find.text(_i18n.t('stages.rewards')), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('without the pack only the ladder is missing',
          (tester) async {
        final packs = FakePackService();
        await pump(tester, 'camp_01', packs: packs);

        expect(find.text('체르노보그'), findsOneWidget);
        expect(find.text('camp_zone_3'), findsNothing);
        final retry = find.text(_i18n.t('kit.retry'));
        await _show(tester, retry);
        packs.put(RegionCode.kr, eventsPack, fixture.events);
        await tester.tap(retry);
        await tester.pumpAndSettle();
        expect(
          find.text(_i18n.t('stages.annihilation.kills', {'count': 400})),
          findsOneWidget,
        );
      });

      testWidgets('the zone of an event stage opens the event', (tester) async {
        await pump(tester, 'act16d5_08');

        expect(find.text(_i18n.t('stages.event.permanent')), findsOneWidget);
        await tester.tap(find.text('화중인 (재개방) · 그림 속으로'));
        await tester.pumpAndSettle();
        expect(find.text('EVENT act9sre'), findsOneWidget);

        // Plain text while the events tool is not there.
        await pump(tester, 'act16d5_08', tools: const []);
        await tester.tap(find.text('화중인 (재개방) · 그림 속으로'));
        await tester.pumpAndSettle();
        expect(find.text('EVENT act9sre'), findsNothing);
      });

      testWidgets('the simulator opens from a stage with a level, once there',
          (tester) async {
        final button = find.widgetWithText(RdButton, _i18n.t('sim.tool.title'));
        const levelFailure = NetworkFailure('down');
        await pump(
          tester,
          'main_01-07',
          tools: const [],
          levelFailure: levelFailure,
        );
        expect(button, findsNothing);

        final sim = NexusTool(
          id: simTool.id,
          slug: simTool.slug,
          group: simTool.group,
          icon: simTool.icon,
          routes: simTool.routes,
          available: true,
        );
        // The page has just said that this one has no map.
        await pump(tester, 'main_01-07', tools: [sim]);
        expect(find.text(_i18n.t('stages.noLevel')), findsOneWidget);
        expect(button, findsNothing);

        await pump(
          tester,
          'main_01-07',
          tools: [sim],
          levelFailure: levelFailure,
        );
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.text('SIM main_01-07'), findsOneWidget);
      });

      testWidgets('leads to the modules whose missions are cleared in it',
          (tester) async {
        final button =
            find.widgetWithText(RdButton, _i18n.t('modules.tool.title'));
        final modules = ModulesData.of(
          RegionSnapshot(
            schemaVersionValue: RegionSnapshot.schemaVersion,
            region: RegionCode.kr,
            sourceRevision: '',
            sourceVersion: const DataVersion(versionControl: '1'),
            fetchedAt: DateTime.utc(2026),
            operators: const [
              OperatorDetail(
                id: 'char_x',
                name: 'X',
                codename: 'X',
                rarity: 6,
                profession: 'SNIPER',
                branch: '',
                quote: '',
                archetypeDescription: '',
                thumbnailHue: 0,
                modules: [
                  OperatorModule(
                    uniEquipId: 'uniequip_002_x',
                    uniEquipName: 'X',
                    uniEquipIcon: '',
                    typeIcon: 'arc-x',
                    unlockEvolvePhase: 'PHASE_2',
                    charId: 'char_x',
                    unlockLevel: 60,
                    isSpecialEquip: false,
                    missions: [
                      OperatorModuleMission(
                        id: 'm1',
                        description: '',
                        template: 'EquipmentSquadPro',
                        params: ['3', 'main_01-07'],
                        jumpStageId: 'main_01-07',
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        );
        Future<void> open(String stageId, List<NexusTool> tools) => pump(
              tester,
              stageId,
              tools: tools,
              overrides: [
                modulesDataOfProvider.overrideWith((ref, _) => modules),
              ],
            );
        await open('main_01-07', const []);
        expect(button, findsNothing);
        await open('act16d5_08', const [modulesTool]);
        expect(button, findsNothing);
        await open('main_01-07', const [modulesTool]);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.text('MODULES main_01-07'), findsOneWidget);
      });

      testWidgets('leads to the first episode told at it', (tester) async {
        final button = find.byKey(const Key('stage-story'));
        const set = StorySet(
          id: 'main_1',
          kind: StoryKind.main,
          episodes: [
            StoryEpisode(
              script: 'obt/main/level_main_01-07_beg',
              stageId: 'main_01-07',
            ),
            StoryEpisode(
              script: 'obt/main/level_main_01-07_end',
              stageId: 'main_01-07',
            ),
          ],
        );
        Future<void> open(String stageId, List<NexusTool> tools) => pump(
              tester,
              stageId,
              tools: tools,
              overrides: [
                storiesDataOfProvider
                    .overrideWith((ref, _) async => StoriesData(sets: [set])),
              ],
            );
        await open('main_01-07', const []);
        expect(button, findsNothing);
        await open('act16d5_08', const [storiesTool]);
        expect(button, findsNothing);
        await open('main_01-07', const [storiesTool]);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.text('STORY main_1 level_main_01-07_beg'), findsOneWidget);
      });

      testWidgets('asks for the map picture of the normal stage',
          (tester) async {
        final images = FakeImageCacheService();
        await pump(tester, 'lt_05_01_ex', images: images);
        expect(images.requestedIds, contains('lt_05_01'));
        expect(images.requestedIds, isNot(contains('lt_05_01_ex')));
        // A floor costs no sanity: nothing says "0".
        expect(find.textContaining('이성'), findsNothing);
        // Missing: no gap, no button.
        expect(find.byIcon(Icons.zoom_in), findsNothing);
      });
    });
  }

  testWidgets('a reward the region does not name says what it is',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: stagePageFakes(),
        child: const MaterialApp(
          home: Scaffold(
            body: StageRewardsCard(
              i18n: _i18n,
              stage: StageSummary(
                stageId: 'act12side_01',
                code: 'DH-1',
                name: '',
                zoneId: 'act12side_zone1',
                stageType: 'ACTIVITY',
                difficulty: 'NORMAL',
                diffGroup: 'NONE',
                apCost: 9,
                rewards: [
                  StageReward(
                    type: 'CHARM',
                    id: 'charm_coin_1',
                    dropType: 'NORMAL',
                    occPercent: 'SOMETIMES',
                  ),
                ],
              ),
              items: {},
              operatorNames: {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('스티커'), findsOneWidget);
    expect(find.textContaining('charm_coin'), findsNothing);
    expect(find.byIcon(Icons.sell_outlined), findsOneWidget);
  });

  test('the strings of the stage pages exist in every locale', () {
    const keys = [
      'stages.category.annihilation',
      'stages.category.supplies',
      'stages.category.chips',
      'stages.category.security',
      'stages.category.other',
      'stages.zone.tutorial',
      'stages.zone.closedTower',
      'stages.zone.namesFailed',
      'stages.event.info',
      'stages.event.permanent',
      'stages.event.permanentNote',
      'stages.event.open',
      'stages.searchCount',
      'stages.rewards.first',
      'stages.rewards.regular',
      'stages.rewards.special',
      'stages.rewards.extra',
      'stages.rewards.recordDrops',
      'stages.rewards.rank',
      'stages.rewards.rankNote',
      'stages.rewards.rankLabel',
      'stages.rewards.short',
      'stages.rewards.shortNote',
      'stages.rewards.fewSamples',
      'stages.rewards.recordLists',
      'stages.rewards.recordRates',
      'stages.rewards.recordCost',
      'stages.rewards.recordOwn',
      'stages.apRecord',
      'stages.gainEstimate',
      'stages.gainEstimateNote',
      'stages.rewards.eventWord',
      'stages.rewards.noRates',
      'stages.annihilation.rewards',
      'stages.annihilation.rewardsNote',
      'stages.annihilation.kills',
      'stages.preview.open',
      'stages.preview.title',
      'stages.preview.none',
      'stages.difficulty.story',
      'stages.ahead.note',
      'stages.ahead.noteUndated',
      'stages.ahead.page',
      'stages.ahead.rewards',
      'stages.ahead.failed',
      'stages.notCounted',
      'stages.notCounted.more',
      'stages.notCounted.note',
      'stages.notCounted.lanes',
    ];
    for (final region in RegionCode.values) {
      for (final key in keys) {
        expect(
          stagesExtraMessages[region.value]!.keys,
          contains(key),
          reason: '$key in ${region.value}',
        );
      }
    }
  });
}

/// Scrolls the page until [target] is on screen.
Future<void> _show(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

Future<GoRouter> _pump(
  WidgetTester tester,
  Size size,
  StageListsFixture fixture,
  String stageId, {
  required List<NexusTool> tools,
  required List<Override> fakes,
  required AppFailure levelFailure,
  FakeImageCacheService? images,
}) async {
  // As wide as the window and long enough for the whole page, so that every
  // card is built; the header keeps its size.
  tester.view.physicalSize = Size(size.width, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  Widget page(String text) => Scaffold(body: Text(text));
  final router = GoRouter(
    initialLocation: '/stages/${Uri.encodeComponent(stageId)}',
    routes: [
      GoRoute(
        path: '/stages/:stageId',
        builder: (context, state) =>
            StageDetailScreen(stageId: state.pathParameters['stageId']!),
      ),
      GoRoute(
        path: '/items/:id',
        builder: (_, state) => page('ITEM ${state.pathParameters['id']}'),
      ),
      GoRoute(
        path: '/tools/events/:id',
        builder: (_, state) => page('EVENT ${state.pathParameters['id']}'),
      ),
      GoRoute(
        path: '/tools/modules',
        builder: (_, state) =>
            page('MODULES ${state.uri.queryParameters['stage']}'),
      ),
      GoRoute(
        path: '/tools/stories/:set/:episode',
        builder: (_, state) => page(
          'STORY ${state.pathParameters['set']} '
          '${state.pathParameters['episode']}',
        ),
      ),
      GoRoute(
        path: '/tools/sim/:id',
        builder: (_, state) => page('SIM ${state.pathParameters['id']}'),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        stageServiceProvider.overrideWithValue(
          _Stages(fixture.stages, levelFailure),
        ),
        operatorServiceProvider.overrideWithValue(const _NoOperators()),
        itemServiceProvider.overrideWithValue(_Items(fixture.items)),
        imageCacheServiceProvider
            .overrideWithValue(images ?? FakeImageCacheService()),
        appLoggerProvider.overrideWithValue(NoopAppLogger()),
        regionReferenceOfProvider
            .overrideWith((ref, _) => const RegionReference()),
        nexusToolsProvider.overrideWithValue(tools),
        ...fakes,
      ],
      child: MaterialApp.router(
        theme: NexusTheme.dark(),
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

/// The stage list; the level file of every stage fails with [levelFailure].
class _Stages implements StageService {
  const _Stages(this.stages, this.levelFailure);

  final List<StageSummary> stages;
  final AppFailure levelFailure;

  @override
  Future<List<StageSummary>> listStages(RegionCode region) async => stages;

  @override
  Future<StageDetail> stageDetail(RegionCode region, String stageId) async =>
      throw levelFailure;

  @override
  Future<Map<String, String>> termNames(RegionCode region) async => const {};

  @override
  Future<StageDetail> levelDetail(RegionCode region, LevelRef ref) =>
      throw UnimplementedError();
}

class _Items implements ItemService {
  const _Items(this.items);

  final List<ItemEntry> items;

  @override
  Future<List<ItemEntry>> listItems(ItemQuery query) async => items;

  @override
  Future<BuildingFormulaBundle> listBuildingFormulas(RegionCode region) async =>
      const BuildingFormulaBundle();
}

class _NoOperators implements OperatorService {
  const _NoOperators();

  @override
  Future<List<OperatorSummary>> listOperators(OperatorQuery query) async =>
      const [];

  @override
  Future<OperatorDetail?> getOperatorDetail(
    RegionCode region,
    String operatorId,
  ) async =>
      null;
}
