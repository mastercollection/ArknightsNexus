import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/building_formula.dart';
import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/plan/plan_operators.dart';
import 'package:arknight_nexus/features/plan/plan_shortage.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/item_service.dart';
import 'package:arknight_nexus/services/normalizers/packs/operator_forms_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/preview_pack.dart';
import 'package:arknight_nexus/services/plan_cost_service.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import 'plan_fixture.dart';
import 'plan_forms_fixture.dart';
import 'plan_test_support.dart';

void main() {
  group('planShortageProvider (KR costs)', () {
    const costService = DartPlanCostService();
    const owned = {
      '30014': 1,
      '30013': 5,
      '30012': 100,
      '3303': 7,
      '3302': 30,
      '4001': 1000000,
      '2004': 100,
    };

    late PlanKrFixture fixture;
    late PlanMemoryUserDataRepository repository;
    late _CountingItemService itemService;

    /// Exusiai's whole route, saved as the plan.
    UserPlanOperator exusiaiPlan() {
      final detail = fixture.operator(PlanKrFixture.exusiai);
      return costService.maximizePlanTarget(
        detail,
        costService.createDefaultPlanOperator(detail),
      );
    }

    ProviderContainer container() {
      final container = ProviderContainer(
        overrides: [
          operatorServiceProvider.overrideWithValue(
            PlanFakeOperatorService(fixture.operators),
          ),
          itemServiceProvider.overrideWithValue(itemService),
          packServiceProvider.overrideWithValue(FakePackService()),
          userDataServiceProvider.overrideWithValue(
            UserDataService(repository),
          ),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    /// Keeps the auto-dispose provider alive for the length of the test.
    Future<PlanShortage> read(
      ProviderContainer container,
      PlanShortageMode mode,
    ) {
      container.listen(planShortageProvider(mode), (previous, next) {});
      return container.read(
          planShortageOfProvider((container.read(regionProvider), mode))
              .future);
    }

    setUp(() {
      fixture = PlanKrFixture.load(owned: owned);
      itemService = _CountingItemService(fixture);
      repository = PlanMemoryUserDataRepository(
        UserData(
          selectedOperatorIds: const [PlanKrFixture.exusiai],
          operatorPlans: [exusiaiPlan()],
        ),
      );
    });

    test('planned: need minus owned of the items the plan lists', () async {
      final shortage = await read(container(), PlanShortageMode.planned);

      expect(shortage.expanded, isFalse);
      expect(shortage.complete, isTrue);
      expect(shortage.entries.length, 32);
      expect(shortage.shortOf('30014'), 3);
      expect(shortage.shortOf('3303'), 100);
      expect(shortage.shortOf('4001'), 934796);
      // Owned, but not something the plan uses directly.
      expect(shortage.shortOf('30013'), 0);
      // 1,111,400 EXP against 100 records of 2,000.
      expect(shortage.exp.shortage, 911400);
      // The recipes are not read for this mode.
      expect(itemService.formulaReads, 0);
    });

    test('expanded: craftable items are passed down to what is farmed',
        () async {
      final shortage = await read(container(), PlanShortageMode.expanded);

      expect(shortage.expanded, isTrue);
      expect(shortage.entries.length, 59);
      expect(shortage.shortOf('30014'), 0);
      expect(shortage.entries['30014']!.crafted, 27);
      expect(shortage.shortOf('30011'), 1737);
      expect(shortage.shortOf('3301'), 892);
      // The plan's LMD and the recipes' LMD, less the million owned.
      expect(shortage.shortOf('4001'), 1312496);
      expect(itemService.formulaReads, 1);
    });

    test('nothing planned: empty, and no game data is read', () async {
      repository.data = const UserData();
      final shortage = await read(container(), PlanShortageMode.expanded);

      expect(shortage.isEmpty, isTrue);
      expect(shortage.shortOf('4001'), 0);
      expect(itemService.itemReads, 0);
    });

    test('operators the region does not have are skipped', () async {
      repository.data = UserData(
        selectedOperatorIds: const ['char_unknown', PlanKrFixture.exusiai],
        operatorPlans: [exusiaiPlan()],
      );
      final some = await read(container(), PlanShortageMode.planned);
      expect(some.entries.length, 32);

      repository.data = const UserData(selectedOperatorIds: ['char_unknown']);
      final none = await read(container(), PlanShortageMode.planned);
      expect(none.isEmpty, isTrue);
    });

    test('an operator without a saved plan counts with its default', () async {
      // Popukar, selected but never edited: Elite 1 Lv.55 by default.
      final detail = fixture.operator(PlanKrFixture.popukar);
      repository.data = const UserData(
        selectedOperatorIds: [PlanKrFixture.popukar],
      );
      final shortage = await read(container(), PlanShortageMode.planned);

      final expected = costService.computeShortage(
        costService.calculatePlanCostsWithItems(
          detail,
          costService.createDefaultPlanOperator(detail),
          fixture.itemsById,
        ),
        fixture.itemsById,
      );
      expect(shortage.entries.keys, expected.entries.keys);
      expect(shortage.shortOf('4001'), expected.shortOf('4001'));
      expect(shortage.isEmpty, isFalse);
    });

    test('a failing item service is one error, with none left unhandled',
        () async {
      // Items and recipes are read side by side: the second failure must
      // not escape as an unhandled error (which fails a test by itself).
      itemService
        ..failItems = true
        ..failFormulas = true;
      final container0 = container();

      await expectLater(
        read(container0, PlanShortageMode.expanded),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'items failed',
          ),
        ),
      );
      await pumpEventQueue();
      expect(itemService.formulaReads, 1);
      expect(
        container0.read(planShortageProvider(PlanShortageMode.expanded)),
        isA<AsyncError<PlanShortage>>(),
      );
    });

    test('recomputes after a plan save, a data refresh and a region switch',
        () async {
      final container0 = container();
      expect(
        (await read(container0, PlanShortageMode.planned)).shortOf('3303'),
        100,
      );

      // The operator plan page saved a smaller plan.
      final detail = fixture.operator(PlanKrFixture.exusiai);
      repository.data = UserData(
        selectedOperatorIds: const [PlanKrFixture.exusiai],
        operatorPlans: [
          costService.setPlanTargetLevel(
            detail,
            costService.createDefaultPlanOperator(detail).copyWith(
                  target: costService.createDefaultPlanOperator(detail).current,
                ),
            elite: 1,
            level: 1,
          ),
        ],
      );
      container0.read(planSaveRevisionProvider.notifier).state++;
      final afterSave = await container0.read(planShortageOfProvider(
          (container0.read(regionProvider), PlanShortageMode.planned)).future);
      expect(afterSave.shortOf('3303'), 0);
      expect(afterSave.entries.containsKey('3303'), isFalse);

      final reads = itemService.itemReads;
      container0.read(dataRevisionProvider.notifier).state++;
      await container0.read(planShortageOfProvider(
          (container0.read(regionProvider), PlanShortageMode.planned)).future);
      expect(itemService.itemReads, reads + 1);

      container0.read(regionProvider.notifier).state = RegionCode.en;
      await container0.read(planShortageOfProvider(
          (container0.read(regionProvider), PlanShortageMode.planned)).future);
      expect(itemService.lastRegion, RegionCode.en);
    });
  });

  group('planShortageProvider with forms and modules of a region ahead', () {
    const costService = DartPlanCostService();
    late PlanFormsFixture fixture;
    late ProviderContainer container;

    /// The plan of [id] at its maximum, with the module of CN at stage 3.
    UserPlanOperator maxPlan(String id) {
      final detail = fixture.detail(id);
      final plan = costService.maximizePlanTarget(
        detail,
        costService.createDefaultPlanOperator(detail),
      );
      return id != PlanFormsFixture.shu
          ? plan
          : plan.copyWith(
              target: plan.target.withModuleStage(
                PlanFormsFixture.aheadModule,
                targetStage: 3,
              ),
            );
    }

    void plan(List<String> ids) {
      container = ProviderContainer(
        overrides: [
          operatorServiceProvider.overrideWithValue(
            PlanFakeOperatorService(fixture.operators),
          ),
          itemServiceProvider.overrideWithValue(
            PlanFakeItemService(items: fixture.items),
          ),
          packServiceProvider.overrideWithValue(fixture.packs),
          userDataServiceProvider.overrideWithValue(
            UserDataService(
              PlanMemoryUserDataRepository(
                UserData(
                  selectedOperatorIds: ids,
                  operatorPlans: [for (final id in ids) maxPlan(id)],
                ),
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
    }

    Future<PlanShortage> read() {
      const key = (RegionCode.kr, PlanShortageMode.planned);
      container.listen(planShortageOfProvider(key), (previous, next) {});
      return container.read(planShortageOfProvider(key).future);
    }

    Map<String, double> needOf(List<String> ids) => {
          for (final material in costService.aggregatePlanCostsWithItems(
            [
              for (final id in ids)
                PlanCostEntry(
                  detail: fixture.detail(id),
                  plan: maxPlan(id),
                ),
            ],
            fixture.itemsById,
          ).materials)
            material.id: material.count,
        };

    Map<String, double> needs(PlanShortage shortage) => {
          for (final entry in shortage.entries.values) entry.itemId: entry.need,
        };

    setUp(() => fixture = PlanFormsFixture.load());

    test('a planned form counts, with its masteries and modules', () async {
      const ids = [PlanFormsFixture.amiya, PlanFormsFixture.guard];
      plan(ids);
      final shortage = await read();

      expect(shortage.complete, isTrue);
      expect(needs(shortage), needOf(ids));
      expect(needOf(ids), isNot(needOf([PlanFormsFixture.amiya])));
    });

    test('a form nobody can look up is missing, and the result says so',
        () async {
      fixture.packs.down.add(operatorFormsPack.id);
      plan([PlanFormsFixture.amiya, PlanFormsFixture.guard]);
      final shortage = await read();

      expect(shortage.complete, isFalse);
      expect(needs(shortage), needOf([PlanFormsFixture.amiya]));

      fixture.packs.down.clear();
      retryPlanPacks(container, RegionCode.kr);
      final again = await read();
      expect(again.complete, isTrue);
      expect(
        needs(again),
        needOf([PlanFormsFixture.amiya, PlanFormsFixture.guard]),
      );
    });

    test(
        'a planned module of a region ahead counts; without its data the '
        'result is not complete', () async {
      plan([PlanFormsFixture.shu]);
      final full = await read();
      expect(full.complete, isTrue);
      expect(needs(full), needOf([PlanFormsFixture.shu]));

      fixture = PlanFormsFixture.load();
      fixture.packs.down.add(previewPack.id);
      plan([PlanFormsFixture.shu]);
      final partial = await read();
      expect(partial.complete, isFalse);
      expect(partial.shortOf('4001'), lessThan(full.shortOf('4001')));

      fixture.packs.down.clear();
      retryPlanPacks(container, RegionCode.kr);
      expect(needs(await read()), needs(full));
    });
  });
}

/// The fixture's items and recipes, counting how often they are read.
class _CountingItemService extends PlanFakeItemService {
  _CountingItemService(PlanKrFixture fixture)
      : super(items: fixture.items, formulas: fixture.formulas);

  int itemReads = 0;
  int formulaReads = 0;
  RegionCode? lastRegion;

  /// Make the two reads fail, each after a turn of the event loop.
  bool failItems = false;
  bool failFormulas = false;

  @override
  Future<List<ItemEntry>> listItems(ItemQuery query) async {
    itemReads++;
    lastRegion = query.region;
    if (failItems) {
      await Future<void>.delayed(Duration.zero);
      throw StateError('items failed');
    }
    return super.listItems(query);
  }

  @override
  Future<BuildingFormulaBundle> listBuildingFormulas(RegionCode region) async {
    formulaReads++;
    if (failFormulas) {
      await Future<void>.delayed(Duration.zero);
      throw StateError('formulas failed');
    }
    return super.listBuildingFormulas(region);
  }
}
