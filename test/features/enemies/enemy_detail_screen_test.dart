import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/features/enemies/enemies_tool.dart';
import 'package:arknight_nexus/features/enemies/enemy_detail_screen.dart';
import 'package:arknight_nexus/features/enemies/enemy_section_widgets.dart';
import 'package:arknight_nexus/features/enemies/enemy_stat_widgets.dart';
import 'package:arknight_nexus/features/enemies/enemy_widgets.dart';
import 'package:arknight_nexus/features/enemies/sections/enemy_sections.dart';
import 'package:arknight_nexus/features/operators/operators_common.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/enemy_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/tool_test_support.dart';
import 'enemy_test_support.dart';

void main() {
  final fixture = EnemyFixture.load();
  final operators = [
    applyingOperator('char_stun', '기절 담당', ['ba.stun']),
    applyingOperator('char_both', '둘 다', ['ba.stun', 'ba.sleep']),
    applyingOperator('char_none', '아무것도', ['ba.sluggish']),
    applyingOperator('char_cn', '冻河', ['ba.stun'], unreleasedSource: 'cn'),
  ];

  Finder section(String id) => find.byKey(Key('enemy-section-$id'));
  Finder inSection(String id, Finder matching) =>
      find.descendant(of: section(id), matching: matching);

  Future<void> open(
    WidgetTester tester,
    String enemyId,
    Size size, {
    List<Override> overrides = const [],
  }) async {
    await pumpTool(
      tester,
      tool: enemiesTool,
      size: size,
      location: enemyPath(enemyId),
      overrides: [
        ...enemyOverrides(fixture, operators: operators),
        ...overrides,
      ],
    );
  }

  Future<void> show(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder.first);
    await tester.pumpAndSettle();
  }

  test('the page lists its blocks in a fixed order, the stages last', () {
    expect(
      [for (final section in enemySections) section.id],
      [
        'abilities',
        'stats',
        'range',
        'status',
        'linked',
        'parameters',
        'appearances',
      ],
    );
  });

  test('the range fact says melee only of an enemy that fights hand to hand',
      () {
    const i18n = NexusI18n(RegionCode.kr);
    String range(String id) =>
        formatEnemyRange(i18n, enemyBaseStats(fixture.enemy(id)));
    expect(range('enemy_1011_wizard_2'), '2.0');
    expect(range('enemy_1007_slime'), '근거리');
    // It does not attack, and the data gives it no radius.
    expect(range('enemy_1351_yhhshp'), '-');
  });

  for (final (name, size) in enemyTestSizes) {
    final wide = size.width >= 1000;

    group(name, () {
      testWidgets('a boss: facts, headed and numbered abilities, graded stats',
          (tester) async {
        await open(tester, 'enemy_1506_patrt', size);

        final view = find.byType(EnemyDetailView);
        expect(view, findsOneWidget);
        // On a wide window the list is still there, next to the pane.
        expect(find.byType(EnemyCard), wide ? findsWidgets : findsNothing);
        Finder inView(String text) =>
            find.descendant(of: view, matching: find.text(text));

        // Header: name, code, rank, race, attack method, movement, damage.
        expect(inView('패트리어트'), findsOneWidget);
        expect(inView('보스'), findsOneWidget);
        for (final fact in ['살카즈', '근거리', '지상', '물리']) {
          expect(inView(fact), findsWidgets, reason: fact);
        }
        expect(
          find.descendant(
            of: view,
            matching: find.textContaining('패트리어트는 절대 동요하지도'),
          ),
          findsOneWidget,
        );

        // Abilities: one line, then two headed groups, each numbered anew.
        expect(inSection('abilities', find.text('행군 모드')), findsOneWidget);
        expect(inSection('abilities', find.text('섬멸 모드')), findsOneWidget);
        expect(inSection('abilities', find.text('1.')), findsNWidgets(3));
        expect(inSection('abilities', find.text('2.')), findsNWidgets(2));
        expect(inSection('abilities', find.text('4.')), findsOneWidget);
        expect(inSection('abilities', find.text('침묵 시 사라짐')), findsNothing);

        // Stats: the six graded ones with the archive's letters.
        await show(tester, section('stats'));
        expect(inSection('stats', find.text('45,000')), findsOneWidget);
        expect(inSection('stats', find.text('1,600')), findsOneWidget);
        expect(inSection('stats', find.text('4.0초')), findsOneWidget);
        // HP 45,000 and ATK 1,600 are A+, DEF 500 is B, RES 45 is B+.
        expect(inSection('stats', find.text('A+')), findsNWidgets(2));
        expect(inSection('stats', find.text('B')), findsOneWidget);
        expect(inSection('stats', find.text('B+')), findsOneWidget);
        // Each with where it stands among the archive's enemies.
        expect(
          inSection('stats', find.textContaining(RegExp(r'^상위 \d+%$'))),
          findsNWidgets(6),
        );
        // 500 DEF holds hits of up to 500 / 0.95 ATK at the 5% floor.
        expect(
          inSection('stats', find.textContaining('공격력 526 이하의 물리 공격')),
          findsOneWidget,
        );
        expect(
          inSection('stats', find.textContaining('마법 대미지는 55%')),
          findsOneWidget,
        );
        // The standing is said to be the app's, and so is its reading of a
        // value on the bound of two brackets.
        expect(
          inSection('stats', find.textContaining('앱이 계산한 값')),
          findsOneWidget,
        );
        expect(
          inSection('stats', find.textContaining('앱의 해석')),
          findsOneWidget,
        );

        // A melee enemy has no range picture; every enemy has the stages.
        expect(section('range'), findsNothing);
        expect(section('appearances'), findsOneWidget);
        expect(section('linked'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a reinforced level shows its own numbers against the base',
          (tester) async {
        await open(tester, 'enemy_1506_patrt', size);

        expect(find.byKey(const Key('enemy-level-0')), findsOneWidget);
        await show(tester, find.byKey(const Key('enemy-level-1')));
        await tester.tap(find.byKey(const Key('enemy-level-1')));
        await tester.pumpAndSettle();

        await show(tester, section('stats'));
        expect(inSection('stats', find.text('60,000')), findsOneWidget);
        expect(inSection('stats', find.text('+15,000')), findsOneWidget);
        expect(inSection('stats', find.text('2,000')), findsOneWidget);
        expect(inSection('stats', find.text('+400')), findsOneWidget);
        // DEF does not change: no difference shown.
        expect(inSection('stats', find.text('500')), findsOneWidget);
        // 2,000 ATK is the first value of S.
        expect(inSection('stats', find.text('S')), findsOneWidget);

        // The level's row names one skill; the other two are the base
        // level's, and the table says so.
        await show(tester, section('parameters'));
        for (final skill in [
          'Immo[Rage]',
          'throwspear[Rage]',
          'immo_trigger[reborning]',
        ]) {
          expect(
            find.byKey(Key('enemy-skill-$skill')),
            findsOneWidget,
            reason: skill,
          );
        }
        expect(
          find.descendant(
            of: find.byKey(const Key('enemy-skill-Immo[Rage]')),
            matching: find.text('0.05'),
          ),
          findsOneWidget,
        );
        final note = tester.widget<Text>(
          find.byKey(const Key('enemy-raw-level-note')),
        );
        expect(note.data, contains('기본 단계와 다른 값'));
        expect(note.data, contains('추정'));

        // Back on the base level there is nothing to explain.
        await show(tester, find.byKey(const Key('enemy-level-0')));
        await tester.tap(find.byKey(const Key('enemy-level-0')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('enemy-raw-level-note')), findsNothing);
        expect(inSection('stats', find.text('+15,000')), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('an enemy without reinforced levels has no level picker',
          (tester) async {
        await open(tester, 'enemy_1041_lazerd', size);
        expect(find.byKey(const Key('enemy-level-0')), findsNothing);
        expect(find.byKey(const Key('enemy-level-1')), findsNothing);
      });

      testWidgets('marks what Silence removes and explains a battle term',
          (tester) async {
        await open(tester, 'enemy_1164_bmbmot_3', size);

        expect(
          inSection('abilities', find.text('침묵 시 사라짐')),
          findsOneWidget,
        );
        // The description names the term too, as plain text; the ability
        // line links it.
        await tapTextSpan(tester, '침식 손상', occurrence: 1);
        // The sheet shows what the game says of the term.
        expect(
          find.textContaining('1000까지 누적될 경우', findRichText: true),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('lists the raw talent values in groups and calls them raw',
          (tester) async {
        await open(tester, 'enemy_1164_bmbmot_3', size);

        await show(tester, section('parameters'));
        for (final text in ['Bleed', 'hp_ratio', 'Boom', 'atk_scale']) {
          expect(inSection('parameters', find.text(text)), findsOneWidget);
        }
        expect(
          inSection('parameters', find.textContaining('원본 데이터')),
          findsOneWidget,
        );
      });

      testWidgets('a raw value longer than its block wraps inside it',
          (tester) async {
        await open(tester, 'enemy_1587_ubbplwq', size);

        await show(tester, section('parameters'));
        final block = find.byKey(const Key('enemy-skill-Skill_Speech'));
        await show(tester, block);
        final list = find.descendant(
          of: block,
          matching: find.textContaining('enemy_10194_ubdg'),
        );
        final value = tester.getRect(list);
        final inside = tester.getRect(block);
        expect(value.left, greaterThanOrEqualTo(inside.left));
        expect(value.right, lessThanOrEqualTo(inside.right));
        // It has the lines under its key.
        final key = tester.getRect(
          find.descendant(of: block, matching: find.text('enemy_key_list_2')),
        );
        expect(key.bottom, lessThanOrEqualTo(value.top));
        expect(tester.takeException(), isNull);
      });

      testWidgets(
          'draws the range of a ranged enemy and says what is estimated',
          (tester) async {
        await open(tester, 'enemy_1011_wizard_2', size);

        await show(tester, section('range'));
        expect(
          inSection('range', find.byType(EnemyRangeDiagram)),
          findsOneWidget,
        );
        expect(inSection('range', find.byType(CustomPaint)), findsWidgets);
        expect(
          inSection('range', find.textContaining('반경 2.0칸')),
          findsOneWidget,
        );
        expect(inSection('range', find.textContaining('추정')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a range across the map is a sentence, not a picture',
          (tester) async {
        await open(tester, 'enemy_1289_dubmb', size);

        await show(tester, section('range'));
        expect(inSection('range', find.byType(CustomPaint)), findsNothing);
        expect(
          inSection('range', find.textContaining('반경 10.0칸')),
          findsOneWidget,
        );
      });

      testWidgets('shows the nine statuses and the operators that apply one',
          (tester) async {
        await open(tester, 'enemy_1351_yhhshp', size);

        await show(tester, section('status'));
        // Immune to five of the nine by the table's flags.
        expect(inSection('status', find.text('면역')), findsNWidgets(5));
        expect(inSection('status', find.text('면역 아님')), findsNWidgets(4));
        for (final status in [
          '기절',
          '침묵',
          '수면',
          '빙결',
          '공중 부양',
          '무장해제',
          '공포',
          '마비',
          '유도',
        ]) {
          expect(inSection('status', find.text(status)), findsOneWidget);
        }
        expect(
          inSection('status', find.textContaining('면역 속성 기준')),
          findsOneWidget,
        );
        expect(inSection('status', find.text('기절 담당')), findsNothing);

        await tester.tap(inSection('status', find.text('기절')));
        await tester.pumpAndSettle();
        expect(inSection('status', find.text('기절 담당')), findsOneWidget);
        expect(inSection('status', find.text('둘 다')), findsOneWidget);
        expect(inSection('status', find.text('아무것도')), findsNothing);
        // One the region has not released has its source's name and the
        // badge; the others have none.
        expect(inSection('status', find.text('冻河')), findsOneWidget);
        expect(
          inSection('status', find.byType(UnreleasedBadge)),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('enemy-status-unreleased-char_cn')),
          findsOneWidget,
        );
        // This enemy is immune to it.
        expect(
          inSection('status', find.textContaining('통하지 않습니다')),
          findsOneWidget,
        );

        expect(tester.takeException(), isNull);
      });

      testWidgets('a status the enemy is not immune to lists them plainly',
          (tester) async {
        await open(tester, 'enemy_1007_slime', size);
        await show(tester, section('status'));
        expect(inSection('status', find.text('면역')), findsNothing);
        await tester.tap(inSection('status', find.text('수면')));
        await tester.pumpAndSettle();
        expect(inSection('status', find.text('둘 다')), findsOneWidget);
        expect(inSection('status', find.text('기절 담당')), findsNothing);
        expect(
          inSection('status', find.textContaining('통하지 않습니다')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('links to the enemies the archive shows with it',
          (tester) async {
        await open(tester, 'enemy_1164_bmbmot_3', size);

        final link = find.byKey(const Key('enemy-link-enemy_1522_captan'));
        await show(tester, link);
        expect(inSection('linked', find.text('판초 살라스')), findsOneWidget);
        await tester.tap(link);
        await tester.pumpAndSettle();

        final view = tester.widget<EnemyDetailView>(
          find.byType(EnemyDetailView).last,
        );
        expect(view.enemyId, 'enemy_1522_captan');
        if (wide) {
          expect(toolLocation(tester), enemyPath('enemy_1522_captan'));
        } else {
          // A page on top: back returns to the enemy it came from.
          await tester.tap(find.byTooltip('뒤로').last);
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<EnemyDetailView>(find.byType(EnemyDetailView).last)
                .enemyId,
            'enemy_1164_bmbmot_3',
          );
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('says when the archive hides the details of the enemy',
          (tester) async {
        await open(tester, 'enemy_1276_telex', size);
        expect(find.textContaining('상세 정보가 가려져 있는 적'), findsOneWidget);
      });

      testWidgets('shows an enemy the archive does not list, and says so',
          (tester) async {
        await open(tester, 'enemy_1324_wdsdw', size);
        expect(find.textContaining('게임 도감에 실리지 않은 적'), findsOneWidget);
        expect(section('status'), findsOneWidget);
      });

      testWidgets('says so when the enemy does not count', (tester) async {
        final marked = regionSnapshotOfProvider.overrideWith(
          (ref, _) async => fixture.snapshot(
            // Not in the number of enemies in the game either.
            notCounted: const {'enemy_1351_yhhshp'},
          ),
        );
        await open(tester, 'enemy_1351_yhhshp', size, overrides: [marked]);
        expect(find.byKey(const Key('enemy-not-counted')), findsOneWidget);
        expect(find.textContaining('적 수에 넣지 않는 적입니다'), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
        await open(tester, 'enemy_1007_slime', size, overrides: [marked]);
        expect(find.byKey(const Key('enemy-not-counted')), findsNothing);
        expect(find.textContaining('적 수에 넣지 않는 적입니다'), findsNothing);
      });

      testWidgets('an unknown id says so and leads back to the list',
          (tester) async {
        await open(tester, 'enemy_0000_nobody', size);

        expect(find.text('이 적을 찾을 수 없습니다'), findsOneWidget);
        // Why it may be, and not the id.
        expect(find.textContaining('숨겨 둔 미실장 콘텐츠'), findsOneWidget);
        expect(find.textContaining('enemy_0000_nobody'), findsNothing);
        await tester.tap(find.text('적 목록으로'));
        await tester.pumpAndSettle();
        expect(toolLocation(tester), '/tools/enemies');
        expect(find.byType(EnemyCard), findsWidgets);
      });
    });
  }

  testWidgets('without unreleased content the operators of it are left out',
      (tester) async {
    await open(
      tester,
      'enemy_1351_yhhshp',
      const Size(390, 844),
      overrides: [includeUnreleasedProvider.overrideWithValue(false)],
    );
    await show(tester, section('status'));
    await tester.tap(inSection('status', find.text('기절')));
    await tester.pumpAndSettle();
    expect(inSection('status', find.text('기절 담당')), findsOneWidget);
    expect(inSection('status', find.text('冻河')), findsNothing);
  });

  testWidgets('the status block is the one the page and the stage share',
      (tester) async {
    await open(tester, 'enemy_1506_patrt', const Size(390, 844));
    expect(
      find.descendant(
        of: section('status'),
        matching: find.byType(EnemyStatusPanel),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: section('abilities'),
        matching: find.byType(EnemyAbilityList),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: section('parameters'),
        matching: find.byType(EnemyParameterTable),
      ),
      findsOneWidget,
    );
  });
}
