import 'package:arknight_nexus/domain/account_profile.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/farm/farm_sources_sheet.dart';
import 'package:arknight_nexus/features/plan/plan_screen.dart';
import 'package:arknight_nexus/features/plan/plan_widgets.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/services/plan_cost_service.dart';
import 'package:arknight_nexus/services/plan_share_code.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../farm/farm_test_support.dart';
import 'plan_fixture.dart';
import 'plan_test_support.dart';

const _phone = Size(390, 844);
const _pc = Size(1440, 900);
const _angel = PlanKrFixture.exusiai;
const _scoot = PlanKrFixture.windscoot;
const _service = DartPlanCostService();

void main() {
  late PlanMemoryUserDataRepository repository;

  Future<void> pump(
    WidgetTester tester, {
    required UserData data,
    Size size = _phone,
    String? location,
    bool farm = false,
    Map<String, int> owned = const {},
    List<Override> overrides = const [],
    String? unreleased,
  }) async {
    final fixture = PlanKrFixture.load(owned: owned);
    repository = PlanMemoryUserDataRepository(data);
    await pumpPlanPage(
      tester,
      operatorService: PlanFakeOperatorService([
        ...fixture.operators,
        if (unreleased != null)
          planOperatorDetail(
            unreleased,
            '莫菲丝',
            'Medic',
            unreleasedSource: 'cn',
          ),
      ]),
      itemService: PlanFakeItemService(
        items: fixture.items,
        formulas: fixture.formulas,
      ),
      userDataRepository: repository,
      size: size,
      inShell: true,
      location: location,
      snapshot: farm ? loadFarmSnapshot() : null,
      matrix: farm ? loadFarmMatrix() : null,
      overrides: overrides,
    );
  }

  Future<void> save(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pumpAndSettle();
  }

  UserPlanOperator stored(String id) =>
      repository.data.operatorPlans.firstWhere((plan) => plan.operatorId == id);

  Finder inStep(String key, Finder matching) =>
      find.descendant(of: find.byKey(ValueKey(key)), matching: matching);

  String planCode({bool unknown = false}) {
    final fixture = PlanKrFixture.load();
    PlanShareEntry max(String id) {
      final detail = fixture.operator(id);
      return PlanShareEntry.of(
        _service,
        detail,
        _service.maximizePlanTarget(
          detail,
          _service.createDefaultPlanOperator(detail),
        ),
      );
    }

    return encodePlanShareCode([
      max(_scoot),
      max(PlanKrFixture.popukar),
      if (unknown)
        const PlanShareEntry(operatorId: 'char_9999_none', elite: 2, level: 1),
    ]);
  }

  /// Collects what the page copies; with [fails] the clipboard refuses.
  List<String> mockClipboard(WidgetTester tester, {bool fails = false}) {
    final copied = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        if (fails) {
          throw PlatformException(code: 'denied');
        }
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    return copied;
  }

  String location(WidgetTester tester) =>
      GoRouter.of(tester.element(find.byType(PlanScreen)))
          .routerDelegate
          .currentConfiguration
          .uri
          .toString();

  for (final (label, size) in [('phone', _phone), ('PC', _pc)]) {
    testWidgets('a step implies the earlier ones on $label', (tester) async {
      await pump(
        tester,
        data: const UserData(selectedOperatorIds: [_angel]),
        size: size,
      );
      await tapPlanKey(tester, 'plan-operator-$_angel');
      // One mastery takes the operator to Elite 2 and the skills to 7.
      await tapPlanKey(tester, 'plan-step-$_angel-mastery-1-2');
      await save(tester);
      var target = _service.readSkillState(
        PlanKrFixture.load().operator(_angel),
        stored(_angel).target,
      );
      expect(stored(_angel).target.elite, 2);
      expect(target.level, 7);
      expect(target.masteries, [0, 2, 0]);

      await tapPlanKey(tester, 'plan-step-$_angel-skill-0-4');
      await save(tester);
      target = _service.readSkillState(
        PlanKrFixture.load().operator(_angel),
        stored(_angel).target,
      );
      expect(target.level, 4);
      expect(target.masteries, [0, 0, 0]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('reached steps carry a check on $label', (tester) async {
      await pump(
        tester,
        data: const UserData(selectedOperatorIds: [_angel]),
        size: size,
      );
      await tapPlanKey(tester, 'plan-operator-$_angel');
      final check = inStep(
        'plan-step-$_angel-skill-0-3',
        find.byIcon(Icons.check),
      );
      expect(check, findsNothing);
      expect(
        find.byKey(const ValueKey('plan-now-$_angel-skill-0-3')),
        findsNothing,
      );

      await tapPlanKey(tester, 'plan-progress-$_angel');
      await tapPlanKey(tester, 'plan-now-$_angel-skill-0-3');
      expect(check, findsOneWidget);
      await save(tester);
      expect(
        _service
            .readSkillState(
              PlanKrFixture.load().operator(_angel),
              stored(_angel).current,
            )
            .level,
        3,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('previews a shared link and merges it on $label', (
      tester,
    ) async {
      await pump(
        tester,
        data: const UserData(selectedOperatorIds: [_angel, _scoot]),
        size: size,
        location: '/plan?p=${planCode(unknown: true)}',
      );
      expect(
        find.byKey(const Key('plan-import-unknownOperators')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('plan-import-row-$_scoot')),
        findsOneWidget,
      );
      // Nothing changes before the choice.
      expect(repository.data.selectedOperatorIds, [_angel, _scoot]);
      expect(tester.takeException(), isNull);

      await tapPlanKey(tester, 'plan-import-merge');
      expect(
        repository.data.selectedOperatorIds,
        unorderedEquals([_angel, _scoot, PlanKrFixture.popukar]),
      );
      expect(stored(_scoot).target.level, 70);
      expect(location(tester), '/plan');
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('suggests where to farm what is short on $label', (
      tester,
    ) async {
      await pump(
        tester,
        data: const UserData(selectedOperatorIds: [_angel]),
        size: size,
        farm: true,
      );
      if (size == _phone) {
        expect(find.byKey(const Key('plan-totals-panel')), findsNothing);
      } else {
        expect(find.byKey(const Key('plan-totals-panel')), findsOneWidget);
      }
      await tapPlanKey(tester, 'plan-operator-$_angel');
      await tapPlanKey(tester, 'plan-step-$_angel-level-1-1');
      if (size == _phone) {
        await tester.tap(find.text('종합 결과'));
        await tester.pumpAndSettle();
      }
      // Elite 1 takes twelve 30012, which drop in 1-7.
      expect(inStep('plan-farm-30012', find.text('1-7')), findsOneWidget);
      expect(find.byKey(const Key('plan-farm-total')), findsOneWidget);
      await tapPlanKey(tester, 'plan-farm-30012');
      final sheet =
          tester.widget<FarmSourcesSheet>(find.byType(FarmSourcesSheet));
      expect((sheet.itemId, sheet.need), ('30012', 12));
      expect(find.byType(PlanScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('without drop statistics the supply stages remain', (
    tester,
  ) async {
    await pump(
      tester,
      data: const UserData(selectedOperatorIds: [_angel]),
      size: _pc,
    );
    expect(find.byKey(const Key('plan-farm-total')), findsNothing);
    expect(find.byType(PlanFarmingRows), findsOneWidget);
  });

  testWidgets('takes the current state from the game account', (tester) async {
    await pump(
      tester,
      data: UserData(
        selectedOperatorIds: const [_angel],
        account: AccountProfile(
          region: 'kr',
          uid: '1',
          nickName: 'T',
          nickNumber: '1',
          level: 100,
          syncedAt: DateTime(2026),
          operators: const [
            AccountOperator(operatorId: _angel, elite: 2, level: 60),
            AccountOperator(operatorId: _scoot, elite: 1, level: 20),
          ],
        ),
      ),
    );
    await tapPlanKey(tester, 'plan-operator-$_angel');
    await tapPlanKey(tester, 'plan-progress-$_angel');
    await tapPlanKey(tester, 'plan-use-account-$_angel');
    await save(tester);
    expect(
      (stored(_angel).current.elite, stored(_angel).current.level),
      (2, 60),
    );

    // An operator the account has is added with its state.
    await tapPlanKey(tester, 'plan-picker-open');
    await tester.enterText(find.byType(EditableText).last, 'windsc');
    await tester.pumpAndSettle();
    await tester.tap(find.text('윈드스쿠트'));
    await tester.pumpAndSettle();
    expect(
      (stored(_scoot).current.elite, stored(_scoot).current.level),
      (1, 20),
    );
    expect(repository.data.selectedOperatorIds, [_angel, _scoot]);
  });

  testWidgets('leaving the page saves the last edit', (tester) async {
    await pump(tester, data: const UserData(selectedOperatorIds: [_angel]));
    await tapPlanKey(tester, 'plan-operator-$_angel');
    final step = find.byKey(const ValueKey('plan-step-$_angel-skill-0-5'));
    await tester.ensureVisible(step);
    await tester.pumpAndSettle();
    await tester.tap(step);
    await tester.pump();
    expect(repository.data.operatorPlans, isEmpty);
    await tapPlanKey(tester, 'plan-open-detail-$_angel');
    expect(stored(_angel).operatorId, _angel);
  });

  testWidgets('a failed save says so', (tester) async {
    await pump(tester, data: const UserData(selectedOperatorIds: [_angel]));
    await tapPlanKey(tester, 'plan-operator-$_angel');
    repository.failWrites = true;
    await tapPlanKey(tester, 'plan-step-$_angel-skill-0-5');
    await save(tester);
    expect(find.byType(PlanErrorToast), findsOneWidget);
    repository.failWrites = false;
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(find.byType(PlanErrorToast), findsNothing);
  });

  testWidgets('the picker hides unreleased operators when asked', (
    tester,
  ) async {
    await pump(
      tester,
      data: const UserData(selectedOperatorIds: [_angel]),
      unreleased: 'char_1050_x',
      overrides: [includeUnreleasedProvider.overrideWithValue(false)],
    );
    await tapPlanKey(tester, 'plan-picker-open');
    expect(find.text('포푸카'), findsOneWidget);
    expect(find.text('莫菲丝'), findsNothing);
  });

  testWidgets('replacing drops the operators the shared plan lacks', (
    tester,
  ) async {
    await pump(
      tester,
      data: const UserData(selectedOperatorIds: [_angel]),
      location: '/plan?p=${planCode()}',
    );
    await tapPlanKey(tester, 'plan-import-replace');
    expect(
      repository.data.selectedOperatorIds,
      unorderedEquals([_scoot, PlanKrFixture.popukar]),
    );
    expect(location(tester), '/plan');
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('cancelling a shared link changes nothing', (tester) async {
    await pump(
      tester,
      data: const UserData(selectedOperatorIds: [_angel]),
      location: '/plan?p=${planCode()}',
    );
    await tapPlanKey(tester, 'plan-import-cancel');
    expect(repository.data.selectedOperatorIds, [_angel]);
    expect(repository.data.operatorPlans, isEmpty);
    expect(location(tester), '/plan');
  });

  testWidgets('a broken link shows an error and leaves the address', (
    tester,
  ) async {
    await pump(
      tester,
      data: const UserData(selectedOperatorIds: [_angel]),
      location: '/plan?p=broken',
    );
    expect(find.byKey(const Key('plan-import-close')), findsNothing);
    expect(find.byType(PlanErrorToast), findsOneWidget);
    expect(location(tester), '/plan');
    await tester.pump(const Duration(seconds: 7));
  });

  testWidgets('copies the plan as a link and as a code', (tester) async {
    final copied = mockClipboard(tester);
    await pump(tester, data: const UserData(selectedOperatorIds: [_angel]));
    await tapPlanKey(tester, 'plan-share');
    await tapPlanKey(tester, 'plan-share-copy-link');
    await tapPlanKey(tester, 'plan-share-copy-code');
    expect(copied, hasLength(2));
    expect(copied.first, contains('/plan?p='));
    for (final text in copied) {
      final code = findPlanShareCode(text);
      expect(decodePlanShareCode(code!).single.operatorId, _angel);
    }
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('a refused clipboard shows the text to copy', (tester) async {
    mockClipboard(tester, fails: true);
    await pump(tester, data: const UserData(selectedOperatorIds: [_angel]));
    await tapPlanKey(tester, 'plan-share');
    await tapPlanKey(tester, 'plan-share-copy-code');
    final text = tester.widget<SelectableText>(
      find.byKey(const Key('plan-share-manual')),
    );
    expect(decodePlanShareCode(text.data!).single.operatorId, _angel);
  });

  testWidgets('a pasted code starts an empty plan', (tester) async {
    await pump(tester, data: const UserData());
    await tapPlanKey(tester, 'plan-share');
    expect(find.byKey(const Key('plan-share-none')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('plan-share-field')),
      'nothing here',
    );
    await tester.pumpAndSettle();
    await tapPlanKey(tester, 'plan-share-preview');
    expect(find.byKey(const Key('plan-share-error')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('plan-share-field')),
      ' ${planCode()}\n',
    );
    await tester.pumpAndSettle();
    await tapPlanKey(tester, 'plan-share-preview');
    // Nothing to replace: one button takes the plan over.
    expect(find.byKey(const Key('plan-import-replace')), findsNothing);
    await tapPlanKey(tester, 'plan-import-merge');
    expect(
      repository.data.selectedOperatorIds,
      unorderedEquals([_scoot, PlanKrFixture.popukar]),
    );
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('the share dialog stays above the keyboard', (tester) async {
    await pump(tester, data: const UserData(), size: _pc);
    await tapPlanKey(tester, 'plan-share');
    tester.view.viewInsets = const FakeViewPadding(bottom: 400);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('plan-share-preview')));
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(find.byKey(const Key('plan-share-preview'))).dy,
      lessThanOrEqualTo(500),
    );
    expect(tester.takeException(), isNull);
  });
}
