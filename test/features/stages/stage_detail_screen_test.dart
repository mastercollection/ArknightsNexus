import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/app/theme.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/core/http/http_client.dart';
import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/building_formula.dart';
import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/region_reference.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/features/stages/stage_detail_screen.dart';
import 'package:arknight_nexus/features/stages/stage_format.dart';
import 'package:arknight_nexus/features/stages/stage_player.dart';
import 'package:arknight_nexus/features/stages/stages_screen.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/raw_models/enemy_database.dart';
import 'package:arknight_nexus/raw_models/enemy_handbook.dart';
import 'package:arknight_nexus/raw_models/stage_table.dart';
import 'package:arknight_nexus/raw_models/zone_table.dart';
import 'package:arknight_nexus/repositories/memory_region_cache_repository.dart';
import 'package:arknight_nexus/services/item_service.dart';
import 'package:arknight_nexus/services/normalizers/stage_normalizer.dart';
import 'package:arknight_nexus/services/operator_service.dart';
import 'package:arknight_nexus/services/stage_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/fake_http_client.dart';
import '../../support/fake_image_cache_service.dart';
import '../../support/noop_app_logger.dart';
import '../../support/text_fit.dart';
import 'stage_page_fakes.dart';

const _i18n = NexusI18n(RegionCode.kr);
const _stageId = 'main_01-07';
const _challengeId = 'main_01-07#f#';
const _levelId = 'Obt/Main/level_main_01-07';

const _phone = Size(390, 844);
const _desktop = Size(1440, 900);
const _sizes = {'390x844': _phone, '1440x900': _desktop};

