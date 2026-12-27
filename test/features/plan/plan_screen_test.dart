import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/farm/farm_sources_sheet.dart';
import 'package:arknight_nexus/features/plan/operator_plan_screen.dart';
import 'package:arknight_nexus/features/plan/plan_materials_grid.dart';
import 'package:arknight_nexus/features/plan/plan_operator_block.dart';
import 'package:arknight_nexus/features/plan/plan_screen.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'plan_fixture.dart';
import 'plan_test_support.dart';

const _phone = Size(390, 844);
const _tablet = Size(800, 1000);
const _pc = Size(1440, 900);

/// Counts how often the plan is written.
class _CountingRepository extends PlanMemoryUserDataRepository {
  _CountingRepository(super.data);

  int writes = 0;

  @override
  Future<void> write(UserData data) {
    writes++;
    return super.write(data);
  }
}

void main() {
  group('plan screen', () {
    late PlanFakeOperatorService operatorService;
    late PlanFakeItemService itemService;
    late PlanMemoryUserDataRepository userDataRepository;

    setUp(() {
      operatorService = PlanFakeOperatorService([
        planOperatorDetail('char_002_amiya', 'Amiya', 'Caster'),
        planOperatorDetail('char_003_kalts', 'Kaltsit', 'Medic'),
      ]);
      itemService = PlanFakeItemService(formulas: planSkillBookFormulas);
      userDataRepository = PlanMemoryUserDataRepository(
        const UserData(
          favorites: ['char_003_kalts'],
          selectedOperatorIds: ['char_002_amiya'],
          operatorPlans: [
            UserPlanOperator(
              operatorId: 'char_002_amiya',
              current: UserPlanOperatorState(elite: 0, level: 1),
              target: UserPlanOperatorState(
                elite: 0,
                level: 3,
                skillLevels: [2],
              ),
            ),
          ],
        ),
      );
    });

    Future<void> pump(
      WidgetTester tester, {
      Size size = const Size(1000, 2400),
      bool inShell = false,
    }) =>
        pumpPlanPage(
          tester,
          operatorService: operatorService,
          itemService: itemService,
          userDataRepository: userDataRepository,
          size: size,
          inShell: inShell,
        );

    testWidgets('lists the plan operators and shows them as tiles', (
      tester,
    ) async {
      await pump(tester);

      expect(find.text('오퍼레이터'), findsOneWidget);
      expect(find.text('종합 결과'), findsOneWidget);
      expect(find.text('선택한 오퍼레이터'), findsOneWidget);
      expect(find.text('Amiya'), findsOneWidget);
      expect(find.text('E0 Lv.1 → E0 Lv.3'), findsOneWidget);
      // Favorites are only listed while nothing is selected.
      expect(find.text('Kaltsit'), findsNothing);
      expect(find.text('★★★★★★'), findsNothing);

      await tapPlanKey(tester, 'plan-view-toggle');
      expect(find.text('현재 육성 계획에 포함된 오퍼레이터입니다.'), findsOneWidget);
      expect(find.text('★★★★★★'), findsOneWidget);
      expect(find.byType(PlanOperatorBlock), findsNothing);

      await tester.tap(find.text('Amiya'));
      await tester.pumpAndSettle();
      expect(find.byType(OperatorPlanScreen), findsOneWidget);
    });

    testWidgets('opens the operator plan from its block', (
      tester,
    ) async {
      await pump(tester);

      await openPlanDetail(tester, 'char_002_amiya');

      expect(find.byType(OperatorPlanScreen), findsOneWidget);
      expect(find.text('상태 비교'), findsOneWidget);
    });

    testWidgets('adds operators through the picker dialog', (tester) async {
      await pump(tester);

      await tester.tap(find.byKey(const Key('plan-picker-open')));
      await tester.pumpAndSettle();

      expect(find.text('오퍼레이터 선택'), findsOneWidget);
      expect(find.text('메딕'), findsOneWidget);
      expect(find.text('Kaltsit'), findsOneWidget);
      expect(find.text('추가'), findsOneWidget);
      // PC/tablet: a centred dialog, not a bottom sheet.
      expect(find.byType(BottomSheet), findsNothing);

      await tester.tap(find.text('Kaltsit'));
      await tester.pumpAndSettle();

      expect(
        (await userDataRepository.read()).selectedOperatorIds,
        ['char_002_amiya', 'char_003_kalts'],
      );
      // The picker stays open and the added operator leaves the list.
      expect(find.text('추가할 수 있는 오퍼레이터가 없습니다.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('plan-picker-close')));
      await tester.pumpAndSettle();
      expect(find.text('오퍼레이터 선택'), findsNothing);
      expect(find.text('Kaltsit'), findsOneWidget);
    });

    testWidgets('filters the picker by search text', (tester) async {
      userDataRepository.data = const UserData();
      await pump(tester);

      await tester.tap(find.byKey(const Key('plan-picker-open')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).last, 'kal');
      await tester.pumpAndSettle();

      expect(find.text('Kaltsit'), findsOneWidget);
      expect(find.text('Amiya'), findsNothing);
    });

    testWidgets('picker search matches the translated profession', (
      tester,
    ) async {
      userDataRepository.data = const UserData();
      await pump(tester);

      await tester.tap(find.byKey(const Key('plan-picker-open')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).last, '캐스터');
      await tester.pumpAndSettle();

      expect(find.text('Amiya'), findsOneWidget);
      expect(find.text('Kaltsit'), findsNothing);
    });

    testWidgets(
        'removes operators in selection mode and falls back to '
        'favorites', (tester) async {
      await pump(tester);

      await tester.tap(find.byKey(const Key('plan-selection-action')));
      await tester.pumpAndSettle();
      expect(
        find.text('제거할 오퍼레이터를 고른 뒤 상단 체크 버튼을 누르세요.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('plan-picker-open')), findsNothing);
      expect(find.byKey(const Key('plan-selection-cancel')), findsOneWidget);
      // Nothing marked yet: confirming is a no-op.
      expect(find.text('제거'), findsOneWidget);
      await tester.tap(find.byKey(const Key('plan-selection-action')));
      await tester.pumpAndSettle();
      expect(
        (await userDataRepository.read()).selectedOperatorIds,
        ['char_002_amiya'],
      );

      await tester.tap(find.text('Amiya'));
      await tester.pumpAndSettle();
      expect(find.text('1명 제거'), findsOneWidget);
      await tester.tap(find.byKey(const Key('plan-selection-action')));
      await tester.pumpAndSettle();

      final data = await userDataRepository.read();
      expect(data.selectedOperatorIds, isEmpty);
      expect(data.operatorPlans, isEmpty);
      expect(find.text('즐겨찾기 오퍼레이터'), findsOneWidget);
      expect(find.text('Kaltsit'), findsOneWidget);
      expect(find.text('+ 육성 계획에 추가'), findsOneWidget);

      // Tapping a favorite adds it to the plan.
      await tester.tap(find.text('Kaltsit'));
      await tester.pumpAndSettle();
      expect(
        (await userDataRepository.read()).selectedOperatorIds,
        ['char_003_kalts'],
      );
      expect(find.text('선택한 오퍼레이터'), findsOneWidget);
    });

    testWidgets('cancelling selection mode keeps the plan', (tester) async {
      await pump(tester);

      await tester.tap(find.byKey(const Key('plan-selection-action')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Amiya'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('plan-selection-cancel')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('plan-picker-open')), findsOneWidget);
      expect(find.byType(PlanOperatorBlock), findsOneWidget);
      expect(
        (await userDataRepository.read()).selectedOperatorIds,
        ['char_002_amiya'],
      );
    });

    testWidgets('shows the empty state without plan or favorites', (
      tester,
    ) async {
      userDataRepository.data = const UserData();
      await pump(tester);

      expect(find.text('아직 선택한 오퍼레이터가 없습니다.'), findsOneWidget);
      expect(find.byKey(const Key('plan-selection-action')), findsNothing);
    });

    testWidgets('summarizes planned costs, farming and materials', (
      tester,
    ) async {
      await pump(tester);

      await tester.tap(find.text('종합 결과'));
      await tester.pumpAndSettle();

      // Selection (trash) is only offered on the operators tab.
      expect(find.byKey(const Key('plan-selection-action')), findsNothing);
      expect(find.text('집계 오퍼레이터'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('plan-summary-count'))).data,
        '1',
      );
      expect(find.text('300'), findsOneWidget);
      expect(find.text('30'), findsOneWidget);
      expect(find.text('부족 30'), findsOneWidget);
      expect(find.text('파밍 환산'), findsOneWidget);
      expect(find.text('경험치 LS-6'), findsOneWidget);
      expect(find.text('용문폐 CE-6'), findsOneWidget);
      expect(find.text('1회 클리어'), findsNWidgets(2));
      expect(find.text('72 이성 소모'), findsOneWidget);
      expect(find.text('필요 재료'), findsOneWidget);
      expect(find.text('T3'), findsOneWidget);
      expect(find.text('Skill Book'), findsOneWidget);
      expect(
        planMaterialCounts(tester, 'Skill Book'),
        ['필요 3', '부족 2'],
      );
      expect(find.text('E0 Lv.1 → E0 Lv.3'), findsOneWidget);
      expect(find.text('상세 열기'), findsOneWidget);

      await tester.tap(find.text('상세 열기'));
      await tester.pumpAndSettle();
      expect(find.byType(OperatorPlanScreen), findsOneWidget);
    });

    testWidgets('the summary sets the EXP against the owned battle records', (
      tester,
    ) async {
      // 300 EXP and 30 LMD needed.
      itemService = PlanFakeItemService(owned: {'2001': 1, '4001': 30});
      await pump(tester);

      await tester.tap(find.text('종합 결과'));
      await tester.pumpAndSettle();

      final block = find.byKey(const Key('plan-exp-records'));
      expect(block, findsOneWidget);
      expect(
        find.descendant(of: block, matching: findPlanText('100 경험치')),
        findsOneWidget,
      );
      expect(find.text('부족 100'), findsOneWidget);
      // Only LS-6 is left to run.
      expect(find.text('경험치 LS-6'), findsOneWidget);
      expect(find.textContaining('CE-6'), findsNothing);
      expect(find.text('36 이성 소모'), findsOneWidget);
    });

    testWidgets('"all to Elite 2 Lv.60" asks first and saves every target', (
      tester,
    ) async {
      userDataRepository.data = const UserData(
        selectedOperatorIds: ['char_002_amiya', 'char_003_kalts'],
        operatorPlans: [
          UserPlanOperator(
            operatorId: 'char_002_amiya',
            current: UserPlanOperatorState(elite: 0, level: 1),
            target: UserPlanOperatorState(
              elite: 0,
              level: 3,
              skillLevels: [2],
            ),
          ),
          // Already past Elite 2 Lv.60: its current state stays the target.
          UserPlanOperator(
            operatorId: 'char_003_kalts',
            current: UserPlanOperatorState(elite: 2, level: 70),
            target: UserPlanOperatorState(elite: 2, level: 90),
          ),
        ],
      );
      await pump(tester);

      await tester.tap(find.byKey(const Key('plan-bulk-elite2')));
      await tester.pumpAndSettle();
      expect(find.text('전원을 정예화 2 Lv.60으로'), findsOneWidget);
      expect(find.textContaining('오퍼레이터 2명의 목표'), findsOneWidget);

      // Cancelling changes nothing.
      await tester.tap(find.byKey(const Key('plan-confirm-cancel')));
      await tester.pumpAndSettle();
      UserPlanOperator stored(String id) =>
          userDataRepository.data.operatorPlans
              .singleWhere((plan) => plan.operatorId == id);
      expect(stored('char_002_amiya').target.level, 3);
      expect(find.byKey(const Key('plan-bulk-notice')), findsNothing);

      await tester.tap(find.byKey(const Key('plan-bulk-elite2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('plan-confirm-apply')));
      await tester.pumpAndSettle();

      final amiya = stored('char_002_amiya');
      expect((amiya.target.elite, amiya.target.level), (2, 60));
      // Skill targets are not part of this preset.
      expect(amiya.target.skillLevels.first, 2);
      final kaltsit = stored('char_003_kalts');
      expect((kaltsit.target.elite, kaltsit.target.level), (2, 70));
      expect(find.text('2명의 목표를 바꿨습니다.'), findsOneWidget);

      // The summary counts the new targets.
      await tester.tap(find.text('종합 결과'));
      await tester.pumpAndSettle();
      expect(find.text('E0 Lv.1 → E2 Lv.60'), findsOneWidget);
      expect(find.text('E2 Lv.70 → E2 Lv.70'), findsOneWidget);
    });

    testWidgets('"max everything" sets every target to the maximum once', (
      tester,
    ) async {
      await pump(tester);

      await tester.tap(find.byKey(const Key('plan-bulk-max')));
      await tester.pumpAndSettle();
      expect(find.text('전원을 최대 육성으로'), findsOneWidget);
      await tester.tap(find.byKey(const Key('plan-confirm-apply')));
      await tester.pumpAndSettle();

      final plan = userDataRepository.data.operatorPlans.single;
      expect((plan.target.elite, plan.target.level), (2, 90));
      expect(plan.target.skillLevels.first, 10);
      expect((plan.current.elite, plan.current.level), (0, 1));
      expect(find.text('1명의 목표를 바꿨습니다.'), findsOneWidget);

      // A second time there is nothing left to change.
      await tester.tap(find.byKey(const Key('plan-bulk-max')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('plan-confirm-apply')));
      await tester.pumpAndSettle();
      expect(
        find.text('바꿀 목표가 없습니다. 모두 이미 그렇게 설정되어 있습니다.'),
        findsOneWidget,
      );
    });

    testWidgets('a bulk action saves all operators with one write', (
      tester,
    ) async {
      final repository = _CountingRepository(
        const UserData(
          selectedOperatorIds: ['char_002_amiya', 'char_003_kalts'],
        ),
      );
      userDataRepository = repository;
      await pump(tester);

      await tester.tap(find.byKey(const Key('plan-bulk-max')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('plan-confirm-apply')));
      await tester.pumpAndSettle();

      expect(find.text('2명의 목표를 바꿨습니다.'), findsOneWidget);
      expect(
        [for (final plan in repository.data.operatorPlans) plan.target.level],
        [90, 90],
      );
      expect(repository.writes, 1);
    });

    testWidgets('a bulk action counts only the operators it changes', (
      tester,
    ) async {
      // KR costs: 12F has one phase (its default target is already the
      // maximum), Popukar stops at Elite 1, neither has a saved plan.
      final fixture = PlanKrFixture.load();
      userDataRepository.data = const UserData(
        selectedOperatorIds: [
          PlanKrFixture.exusiai,
          PlanKrFixture.popukar,
          PlanKrFixture.twelveF,
        ],
      );
      await pumpPlanPage(
        tester,
        operatorService: PlanFakeOperatorService(fixture.operators),
        itemService: PlanFakeItemService(items: fixture.items),
        userDataRepository: userDataRepository,
      );

      await tester.tap(find.byKey(const Key('plan-bulk-elite2')));
      await tester.pumpAndSettle();
      expect(find.textContaining('오퍼레이터 3명의 목표'), findsOneWidget);
      await tester.tap(find.byKey(const Key('plan-confirm-apply')));
      await tester.pumpAndSettle();

      // Exusiai goes from the default Elite 2 Lv.90 to Lv.60; Popukar's
      // default is already its last phase at the cap, 12F's too.
      expect(find.text('1명의 목표를 바꿨습니다.'), findsOneWidget);
      final plan = userDataRepository.data.operatorPlans.single;
      expect(plan.operatorId, PlanKrFixture.exusiai);
      expect((plan.target.elite, plan.target.level), (2, 60));

      await tester.tap(find.byKey(const Key('plan-bulk-max')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('plan-confirm-apply')));
      await tester.pumpAndSettle();

      // Exusiai's level, skills and modules; Popukar's skill level 7.
      expect(find.text('2명의 목표를 바꿨습니다.'), findsOneWidget);
      final byId = {
        for (final plan in userDataRepository.data.operatorPlans)
          plan.operatorId: plan,
      };
      expect(byId.keys, {PlanKrFixture.exusiai, PlanKrFixture.popukar});
      expect(byId[PlanKrFixture.exusiai]!.target.skillLevels, [10, 10, 10]);
      final popukar = byId[PlanKrFixture.popukar]!.target;
      expect((popukar.elite, popukar.level), (1, 55));
      expect(popukar.skillLevels, [7, 7, 7]);
    });

    testWidgets('a failed bulk save says so', (tester) async {
      await pump(tester);
      userDataRepository.failWrites = true;

      await tester.tap(find.byKey(const Key('plan-bulk-max')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('plan-confirm-apply')));
      await tester.pumpAndSettle();

      expect(find.textContaining('disk full'), findsOneWidget);
      expect(userDataRepository.data.operatorPlans.single.target.level, 3);
      // The buttons work again.
      expect(
        tester
            .widget<RdButton>(find.byKey(const Key('plan-bulk-max')))
            .onPressed,
        isNotNull,
      );
    });

    testWidgets('the bulk actions hide in selection mode and without a plan', (
      tester,
    ) async {
      await pump(tester);
      expect(find.byKey(const Key('plan-bulk-max')), findsOneWidget);

      await tester.tap(find.byKey(const Key('plan-selection-action')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('plan-bulk-max')), findsNothing);
      expect(find.byKey(const Key('plan-bulk-elite2')), findsNothing);

      // Removing the only operator leaves the favorites, not a plan.
      await tester.tap(find.text('Amiya'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('plan-selection-action')));
      await tester.pumpAndSettle();
      expect(find.text('즐겨찾기 오퍼레이터'), findsOneWidget);
      expect(find.byKey(const Key('plan-bulk-max')), findsNothing);
    });

    testWidgets('the summary follows a save of the operator page above it', (
      tester,
    ) async {
      await pump(tester);

      await tester.tap(find.text('종합 결과'));
      await tester.pumpAndSettle();
      expect(find.text('E0 Lv.1 → E0 Lv.3'), findsOneWidget);

      await tester.tap(find.text('상세 열기'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('plan-target-level')),
          matching: find.byType(EditableText),
        ),
        '4',
      );
      // Back before the autosave debounce ends: the page saves as it closes.
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byTooltip('육성 계획으로 돌아가기'));
      await tester.pumpAndSettle();

      expect(userDataRepository.data.operatorPlans.single.target.level, 4);
      expect(find.text('E0 Lv.1 → E0 Lv.4'), findsOneWidget);
    });

    testWidgets('a summary material opens its sources in place', (
      tester,
    ) async {
      await pump(tester);

      await tester.tap(find.text('종합 결과'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Skill Book 획득처 보기'));
      await tester.pumpAndSettle();

      final sheet =
          tester.widget<FarmSourcesSheet>(find.byType(FarmSourcesSheet));
      expect((sheet.itemId, sheet.need), ('skill_book', 3));
      expect(find.byType(PlanScreen), findsOneWidget);
    });

    testWidgets('shows validation errors in the summary', (tester) async {
      userDataRepository.data = const UserData(
        selectedOperatorIds: ['char_002_amiya'],
        operatorPlans: [
          UserPlanOperator(
            operatorId: 'char_002_amiya',
            current: UserPlanOperatorState(elite: 0, level: 10),
            target: UserPlanOperatorState(elite: 0, level: 3),
          ),
        ],
      );
      await pump(tester);

      await tester.tap(find.text('종합 결과'));
      await tester.pumpAndSettle();

      expect(find.text('입력 확인 필요'), findsOneWidget);
      expect(find.text('Amiya: 초기 정예화·레벨이 목표보다 높습니다.'), findsOneWidget);
    });

    testWidgets('expands workshop recipes in the summary', (tester) async {
      await pump(tester);

      await tester.tap(find.text('종합 결과'));
      await tester.pumpAndSettle();
      expect(find.text('조합식 펼쳐보기'), findsOneWidget);

      await tester.tap(find.byType(PlanRecipeSwitch));
      await tester.pumpAndSettle();

      expect(find.text('원본 재료 보기'), findsOneWidget);
      expect(find.text('Skill Book'), findsNothing);
      expect(find.text('Skill Page'), findsOneWidget);
      expect(find.text('T2'), findsOneWidget);
      expect(
        planMaterialCounts(tester, 'Skill Page'),
        ['필요 6', '부족 6'],
      );
    });

    testWidgets('a region switch reloads and turns the recipe expansion off', (
      tester,
    ) async {
      await pump(tester);

      await tester.tap(find.text('종합 결과'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(PlanRecipeSwitch));
      await tester.pumpAndSettle();
      expect(
        tester.widget<PlanRecipeSwitch>(find.byType(PlanRecipeSwitch)).value,
        isTrue,
      );

      final container = ProviderScope.containerOf(
        tester.element(find.byType(PlanScreen)),
      );
      container.read(regionProvider.notifier).state = RegionCode.en;
      await tester.pumpAndSettle();

      expect(find.text('Summary'), findsOneWidget);
      expect(find.text('Expand Recipes'), findsOneWidget);
      expect(
        tester.widget<PlanRecipeSwitch>(find.byType(PlanRecipeSwitch)).value,
        isFalse,
      );
      expect(find.text('Skill Book'), findsOneWidget);
    });

    testWidgets('shows the empty summary state', (tester) async {
      userDataRepository.data = const UserData();
      await pump(tester);

      await tester.tap(find.text('종합 결과'));
      await tester.pumpAndSettle();

      expect(find.text('종합할 오퍼레이터가 없습니다.'), findsOneWidget);
    });

    testWidgets('shows the load error with a retry', (tester) async {
      operatorService.failList = true;
      await pump(tester);

      expect(find.text('육성 계획을 불러오지 못했습니다.'), findsOneWidget);
      expect(find.textContaining('list failed'), findsOneWidget);

      operatorService.failList = false;
      await tester.tap(find.text('다시 불러오기'));
      await tester.pumpAndSettle();
      expect(find.text('Amiya'), findsOneWidget);
    });

    for (final (label, size) in [
      ('phone', _phone),
      ('tablet', _tablet),
      ('PC', _pc),
    ]) {
      testWidgets('lays out on $label inside the shell', (tester) async {
        await pump(tester, size: size, inShell: true);

        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('plan-picker-open')), findsOneWidget);
        expect(find.byKey(const Key('plan-selection-action')), findsOneWidget);
        expect(find.text('Amiya'), findsOneWidget);

        // The bulk actions and their confirmation.
        expect(find.byKey(const Key('plan-bulk-elite2')), findsOneWidget);
        await tester.tap(find.byKey(const Key('plan-bulk-max')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('전원을 최대 육성으로'), findsOneWidget);
        // A dialog at every size, never a bottom sheet.
        expect(find.byType(BottomSheet), findsNothing);
        await tester.tap(find.byKey(const Key('plan-confirm-cancel')));
        await tester.pumpAndSettle();

        // Selection mode header (confirm + cancel) fits as well.
        await tester.tap(find.byKey(const Key('plan-selection-action')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Amiya'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('1명 제거'), findsOneWidget);
        await tester.tap(find.byKey(const Key('plan-selection-cancel')));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('plan-picker-open')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('오퍼레이터 선택'), findsOneWidget);
        // Phones get a bottom sheet, PC a centred dialog.
        expect(
          find.byType(BottomSheet),
          size == _phone ? findsOneWidget : findsNothing,
        );
        await tester.tap(find.byKey(const Key('plan-picker-close')));
        await tester.pumpAndSettle();

        await tester.tap(find.text('종합 결과'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('필요 재료'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('상세 열기'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('상세 열기'), findsOneWidget);
      });
    }

    for (final (label, size) in [('phone', _phone), ('PC', _pc)]) {
      testWidgets('an unreleased operator carries its badge on $label', (
        tester,
      ) async {
        // Shown with the CN name until the region releases them.
        operatorService = PlanFakeOperatorService([
          planOperatorDetail(
            'char_4152_morphs',
            '莫菲丝',
            'Caster',
            unreleasedSource: 'cn',
          ),
          planOperatorDetail('char_003_kalts', 'Kaltsit', 'Medic'),
          planOperatorDetail(
            'char_4999_later',
            '后来者',
            'Medic',
            unreleasedSource: 'cn',
          ),
        ]);
        userDataRepository.data = const UserData(
          selectedOperatorIds: ['char_4152_morphs', 'char_003_kalts'],
        );
        await pump(tester, size: size, inShell: true);
        expect(tester.takeException(), isNull);

        // The tile: the source region's code, as in the operator list.
        final onTile = find.byKey(
          const ValueKey('plan-unreleased-char_4152_morphs'),
        );
        expect(onTile, findsOneWidget);
        expect(
          find.descendant(of: onTile, matching: find.text('CN')),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel('莫菲丝 (미실장 · CN) 편집 열기'),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('plan-unreleased-char_003_kalts')),
          findsNothing,
        );

        // The picker row.
        await tester.tap(find.byKey(const Key('plan-picker-open')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          find.descendant(
            of: find.byKey(
              const ValueKey('plan-picker-unreleased-char_4999_later'),
            ),
            matching: find.text('미실장 · CN'),
          ),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('plan-picker-close')));
        await tester.pumpAndSettle();

        // The route row of the summary.
        await tester.tap(find.text('종합 결과'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          find.descendant(
            of: find.byKey(
              const ValueKey('plan-route-unreleased-char_4152_morphs'),
            ),
            matching: find.text('미실장 · CN'),
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('plan-route-unreleased-char_003_kalts')),
          findsNothing,
        );
      });
    }

    testWidgets('phone layout shows favorites with the short add hint', (
      tester,
    ) async {
      userDataRepository.data = const UserData(favorites: ['char_003_kalts']);
      await pump(tester, size: _phone, inShell: true);

      expect(tester.takeException(), isNull);
      expect(find.text('+ 추가'), findsOneWidget);
      await tester.tap(find.text('Kaltsit'));
      await tester.pumpAndSettle();
      expect(
        (await userDataRepository.read()).selectedOperatorIds,
        ['char_003_kalts'],
      );
    });
  });
}
