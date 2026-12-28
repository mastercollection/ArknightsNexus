import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/plan/operator_plan_screen.dart';
import 'package:arknight_nexus/features/plan/plan_picture_sheet.dart';
import 'package:arknight_nexus/features/plan/plan_screen.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/services/normalizers/packs/operator_forms_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/preview_pack.dart';
import 'package:arknight_nexus/services/plan_cost_service.dart';
import 'package:arknight_nexus/services/plan_share_code.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'plan_forms_fixture.dart';
import 'plan_test_support.dart';

const _phone = Size(390, 844);
const _pc = Size(1440, 900);
const _costService = DartPlanCostService();
const _amiya = PlanFormsFixture.amiya;
const _guard = PlanFormsFixture.guard;
const _medic = PlanFormsFixture.medic;
const _shu = PlanFormsFixture.shu;

const _formArt = [_guard, _medic];
const _ahead = PlanFormsFixture.aheadModule;

/// The forms of an operator and the modules of a region ahead on the plan
/// pages, with KR data.
void main() {
  late PlanFormsFixture fixture;
  late PlanMemoryUserDataRepository repository;

  setUp(() {
    fixture = PlanFormsFixture.load();
    repository = PlanMemoryUserDataRepository(const UserData());
  });

  UserPlanOperator defaultPlan(String id) =>
      _costService.createDefaultPlanOperator(fixture.detail(id));

  /// Shu untrained, with her module of CN planned to [stage].
  UserPlanOperator shuPlan(int stage) {
    final plan = defaultPlan(_shu);
    return plan.copyWith(
      target: plan.target.withModuleStage(_ahead, targetStage: stage),
    );
  }

  void save(List<UserPlanOperator> plans) => repository.data = UserData(
        selectedOperatorIds: [for (final plan in plans) plan.operatorId],
        operatorPlans: plans,
      );

  UserPlanOperator saved(String id) =>
      repository.data.operatorPlans.firstWhere((plan) => plan.operatorId == id);

  Future<void> pump(
    WidgetTester tester, {
    Size size = _phone,
    String? location,
    bool? unreleased,
  }) =>
      pumpPlanPage(
        tester,
        operatorService: PlanFakeOperatorService(fixture.operators),
        itemService: PlanFakeItemService(items: fixture.items),
        userDataRepository: repository,
        size: size,
        location: location,
        overrides: [
          packServiceProvider.overrideWithValue(fixture.packs),
          if (unreleased != null)
            includeUnreleasedProvider.overrideWithValue(unreleased),
        ],
      );

  Finder key(String value) => find.byKey(ValueKey(value));

  /// The pictures of operators on the screen.
  Set<String> portraits(WidgetTester tester) => {
        for (final portrait
            in tester.widgetList<RdPortrait>(find.byType(RdPortrait)))
          portrait.charId,
      };

  Future<void> goBack(WidgetTester tester) async {
    final button = find.byTooltip('육성 계획으로 돌아가기');
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  /// Lets the autosave of an edit happen.
  Future<void> settleSave(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  for (final size in [_phone, _pc]) {
    group('at $size', () {
      testWidgets('a planned form has a block with masteries and modules only',
          (tester) async {
        save([defaultPlan(_amiya), defaultPlan(_guard)]);
        await pump(tester, size: size);

        expect(key('plan-operator-$_amiya'), findsOneWidget);
        expect(find.text('가드 · M0/M0 → M0/M0 · 모듈 3'), findsOneWidget);

        await tapPlanKey(tester, 'plan-operator-$_guard');
        expect(key('plan-step-$_guard-mastery-0-3'), findsOneWidget);
        expect(key('plan-step-$_guard-module-1-3'), findsOneWidget);
        expect(key('plan-block-target-level-$_guard'), findsNothing);
        expect(key('plan-step-$_guard-skill-0-7'), findsNothing);

        await tapPlanKey(tester, 'plan-step-$_guard-mastery-0-3');
        await settleSave(tester);
        expect(find.text('가드 · M0/M0 → M3/M0 · 모듈 3'), findsOneWidget);
        expect(saved(_guard).target.skillLevels.first, 10);
        expect(tester.takeException(), isNull);
      });

      testWidgets('the page of a form leads to its base and back',
          (tester) async {
        save([defaultPlan(_amiya)]);
        await pump(tester, size: size, location: '/plan/$_guard');

        expect(find.text('아미야 (가드)'), findsWidgets);
        expect(key('plan-target-elite'), findsNothing);
        expect(key('plan-target-level'), findsNothing);
        expect(key('plan-target-skill-level'), findsNothing);
        expect(key('plan-target-mastery-0'), findsOneWidget);
        expect(key('plan-target-module-uniequip_002_amiya2'), findsOneWidget);

        await tapPlanKey(tester, 'plan-target-max');
        await settleSave(tester);
        expect(saved(_guard).target.skillLevels.take(2), [10, 10]);

        await tapPlanKey(tester, 'plan-open-base');
        final page = find.byType(OperatorPlanScreen).last;
        expect(tester.widget<OperatorPlanScreen>(page).operatorId, _amiya);
        expect(key('plan-target-elite'), findsOneWidget);
        // Her own module, none of those of her forms.
        expect(key('plan-target-module-uniequip_002_amiya'), findsOneWidget);
        expect(key('plan-target-module-uniequip_002_amiya2'), findsNothing);
        expect(key('plan-open-form-$_guard'), findsOneWidget);

        await tapPlanKey(tester, 'plan-open-form-$_medic');
        expect(
          tester
              .widget<OperatorPlanScreen>(find.byType(OperatorPlanScreen).last)
              .operatorId,
          _medic,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('the plan of a form leads to the page of the form',
          (tester) async {
        save([defaultPlan(_guard)]);
        await pump(tester, size: size);
        await openPlanDetail(tester, _guard);
        await tapPlanKey(tester, 'plan-open-operator');
        expect(find.text('operator:$_guard'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(OperatorPlanScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('going to a form and back leaves one page of the plan',
          (tester) async {
        save([defaultPlan(_amiya), defaultPlan(_guard)]);
        await pump(tester, size: size);
        await openPlanDetail(tester, _amiya);
        final level = saved(_amiya).target.skillLevels.first;
        await tester.ensureVisible(key('plan-target-mastery-0-1'));
        await tester.pumpAndSettle();
        await tester.tap(key('plan-target-mastery-0-1'));
        await tester.pump();
        await tester.ensureVisible(key('plan-open-form-$_guard'));
        await tester.pump();
        // Still waiting to be stored when the page of the form opens.
        expect(level, isNot(8));
        expect(saved(_amiya).target.skillLevels.first, level);
        await tester.tap(key('plan-open-form-$_guard'));
        await tester.pumpAndSettle();
        expect(saved(_amiya).target.skillLevels.first, 8);
        await tapPlanKey(tester, 'plan-open-base');
        await tapPlanKey(tester, 'plan-target-elite-1');
        await settleSave(tester);
        expect(saved(_amiya).target.elite, 1);

        // Back is the plan, not an older page of the same operator.
        await goBack(tester);
        expect(find.byType(OperatorPlanScreen), findsNothing);
        expect(find.byType(PlanScreen), findsOneWidget);

        await openPlanDetail(tester, _amiya);
        await tapPlanKey(tester, 'plan-target-mastery-0-3');
        await settleSave(tester);
        expect(saved(_amiya).target.elite, 1);
        expect(saved(_amiya).target.skillLevels.first, 10);
        expect(tester.takeException(), isNull);
      });

      testWidgets('the picker offers the forms next to their base',
          (tester) async {
        await pump(tester, size: size);
        await tapPlanKey(tester, 'plan-picker-open');

        expect(find.text('아미야'), findsNWidgets(3));
        expect(portraits(tester), containsAll(<String>[_amiya, ..._formArt]));
        await tester.tap(find.text('가드'));
        await tester.pumpAndSettle();
        await tester.tap(key('plan-picker-close'));
        await tester.pumpAndSettle();

        expect(repository.data.selectedOperatorIds, [_guard]);
        expect(key('plan-operator-$_guard'), findsOneWidget);
      });

      testWidgets('a module of a region ahead is offered with its badge',
          (tester) async {
        save([defaultPlan(_shu)]);
        await pump(tester, size: size, location: '/plan/$_shu');

        expect(key('plan-target-module-$_ahead'), findsOneWidget);
        expect(key('plan-module-unreleased-$_ahead'), findsOneWidget);
        expect(find.text('好时节'), findsOneWidget);
        // Offered, not planned: it costs nothing yet.
        expect(key('plan-ahead-included'), findsNothing);

        await tapPlanKey(tester, 'plan-target-module-$_ahead-3');
        await settleSave(tester);
        expect(key('plan-ahead-included'), findsOneWidget);
        expect(saved(_shu).target.module(_ahead)?.targetStage, 3);
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('a page under another one takes over what that one saved',
      (tester) async {
    save([defaultPlan(_amiya)]);
    await pump(tester, location: '/plan/$_amiya');
    GoRouter.of(tester.element(find.byType(OperatorPlanScreen)))
        .push('/plan/$_amiya');
    await tester.pumpAndSettle();
    await tapPlanKey(tester, 'plan-target-elite-1');
    await settleSave(tester);
    final edited = saved(_amiya).target;
    expect(edited.elite, 1);

    await goBack(tester);
    await tapPlanKey(tester, 'plan-target-mastery-0-3');
    await settleSave(tester);
    expect(saved(_amiya).target.elite, 1);
    expect(saved(_amiya).target.level, edited.level);
    expect(saved(_amiya).target.skillLevels.first, 10);
  });

  testWidgets('an edit that cannot be saved keeps its page open',
      (tester) async {
    save([defaultPlan(_amiya)]);
    await pump(tester, location: '/plan/$_amiya');

    /// Waits until the message of a failed save is gone from over the links.
    Future<void> messageGone() async {
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    }

    repository.failWrites = true;
    await tapPlanKey(tester, 'plan-target-elite-1');
    await messageGone();
    await tapPlanKey(tester, 'plan-open-form-$_guard');
    await messageGone();
    expect(
      tester
          .widget<OperatorPlanScreen>(find.byType(OperatorPlanScreen))
          .operatorId,
      _amiya,
    );

    repository.failWrites = false;
    await tapPlanKey(tester, 'plan-open-form-$_guard');
    expect(saved(_amiya).target.elite, 1);
    expect(
      tester
          .widget<OperatorPlanScreen>(find.byType(OperatorPlanScreen))
          .operatorId,
      _guard,
    );
  });

  testWidgets('with unreleased content off only a planned module is there',
      (tester) async {
    save([defaultPlan(_shu)]);
    await pump(tester, location: '/plan/$_shu', unreleased: false);
    expect(key('plan-target-module-uniequip_002_shu'), findsOneWidget);
    expect(key('plan-target-module-$_ahead'), findsNothing);
    expect(find.text('好时节'), findsNothing);
  });

  testWidgets('a planned module of a region ahead stays with the setting off',
      (tester) async {
    save([shuPlan(3)]);
    await pump(tester, location: '/plan/$_shu', unreleased: false);
    expect(key('plan-target-module-$_ahead'), findsOneWidget);
    expect(key('plan-module-unreleased-$_ahead'), findsOneWidget);
    expect(key('plan-ahead-included'), findsOneWidget);

    // Taken back by mistake, it can be set again.
    await tapPlanKey(tester, 'plan-target-module-$_ahead-0');
    await settleSave(tester);
    expect(key('plan-ahead-included'), findsNothing);
    expect(key('plan-target-module-$_ahead'), findsOneWidget);
  });

  testWidgets('the plan page names what is for modules of a region ahead',
      (tester) async {
    save([shuPlan(3)]);
    await pump(tester, size: _pc, unreleased: false);

    final panel = key('plan-totals-panel');
    final notice =
        find.descendant(of: panel, matching: key('plan-ahead-included'));
    expect(notice, findsOneWidget);
    expect(
      find.descendant(of: notice, matching: find.text('미실장 · CN')),
      findsOneWidget,
    );

    await tapPlanKey(tester, 'plan-operator-$_shu');
    expect(key('plan-step-$_shu-module-2-3'), findsOneWidget);
    expect(key('plan-step-$_shu-module-1-3'), findsOneWidget);
  });

  group('an old plan of Amiya with the modules of her forms', () {
    /// As the app before the plans of the forms made it.
    UserPlanOperator oldPlan() => _costService.createDefaultPlanOperator(
          fixture.operators.firstWhere((operator) => operator.id == _amiya),
        );

    Map<String, int> targetsOf(String id) => {
          for (final module in saved(id).target.modules)
            if (module.targetStage > 0) module.moduleId: module.targetStage,
        };

    for (final location in ['/plan', '/plan/$_amiya']) {
      testWidgets('gives them plans of their own at $location', (tester) async {
        save([oldPlan()]);
        await pump(tester, location: location);

        expect(
          repository.data.selectedOperatorIds,
          [_amiya, _guard, _medic],
        );
        expect(targetsOf(_amiya), {'uniequip_002_amiya': 3});
        expect(targetsOf(_guard), {'uniequip_002_amiya2': 3});
        expect(targetsOf(_medic), {'uniequip_002_amiya3': 3});
        if (location == '/plan') {
          for (final id in [_amiya, _guard, _medic]) {
            expect(key('plan-operator-$id'), findsOneWidget);
          }
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('keeps them through an edit until the forms can be loaded',
        (tester) async {
      save([oldPlan()]);
      fixture.packs.down.addAll([operatorFormsPack.id, previewPack.id]);
      await pump(tester, location: '/plan/$_amiya');

      expect(key('plan-ahead-missing'), findsOneWidget);
      await tapPlanKey(tester, 'plan-target-elite-0');
      await settleSave(tester);
      expect(saved(_amiya).target.elite, 0);
      expect(targetsOf(_amiya), {
        'uniequip_002_amiya': 3,
        'uniequip_002_amiya2': 3,
        'uniequip_002_amiya3': 3,
      });

      fixture.packs.down.clear();
      await tapPlanKey(tester, 'plan-packs-retry');
      expect(key('plan-ahead-missing'), findsNothing);
      expect(targetsOf(_amiya), {'uniequip_002_amiya': 3});
      expect(targetsOf(_guard), {'uniequip_002_amiya2': 3});
      expect(targetsOf(_medic), {'uniequip_002_amiya3': 3});
    });
  });

  group('while the modules of the region ahead cannot be loaded', () {
    testWidgets('an edit keeps the planned one, and a retry its cost',
        (tester) async {
      save([shuPlan(3)]);
      fixture.packs.down.add(previewPack.id);
      await pump(tester, location: '/plan/$_shu');

      expect(key('plan-ahead-missing'), findsOneWidget);
      expect(key('plan-target-module-$_ahead'), findsNothing);
      await tapPlanKey(tester, 'plan-target-elite-0');
      await settleSave(tester);
      expect(saved(_shu).target.elite, 0);
      expect(saved(_shu).target.module(_ahead)?.targetStage, 3);

      fixture.packs.down.clear();
      await tapPlanKey(tester, 'plan-packs-retry');
      expect(key('plan-ahead-missing'), findsNothing);
      expect(key('plan-ahead-included'), findsOneWidget);
      expect(key('plan-target-module-$_ahead'), findsOneWidget);
      expect(saved(_shu).target.module(_ahead)?.targetStage, 3);
    });

    testWidgets('so does a bulk action', (tester) async {
      save([shuPlan(2)]);
      fixture.packs.down.add(previewPack.id);
      await pump(tester, size: _pc);

      expect(key('plan-ahead-missing'), findsOneWidget);
      await tapPlanKey(tester, 'plan-bulk-max');
      await tester.tap(find.text('적용').last);
      await tester.pumpAndSettle();
      expect(saved(_shu).target.level, 90);
      expect(saved(_shu).target.module(_ahead)?.targetStage, 2);

      fixture.packs.down.clear();
      await tapPlanKey(tester, 'plan-packs-retry');
      expect(key('plan-ahead-missing'), findsNothing);
      expect(key('plan-ahead-included'), findsOneWidget);
    });
  });

  testWidgets('a form that cannot be looked up is said to be missing',
      (tester) async {
    save([defaultPlan(_amiya), defaultPlan(_guard)]);
    fixture.packs.down.add(operatorFormsPack.id);
    await pump(tester);

    expect(key('plan-operators-failed'), findsOneWidget);
    expect(key('plan-operator-$_amiya'), findsOneWidget);
    expect(key('plan-operator-$_guard'), findsNothing);
    // A code would lack it.
    await tapPlanKey(tester, 'plan-share');
    expect(key('plan-share-none'), findsOneWidget);
    // A picture says so itself.
    await tapPlanKey(tester, 'plan-share-picture');
    expect(
      find.descendant(
        of: find.byType(PlanPicture),
        matching: find.textContaining('오퍼레이터 1명의 데이터를 불러오지 못해'),
      ),
      findsOneWidget,
    );
    await tapPlanKey(tester, 'plan-picture-close');

    fixture.packs.down.clear();
    await tapPlanKey(tester, 'plan-packs-retry');
    expect(key('plan-operators-failed'), findsNothing);
    expect(key('plan-operator-$_guard'), findsOneWidget);
    expect(repository.data.selectedOperatorIds, [_amiya, _guard]);
    await tapPlanKey(tester, 'plan-share');
    await tapPlanKey(tester, 'plan-share-picture');
    expect(key('plan-picture-missing'), findsNothing);
  });

  testWidgets('a shared plan brings a form and a module of a region ahead',
      (tester) async {
    PlanShareEntry entry(UserPlanOperator plan) => PlanShareEntry.of(
          _costService,
          fixture.detail(plan.operatorId),
          plan,
        );
    final guard = fixture.detail(_guard);
    final code = encodePlanShareCode([
      entry(_costService.maximizePlanTarget(guard, defaultPlan(_guard))),
      entry(shuPlan(1)),
    ]);
    await pump(tester, location: '/plan?p=$code');

    final row = key('plan-import-row-$_guard');
    expect(row, findsOneWidget);
    expect(
      find.descendant(of: row, matching: find.text('가드 · M3/M3 · 모듈 3')),
      findsOneWidget,
    );
    expect(find.text('모듈: 미실장 · CN'), findsOneWidget);
    await tapPlanKey(tester, 'plan-import-merge');
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(repository.data.selectedOperatorIds, [_guard, _shu]);
    expect(saved(_shu).target.module(_ahead)?.targetStage, 1);
    expect(saved(_guard).target.skillLevels.take(2), [10, 10]);
  });

  testWidgets('an old shared plan of Amiya brings her forms', (tester) async {
    final before =
        fixture.operators.firstWhere((operator) => operator.id == _amiya);
    final code = encodePlanShareCode([
      PlanShareEntry.of(
        _costService,
        before,
        _costService.createDefaultPlanOperator(before),
      ),
    ]);
    await pump(tester, location: '/plan?p=$code');

    for (final id in [_amiya, _guard, _medic]) {
      expect(key('plan-import-row-$id'), findsOneWidget);
    }
    await tapPlanKey(tester, 'plan-import-merge');
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(repository.data.selectedOperatorIds, [_amiya, _guard, _medic]);
    expect(
      saved(_medic).target.module('uniequip_002_amiya3')?.targetStage,
      3,
    );
  });

  testWidgets('the tiles of the forms show their class', (tester) async {
    save([defaultPlan(_amiya), defaultPlan(_guard), defaultPlan(_medic)]);
    await pump(tester);
    expect(portraits(tester), {_amiya, ..._formArt});
    ProviderScope.containerOf(tester.element(find.byType(PlanScreen)))
        .read(planTilesProvider.notifier)
        .state = true;
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: key('plan-operator-$_guard'),
        matching: find.text('가드'),
      ),
      findsOneWidget,
    );
    expect(portraits(tester), {_amiya, ..._formArt});

    await tapPlanKey(tester, 'plan-share');
    await tapPlanKey(tester, 'plan-share-picture');
    final pictured = find.descendant(
      of: find.byType(PlanPicture),
      matching: find.byType(RdPortrait),
    );
    expect(
      [
        for (final portrait in tester.widgetList<RdPortrait>(pictured))
          portrait.charId,
      ],
      [_amiya, ..._formArt],
    );
  });
}
