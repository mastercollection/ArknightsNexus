import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/app/theme.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/building_formula.dart';
import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/domain/packs/preview.dart';
import 'package:arknight_nexus/domain/region_reference.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/enemies/enemies_tool.dart';
import 'package:arknight_nexus/features/events/events_tool.dart';
import 'package:arknight_nexus/features/farm/farm_providers.dart';
import 'package:arknight_nexus/features/farm/farm_widgets.dart';
import 'package:arknight_nexus/features/modules/modules_tool.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/features/sim/sim_tool.dart';
import 'package:arknight_nexus/features/stages/stage_detail_screen.dart';
import 'package:arknight_nexus/features/stages/stage_format.dart';
import 'package:arknight_nexus/features/stages/stage_player.dart';
import 'package:arknight_nexus/features/stages/stages_screen.dart';
import 'package:arknight_nexus/features/stories/stories_tool.dart';
import 'package:arknight_nexus/features/tools/tool_registry.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/raw_models/enemy_database.dart';
import 'package:arknight_nexus/raw_models/enemy_handbook.dart';
import 'package:arknight_nexus/repositories/memory_region_cache_repository.dart';
import 'package:arknight_nexus/services/item_service.dart';
import 'package:arknight_nexus/services/normalizers/packs/events_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/preview_pack.dart';
import 'package:arknight_nexus/services/normalizers/stage_normalizer.dart';
import 'package:arknight_nexus/services/operator_service.dart';
import 'package:arknight_nexus/services/plan_cost_service.dart';
import 'package:arknight_nexus/services/stage_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/fake_http_client.dart';
import '../../support/fake_image_cache_service.dart';
import '../../support/fake_pack_service.dart';
import '../../support/noop_app_logger.dart';
import '../../support/text_fit.dart';
import 'stage_lists_fixture.dart';
import 'stage_page_fakes.dart';
import 'stages_ahead_fixture.dart';

const _i18n = NexusI18n(RegionCode.kr);

const _sizes = {
  '390x844': Size(390, 844),
  '1440x900': Size(1440, 900),
};

const _stageId = 'act56side_01';
const _levelId = 'Activities/act56side/level_act56side_01';

/// In the level, and in the preview pack only.
const _rioter = 'enemy_1027_mob';

/// In the level only.
const _hound = 'enemy_1002_nsabr';

final _comingTitle = _i18n.t('events.upcoming.title');
final _badge = _i18n.t('rd.operators.unreleased', {'source': 'CN'});

/// Whether unreleased content shows, for a test that switches it.
final _unreleased = StateProvider<bool>((ref) => true);