void main() {
  late RegionSnapshot snapshot;
  late String levelText;
  late MemoryRegionCacheRepository cache;
  late FakeHttpClient http;
  late CachedStageService service;

  final levelUri = RegionCode.kr.descriptor.levelUri(_levelId);

  setUpAll(() async {
    snapshot = await _snapshot();
    levelText = await _fixtureText('level_main_01-07.json');
  });

  setUp(() async {
    cache = MemoryRegionCacheRepository();
    http = FakeHttpClient();
    service = CachedStageService(cache, http);
    await cache.writeSnapshot(snapshot);
  });

  /// The level is built on another isolate, which never answers inside the
  /// fake clock of a widget test: load it first, so the page gets the
  /// service's cached entry.
  Future<StageDetail> warmUp(WidgetTester tester, String stageId) async {
    http.registerText(levelUri, levelText);
    final detail = await tester.runAsync(
      () => service.stageDetail(RegionCode.kr, stageId),
    );
    return detail!;
  }

  for (final MapEntry(key: label, value: size) in _sizes.entries) {
    final compact = size == _phone;

    group(label, () {
      testWidgets('shows the stage, its numbers, map, enemies and rewards',
          (tester) async {
        final detail = await warmUp(tester, _stageId);
        await _pumpStage(tester, service, size: size);

        final stage = snapshot.stages.firstWhere((s) => s.stageId == _stageId);
        expect(find.text('1-7'), findsOneWidget);
        expect(find.text('The Tyrant'), findsOneWidget);
        expect(find.text(stage.zoneName!), findsOneWidget);
        expect(find.text(_i18n.t('stages.ap', {'ap': 6})), findsOneWidget);
        expect(
          find.text(_i18n.t('stages.recommended', {'level': 'LV.10'})),
          findsOneWidget,
        );

        final total = detail.enemies.fold(0, (sum, e) => sum + e.count);
        expect(_infoValues(tester), {
          _i18n.t('stages.characterLimit'): '8',
          _i18n.t('stages.lifePoint'): '10',
          _i18n.t('stages.enemyTotal'): '$total',
          _i18n.t('stages.initialCost'): '10',
          _i18n.t('stages.maxCost'): '99',
          _i18n.t('stages.costRecovery'):
              _i18n.t('stages.perSecond', {'value': '1'}),
          _i18n.t('stages.lastSpawn'): formatStageTime(detail.lastSpawnTime),
        });
        expect(
          find.text(plainStageText(stage.description!)),
          findsOneWidget,
        );
        // What a clear gives: the table's number and the three-star one.
        expect(
          find.text(_i18n.t('stages.exp', {'exp': '60', 'full': '72'})),
          findsOneWidget,
        );
        expect(
          find.text(_i18n.t('stages.lmd', {'lmd': '60', 'full': '72'})),
          findsOneWidget,
        );
        // The normal stage has no rule. The fixture level sets the HP of
        // one slug itself: that row says so, and what the asterisk means.
        expect(find.text(_i18n.t('stages.rules')), findsNothing);
        expect(find.text(_i18n.t('stages.statsChanged')), findsOneWidget);
        expect(find.text('*'), findsOneWidget);
        expect(find.text(_i18n.t('stages.changed.stage')), findsOneWidget);
        expect(find.text(_i18n.t('stages.changed.rule')), findsNothing);
        expect(find.byIcon(Icons.arrow_drop_up), findsNothing);

        // The map card with its playback controls.
        expect(find.text(_i18n.t('stages.map')), findsOneWidget);
        final player = tester.widget<StagePlayer>(find.byType(StagePlayer));
        expect(identical(player.detail, detail), isTrue);
        expect(player.code, '1-7');
        expect(_mapPainter(tester).detail, same(detail));
        expect(find.byTooltip(_i18n.t('stages.play')), findsOneWidget);
        for (final speed in ['1×', '2×', '4×']) {
          expect(find.text(speed), findsOneWidget);
        }
        expect(find.text(_i18n.t('stages.nextSpawns')), findsOneWidget);

        // One row per enemy, most numerous first.
        final enemies = [...detail.enemies]
          ..sort((a, b) => b.count.compareTo(a.count));
        expect(enemies, hasLength(6));
        expect(
          find.text(
            _i18n.t('stages.enemiesSummary', {
              'kinds': enemies.length,
              'count': total,
            }),
          ),
          findsOneWidget,
        );
        expect(
          compact
              ? _enemyCards(tester, {for (final e in enemies) e.name})
              : _enemyTableRows(tester, {for (final e in enemies) e.name}),
          [for (final enemy in enemies) (enemy.name, enemy.count)],
        );

        // Rewards name what the services know and link to it.
        expect(find.text(_i18n.t('stages.rewards')), findsOneWidget);
        expect(find.text('Orirock Cube'), findsOneWidget);
        expect(find.text('Orchid'), findsOneWidget);
        expect(find.text('30011'), findsOneWidget);
      });

      testWidgets('rewards open the item and the operator', (tester) async {
        await warmUp(tester, _stageId);
        await _pumpStage(tester, service, size: size);

        await tester.ensureVisible(find.text('Orirock Cube'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Orirock Cube'));
        await tester.pumpAndSettle();
        expect(find.text('ITEM 30012'), findsOneWidget);

        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Orchid'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Orchid'));
        await tester.pumpAndSettle();
        expect(find.text('OPERATOR char_278_orchid'), findsOneWidget);
      });

      testWidgets('says so when the stage has no level file', (tester) async {
        // Nothing registered: the level request answers 404.
        await _pumpStage(tester, service, size: size);

        expect(find.text('1-7'), findsOneWidget);
        expect(find.text('The Tyrant'), findsOneWidget);
        expect(find.text(_i18n.t('stages.noLevel')), findsOneWidget);
        expect(find.byType(StagePlayer), findsNothing);
        expect(find.text(_i18n.t('stages.enemies')), findsNothing);
        expect(_infoValues(tester), isEmpty);
        expect(find.text(_i18n.t('stages.rewards')), findsOneWidget);
        expect(http.requestedUris, [levelUri]);
      });

      testWidgets('offers a retry when the level cannot be downloaded',
          (tester) async {
        final failing = _FailingHttpClient();
        await _pumpStage(
          tester,
          CachedStageService(cache, failing),
          size: size,
        );

        expect(find.text(_i18n.t('stages.levelFailed')), findsOneWidget);
        expect(
          find.text(_i18n.t('kit.error.server', {'status': 500})),
          findsOneWidget,
        );
        expect(find.textContaining('level server down'), findsNothing);
        expect(find.byType(StagePlayer), findsNothing);
        expect(failing.requests, 1);

        await tester.tap(find.text(_i18n.t('stages.retry')));
        await tester.pumpAndSettle();
        expect(failing.requests, 2);
        expect(find.text(_i18n.t('stages.levelFailed')), findsOneWidget);
      });

      testWidgets('shows the failure when the stages cannot be read',
          (tester) async {
        await _pumpStage(
          tester,
          CachedStageService(_BrokenCache(), http),
          size: size,
        );

        expect(find.text(_i18n.t('stages.loadFailed')), findsOneWidget);
        expect(find.textContaining('cache is broken'), findsOneWidget);
        // The header falls back to the section title.
        expect(find.text(_i18n.t('stages.title')), findsOneWidget);
        expect(find.byType(StagePlayer), findsNothing);
      });

      testWidgets('an unknown stage offers the way back to the list',
          (tester) async {
        final router = await _pumpStage(
          tester,
          service,
          size: size,
          stageId: 'no_such_stage',
        );

        expect(find.text(_i18n.t('stages.missing')), findsOneWidget);
        await tester.tap(find.text(_i18n.t('stages.backToList')));
        await tester.pumpAndSettle();
        expect(_location(router), '/stages');
      });

      testWidgets('back goes to the stage list when nothing can pop',
          (tester) async {
        await warmUp(tester, _stageId);
        final router = await _pumpStage(tester, service, size: size);

        await tester.tap(find.byTooltip(_i18n.t('stages.backToList')));
        await tester.pumpAndSettle();

        expect(_location(router), '/stages');
        expect(find.text('LIST'), findsOneWidget);
      });

      testWidgets('back pops to the page the stage was opened from',
          (tester) async {
        await warmUp(tester, _stageId);
        final router = await _pumpStage(
          tester,
          service,
          size: size,
          from: '/items/30012',
        );
        expect(find.byType(StageDetailScreen), findsOneWidget);

        await tester.tap(find.byTooltip(_i18n.t('stages.backToList')));
        await tester.pumpAndSettle();

        expect(_location(router), '/items/30012');
        expect(find.text('ITEM 30012'), findsOneWidget);
      });

      testWidgets('picking a variant replaces the route', (tester) async {
        await warmUp(tester, _stageId);
        await warmUp(tester, _challengeId);
        final router = await _pumpStage(
          tester,
          service,
          size: size,
          from: '/stages',
        );
        expect(_stackDepth(router), 2);
        final variants = find.byType(RdSegmented<String>);
        expect(_texts(tester, variants), [
          _i18n.t('stages.difficulty.normal'),
          _i18n.t('stages.difficulty.challenge'),
        ]);

        await tester.tap(
          find.descendant(
            of: variants,
            matching: find.text(_i18n.t('stages.difficulty.challenge')),
          ),
        );
        await tester.pumpAndSettle();

        expect(_location(router), StagesScreen.detailPath(_challengeId));
        expect(_stackDepth(router), 2);
        final screen = tester.widget<StageDetailScreen>(
          find.byType(StageDetailScreen),
        );
        expect(screen.stageId, _challengeId);
        // The challenge stage has no recommended level, and its own text.
        expect(find.textContaining('LV.10'), findsNothing);
        // Its level is the normal stage's, played by its own rules.
        expect(
          _infoValues(tester)[_i18n.t('stages.lifePoint')],
          '1',
        );
        expect(find.text(_i18n.t('stages.rules')), findsOneWidget);
        expect(
          find.textContaining('Deployment Points recover at half'),
          findsOneWidget,
        );
        expect(find.byType(StagePlayer), findsOneWidget);

        // The variant took the stage's place: back is the list.
        await tester.tap(find.byTooltip(_i18n.t('stages.backToList')));
        await tester.pumpAndSettle();
        expect(_location(router), '/stages');
        expect(find.text('LIST'), findsOneWidget);
      });

      testWidgets('an enemy the game does not count is marked and left out',
          (tester) async {
        final level = jsonDecode(levelText) as Map<String, Object?>;
        final ref = (level['enemyDbRefs']! as List).first as Map;
        ref['overwrittenData'] = {
          'notCountInTotal': {'m_defined': true, 'm_value': true},
        };
        http.registerText(levelUri, jsonEncode(level));
        final detail = (await tester.runAsync(
          () => service.stageDetail(RegionCode.kr, _stageId),
        ))!;
        await _pumpStage(tester, service, size: size);

        final uncounted = detail.enemies.singleWhere((e) => e.notCounted);
        final all = detail.enemies.fold(0, (sum, e) => sum + e.count);
        final counted = all - uncounted.count;
        expect(uncounted.count, greaterThan(0));
        expect(_infoValues(tester)[_i18n.t('stages.enemyTotal')], '$counted');
        expect(
          find.text(
            _i18n.t('stages.notCounted.more', {'count': uncounted.count}),
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            _i18n.t('stages.enemiesSummary', {
              'kinds': detail.enemies.length,
              'count': counted,
            }),
          ),
          findsOneWidget,
        );
        // It stays on the list, with its own number.
        expect(
          compact
              ? _enemyCards(tester, {for (final e in detail.enemies) e.name})
              : _enemyTableRows(
                  tester,
                  {for (final e in detail.enemies) e.name},
                ),
          contains((uncounted.name, uncounted.count)),
        );
        final pill = find.text(_i18n.t('stages.notCounted'));
        expect(pill, findsOneWidget);
        final note = find.text(
          _i18n.t('stages.notCounted.note', {'count': uncounted.count}),
        );
        expect(note, findsOneWidget);
        expectTextsWhole(
          tester,
          find.ancestor(of: pill, matching: find.byType(RdPill)),
        );
        // The routes above the map show all that come, and say so.
        final everyRoute = find.ancestor(
          of: find.text(_i18n.t('stages.lane.all')),
          matching: find.byType(RdChip),
        );
        expect(
          find.descendant(of: everyRoute, matching: find.text('$all')),
          findsOneWidget,
        );
        expect(
          find.text(
            _i18n.t('stages.notCounted.lanes', {'count': uncounted.count}),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('without such an enemy nothing is said', (tester) async {
        await warmUp(tester, _stageId);
        await _pumpStage(tester, service, size: size);

        expect(find.text(_i18n.t('stages.notCounted')), findsNothing);
        expect(find.textContaining('미포함'), findsNothing);
        expect(find.textContaining('적 수에 들어가지'), findsNothing);
      });

      testWidgets('the story environment is a variant with a map',
          (tester) async {
        const storyId = 'easy_01-07';
        final normal = snapshot.stages.firstWhere((s) => s.stageId == _stageId);
        // The fixtures are files: read outside the fake clock.
        final withStory = await tester.runAsync(
          () => _snapshot(
            also: StageSummary(
              stageId: storyId,
              code: normal.code,
              name: normal.name,
              zoneId: normal.zoneId,
              zoneName: normal.zoneName,
              zoneType: normal.zoneType,
              stageType: normal.stageType,
              difficulty: 'NORMAL',
              diffGroup: 'EASY',
              levelId: 'Obt/Main/level_easy_01-07',
              apCost: 0,
            ),
          ),
        );
        await cache.writeSnapshot(withStory!);
        // The rule every story environment stage has.
        final level = jsonDecode(levelText) as Map<String, Object?>;
        (level['runes']! as List).add({
          'difficultyMask': 'EASY',
          'key': 'global_initial_cost_add',
          'blackboard': [
            {'key': 'value', 'value': 20.0, 'valueStr': null},
          ],
        });
        http.registerText(levelUri, jsonEncode(level));
        for (final id in [_stageId, storyId]) {
          await tester.runAsync(() => service.stageDetail(RegionCode.kr, id));
        }
        await _pumpStage(tester, service, size: size, from: '/stages');
        expect(find.text(_i18n.t('sim.tool.title')), findsOneWidget);
        final variants = find.byType(RdSegmented<String>);
        expect(_texts(tester, variants), [
          _i18n.t('stages.difficulty.story'),
          _i18n.t('stages.difficulty.normal'),
          _i18n.t('stages.difficulty.challenge'),
        ]);
        expectTextsWhole(tester, variants);

        await tester.tap(
          find.descendant(
            of: variants,
            matching: find.text(_i18n.t('stages.difficulty.story')),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(StagePlayer), findsOneWidget);
        expect(find.text(_i18n.t('stages.noLevel')), findsNothing);
        expect(_infoValues(tester)[_i18n.t('stages.initialCost')], '30');
        expect(_infoValues(tester)[_i18n.t('stages.lifePoint')], '10');
        expect(find.text(_i18n.t('stages.rules')), findsOneWidget);
        // The simulator does not play it.
        expect(find.text(_i18n.t('sim.tool.title')), findsNothing);
      });
    });
  }
}

/// Pumps the stage page as the app's `/stages/:stageId` route. With [from]
/// the page is pushed on top of that location, as a link does.
Future<GoRouter> _pumpStage(
  WidgetTester tester,
  StageService service, {
  required Size size,
  String stageId = _stageId,
  String? from,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final path = StagesScreen.detailPath(stageId);
  final router = GoRouter(
    initialLocation: from ?? path,
    routes: [
      GoRoute(
        path: '/stages',
        builder: (context, state) => const Scaffold(body: Text('LIST')),
      ),
      GoRoute(
        path: '/stages/:stageId',
        builder: (context, state) => StageDetailScreen(
          stageId: state.pathParameters['stageId']!,
        ),
      ),
      GoRoute(
        path: '/items/:itemId',
        builder: (context, state) => Scaffold(
          appBar: AppBar(),
          body: Text('ITEM ${state.pathParameters['itemId']}'),
        ),
      ),
      GoRoute(
        path: '/operators/:operatorId',
        builder: (context, state) => Scaffold(
          body: Text('OPERATOR ${state.pathParameters['operatorId']}'),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        stageServiceProvider.overrideWithValue(service),
        operatorServiceProvider.overrideWithValue(const _FakeOperatorService()),
        itemServiceProvider.overrideWithValue(const _FakeItemService()),
        imageCacheServiceProvider.overrideWithValue(FakeImageCacheService()),
        appLoggerProvider.overrideWithValue(NoopAppLogger()),
        ...stagePageFakes(),
        // The tile and device names come from the region's snapshot, which
        // these tests do not go through.
        regionReferenceOfProvider
            .overrideWith((ref, _) => const RegionReference()),
      ],
      child: MaterialApp.router(
        theme: NexusTheme.dark(),
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
  if (from != null) {
    // Not awaited: the future of a push completes when the page pops.
    router.push(path);
    await tester.pumpAndSettle();
  }
  return router;
}

/// The location of the top page; a pushed page keeps its own.
String _location(GoRouter router) {
  final configuration = router.routerDelegate.currentConfiguration;
  final top = configuration.last;
  return top is ImperativeRouteMatch
      ? top.matches.uri.toString()
      : configuration.uri.toString();
}

int _stackDepth(GoRouter router) =>
    router.routerDelegate.currentConfiguration.matches.length;

StageMapPainter _mapPainter(WidgetTester tester) {
  final paints = tester.widgetList<CustomPaint>(
    find.descendant(
      of: find.byType(StagePlayer),
      matching: find.byType(CustomPaint),
    ),
  );
  return paints
      .map((paint) => paint.painter)
      .whereType<StageMapPainter>()
      .single;
}

/// Label and value of every number in the info card.
Map<String, String> _infoValues(WidgetTester tester) {
  final card = find.ancestor(
    of: find.text(_i18n.t('stages.info')),
    matching: find.byType(RdCard),
  );
  expect(card, findsOneWidget);
  final insets = find.descendant(of: card, matching: find.byType(RdInset));
  return {
    for (final inset in insets.evaluate())
      for (final texts in [_texts(tester, find.byWidget(inset.widget))])
        texts[0]: texts[1],
  };
}

/// Name and count of every row of the enemy table (PC). [names] are the
/// names to look for: the cell also has the icon, whose placeholder is the
/// handbook index, and the row's pills.
List<(String, int)> _enemyTableRows(WidgetTester tester, Set<String> names) {
  final table = tester.widget<Table>(find.byType(Table));
  return [
    for (final row in table.children.skip(1))
      (
        _texts(tester, find.byWidget(row.children[1]))
            .singleWhere(names.contains),
        int.parse(_texts(tester, find.byWidget(row.children[3])).single),
      ),
  ];
}

final _cardCount = RegExp(r'^×(\d+)$');

/// Name and count of every enemy card (phones), top to bottom. [names] are
/// the names to look for: a card's first row also has the handbook index
/// (twice while the icon shows its placeholder) and the level pill.
List<(String, int)> _enemyCards(WidgetTester tester, Set<String> names) {
  final card = find.ancestor(
    of: find.text(_i18n.t('stages.enemies')),
    matching: find.byType(RdCard),
  );
  expect(card, findsOneWidget);
  final counts = find.descendant(
    of: card,
    matching: find.textContaining(_cardCount),
  );
  return [
    for (final element in counts.evaluate())
      (
        _texts(
          tester,
          find
              .ancestor(
                of: find.byWidget(element.widget),
                matching: find.byType(Row),
              )
              .first,
        ).singleWhere(names.contains),
        int.parse(
          _cardCount.firstMatch((element.widget as Text).data!)!.group(1)!,
        ),
      ),
  ];
}

List<String> _texts(WidgetTester tester, Finder within) => [
      for (final text in tester.widgetList<Text>(
        find.descendant(of: within, matching: find.byType(Text)),
      ))
        text.data ?? text.textSpan!.toPlainText(),
    ];

class _FakeOperatorService implements OperatorService {
  const _FakeOperatorService();

  @override
  Future<List<OperatorSummary>> listOperators(OperatorQuery query) async {
    return const [
      OperatorSummary(
        id: 'char_278_orchid',
        name: 'Orchid',
        rarity: 3,
        profession: 'Supporter',
        branch: '',
        thumbnailHue: 0,
      ),
    ];
  }

  @override
  Future<OperatorDetail?> getOperatorDetail(
    RegionCode region,
    String operatorId,
  ) async =>
      null;
}

class _FakeItemService implements ItemService {
  const _FakeItemService();

  @override
  Future<List<ItemEntry>> listItems(ItemQuery query) async {
    return const [
      ItemEntry(
        itemId: '30012',
        name: 'Orirock Cube',
        description: '',
        rarity: 'TIER_2',
        iconId: 'MTL_SL_G2',
        sortId: 0,
        usage: '',
        obtainApproach: '',
        classifyType: 'MATERIAL',
        itemType: 'MATERIAL',
      ),
    ];
  }

  @override
  Future<BuildingFormulaBundle> listBuildingFormulas(RegionCode region) =>
      throw UnimplementedError();
}

/// A level server that answers every request with an error.
class _FailingHttpClient implements NexusHttpClient {
  int requests = 0;

  @override
  Future<String> getText(Uri uri) async {
    requests++;
    throw const NetworkFailure('level server down', statusCode: 500);
  }

  @override
  Future<HttpTextResponse> getTextWithRevision(Uri uri) async =>
      HttpTextResponse(await getText(uri));

  @override
  Future<Uint8List> getBytes(Uri uri) => throw UnimplementedError();
}

class _BrokenCache extends MemoryRegionCacheRepository {
  @override
  Future<RegionSnapshot?> readSnapshot(RegionCode region) async =>
      throw const CacheFailure('cache is broken');
}

/// The fixtures' region, with the stage [also].
Future<RegionSnapshot> _snapshot({StageSummary? also}) async {
  const normalizer = StageNormalizer();
  return RegionSnapshot(
    schemaVersionValue: RegionSnapshot.schemaVersion,
    region: RegionCode.kr,
    sourceRevision: 'etag',
    sourceVersion: const DataVersion(versionControl: '68.2.0'),
    fetchedAt: DateTime.utc(2026, 11, 3),
    stages: [
      ...normalizer.summaries(
        RawStageTable.fromJson(await _fixture('stage_table.json')),
        RawZoneTable.fromJson(await _fixture('zone_table.json')),
      ),
      if (also != null) also,
    ],
    enemies: normalizer.enemies(
      RawEnemyDatabase.fromJson(await _fixture('enemy_database.json')),
      RawEnemyHandbookTable.fromJson(
        await _fixture('enemy_handbook_table.json'),
      ),
    ),
  );
}

Future<String> _fixtureText(String name) =>
    File('test/support/fixtures/stage/$name').readAsString();

Future<Map<String, Object?>> _fixture(String name) async =>
    Map<String, Object?>.from(jsonDecode(await _fixtureText(name)) as Map);
