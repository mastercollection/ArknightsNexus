import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/app/theme.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/level_ref.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/events/events_tool.dart';
import 'package:arknight_nexus/features/stages/stage_format.dart';
import 'package:arknight_nexus/features/stages/stages_screen.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/features/tools/tool_registry.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/normalizers/packs/events_pack.dart';
import 'package:arknight_nexus/services/stage_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/fake_pack_service.dart';
import '../../support/noop_app_logger.dart';
import 'stage_lists_fixture.dart';
import 'stage_page_fakes.dart';

const _i18n = NexusI18n(RegionCode.kr);

const _sizes = {
  '390x844': Size(390, 844),
  '1440x900': Size(1440, 900),
};

/// An episode with a six-star stage and a story environment stage, and a tower
/// of the Stationary Security Service with the Emergency Supply of each floor.
final _stages = [
  _stage('main_15-01', '15-2', '첫 번째', zone: 'main_15', zoneName: '에피소드 15'),
  _stage('main_15-02', '15-3', '이른바 기적', zone: 'main_15', zoneName: '에피소드 15'),
  _stage(
    'main_15-02#s',
    '15-3',
    '이른바 기적',
    zone: 'main_15',
    zoneName: '에피소드 15',
    difficulty: 'SIX_STAR',
  ),
  _stage(
    'easy_15-02',
    '15-3',
    '이른바 기적',
    zone: 'main_15',
    zoneName: '에피소드 15',
    diffGroup: 'EASY',
  ),
  for (final (floor, name) in [(1, '선수'), (2, '기회는 균등하게')]) ...[
    _stage(
      'lt_05_0$floor',
      'LT-$floor',
      name,
      zone: 'tower_n_05',
      zoneName: '',
      zoneType: 'CLIMB_TOWER',
      stageType: 'CLIMB_TOWER',
    ),
    _stage(
      'lt_05_0${floor}_ex',
      'LT-$floor',
      name,
      zone: 'tower_n_05',
      zoneName: '',
      zoneType: 'CLIMB_TOWER',
      stageType: 'CLIMB_TOWER',
    ),
  ],
];

