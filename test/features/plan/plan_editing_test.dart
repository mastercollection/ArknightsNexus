import 'dart:convert';

import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/account_profile.dart';
import 'package:arknight_nexus/domain/penguin_matrix.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/farm/farm_format.dart';
import 'package:arknight_nexus/features/farm/farm_sources_sheet.dart';
import 'package:arknight_nexus/features/plan/plan_screen.dart';
import 'package:arknight_nexus/features/plan/plan_widgets.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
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
  late _CountingRepository repository;
  late PlanFakeOperatorService operatorService;

  Future<void> pump(
    WidgetTester tester, {
    required UserData data,
    Size size = _phone,
    String? location,
    bool farm = false,
    PenguinMatrix? matrix,
    Map<String, int> owned = const {},
    bool failDetail = false,
    List<Override> overrides = const [],
    String? unreleased,
  }) async {
    final fixture = PlanKrFixture.load();
    repository = _CountingRepository(data);
    operatorService = PlanFakeOperatorService([
      ...fixture.operators,
      if (unreleased != null)
        planOperatorDetail(
          unreleased,
          '莫菲丝',
          'Medic',
          unreleasedSource: 'cn',
        ),
    ])
      ..failDetail = failDetail;
    await pumpPlanPage(
      tester,
      operatorService: operatorService,
      itemService: PlanFakeItemService(
        items: fixture.items,
        formulas: fixture.formulas,
        owned: owned,
      ),
      userDataRepository: repository,
      size: size,
      inShell: true,
      location: location,
      snapshot: farm ? loadFarmSnapshot() : null,
      matrix: farm ? matrix ?? loadFarmMatrix() : null,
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

  for (final (label, size) in [('phone', _phone), ('PC', _pc)]) {
    testWidgets('a target level above the current one can be typed on $label', (
      tester,
    ) async {
      final angel = PlanKrFixture.load().operator(_angel);
      await pump(
        tester,
        data: UserData(
          selectedOperatorIds: const [_angel],
          operatorPlans: [
            _service.maximizePlanTarget(
              angel,
              _service.createDefaultPlanOperator(angel).copyWith(
                    current: const UserPlanOperatorState(elite: 2, level: 40),
                  ),
            ),
          ],
        ),
        size: size,
      );
      await tapPlanKey(tester, 'plan-operator-$_angel');
      final field = inStep(
        'plan-block-target-level-$_angel',
        find.byType(EditableText),
      );
      String text() => tester.widget<EditableText>(field).controller.text;
      await tester.ensureVisible(field);
      await tester.pumpAndSettle();
      expect(text(), '90');

      await tester.enterText(field, '6');
      await tester.pumpAndSettle();
      expect(text(), '6');
      await tester.enterText(field, '60');
      await tester.pumpAndSettle();
      expect(text(), '60');
      await save(tester);
      expect(
        (stored(_angel).target.elite, stored(_angel).target.level),
        (2, 60),
      );

      // Deleting a digit leaves the text, too; a level below the current one
      // that stays becomes the current one.
      await tester.enterText(field, '');
      await tester.pumpAndSettle();
      expect(text(), '');
      await tester.enterText(field, '3');
      await save(tester);
      expect(text(), '3');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(text(), '40');
      expect(stored(_angel).target.level, 40);
      expect(stored(_angel).current.level, 40);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a farming row says when its stage closes', (tester) async {
    final closes = farmFixtureNow.add(const Duration(days: 5));
    final body = jsonDecode(loadFarmMatrixBody()) as Map<String, Object?>;
    for (final row in (body['matrix'] as List).cast<Map<String, Object?>>()) {
      if (row['stageId'] == 'main_01-07' && row['itemId'] == '30012') {
        row['end'] = closes.millisecondsSinceEpoch;
      }
    }
    await pump(
      tester,
      data: const UserData(selectedOperatorIds: [_angel]),
      size: _pc,
      farm: true,
      matrix: PenguinMatrix.fromApiBody(
        jsonEncode(body),
        server: PenguinServer.kr,
        fetchedAt: farmFixtureFetchedAt,
      ),
    );
    await tapPlanKey(tester, 'plan-operator-$_angel');
    await tapPlanKey(tester, 'plan-step-$_angel-level-1-1');
    expect(
      inStep(
        'plan-farm-30012',
        find.textContaining(formatFarmTime(closes)),
      ),
      findsOneWidget,
    );
  });

  testWidgets('coming back from an item page reads the owned counts again', (
    tester,
  ) async {
    final owned = <String, int>{};
    await pump(
      tester,
      data: const UserData(selectedOperatorIds: [_angel]),
      size: _pc,
      owned: owned,
    );
    final lmd = find.ancestor(
      of: find.text('용문폐'),
      matching: find.byType(PlanResourceCard),
    );
    final short = find.descendant(of: lmd, matching: find.textContaining('부족'));
    expect(short, findsOneWidget);
    await tester.tap(find.descendant(of: lmd, matching: find.byType(InkWell)));
    await tester.pumpAndSettle();
    expect(find.text('item:4001'), findsOneWidget);
    owned['4001'] = 100000000;
    tester.state<NavigatorState>(find.byType(Navigator).last).pop();
    await tester.pumpAndSettle();
    expect(lmd, findsOneWidget);
    expect(short, findsNothing);
  });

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
    final writes = repository.writes;
    await tapPlanKey(tester, 'plan-import-replace');
    // Both operators at once, and then the selection.
    expect(repository.writes - writes, 2);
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

  testWidgets('a plan whose data did not load is not offered as a code', (
    tester,
  ) async {
    await pump(
      tester,
      data: const UserData(selectedOperatorIds: [_angel]),
      failDetail: true,
    );
    await tapPlanKey(tester, 'plan-share');
    expect(find.byKey(const Key('plan-share-copy-code')), findsNothing);
    expect(
      find.text(
        const NexusI18n(RegionCode.kr).t('rd.plan.share.notLoaded'),
      ),
      findsOneWidget,
    );
    await tapPlanKey(tester, 'plan-share-close');

    operatorService.failDetail = false;
    await tester.tap(find.text('다시 불러오기'));
    await tester.pumpAndSettle();
    await tapPlanKey(tester, 'plan-share');
    expect(find.byKey(const Key('plan-share-copy-code')), findsOneWidget);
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
