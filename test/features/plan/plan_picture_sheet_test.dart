import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/plan/plan_picture_sheet.dart';
import 'package:arknight_nexus/features/plan/plan_totals.dart';
import 'package:arknight_nexus/features/plan/plan_widgets.dart';
import 'package:arknight_nexus/services/plan_cost_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_image_export_service.dart';
import 'plan_forms_fixture.dart';
import 'plan_test_support.dart';

const _costService = DartPlanCostService();

void main() {
  late FakeImageExportService export;

  setUp(() => export = FakeImageExportService());

  /// [count] operators, each planned to its default target.
  Future<void> pump(WidgetTester tester, int count, Size size) => pumpPlanPage(
        tester,
        operatorService: PlanFakeOperatorService([
          for (var index = 0; index < count; index++)
            planOperatorDetail(
              'char_${100 + index}',
              'Operator $index',
              'Caster',
            ),
        ]),
        itemService: PlanFakeItemService(owned: const {'4001': 5}),
        userDataRepository: PlanMemoryUserDataRepository(
          UserData(
            selectedOperatorIds: [
              for (var index = 0; index < count; index++) 'char_${100 + index}',
            ],
          ),
        ),
        size: size,
        overrides: [imageExportServiceProvider.overrideWithValue(export)],
      );

  Finder key(String value) => find.byKey(ValueKey(value));

  Future<void> save(WidgetTester tester) async {
    await tester.runAsync(() async {
      await tester.tap(key('plan-picture-save'));
      await tester.pump();
      for (var wait = 0; wait < 50 && export.saved.isEmpty; wait++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  }

  int operatorsShown(WidgetTester tester) => tester
      .widgetList(
        find.descendant(
          of: find.byType(PlanPicture),
          matching: find.byType(RdPortrait),
        ),
      )
      .length;

  for (final size in [const Size(390, 844), const Size(1440, 900)]) {
    testWidgets('one picture holds thirty operators, at $size', (tester) async {
      await pump(tester, planPictureOperators, size);
      await tapPlanKey(tester, 'plan-share');
      await tapPlanKey(tester, 'plan-share-picture');

      expect(operatorsShown(tester), 30);
      expect(key('plan-picture-next'), findsNothing);
      expect(find.text('필요한 재료'), findsOneWidget);
      expect(find.textContaining('30명까지'), findsOneWidget);

      await save(tester);
      expect(
        export.saved.single.fileName,
        matches(RegExp(r'^plan-kr-\d{8}\.png$')),
      );
      expect(export.saved.single.bytes, isNotEmpty);
      // Saved: there is no other picture.
      expect(find.byType(PlanPictureSheet), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the next one goes in a second picture, at $size',
        (tester) async {
      await pump(tester, planPictureOperators + 1, size);
      await tapPlanKey(tester, 'plan-share');
      await tapPlanKey(tester, 'plan-share-picture');

      expect(operatorsShown(tester), 30);
      final last = find.descendant(
        of: find.byType(PlanPicture),
        matching: find.text('Operator 30'),
      );
      expect(last, findsNothing);
      await tapPlanKey(tester, 'plan-picture-next');
      expect(operatorsShown(tester), 1);
      expect(last, findsOneWidget);
      // The materials are for the whole plan, and on the first.
      expect(find.text('필요한 재료'), findsNothing);

      await save(tester);
      expect(
        export.saved.single.fileName,
        matches(RegExp(r'^plan-kr-\d{8}-2\.png$')),
      );
      expect(find.byType(PlanPictureSheet), findsOneWidget);
    });
  }

  testWidgets('a failed save says so and keeps the sheet', (tester) async {
    export.error = StateError('disk full');
    await pump(tester, 1, const Size(390, 844));
    await tapPlanKey(tester, 'plan-share');
    await tapPlanKey(tester, 'plan-share-picture');
    await tester.runAsync(() async {
      await tester.tap(key('plan-picture-save'));
      for (var wait = 0; wait < 20; wait++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });
    await tester.pump();
    expect(find.text('육성 계획 그림을 저장하지 못했습니다.'), findsOneWidget);
    expect(find.byType(PlanPictureSheet), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('an empty plan has no picture', (tester) async {
    await pump(tester, 0, const Size(390, 844));
    await tapPlanKey(tester, 'plan-share');
    expect(key('plan-share-picture'), findsNothing);
  });

  test('the rows are EXP, LMD, then the materials from the dearest tier', () {
    final fixture = PlanFormsFixture.load();
    final detail = fixture.detail(PlanFormsFixture.shu);
    final totals = PlanTotals.aggregate(
      _costService,
      [
        PlanCostEntry(
          detail: detail,
          plan: _costService.maximizePlanTarget(
            detail,
            _costService.createDefaultPlanOperator(detail),
          ),
        ),
      ],
      fixture.itemsById,
    );
    final rows = PlanPicture.rowsOf(totals, fixture.itemsById);
    expect(rows.take(2).map((row) => row.itemId), ['5001', '4001']);
    expect(rows.length, totals.breakdown.materials.length + 1);
    final tiers = [
      for (final row in rows.skip(2)) planTierOf(row.rarity),
    ];
    expect(tiers, [...tiers]..sort((a, b) => b - a));
    expect(rows.every((row) => row.short == row.need - row.owned), isTrue);
  });
}
