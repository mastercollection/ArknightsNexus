import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/app/theme.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/level_ref.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/stages/stage_format.dart';
import 'package:arknight_nexus/features/stages/stages_screen.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/stage_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/noop_app_logger.dart';

const _i18n = NexusI18n(RegionCode.kr);

const _sizes = {
  '390x844': Size(390, 844),
  '1440x900': Size(1440, 900),
};

/// An episode with a six-star stage and a Story Mode stage, and a tower of
/// the Stationary Security Service with the Emergency Supply of each floor.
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

        await tester.tap(find.text(_i18n.t(StageCategory.other.labelKey)));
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
        // Only the stage that has one; Story Mode is no variant.
        expect(find.text('15-2'), findsNothing);
        expect(find.text('15-3'), findsOneWidget);

        await tester.tap(find.text('15-3'));
        await tester.pumpAndSettle();
        expect(find.text('STAGE main_15-02#s'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a search finds an operation once, whatever its variants',
          (tester) async {
        await _pumpList(tester, size);

        await tester.enterText(find.byType(TextField), 'lt-1');
        await tester.pumpAndSettle();
        expect(find.text('LT-1'), findsOneWidget);
        // No switch over a search.
        expect(find.byType(RdSegmented<StageDifficulty>), findsNothing);

        // By name, so the field's own text is not a match.
        await tester.enterText(find.byType(TextField), '기적');
        await tester.pumpAndSettle();
        expect(find.text('15-3'), findsOneWidget);

        await tester.tap(find.text('15-3'));
        await tester.pumpAndSettle();
        expect(find.text('STAGE main_15-02'), findsOneWidget);
      });

      testWidgets('another zone starts at the normal variant again',
          (tester) async {
        await _pumpList(tester, size);

        await tester.tap(find.text(_i18n.t('stages.difficulty.sixStar')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(_i18n.t(StageCategory.other.labelKey)));
        await tester.pumpAndSettle();

        final shown = tester.widget<RdSegmented<StageDifficulty>>(
          find.byType(RdSegmented<StageDifficulty>),
        );
        expect(shown.selected, StageDifficulty.normal);
        expect(find.text('LT-1'), findsOneWidget);
      });
    });
  }
}

List<String> _switchLabels(WidgetTester tester) => [
      for (final segment in tester
          .widget<RdSegmented<StageDifficulty>>(
            find.byType(RdSegmented<StageDifficulty>),
          )
          .segments)
        segment.label,
    ];

Future<GoRouter> _pumpList(WidgetTester tester, Size size) async {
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
        stageServiceProvider.overrideWithValue(const _ListOnlyStageService()),
        appLoggerProvider.overrideWithValue(NoopAppLogger()),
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
  const _ListOnlyStageService();

  @override
  Future<List<StageSummary>> listStages(RegionCode region) async => _stages;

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
      apCost: 6,
    );