void main() {
  final own = StageListsFixture.read();
  final fixture = StagesAheadFixture.read();
  final events = EventsData(
    events: own.events.events,
    zoneNames: own.events.zoneNames,
    annihilations: own.events.annihilations,
    retros: own.events.retros,
    upcoming: fixture.upcoming,
  );
  // What the list opens with.
  final firstCode = stageZones(own.stages, const StageZoneNames(_i18n))
      .first
      .stages
      .first
      .code;
  late List<EnemyEntry> enemies;
  late String level;

  late FakePackService packs;
  late FakeHttpClient http;
  late CachedStageService service;

  setUpAll(() {
    Map<String, Object?> table(String name) => jsonDecode(
          File('test/support/fixtures/stage/$name').readAsStringSync(),
        ) as Map<String, Object?>;
    level = File('test/support/fixtures/stage/level_main_01-07.json')
        .readAsStringSync();
    enemies = const StageNormalizer().enemies(
      RawEnemyDatabase.fromJson(table('enemy_database.json')),
      RawEnemyHandbookTable.fromJson(table('enemy_handbook_table.json')),
    );
  });

  setUp(() async {
    packs = FakePackService()
      ..put(RegionCode.kr, eventsPack, events)
      ..put(
        RegionCode.kr,
        previewPack,
        fixture.data,
        shard: PreviewShard.stages,
      )
      ..put(
        RegionCode.kr,
        previewPack,
        PreviewData(
          bySource: {'cn': PreviewContent(items: fixture.items)},
        ),
        shard: PreviewShard.items,
      )
      ..put(
        RegionCode.kr,
        previewPack,
        PreviewData(
          bySource: {
            'cn': PreviewContent(
              enemies: [
                for (final enemy in enemies)
                  if (enemy.enemyId == _rioter) enemy,
              ],
            ),
          },
        ),
        shard: PreviewShard.enemies,
      );
    final cache = MemoryRegionCacheRepository();
    await cache.writeSnapshot(
      RegionSnapshot(
        schemaVersionValue: RegionSnapshot.schemaVersion,
        region: RegionCode.kr,
        sourceRevision: 'etag',
        sourceVersion: const DataVersion(versionControl: '1.0.0'),
        fetchedAt: DateTime.utc(2026, 11, 3),
        stages: own.stages,
        enemies: [
          for (final enemy in enemies)
            if (enemy.enemyId != _rioter && enemy.enemyId != _hound) enemy,
        ],
      ),
    );
    http = FakeHttpClient()
      ..registerText(RegionCode.cn.descriptor.levelUri(_levelId), level);
    service = CachedStageService(cache, http, packs: packs);
  });

  for (final MapEntry(key: label, value: size) in _sizes.entries) {
    final compact = size.width < 600;

    group('the list, $label:', () {
      Future<ProviderContainer> pump(
        WidgetTester tester, {
        bool unreleased = true,
      }) =>
          _pump(
            tester,
            size,
            location: '/stages',
            service: service,
            packs: packs,
            unreleased: unreleased,
            items: own.items,
          );

      testWidgets('stages to come are the last group, by event',
          (tester) async {
        await pump(tester);

        // Not among the region's own, nor in their number.
        expect(
          find.text(_i18n.t('stages.count', {'count': own.stages.length})),
          findsOneWidget,
        );
        expect(
          tester.widgetList<RdChip>(find.byType(RdChip)).last.label,
          anyOf(_comingTitle, _i18n.t('stages.event.info')),
        );
        await tester.tap(find.text(_comingTitle));
        await tester.pumpAndSettle();

        // The first one to come, its month and where it is from.
        expect(find.text('奇象巡展'), findsAtLeast(1));
        expect(find.text('2027년 1월 예상 (추정)'), findsAtLeast(1));
        expect(find.text(_badge), findsAtLeast(1));
        expect(
          find.text(_i18n.t('stages.ahead.note', {'source': 'CN'})),
          findsOneWidget,
        );
        expect(find.text('EE-01'), findsOneWidget);
        // Counted by group only.
        expect(
          find.text(_i18n.t('stages.count', {'count': own.stages.length})),
          findsOneWidget,
        );
        if (!compact) {
          expect(find.text('섬멸 작전'), findsNWidgets(2));
          expect(
            find.text(_i18n.t('events.upcoming.noEstimate')),
            findsNWidgets(2),
          );
        }
        expect(tester.takeException(), isNull);

        await tester.tap(find.text(_i18n.t('stages.event.info')));
        await tester.pumpAndSettle();
        expect(find.text('EVENT act1arkhub'), findsOneWidget);
      });

      testWidgets('stages without an estimate speak of no date',
          (tester) async {
        await pump(tester);
        await tester.tap(find.text(_comingTitle));
        await tester.pumpAndSettle();
        await _pickGroup(tester, '보안 파견', compact: compact);

        expect(find.text('LT-1'), findsAtLeast(1));
        expect(
          find.text(_i18n.t('events.upcoming.noEstimate')),
          findsAtLeast(1),
        );
        expect(
          find.text(_i18n.t('stages.ahead.noteUndated', {'source': 'CN'})),
          findsOneWidget,
        );
        expect(
          find.text(_i18n.t('stages.ahead.note', {'source': 'CN'})),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('a story stage is an entry that opens nothing',
          (tester) async {
        // Built on another isolate, which never answers inside the fake
        // clock of a widget test.
        await tester.runAsync(
          () => service.stageDetail(RegionCode.kr, _stageId),
        );
        await pump(tester);
        await tester.tap(find.text(_comingTitle));
        await tester.pumpAndSettle();
        await _pickGroup(tester, '星星不愿入睡', compact: compact);

        expect(find.text('美梦时间'), findsOneWidget);
        expect(find.text('嬉闹惊梦'), findsOneWidget);
        await tester.tap(find.text('DS-ST-1'));
        await tester.pumpAndSettle();
        expect(find.textContaining('STAGE'), findsNothing);
        expect(find.text('DS-ST-1'), findsOneWidget);
        expect(
          find.bySemanticsLabel(
            'DS-ST-1 童话伊始 · ${_i18n.t('stages.story')}',
          ),
          findsOneWidget,
        );

        await tester.tap(find.text('DS-1'));
        await tester.pumpAndSettle();
        expect(find.text('DS-1'), findsOneWidget);
        expect(find.byType(StageDetailScreen), findsOneWidget);
      });

      testWidgets('a search has them after the region\'s own', (tester) async {
        await pump(tester);

        await tester.enterText(find.byType(TextField), 'lt-1');
        await tester.pumpAndSettle();
        // One floor and its Emergency Supply, here and there.
        final ownCount =
            own.stages.where((stage) => stage.code == 'LT-1').length;
        expect(find.text('LT-1'), findsNWidgets(ownCount + 2));
        expect(find.text(_badge), findsNWidgets(2));
        final codes = tester.widgetList<Text>(find.text('LT-1')).toList();
        final positions = [
          for (final code in codes) tester.getTopLeft(find.byWidget(code)).dy,
        ];
        expect(
          tester.getTopLeft(find.text(_badge).first).dy,
          greaterThan(positions[ownCount - 1]),
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('a search says in full that the month is an estimate',
          (tester) async {
        await pump(tester);

        await tester.enterText(find.byType(TextField), '小仙女');
        await tester.pumpAndSettle();
        final estimate = find.text('2027년 5월 예상 (추정)');
        expect(estimate, findsAtLeast(1));
        for (final text in tester.widgetList<Text>(estimate)) {
          expect(text.overflow, isNot(TextOverflow.ellipsis));
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('nothing of them shows while they are left out',
          (tester) async {
        final container = await pump(tester, unreleased: false);

        expect(find.text(_comingTitle), findsNothing);
        await tester.enterText(find.byType(TextField), '小仙女');
        await tester.pumpAndSettle();
        expect(find.text(_i18n.t('stages.empty')), findsOneWidget);
        expect(packs.loads, isNot(contains('kr|preview|stages')));

        // Switched off while they show: back to a category.
        container.read(_unreleased.notifier).state = true;
        await tester.enterText(find.byType(TextField), '');
        await tester.pumpAndSettle();
        await tester.tap(find.text(_comingTitle));
        await tester.pumpAndSettle();
        expect(find.text('EE-01'), findsOneWidget);
        container.read(_unreleased.notifier).state = false;
        await tester.pumpAndSettle();
        expect(find.text('EE-01'), findsNothing);
        expect(find.text(firstCode), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a pack that fails says so and is tried again',
          (tester) async {
        packs.fail(RegionCode.kr, 'preview', PackUnavailableReason.network);
        await pump(tester);

        // The region's own stages are there all the same.
        expect(find.text(firstCode), findsOneWidget);
        await tester.tap(find.text(_comingTitle));
        await tester.pumpAndSettle();
        expect(find.text(_i18n.t('stages.ahead.failed')), findsOneWidget);
        expect(tester.takeException(), isNull);

        final loads = packs.loads.length;
        await tester.tap(find.text(_i18n.t('kit.retry')));
        await tester.pumpAndSettle();
        expect(packs.loads.length, greaterThan(loads));
      });

      testWidgets('without the pack there is no such group', (tester) async {
        packs = FakePackService()..put(RegionCode.kr, eventsPack, events);
        await pump(tester);

        expect(find.text(_comingTitle), findsNothing);
        expect(find.text(firstCode), findsOneWidget);
      });
    });

    group('the page, $label:', () {
      /// The level is built on another isolate, which never answers inside
      /// the fake clock of a widget test.
      Future<void> warmUp(WidgetTester tester) =>
          tester.runAsync(() => service.stageDetail(RegionCode.kr, _stageId));

      Future<ProviderContainer> pump(
        WidgetTester tester, {
        String stageId = _stageId,
        bool unreleased = true,
      }) =>
          _pump(
            tester,
            // Long enough for every card to be built.
            Size(size.width, 5000),
            location: StagesScreen.detailPath(stageId),
            service: service,
            packs: packs,
            unreleased: unreleased,
            items: own.items,
            farm: FarmData(
              table: own.table(),
              validUntil: StageListsFixture.now.add(const Duration(days: 1)),
            ),
          );

      testWidgets('shows the stage as the region ahead has it', (tester) async {
        await warmUp(tester);
        await pump(tester);

        expect(find.text('DS-1'), findsOneWidget);
        expect(find.text('小仙女'), findsOneWidget);
        expect(find.text('星星不愿入睡 · 美梦时间'), findsOneWidget);
        expect(find.text('2027년 5월 예상 (추정)'), findsOneWidget);
        expect(
          find.text(_i18n.t('stages.ahead.page', {'source': 'CN'})),
          findsOneWidget,
        );
        expect(find.byType(StagePlayer), findsOneWidget);

        // Its enemies: those the region lacks have the badge as well.
        final rioter = enemies.firstWhere((e) => e.enemyId == _rioter);
        expect(find.text(rioter.name), findsAtLeast(1));
        expect(find.text(_badge), findsNWidgets(2));

        // The rewards by name, those of the region ahead too, without a
        // measured rate.
        expect(find.text('小仙女的赠礼'), findsNWidgets(2));
        expect(find.text(_i18n.t('stages.occ.OFTEN')), findsAtLeast(1));
        expect(find.textContaining('%'), findsNothing);
        expect(find.byType(FarmAttribution), findsNothing);
        expect(
          find.text(_i18n.t('stages.ahead.rewards', {'source': 'CN'})),
          findsOneWidget,
        );

        // No tool that plans with the region's own stages.
        for (final tool in [simTool, modulesTool, storiesTool]) {
          expect(find.text(_i18n.t(tool.titleKey)), findsNothing);
        }
        expect(find.textContaining('부족'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('leads to its event', (tester) async {
        await warmUp(tester);
        await pump(tester);
        await tester.tap(find.text('星星不愿入睡 · 美梦时间'));
        await tester.pumpAndSettle();
        expect(find.text('EVENT act56side'), findsOneWidget);
      });

      testWidgets('an enemy of the region ahead opens its page',
          (tester) async {
        await warmUp(tester);
        await pump(tester);
        final rioter = enemies.firstWhere((e) => e.enemyId == _rioter);
        await tester.tap(find.text(rioter.name).first);
        await tester.pumpAndSettle();
        if (compact) {
          await tester.tap(find.text(_i18n.t('stages.codex')).first);
          await tester.pumpAndSettle();
        }
        expect(find.text('ENEMY $_rioter'), findsOneWidget);
      });

      testWidgets('a missing picture keeps its place', (tester) async {
        await warmUp(tester);
        await pump(tester);

        final place = find.text(_i18n.t('stages.preview.none'));
        expect(place, findsOneWidget);
        final box = tester.getSize(
          find.ancestor(of: place, matching: find.byType(AspectRatio)).first,
        );
        expect(box.width / box.height, closeTo(512 / 286, 0.01));
        expectTextsWhole(
          tester,
          find.ancestor(of: place, matching: find.byType(AspectRatio)).first,
        );
      });

      testWidgets('its variants are the region ahead\'s', (tester) async {
        await pump(tester, stageId: 'act56side_ex01');
        // No level file: the texts and the way to the variant stay.
        expect(find.text(_i18n.t('stages.noLevel')), findsOneWidget);
        final variants = find.byType(RdSegmented<String>);
        expect(variants, findsOneWidget);
        await tester.tap(
          find.descendant(
            of: variants,
            matching: find.text(_i18n.t('stages.difficulty.challenge')),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<StageDetailScreen>(find.byType(StageDetailScreen))
              .stageId,
          'act56side_ex01#f#',
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('an Annihilation operation to come has no ladder',
          (tester) async {
        await pump(tester, stageId: 'camp_r_33');
        expect(find.text('섬멸 작전'), findsOneWidget);
        expect(
          find.text(_i18n.t('stages.annihilation.rewards')),
          findsNothing,
        );
        expect(
          find.text(_i18n.t('events.upcoming.noEstimate')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('is not there while unreleased content is left out',
          (tester) async {
        await warmUp(tester);
        packs.loads.clear();
        final container = await pump(tester, unreleased: false);
        expect(find.text(_i18n.t('stages.missing')), findsOneWidget);
        expect(find.text('DS-1'), findsNothing);
        expect(packs.loads.where((load) => load.contains('preview')), isEmpty);

        // The preference counts at once, both ways.
        container.read(_unreleased.notifier).state = true;
        await tester.pumpAndSettle();
        expect(find.text('DS-1'), findsOneWidget);
        expect(find.byType(StagePlayer), findsOneWidget);
        container.read(_unreleased.notifier).state = false;
        await tester.pumpAndSettle();
        expect(find.text('DS-1'), findsNothing);
        expect(find.text(_i18n.t('stages.missing')), findsOneWidget);
      });

      testWidgets('a pack that fails is not "no such stage"', (tester) async {
        packs.fail(RegionCode.kr, 'preview', PackUnavailableReason.network);
        await pump(tester);
        expect(find.text(_i18n.t('stages.missing')), findsNothing);
        expect(find.text(_i18n.t('stages.loadFailed')), findsOneWidget);

        final loads = packs.loads.length;
        await tester.tap(find.text(_i18n.t('kit.retry')));
        await tester.pumpAndSettle();
        expect(packs.loads.length, greaterThan(loads));
      });

      testWidgets('a stage nobody has is missing', (tester) async {
        await pump(tester, stageId: 'no_such_stage');
        expect(find.text(_i18n.t('stages.missing')), findsOneWidget);
      });
    });
  }
}

/// Picks the group [name] in the sidebar, or in the phone's menu.
Future<void> _pickGroup(
  WidgetTester tester,
  String name, {
  required bool compact,
}) async {
  if (compact) {
    await tester.tap(find.byType(RdSelect<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(name).last);
  } else {
    // A mode is a category of the region's own too, above the groups.
    await tester.tap(find.text(name).last);
  }
  await tester.pumpAndSettle();
}

Future<ProviderContainer> _pump(
  WidgetTester tester,
  Size size, {
  required String location,
  required StageService service,
  required FakePackService packs,
  required bool unreleased,
  required List<ItemEntry> items,
  FarmData? farm,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  Widget page(String text) => Scaffold(body: Text(text));
  final router = GoRouter(
    initialLocation: location,
    routes: [
      GoRoute(
        path: '/stages',
        builder: (_, __) => const Scaffold(body: StagesScreen()),
      ),
      GoRoute(
        path: '/stages/:stageId',
        builder: (_, state) =>
            StageDetailScreen(stageId: state.pathParameters['stageId']!),
      ),
      GoRoute(
        path: '/tools/events/:id',
        builder: (_, state) => page('EVENT ${state.pathParameters['id']}'),
      ),
      GoRoute(
        path: '/tools/enemies/:id',
        builder: (_, state) => page('ENEMY ${state.pathParameters['id']}'),
      ),
    ],
  );
  addTearDown(router.dispose);
  final container = ProviderContainer(
    overrides: [
      stageServiceProvider.overrideWithValue(service),
      operatorServiceProvider.overrideWithValue(const _NoOperators()),
      itemServiceProvider.overrideWithValue(_Items(items)),
      imageCacheServiceProvider.overrideWithValue(FakeImageCacheService()),
      appLoggerProvider.overrideWithValue(NoopAppLogger()),
      regionReferenceOfProvider
          .overrideWith((ref, _) => const RegionReference()),
      nexusToolsProvider.overrideWithValue(
        const [eventsTool, enemiesTool, simTool, modulesTool, storiesTool],
      ),
      includeUnreleasedProvider.overrideWith((ref) => ref.watch(_unreleased)),
      _unreleased.overrideWith((ref) => unreleased),
      ...stagePageFakes(
        packs: packs,
        farm: farm,
        // The plan lacks what DS-1 drops: its page must not say so.
        shortage: const PlanShortage(
          entries: {
            '30011': PlanShortageEntry(itemId: '30011', need: 5, owned: 0),
          },
        ),
      ),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: NexusTheme.dark(),
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

class _Items implements ItemService {
  const _Items(this.items);

  final List<ItemEntry> items;

  @override
  Future<List<ItemEntry>> listItems(ItemQuery query) async => items;

  @override
  Future<BuildingFormulaBundle> listBuildingFormulas(RegionCode region) =>
      throw UnimplementedError();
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
