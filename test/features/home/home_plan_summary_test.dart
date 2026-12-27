import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/home/home_plan_summary.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/services/normalizers/packs/operator_forms_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/preview_pack.dart';
import 'package:arknight_nexus/services/plan_cost_service.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../plan/plan_forms_fixture.dart';
import 'home_test_support.dart';

const _costService = DartPlanCostService();
const _incomplete = Key('home-plan-incomplete');

void main() {
  late PlanFormsFixture fixture;

  setUp(() => fixture = PlanFormsFixture.load());

  UserData planned(List<String> ids) => UserData(
        selectedOperatorIds: ids,
        operatorPlans: [
          for (final id in ids)
            if (id == PlanFormsFixture.shu)
              _shuWithAheadModule(fixture)
            else
              _costService.maximizePlanTarget(
                fixture.detail(id),
                _costService.createDefaultPlanOperator(fixture.detail(id)),
              ),
        ],
      );

  Future<void> pump(WidgetTester tester, UserData data, Size size) =>
      pumpHomeArea(
        tester,
        size: size,
        operators: HomeFakeOperatorService(details: fixture.operators),
        items: HomeFakeItemService(items: fixture.items),
        userData: HomeMemoryUserDataRepository(data),
        overrides: [packServiceProvider.overrideWithValue(fixture.packs)],
      );

  for (final size in [phoneSize, desktopSize]) {
    testWidgets('a planned form is listed and counted, at $size',
        (tester) async {
      await pump(
        tester,
        planned([PlanFormsFixture.amiya, PlanFormsFixture.guard]),
        size,
      );

      final row = find.byKey(const Key('home-planned-char_1001_amiya2'));
      expect(row, findsOneWidget);
      expect(
        tester
            .widget<RdPortrait>(
              find.descendant(of: row, matching: find.byType(RdPortrait)),
            )
            .charId,
        'char_1001_amiya2_2',
      );
      // The class, as both have the same name, and no level of its own.
      expect(
        find.descendant(
          of: row,
          matching: find.text('가드 · M0/M0 → M3/M3 · 모듈 3'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(_incomplete), findsNothing);

      await tester.ensureVisible(row);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.text('stub plan:char_1001_amiya2'), findsOneWidget);
    });
  }

  testWidgets('says that modules not released here are in the totals',
      (tester) async {
    await pump(tester, planned([PlanFormsFixture.shu]), phoneSize);
    expect(find.byKey(const Key('home-plan-ahead')), findsOneWidget);
  });

  testWidgets('says when a form could not be looked up, and tries again',
      (tester) async {
    fixture.packs.down.add(operatorFormsPack.id);
    await pump(tester, planned([PlanFormsFixture.guard]), phoneSize);

    expect(
      find.byKey(const Key('home-planned-char_1001_amiya2')),
      findsNothing,
    );
    expect(find.byKey(_incomplete), findsOneWidget);

    fixture.packs.down.clear();
    final retry = find.byKey(const Key('plan-packs-retry'));
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(find.byKey(_incomplete), findsNothing);
    expect(
      find.byKey(const Key('home-planned-char_1001_amiya2')),
      findsOneWidget,
    );
  });

  group('homePlanSummaryProvider', () {
    Future<HomePlanSummary> read({required bool unreleased}) async {
      final container = ProviderContainer(
        overrides: [
          operatorServiceProvider.overrideWithValue(
            HomeFakeOperatorService(details: fixture.operators),
          ),
          itemServiceProvider.overrideWithValue(
            HomeFakeItemService(items: fixture.items),
          ),
          packServiceProvider.overrideWithValue(fixture.packs),
          includeUnreleasedProvider.overrideWithValue(unreleased),
          userDataServiceProvider.overrideWithValue(
            UserDataService(
              HomeMemoryUserDataRepository(planned([PlanFormsFixture.shu])),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final provider = homePlanSummaryOfProvider(RegionCode.kr);
      container.listen(provider, (previous, next) {});
      return container.read(provider.future);
    }

    test('a planned module of a region ahead counts with the setting off too',
        () async {
      final on = await read(unreleased: true);
      final off = await read(unreleased: false);
      expect(on.totals!.ahead.modules, 1);
      expect(off.lmdShortage, on.lmdShortage);
      expect(off.incomplete, isFalse);
    });

    test('without its data the summary is incomplete', () async {
      final full = await read(unreleased: true);
      fixture.packs.down.add(previewPack.id);
      final partial = await read(unreleased: true);
      expect(partial.incomplete, isTrue);
      expect(partial.lmdShortage, lessThan(full.lmdShortage));
    });
  });
}

UserPlanOperator _shuWithAheadModule(PlanFormsFixture fixture) {
  final detail = fixture.detail(PlanFormsFixture.shu);
  final plan = _costService.maximizePlanTarget(
    detail,
    _costService.createDefaultPlanOperator(detail),
  );
  return plan.copyWith(
    target: plan.target.withModuleStage(
      PlanFormsFixture.aheadModule,
      targetStage: 3,
    ),
  );
}
