import 'package:arknight_nexus/app/page_transitions.dart';
import 'package:arknight_nexus/app/theme.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/enemies/enemies_tool.dart';
import 'package:arknight_nexus/features/enemies/enemy_detail_screen.dart';
import 'package:arknight_nexus/features/enemies/enemy_section_widgets.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/features/stages/stage_enemy_view.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'enemy_test_support.dart';

/// The panel the stage page shows for one enemy, built from the blocks of
/// the enemy codex.
void main() {
  final fixture = EnemyFixture.load();
  const i18n = NexusI18n(RegionCode.kr);

  /// [enemyId] as a stage fields it: the stage's own numbers and the plain
  /// ability lines, as `StageService` hands them over.
  StageEnemy staged(String enemyId, {int count = 3}) {
    final entry = fixture.enemy(enemyId);
    return StageEnemy(
      enemyId: enemyId,
      name: entry.name,
      enemyIndex: entry.enemyIndex,
      levelType: entry.levelType,
      count: count,
      stats: entry.levels[0]!,
      damageType: entry.damageType,
      abilities: entry.abilities,
      description: entry.description,
    );
  }

  Future<void> pump(
    WidgetTester tester,
    Widget panel, {
    Size size = const Size(390, 844),
    bool withArchive = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: panel,
            ),
          ),
        ),
        ...enemiesRoutes(
          (
            state,
            child, {
            NexusPageTransition? transition,
          }) =>
              MaterialPage<void>(key: state.pageKey, child: child),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...enemyOverrides(fixture),
          if (!withArchive)
            regionSnapshotOfProvider.overrideWith((ref, _) async => null),
        ],
        child: MaterialApp.router(
          theme: NexusTheme.dark(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final (name, size) in enemyTestSizes) {
    testWidgets('$name: shows the stage numbers in the blocks of the codex',
        (tester) async {
      var closed = 0;
      await pump(
        tester,
        size: size,
        StageEnemyDetails(
          i18n: i18n,
          enemy: staged('enemy_1506_patrt'),
          onClose: () => closed++,
        ),
      );

      // Its own header: name, code, rank and how many the stage fields.
      expect(find.text('패트리어트'), findsOneWidget);
      expect(find.text('PT · 보스 · ×3'), findsOneWidget);
      expect(find.text('45,000'), findsOneWidget);
      expect(find.text('1,600'), findsOneWidget);

      // The archive's headings and numbering, which the stage's plain
      // lines do not carry.
      expect(find.byType(EnemyAbilityList), findsOneWidget);
      expect(find.text('행군 모드'), findsOneWidget);
      expect(find.text('1.'), findsNWidgets(3));
      expect(find.text('9.'), findsNothing);

      // The nine statuses, and the raw values with their note.
      expect(find.byType(EnemyStatusPanel), findsOneWidget);
      expect(find.text('면역'), findsOneWidget);
      expect(find.text('면역 아님'), findsNWidgets(8));
      expect(find.byType(EnemyParameterTable), findsOneWidget);
      expect(find.text('throwspear[Rage]'), findsOneWidget);
      expect(find.textContaining('원본 데이터'), findsOneWidget);

      await tester.tap(find.byTooltip('적 정보 닫기'));
      expect(closed, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('long raw values wrap in the panel of a narrow card',
      (tester) async {
    for (final width in [326.0, 480.0]) {
      await pump(
        tester,
        size: const Size(900, 900),
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: StageEnemyDetails(
              i18n: i18n,
              enemy: staged('enemy_1587_ubbplwq'),
            ),
          ),
        ),
      );
      expect(
        tester.getRect(find.textContaining('enemy_10194_ubdg')).right,
        lessThan(16 + width),
        reason: '$width',
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('a phone card brings its own header: the panel adds none',
      (tester) async {
    await pump(
      tester,
      StageEnemyDetails(
        i18n: i18n,
        enemy: staged('enemy_1506_patrt'),
        inset: false,
      ),
    );

    expect(find.text('패트리어트'), findsNothing);
    expect(find.text('45,000'), findsNothing);
    expect(find.byTooltip('적 정보 닫기'), findsNothing);
    expect(find.text('행군 모드'), findsOneWidget);
    expect(find.byType(EnemyStatusPanel), findsOneWidget);
  });

  testWidgets('without the archive it shows the lines the stage has',
      (tester) async {
    await pump(
      tester,
      withArchive: false,
      StageEnemyDetails(i18n: i18n, enemy: staged('enemy_1506_patrt')),
    );

    // Nine plain lines: the headings are lines like the others.
    expect(find.text('행군 모드'), findsOneWidget);
    expect(find.text('9.'), findsOneWidget);
    expect(find.byKey(const Key('stage-enemy-open-codex')), findsNothing);
    expect(find.byType(EnemyStatusPanel), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lists the operators that apply a status', (tester) async {
    await pump(
      tester,
      StageEnemyDetails(
        i18n: i18n,
        enemy: staged('enemy_1351_yhhshp'),
        immunity: StageImmunityInfo.build(fixture.termNames, [
          applyingOperator('char_stun', '기절 담당', ['ba.stun']),
          applyingOperator('char_sleep', '수면 담당', ['ba.sleep']),
        ]),
      ),
    );

    expect(find.text('면역'), findsNWidgets(5));
    expect(find.text('기절 담당'), findsNothing);
    await tester.ensureVisible(find.text('기절'));
    await tester.tap(find.text('기절'));
    await tester.pumpAndSettle();
    expect(find.text('기절 담당'), findsOneWidget);
    expect(find.text('수면 담당'), findsNothing);
    expect(find.textContaining('통하지 않습니다'), findsOneWidget);
  });

  testWidgets('opens the enemy and its linked enemies in the codex',
      (tester) async {
    await pump(
      tester,
      StageEnemyDetails(i18n: i18n, enemy: staged('enemy_1164_bmbmot_3')),
    );

    expect(find.text('침묵 시 사라짐'), findsOneWidget);
    final link = find.byKey(const Key('enemy-link-enemy_1522_captan'));
    await tester.ensureVisible(link);
    await tester.pumpAndSettle();
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(
      tester.widget<EnemyDetailView>(find.byType(EnemyDetailView)).enemyId,
      'enemy_1522_captan',
    );

    await tester.tap(find.byTooltip('뒤로'));
    await tester.pumpAndSettle();
    final open = find.byKey(const Key('stage-enemy-open-codex'));
    await tester.ensureVisible(open);
    await tester.pumpAndSettle();
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(
      tester.widget<EnemyDetailView>(find.byType(EnemyDetailView)).enemyId,
      'enemy_1164_bmbmot_3',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('an enemy the region does not know gets no link to the codex',
      (tester) async {
    final known = staged('enemy_1007_slime');
    await pump(
      tester,
      StageEnemyDetails(
        i18n: i18n,
        enemy: StageEnemy(
          enemyId: 'enemy_9999_newer',
          name: known.name,
          enemyIndex: null,
          levelType: known.levelType,
          count: 1,
          stats: known.stats,
          damageType: known.damageType,
          abilities: const ['아직 도감에 없는 적'],
        ),
      ),
    );

    expect(find.text('아직 도감에 없는 적'), findsOneWidget);
    expect(find.byKey(const Key('stage-enemy-open-codex')), findsNothing);
  });
}
