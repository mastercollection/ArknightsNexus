import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/farm/farm_sources_sheet.dart';
import 'package:arknight_nexus/features/plan/operator_plan_screen.dart';
import 'package:arknight_nexus/features/plan/plan_cost_reference_sheet.dart';
import 'package:arknight_nexus/features/plan/plan_materials_grid.dart';
import 'package:arknight_nexus/features/plan/plan_screen.dart';
import 'package:arknight_nexus/features/plan/plan_widgets.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/text_fit.dart';
import 'plan_fixture.dart';
import 'plan_test_support.dart';

const _phone = Size(390, 844);
const _tablet = Size(800, 1000);
const _pc = Size(1440, 900);

void main() {
  group('operator plan screen', () {
    late PlanFakeOperatorService operatorService;
    late PlanFakeItemService itemService;
    late PlanMemoryUserDataRepository userDataRepository;

    setUp(() {
      operatorService = PlanFakeOperatorService([
        planOperatorDetail(
          'char_002_amiya',
          'Amiya',
          'Caster',
          modules: const [planTestModule],
        ),
      ]);
      itemService = PlanFakeItemService();
      userDataRepository = PlanMemoryUserDataRepository(
        const UserData(
          selectedOperatorIds: ['char_002_amiya'],
          operatorPlans: [
            UserPlanOperator(
              operatorId: 'char_002_amiya',
              current: UserPlanOperatorState(
                elite: 0,
                level: 1,
                skillLevels: [1],
                modules: [
                  UserPlanModule(
                    moduleId: 'uniequip_002_amiya',
                    currentStage: 0,
                    targetStage: 0,
                  ),
                ],
              ),
              target: UserPlanOperatorState(
                elite: 0,
                level: 3,
                skillLevels: [2],
                modules: [
                  UserPlanModule(
                    moduleId: 'uniequip_002_amiya',
                    currentStage: 0,
                    targetStage: 0,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    });

    Future<void> openDetail(
      WidgetTester tester, {
      Size size = const Size(1000, 2400),
      bool inShell = false,
    }) async {
      await pumpPlanPage(
        tester,
        operatorService: operatorService,
        itemService: itemService,
        userDataRepository: userDataRepository,
        size: size,
        inShell: inShell,
      );
      await openPlanDetail(tester, 'char_002_amiya');
    }

    Future<void> waitForAutosave(WidgetTester tester) async {
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();
    }

    String saveStatusText(WidgetTester tester) => tester
        .widget<PlanSaveStatusPill>(find.byType(PlanSaveStatusPill))
        .label;

    Future<void> tapSegment(WidgetTester tester, String key) async {
      final finder = find.byKey(Key(key));
      await tester.ensureVisible(finder);
      await tester.tap(finder);
    }

    testWidgets('phone: large text leaves the level caps whole',
        (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openDetail(tester, size: const Size(390, 2400));
      final caps = find.text('/ 50');
      expect(caps, findsWidgets);
      for (final cap in caps.evaluate()) {
        expectTextsWhole(tester, find.byElementPredicate((e) => e == cap));
      }
    });

    testWidgets('loads the operator plan with the cost summary', (
      tester,
    ) async {
      await openDetail(tester);

      expect(find.text('Amiya'), findsWidgets);
      // The header shows the translated profession.
      expect(find.text('캐스터 / Core'), findsOneWidget);
      expect(find.text('상태 비교'), findsOneWidget);
      expect(find.text('초기 상태'), findsOneWidget);
      expect(find.text('목표 상태'), findsOneWidget);
      expect(find.text('스킬 설정'), findsOneWidget);
      expect(find.text('Skill 1'), findsOneWidget);
      expect(find.text('모듈 설정'), findsOneWidget);
      expect(find.text('Amiya Module'), findsOneWidget);
      expect(find.text('미해금'), findsNWidgets(2));
      expect(find.text('계산 결과'), findsOneWidget);
      expect(find.text('300'), findsOneWidget);
      expect(find.text('30'), findsOneWidget);
      expect(find.text('72 이성 소모'), findsOneWidget);
      expect(find.text('Skill Book'), findsOneWidget);
      expect(
        planMaterialCounts(tester, 'Skill Book'),
        ['필요 3', '부족 2'],
      );
      // Level caps and the idle autosave pill.
      expect(find.text('/ 50'), findsNWidgets(2));
      expect(saveStatusText(tester), '자동 저장');
      // One level for all skills, then a mastery per skill: the mastery
      // chips use the M1-M3 images.
      expect(find.text('스킬 레벨 (공통)'), findsOneWidget);
      expect(
        find.byKey(const Key('plan-target-skill-level-7')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('plan-target-skill-level-8')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('plan-target-mastery-0-1')),
          matching: find.byType(Image),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('plan-skill-hint')), findsNothing);
      // Released in the region: no unreleased badge by the name.
      expect(find.byKey(const Key('plan-operator-unreleased')), findsNothing);
    });

    for (final (label, size) in [('phone', _phone), ('PC', _pc)]) {
      testWidgets('an unreleased operator carries its badge on $label', (
        tester,
      ) async {
        operatorService = PlanFakeOperatorService([
          planOperatorDetail(
            'char_002_amiya',
            'Amiya',
            'Caster',
            unreleasedSource: 'cn',
          ),
        ]);
        await openDetail(tester, size: size, inShell: true);

        expect(tester.takeException(), isNull);
        expect(
          find.descendant(
            of: find.byKey(const Key('plan-operator-unreleased')),
            matching: find.text('미실장 · CN'),
          ),
          findsOneWidget,
        );
      });
    }

    testWidgets('shows the EXP as battle records against the owned ones', (
      tester,
    ) async {
      // 300 EXP needed; one 200 EXP record is owned.
      itemService = PlanFakeItemService(owned: {'2001': 1});
      await openDetail(tester);

      final block = find.byKey(const Key('plan-exp-records'));
      expect(block, findsOneWidget);
      Finder inBlock(String text) =>
          find.descendant(of: block, matching: findPlanText(text));
      expect(inBlock('작전기록 환산'), findsOneWidget);
      expect(inBlock('300 경험치'), findsOneWidget);
      expect(inBlock('200 경험치'), findsOneWidget);
      expect(inBlock('100 경험치'), findsOneWidget);
      // Need and shortage in the largest record of the data.
      expect(inBlock('Strategic Battle Record 1개 분량'), findsNWidgets(2));
      expect(inBlock('보유 1'), findsOneWidget);
      expect(inBlock('보유 0'), findsNWidgets(3));
      // One more 200 EXP record covers the rest.
      expect(inBlock('부족 1'), findsOneWidget);
      // The EXP card names the shortage, and LS-6 runs are for it.
      expect(find.text('부족 100'), findsOneWidget);
      expect(find.text('72 이성 소모'), findsOneWidget);
    });

    testWidgets('owned records and LMD leave nothing to farm', (tester) async {
      itemService = PlanFakeItemService(owned: {'2002': 1, '4001': 30});
      await openDetail(tester);

      expect(find.byKey(const Key('plan-exp-records-covered')), findsOneWidget);
      expect(find.byKey(const Key('plan-exp-records-short')), findsNothing);
      expect(find.byKey(const Key('plan-farming-covered')), findsOneWidget);
      expect(find.textContaining('이성 소모'), findsNothing);
      expect(find.textContaining('회 클리어'), findsNothing);
    });

    testWidgets('only the missing resource is farmed', (tester) async {
      itemService = PlanFakeItemService(owned: {'2003': 1});
      await openDetail(tester);

      // EXP is covered: one CE-6 run for the LMD is left.
      expect(find.text('1회 클리어'), findsOneWidget);
      expect(find.text('36 이성 소모'), findsOneWidget);
      expect(find.textContaining('LS-6'), findsNothing);
      expect(find.text('용문폐 CE-6'), findsOneWidget);
    });

    testWidgets('autosaves level, skill and module edits after a debounce', (
      tester,
    ) async {
      await openDetail(tester);

      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('plan-target-level')),
          matching: find.byType(EditableText),
        ),
        '4',
      );
      await tester.pump(const Duration(milliseconds: 100));
      // Still inside the 400ms debounce window.
      expect(
        (await userDataRepository.read()).operatorPlans.single.target.level,
        3,
      );
      expect(saveStatusText(tester), '저장 중');
      await waitForAutosave(tester);
      expect(
        (await userDataRepository.read()).operatorPlans.single.target.level,
        4,
      );
      expect(saveStatusText(tester), '육성 계획을 저장했습니다.');
      // 100 + 200 + 300 EXP for Lv.1 -> Lv.4.
      expect(find.text('600'), findsOneWidget);

      await tapSegment(tester, 'plan-target-skill-level-3');
      await waitForAutosave(tester);

      await tapSegment(tester, 'plan-target-module-uniequip_002_amiya-2');
      await waitForAutosave(tester);

      final plan = (await userDataRepository.read()).operatorPlans.single;
      expect(plan.operatorId, 'char_002_amiya');
      expect(plan.target.level, 4);
      expect(plan.target.skillLevels.first, 3);
      expect(
        plan.target.modules
            .singleWhere((module) => module.moduleId == 'uniequip_002_amiya')
            .targetStage,
        2,
      );
      expect(
        planMaterialCounts(tester, 'Skill Book'),
        ['필요 7', '부족 6'],
      );
      // The skill route shows the new target.
      expect(find.text('Lv.3'), findsOneWidget);
    });

    testWidgets('a mastery raises the shared level to 7 and holds it there', (
      tester,
    ) async {
      await openDetail(tester);

      await tapSegment(tester, 'plan-target-mastery-0-3');
      await waitForAutosave(tester);

      List<int> stored() =>
          userDataRepository.data.operatorPlans.single.target.skillLevels;
      // Stored as before: 7 + the mastery rank for the skill.
      expect(stored().first, 10);
      expect(find.bySemanticsLabel('마스터리 3'), findsWidgets);
      expect(find.byKey(const Key('plan-skill-hint')), findsOneWidget);
      expect(
        find.text(
          '마스터리를 올린 스킬이 있으면 스킬 레벨은 7로 고정됩니다. 낮추려면 먼저 마스터리를 해제하세요.',
        ),
        findsOneWidget,
      );
      // Skill Book x7 for levels 2 and 3 (the fixture prices no others) and
      // Skill Page x15 for M1-M3.
      expect(
        planMaterialCounts(tester, 'Skill Book'),
        ['필요 7', '부족 6'],
      );
      expect(
        planMaterialCounts(tester, 'Skill Page'),
        ['필요 15', '부족 15'],
      );

      // A lower level is not offered while the mastery stands.
      await tapSegment(tester, 'plan-target-skill-level-3');
      await waitForAutosave(tester);
      expect(stored().first, 10);

      // Without the mastery the level stays at 7 and can be lowered again.
      await tapSegment(tester, 'plan-target-mastery-0-0');
      await waitForAutosave(tester);
      expect(stored().first, 7);
      expect(find.byKey(const Key('plan-skill-hint')), findsNothing);
      await tapSegment(tester, 'plan-target-skill-level-3');
      await waitForAutosave(tester);
      expect(stored().first, 3);
    });

    testWidgets('"max target" sets every target to the operator maximum', (
      tester,
    ) async {
      await openDetail(tester);

      await tapSegment(tester, 'plan-target-max');
      await waitForAutosave(tester);

      final plan = userDataRepository.data.operatorPlans.single;
      expect(plan.target.elite, 2);
      expect(plan.target.level, 90);
      expect(plan.target.skillLevels.first, 10);
      expect(plan.target.modules.single.targetStage, 3);
      // The current state is left alone.
      expect(plan.current.elite, 0);
      expect(plan.current.level, 1);
      expect(plan.current.skillLevels.first, 1);
      expect(saveStatusText(tester), '육성 계획을 저장했습니다.');
    });

    testWidgets('an operator without skills has no skill section', (
      tester,
    ) async {
      operatorService = PlanFakeOperatorService([
        planOperatorDetail(
          'char_002_amiya',
          'Amiya',
          'Caster',
          withSkills: false,
        ),
      ]);
      await openDetail(tester);

      expect(find.text('상태 비교'), findsOneWidget);
      expect(find.text('스킬 설정'), findsNothing);
      expect(find.byKey(const Key('plan-target-skill-level')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a skill without mastery costs gets no mastery picker', (
      tester,
    ) async {
      final fixture = PlanKrFixture.load();
      operatorService = PlanFakeOperatorService([
        fixture.operator(PlanKrFixture.popukar),
      ]);
      itemService = PlanFakeItemService(items: fixture.items);
      userDataRepository.data = const UserData(
        selectedOperatorIds: [PlanKrFixture.popukar],
      );
      await pumpPlanPage(
        tester,
        operatorService: operatorService,
        itemService: itemService,
        userDataRepository: userDataRepository,
      );
      await openPlanDetail(tester, PlanKrFixture.popukar);

      expect(find.byKey(const Key('plan-target-skill-level')), findsOneWidget);
      expect(find.byKey(const Key('plan-target-mastery-0')), findsNothing);
      expect(find.text('이 오퍼레이터의 스킬은 마스터리를 올릴 수 없습니다.'), findsOneWidget);
    });

    testWidgets('the cost table lists EXP and LMD per phase from the data', (
      tester,
    ) async {
      await openDetail(tester);

      await tapSegment(tester, 'plan-cost-reference');
      await tester.pumpAndSettle();

      final sheet = find.byKey(const Key('plan-cost-reference-sheet'));
      expect(sheet, findsOneWidget);
      Finder inSheet(String text) =>
          find.descendant(of: sheet, matching: find.text(text));
      expect(inSheet('육성 비용표'), findsOneWidget);
      // The fixture prices Lv.1-4 of Elite 0: 600 EXP and 60 LMD.
      expect(find.byKey(const Key('plan-cost-reference-6')), findsOneWidget);
      expect(inSheet('Lv.1 → 50'), findsOneWidget);
      expect(inSheet('Lv.1 → 80'), findsOneWidget);
      expect(inSheet('Lv.1 → 90'), findsOneWidget);
      expect(inSheet('600'), findsOneWidget);
      expect(inSheet('60'), findsOneWidget);
      // The column and the total name EXP as the cards of the page do.
      expect(inSheet('경험치'), findsOneWidget);
      expect(inSheet('합계 경험치 600 · 용문폐 60'), findsOneWidget);

      await tester.tap(find.byTooltip('닫기'));
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
    });

    testWidgets('level steppers respect the elite level cap', (tester) async {
      await openDetail(tester);

      final increase = find.bySemanticsLabel('목표 상태 레벨 올리기');
      await tester.ensureVisible(increase);
      await tester.tap(increase);
      await waitForAutosave(tester);
      expect(
        (await userDataRepository.read()).operatorPlans.single.target.level,
        4,
      );

      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('plan-target-level')),
          matching: find.byType(EditableText),
        ),
        '99',
      );
      await waitForAutosave(tester);
      // E0 caps at 50.
      expect(
        (await userDataRepository.read()).operatorPlans.single.target.level,
        50,
      );
    });

    testWidgets('clamps the level when the elite phase lowers the cap', (
      tester,
    ) async {
      userDataRepository.data = const UserData(
        selectedOperatorIds: ['char_002_amiya'],
        operatorPlans: [
          UserPlanOperator(
            operatorId: 'char_002_amiya',
            current: UserPlanOperatorState(elite: 0, level: 1),
            target: UserPlanOperatorState(elite: 2, level: 90),
          ),
        ],
      );
      await openDetail(tester);

      await tapSegment(tester, 'plan-target-elite-0');
      await waitForAutosave(tester);

      final plan = (await userDataRepository.read()).operatorPlans.single;
      expect(plan.target.elite, 0);
      expect(plan.target.level, 50);
    });

    testWidgets('shows validation errors when current exceeds target', (
      tester,
    ) async {
      await openDetail(tester);

      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('plan-current-level')),
          matching: find.byType(EditableText),
        ),
        '10',
      );
      await waitForAutosave(tester);

      expect(find.text('Amiya: 초기 정예화·레벨이 목표보다 높습니다.'), findsOneWidget);
      expect(find.text('추가 재료가 없습니다.'), findsOneWidget);
    });

    testWidgets('a failed autosave shows the pill state and the error', (
      tester,
    ) async {
      await openDetail(tester);
      userDataRepository.failWrites = true;

      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('plan-target-level')),
          matching: find.byType(EditableText),
        ),
        '5',
      );
      await waitForAutosave(tester);

      expect(saveStatusText(tester), '저장 실패');
      expect(find.byKey(const Key('plan-save-error-toast')), findsOneWidget);
      expect(find.textContaining('disk full'), findsOneWidget);

      await tester.tap(find.byTooltip('알림 닫기'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('plan-save-error-toast')), findsNothing);

      // The next edit retries and recovers.
      userDataRepository.failWrites = false;
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('plan-target-level')),
          matching: find.byType(EditableText),
        ),
        '6',
      );
      await waitForAutosave(tester);
      expect(saveStatusText(tester), '육성 계획을 저장했습니다.');
      expect(
        (await userDataRepository.read()).operatorPlans.single.target.level,
        6,
      );
    });

    group('an edit that waits for its save', () {
      Future<void> edit(WidgetTester tester) async {
        await openDetail(tester);
        await tester.enterText(
          find.descendant(
            of: find.byKey(const Key('plan-target-level')),
            matching: find.byType(EditableText),
          ),
          '5',
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(userDataRepository.data.operatorPlans.single.target.level, 3);
      }

      ProviderContainer container(WidgetTester tester) =>
          ProviderScope.containerOf(
            tester.element(find.byType(OperatorPlanScreen)),
          );

      String level(WidgetTester tester) => tester
          .widget<EditableText>(
            find.descendant(
              of: find.byKey(const Key('plan-target-level')),
              matching: find.byType(EditableText),
            ),
          )
          .controller
          .text;

      testWidgets('is stored when the region changes', (tester) async {
        await edit(tester);
        container(tester).read(regionProvider.notifier).state = RegionCode.jp;
        await tester.pumpAndSettle();
        expect(userDataRepository.data.operatorPlans.single.target.level, 5);
        expect(level(tester), '5');
      });

      testWidgets('is stored when new data comes', (tester) async {
        await edit(tester);
        container(tester).read(dataRevisionProvider.notifier).state++;
        await tester.pumpAndSettle();
        expect(userDataRepository.data.operatorPlans.single.target.level, 5);
        expect(level(tester), '5');
      });

      testWidgets('stays on the page when it cannot be stored', (tester) async {
        await edit(tester);
        userDataRepository.failWrites = true;
        container(tester).read(regionProvider.notifier).state = RegionCode.jp;
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(seconds: 10));
        await tester.pumpAndSettle();
        expect(level(tester), '5');

        // The next edit takes it along.
        userDataRepository.failWrites = false;
        await tapSegment(tester, 'plan-target-skill-level-3');
        await waitForAutosave(tester);
        final target = userDataRepository.data.operatorPlans.single.target;
        expect(target.level, 5);
        expect(target.skillLevels.first, 3);
      });
    });

    testWidgets('the error toast hides itself after a few seconds', (
      tester,
    ) async {
      await openDetail(tester);
      userDataRepository.failWrites = true;

      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('plan-target-level')),
          matching: find.byType(EditableText),
        ),
        '5',
      );
      await waitForAutosave(tester);
      expect(find.byKey(const Key('plan-save-error-toast')), findsOneWidget);

      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('plan-save-error-toast')), findsNothing);
      expect(saveStatusText(tester), '저장 실패');
    });

    testWidgets('expands recipes and opens the sources of a material', (
      tester,
    ) async {
      itemService = PlanFakeItemService(formulas: planSkillBookFormulas);
      await openDetail(tester);

      await tester.ensureVisible(find.byType(PlanRecipeSwitch));
      await tester.tap(find.byType(PlanRecipeSwitch));
      await tester.pumpAndSettle();
      expect(find.text('원본 재료 보기'), findsOneWidget);
      expect(find.text('Skill Page'), findsOneWidget);

      final link = find.bySemanticsLabel('Skill Page 획득처 보기');
      await tester.ensureVisible(link);
      await tester.tap(link);
      await tester.pumpAndSettle();
      final sheet =
          tester.widget<FarmSourcesSheet>(find.byType(FarmSourcesSheet));
      expect(sheet.itemId, 'skill_page');
      expect(sheet.need, isPositive);
      // In place: the page stays under the sheet.
      expect(find.byType(OperatorPlanScreen), findsOneWidget);
    });

    testWidgets('shows the not-found state for an unknown operator', (
      tester,
    ) async {
      await pumpPlanPage(
        tester,
        operatorService: operatorService,
        itemService: itemService,
        userDataRepository: userDataRepository,
      );
      GoRouter.of(tester.element(find.byType(PlanScreen)))
          .push('/plan/char_unknown');
      await tester.pumpAndSettle();

      expect(find.text('육성 상세를 불러오지 못했습니다.'), findsOneWidget);
      expect(find.text('대상 오퍼레이터 정보를 찾을 수 없습니다.'), findsOneWidget);
      expect(find.text('다시 불러오기'), findsOneWidget);
      expect(find.byType(PlanSaveStatusPill), findsNothing);
    });

    for (final (label, size) in [
      ('phone', _phone),
      ('tablet', _tablet),
      ('PC', _pc),
    ]) {
      testWidgets('lays out on $label inside the shell', (tester) async {
        await openDetail(tester, size: size, inShell: true);

        expect(tester.takeException(), isNull);
        expect(find.byType(PlanSaveStatusPill), findsOneWidget);
        expect(find.byKey(const Key('plan-current-elite')), findsOneWidget);
        expect(find.byKey(const Key('plan-target-level')), findsOneWidget);
        expect(find.byKey(const Key('plan-target-max')), findsOneWidget);
        expect(
          find.byKey(const Key('plan-target-skill-level')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('plan-target-mastery-0')), findsOneWidget);
        expect(
          find.byKey(const Key('plan-target-module-uniequip_002_amiya')),
          findsOneWidget,
        );
        await tester.scrollUntilVisible(
          find.text('필요 재료'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tester.takeException(), isNull);

        // Back returns to the plan list (the PC header scrolls with the page).
        await tester.ensureVisible(find.byTooltip('육성 계획으로 돌아가기'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('육성 계획으로 돌아가기'));
        await tester.pumpAndSettle();
        expect(find.text('선택한 오퍼레이터'), findsOneWidget);
      });
    }
  });

  group('operator plan screen with KR costs', () {
    for (final (label, size) in [('phone', _phone), ('PC', _pc)]) {
      testWidgets('edits a three-skill operator on $label', (tester) async {
        final fixture = PlanKrFixture.load(
          owned: {'2004': 100, '2003': 10, '2001': 3, '4001': 1000000},
        );
        final repository = PlanMemoryUserDataRepository(
          const UserData(selectedOperatorIds: [PlanKrFixture.exusiai]),
        );
        await pumpPlanPage(
          tester,
          operatorService: PlanFakeOperatorService(fixture.operators),
          itemService: PlanFakeItemService(
            items: fixture.items,
            formulas: fixture.formulas,
          ),
          userDataRepository: repository,
          size: size,
          inShell: true,
        );
        await openPlanDetail(tester, PlanKrFixture.exusiai);
        expect(tester.takeException(), isNull);

        // One shared level picker, a mastery picker for each of the three
        // skills.
        expect(
          find.byKey(const Key('plan-target-skill-level')),
          findsOneWidget,
        );
        for (var index = 0; index < 3; index++) {
          expect(
            find.byKey(Key('plan-target-mastery-$index')),
            findsOneWidget,
          );
        }
        expect(find.byKey(const Key('plan-target-mastery-3')), findsNothing);

        final max = find.byKey(const Key('plan-target-max'));
        await tester.ensureVisible(max);
        await tester.tap(max);
        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final plan = repository.data.operatorPlans.single;
        expect(plan.target.elite, 2);
        expect(plan.target.level, 90);
        expect(plan.target.skillLevels, [10, 10, 10]);
        // The original badge has no stages; the two modules have three.
        expect(
          [for (final module in plan.target.modules) module.targetStage],
          [0, 3, 3],
        );

        // The whole route: 1,111,400 EXP and 1,934,796 LMD, against 210,600
        // EXP in records and 1,000,000 LMD.
        await tester.scrollUntilVisible(
          find.byKey(const Key('plan-exp-records')),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('1,111,400'), findsOneWidget);
        expect(find.text('1,934,796'), findsOneWidget);
        expect(find.text('부족 900,800'), findsOneWidget);
        expect(find.text('부족 934,796'), findsOneWidget);
        expect(findPlanText('900,800 경험치'), findsOneWidget);
        expect(find.text('고급작전기록 451개 분량'), findsOneWidget);
        // 450 x 2,000 and 2 x 400.
        Finder inRecords(String text) => find.descendant(
              of: find.byKey(const Key('plan-exp-records')),
              matching: find.text(text),
            );
        expect(inRecords('부족 450'), findsOneWidget);
        expect(inRecords('부족 2'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('필요 재료'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('91회 클리어'), findsOneWidget);
        expect(find.text('94회 클리어'), findsOneWidget);
        expect(find.text('6,660 이성 소모'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('the cost table fits on $label', (tester) async {
        final fixture = PlanKrFixture.load();
        await pumpPlanPage(
          tester,
          operatorService: PlanFakeOperatorService(fixture.operators),
          itemService: PlanFakeItemService(items: fixture.items),
          userDataRepository: PlanMemoryUserDataRepository(
            const UserData(selectedOperatorIds: [PlanKrFixture.exusiai]),
          ),
          size: size,
          inShell: true,
        );
        await tester.tap(find.byKey(const Key('plan-cost-reference')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        expect(
          find.byType(BottomSheet),
          size == _phone ? findsOneWidget : findsNothing,
        );
        // Every rarity of the data, six stars first.
        final container = ProviderScope.containerOf(
          tester.element(find.byKey(const Key('plan-cost-reference-sheet'))),
        );
        final references =
            container.read(planCostReferenceProvider).requireValue;
        expect([for (final r in references) r.rarity], [6, 4, 3, 2, 1]);
        expect(find.text('24,400'), findsOneWidget);
        expect(find.text('750,000'), findsOneWidget);
        expect(find.text('합계 경험치 1,111,400 · 용문폐 1,334,796'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.byKey(const Key('plan-cost-reference-1')),
          200,
          scrollable: find.descendant(
            of: find.byKey(const Key('plan-cost-reference-sheet')),
            matching: find.byType(Scrollable),
          ),
        );
        expect(find.text('합계 경험치 9,800 · 용문폐 6,043'), findsNWidgets(2));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the elite picker offers the phases the operator has', (
      tester,
    ) async {
      final fixture = PlanKrFixture.load();
      for (final (id, phases) in [
        (PlanKrFixture.popukar, 2),
        (PlanKrFixture.twelveF, 1),
        (PlanKrFixture.exusiai, 3),
      ]) {
        await pumpPlanPage(
          tester,
          operatorService: PlanFakeOperatorService(fixture.operators),
          itemService: PlanFakeItemService(items: fixture.items),
          userDataRepository: PlanMemoryUserDataRepository(
            const UserData(
              selectedOperatorIds: [
                PlanKrFixture.exusiai,
                PlanKrFixture.popukar,
                PlanKrFixture.twelveF,
              ],
            ),
          ),
          size: _phone,
        );
        await openPlanDetail(tester, id);

        for (var elite = 0; elite < 3; elite++) {
          for (final side in ['current', 'target']) {
            expect(
              find.byKey(Key('plan-$side-elite-$elite')),
              elite < phases ? findsOneWidget : findsNothing,
              reason: '$id $side elite $elite',
            );
          }
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  });
}