void main() {
  for (final MapEntry(key: label, value: size) in _sizes.entries) {
    group(label, () {
      testWidgets('a tower lists each floor once, per variant', (tester) async {
        final router = await _pumpList(tester, size);

        await tester.tap(find.text(_i18n.t(StageCategory.security.labelKey)));
        await tester.pumpAndSettle();

        // The variants of the zone, the floors of the first.
        expect(_switchLabels(tester), [
          _i18n.t('stages.difficulty.normal'),
          _i18n.t('stages.difficulty.emergency'),
        ]);
        expect(find.text('LT-1'), findsOneWidget);
        expect(find.text('LT-2'), findsOneWidget);

        await tester.tap(find.text(_i18n.t('stages.difficulty.emergency')));
        await tester.pumpAndSettle();
        expect(find.text('LT-1'), findsOneWidget);
        expect(find.text('LT-2'), findsOneWidget);

        // The floor that opens is the Emergency Supply one.
        await tester.tap(find.text('LT-1'));
        await tester.pumpAndSettle();
        expect(find.text('STAGE lt_05_01_ex'), findsOneWidget);
        expect(
          router.routerDelegate.currentConfiguration.last.matchedLocation,
          StagesScreen.detailPath('lt_05_01_ex'),
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('an episode offers its six-star stages as a variant',
          (tester) async {
        await _pumpList(tester, size);

        expect(_switchLabels(tester), [
          _i18n.t('stages.difficulty.normal'),
          _i18n.t('stages.difficulty.sixStar'),
        ]);
        expect(find.text('15-2'), findsOneWidget);
        expect(find.text('15-3'), findsOneWidget);

        await tester.tap(find.text(_i18n.t('stages.difficulty.sixStar')));
        await tester.pumpAndSettle();
        // Only the stage that has one; the story environment is not listed.
        expect(find.text('15-2'), findsNothing);
        expect(find.text('15-3'), findsOneWidget);

        await tester.tap(find.text('15-3'));
        await tester.pumpAndSettle();
        expect(find.text('STAGE main_15-02#s'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a search finds every variant and says which it is',
          (tester) async {
        await _pumpList(tester, size);

        await tester.enterText(find.byType(TextField), 'lt-1');
        await tester.pumpAndSettle();
        expect(find.text('LT-1'), findsNWidgets(2));
        // No switch over a search.
        expect(find.byType(RdSegmented<StageDifficulty>), findsNothing);

        // By name, so the field's own text is not a match. The story
        // environment would be the same code and name once more.
        await tester.enterText(find.byType(TextField), '기적');
        await tester.pumpAndSettle();
        expect(find.text('15-3'), findsNWidgets(2));
        expect(
          find.text(_i18n.t('stages.searchCount', {'count': 2})),
          findsOneWidget,
        );
        final sixStar = find.textContaining(
          '${_i18n.t('stages.difficulty.sixStar')} · 에피소드 15',
          findRichText: true,
        );
        expect(sixStar, findsOneWidget);

        await tester.tap(sixStar);
        await tester.pumpAndSettle();
        expect(find.text('STAGE main_15-02#s'), findsOneWidget);
      });

      testWidgets('another zone starts at the normal variant again',
          (tester) async {
        await _pumpList(tester, size);

        await tester.tap(find.text(_i18n.t('stages.difficulty.sixStar')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(_i18n.t(StageCategory.security.labelKey)));
        await tester.pumpAndSettle();

        final shown = tester.widget<RdSegmented<StageDifficulty>>(
          find.byType(RdSegmented<StageDifficulty>),
        );
        expect(shown.selected, StageDifficulty.normal);
        expect(find.text('LT-1'), findsOneWidget);
      });
    });

    group('with the events pack, $label', () {
      final fixture = StageListsFixture.read();
      final compact = size.width < 600;

      Future<GoRouter> pump(
        WidgetTester tester, {
        FakePackService? packs,
        List<NexusTool> tools = const [eventsTool],
        StageListsFixture? from,
      }) =>
          _pumpList(
            tester,
            size,
            stages: (from ?? fixture).stages,
            fakes: [
              ...stagePageFakes(
                events: packs == null ? (from ?? fixture).events : null,
                packs: packs,
              ),
              nexusToolsProvider.overrideWithValue(tools),
            ],
          );

      Future<void> pick(WidgetTester tester, StageCategory category) async {
        await tester.tap(find.text(_i18n.t(category.labelKey)));
        await tester.pumpAndSettle();
      }

      testWidgets('the zones of an event are listed together', (tester) async {
        final router = await pump(tester);
        await pick(tester, StageCategory.event);

        // The latest event is chosen: its zones with their operations.
        expect(find.text('붉게 물든 벨벳 (재개방)'), findsAtLeastNWidgets(1));
        expect(find.text('공연 시작'), findsOneWidget);
        expect(find.text('AD-1'), findsOneWidget);
        expect(find.text('AD-EX-1'), findsOneWidget);
        // Its record opens later, so nothing says it stays.
        if (compact) {
          expect(find.text(_i18n.t('stages.event.permanent')), findsNothing);
        }

        await tester.tap(find.text(_i18n.t('stages.event.info')));
        await tester.pumpAndSettle();
        expect(find.text('EVENT act43sre'), findsOneWidget);
        expect(router.canPop(), isTrue);
        expect(tester.takeException(), isNull);
      });

      testWidgets('an event whose record is open is marked permanent',
          (tester) async {
        await pump(tester);
        await pick(tester, StageCategory.event);
        if (compact) {
          await tester.tap(find.byType(RdSelect<String>));
          await tester.pumpAndSettle();
          await tester.tap(find.textContaining('화중인').last);
        } else {
          await tester.tap(find.text('화중인 (재개방)'));
        }
        await tester.pumpAndSettle();

        expect(find.text('WR-8'), findsOneWidget);
        // Beside the title, and in the list where there is one.
        expect(
          find.text(_i18n.t('stages.event.permanent')),
          findsNWidgets(compact ? 1 : 2),
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('two events of the same name show when they were held',
          (tester) async {
        await pump(tester);
        await pick(tester, StageCategory.event);
        if (compact) {
          await tester.tap(find.byType(RdSelect<String>));
          await tester.pumpAndSettle();
          expect(find.textContaining('인도자의 시련 · 20'), findsNWidgets(2));
        } else {
          expect(find.text('인도자의 시련'), findsNWidgets(2));
          expect(find.text('2023년 1월'), findsOneWidget);
          expect(find.text('2026년 6월'), findsOneWidget);
        }
      });

      testWidgets('what used to be "permanent" has a category each',
          (tester) async {
        await pump(tester);
        for (final (category, zone, code) in [
          (StageCategory.annihilation, '우르수스', '체르노보그'),
          (StageCategory.chips, null, 'PR-A-1'),
          (StageCategory.supplies, null, 'CE-6'),
          (StageCategory.security, '도솔레스 건설부지', 'LT-1'),
        ]) {
          await pick(tester, category);
          if (zone != null) {
            expect(find.text(zone), findsAtLeastNWidgets(1));
          }
          expect(find.textContaining(code), findsAtLeastNWidgets(1));
          expect(tester.takeException(), isNull);
        }
        // Nothing is left over.
        expect(find.text(_i18n.t(StageCategory.other.labelKey)), findsNothing);
      });

      testWidgets('a floor without a sanity cost has no sanity pill',
          (tester) async {
        await pump(tester);
        await pick(tester, StageCategory.security);
        expect(find.textContaining('이성'), findsNothing);
        await pick(tester, StageCategory.main);
        expect(find.textContaining('이성'), findsAtLeastNWidgets(1));
      });

      testWidgets('a stage costs what its permanent record does',
          (tester) async {
        await pump(tester, from: StageListsFixture.records());
        for (final (code, cost) in [('CW-6', 12), ('OF-1', 0), ('15-3', 21)]) {
          await tester.enterText(find.byType(TextField), code);
          await tester.pumpAndSettle();
          expect(find.text(code), findsAtLeastNWidgets(1));
          expect(
            find.text(_i18n.t('stages.ap', {'ap': cost})),
            findsAtLeastNWidgets(1),
          );
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('a search looks at the names of zones and events too',
          (tester) async {
        await pump(tester);

        await tester.enterText(find.byType(TextField), '붉게');
        await tester.pumpAndSettle();
        expect(
          find.text('붉게 물든 벨벳 (재개방) · 공연 시작 · 2026년 12월'),
          findsNWidgets(2),
        );
        expect(
          find.text(_i18n.t('stages.searchCount', {'count': 4})),
          findsOneWidget,
        );

        await tester.enterText(find.byType(TextField), '도솔레스');
        await tester.pumpAndSettle();
        expect(find.text('LT-1'), findsNWidgets(2));
        expect(tester.takeException(), isNull);
      });

      testWidgets('without the pack a zone shows its id and why',
          (tester) async {
        final packs = FakePackService();
        await pump(tester, packs: packs);
        expect(find.text(_i18n.t('stages.zone.namesFailed')), findsNothing);
        await pick(tester, StageCategory.annihilation);

        expect(find.text('camp_zone_3'), findsAtLeastNWidgets(1));
        expect(find.text(_i18n.t('stages.zone.namesFailed')), findsOneWidget);

        // The pack is there on the next try.
        packs.put(RegionCode.kr, eventsPack, fixture.events);
        await tester.tap(find.text(_i18n.t('kit.retry')));
        await tester.pumpAndSettle();
        expect(find.text(_i18n.t('stages.zone.namesFailed')), findsNothing);
        expect(find.text('우르수스'), findsAtLeastNWidgets(1));
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('tiles of one row are as high as each other', (tester) async {
    await _pumpList(
      tester,
      const Size(1440, 900),
      stages: [
        _stage('s_1', 'X-1', '첫째', zone: 'main_1', zoneName: '에피소드 1'),
        // A training stage costs no sanity, so its tile has no chips.
        _stage(
          's_2',
          'X-TR-1',
          '훈련',
          zone: 'main_1',
          zoneName: '에피소드 1',
          apCost: 0,
        ),
        _stage('s_3', 'X-2', '둘째', zone: 'main_1', zoneName: '에피소드 1'),
      ],
    );

    double heightOf(String code) => tester
        .getSize(
          find.ancestor(of: find.text(code), matching: find.byType(InkWell)),
        )
        .height;
    expect(find.textContaining('이성'), findsNWidgets(2));
    expect(heightOf('X-TR-1'), heightOf('X-1'));
    expect(heightOf('X-2'), heightOf('X-1'));
  });

  testWidgets('a search has no upper limit and builds only what shows',
      (tester) async {
    await _pumpList(
      tester,
      const Size(390, 844),
      stages: [
        for (var i = 1; i <= 400; i++)
          _stage('s_$i', 'X-$i', '작전 $i', zone: 'main_1', zoneName: '에피소드 1'),
      ],
    );
    await tester.enterText(find.byType(TextField), '작전');
    await tester.pumpAndSettle();

    expect(
      find.text(_i18n.t('stages.searchCount', {'count': 400})),
      findsOneWidget,
    );
    expect(find.textContaining('작전 ').evaluate().length, lessThan(40));
    await tester.scrollUntilVisible(
      find.text('X-400'),
      4000,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('X-400'), findsOneWidget);
  });
}

List<String> _switchLabels(WidgetTester tester) => [
      for (final segment in tester
          .widget<RdSegmented<StageDifficulty>>(
            find.byType(RdSegmented<StageDifficulty>),
          )
          .segments)
        segment.label,
    ];

Future<GoRouter> _pumpList(
  WidgetTester tester,
  Size size, {
  List<StageSummary>? stages,
  List<Override>? fakes,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final router = GoRouter(
    initialLocation: '/stages',
    routes: [
      GoRoute(
        path: '/stages',
        builder: (context, state) => const Scaffold(body: StagesScreen()),
      ),
      GoRoute(
        path: '/tools/events/:eventId',
        builder: (context, state) => Scaffold(
          body: Text('EVENT ${state.pathParameters['eventId']}'),
        ),
      ),
      GoRoute(
        path: '/stages/:stageId',
        builder: (context, state) => Scaffold(
          body: Text('STAGE ${state.pathParameters['stageId']}'),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        stageServiceProvider.overrideWithValue(
          _ListOnlyStageService(stages ?? _stages),
        ),
        appLoggerProvider.overrideWithValue(NoopAppLogger()),
        ...(fakes ?? stagePageFakes()),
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

class _ListOnlyStageService implements StageService {
  const _ListOnlyStageService(this.stages);

  final List<StageSummary> stages;

  @override
  Future<List<StageSummary>> listStages(RegionCode region) async => stages;

  @override
  Future<StageDetail> stageDetail(RegionCode region, String stageId) =>
      throw UnimplementedError();

  @override
  Future<Map<String, String>> termNames(RegionCode region) async => const {};

  @override
  Future<StageDetail> levelDetail(RegionCode region, LevelRef ref) =>
      throw UnimplementedError();
}

StageSummary _stage(
  String stageId,
  String code,
  String name, {
  required String zone,
  required String zoneName,
  String zoneType = 'MAINLINE',
  String stageType = 'MAIN',
  String difficulty = 'NORMAL',
  String diffGroup = 'NONE',
  int apCost = 6,
}) =>
    StageSummary(
      stageId: stageId,
      code: code,
      name: name,
      zoneId: zone,
      zoneName: zoneName,
      zoneType: zoneType,
      stageType: stageType,
      difficulty: difficulty,
      diffGroup: diffGroup,
      levelId: 'Obt/level_$stageId',
      apCost: apCost,
    );
