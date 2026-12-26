import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/features/plan/plan_farm_route.dart';
import 'package:arknight_nexus/services/farming_service.dart';
import 'package:arknight_nexus/services/plan_cost_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../farm/farm_test_support.dart';

const _service = DartPlanCostService();

PlanMaterialTotal _need(String id, double count) =>
    PlanMaterialTotal(id: id, name: id, count: count);

void main() {
  final snapshot = loadFarmSnapshot();

  PlanFarmRoute route(
    Map<String, double> need, {
    Map<String, int> owned = const {},
    double exp = 0,
    FarmingTable? table,
    bool withTable = true,
  }) {
    return PlanFarmRoute.of(
      _service,
      breakdown: PlanCostBreakdown(
        valid: true,
        exp: exp,
        materials: [
          for (final MapEntry(:key, :value) in need.entries) _need(key, value),
        ],
        errors: const [],
      ),
      itemsById: {
        for (final item in snapshot.items)
          item.itemId: item.copyWith(ownedCount: owned[item.itemId] ?? 0),
      },
      formulas: snapshot.buildingFormulas,
      table: withTable ? table ?? buildFarmTable(snapshot: snapshot) : null,
    );
  }

  test('a material is made where that costs less Sanity than its drop', () {
    // 30013 drops for 27.6 Sanity; five 30012 from 1-7 cost 24.1.
    final made = route({'30014': 2}, owned: {'30013': 3});
    final row = made.rows.single;
    expect(row.item.itemId, '30012');
    expect(row.short, (2 * 4 - 3) * 5);
    expect(row.stage.stage.code, '1-7');
    expect(row.sanityPerItem, closeTo(4.818, 0.001));
    expect(row.sanity, closeTo(25 * 4.818, 0.1));
    // 25 at 1.245 a clear.
    expect(row.runs, 21);
    // The workshop's LMD: 2 x 300 and 5 x 200, one run of CE-6.
    expect(made.supply.lmd.runs, 1);
    expect(made.materialSanity, 121);
    expect(made.sanity, 121 + 36);

    // Skill books are farmed: 15 Sanity against 60 for three of tier 2.
    final books = route({'3303': 8}, owned: {'3303': 3, '3301': 99});
    expect(books.rows.single.item.itemId, '3303');
    expect(books.rows.single.short, 5);
    expect(books.rows.single.sanityPerItem, closeTo(15, 0.001));
    expect(books.rows.single.stage.schedule, isNotNull);
    expect(books.sanity, 75);
  });

  test('what no stage drops is listed apart', () {
    final chips = route({'3253': 2});
    expect(chips.rows.single.item.itemId, '3252');
    expect(chips.rows.single.short, 4);
    expect(chips.rows.single.stage.stage.code, 'PR-B-2');
    expect(
      [for (final gap in chips.gaps) (gap.item.itemId, gap.short)],
      [('32001', 2)],
    );
  });

  test('a stage with few reports is not suggested over a proven one', () {
    final table = buildFarmTable(snapshot: snapshot);
    // GT-1 dropped 30012 twice in the one clear that was reported.
    final material = table.material('30012')!;
    expect(material.stages.first.stage.code, 'GT-1');
    expect(material.stages.first.samples, 1);
    expect(bestFarmStage(material)!.stage.code, '1-7');
    expect(bestFarmStage(null), isNull);
    expect(bestFarmStage(table.material('32001')), isNull);
  });

  test('rows run from the most to the least expensive', () {
    final all = route({'30012': 1, '3303': 40, '3252': 1});
    expect(
      [for (final row in all.rows) row.item.itemId],
      ['3303', '3252', '30012'],
    );
  });

  test('without drop statistics the supply stages remain', () {
    const need = {'30014': 2.0, lmdItemId: 25000.0};
    for (final offline in [
      route(need, exp: 20000, withTable: false),
      route(
        need,
        exp: 20000,
        table: buildFarmTable(snapshot: snapshot, withMatrix: false),
      ),
    ]) {
      expect(offline.hasMatrix, isFalse);
      expect(offline.rows, isEmpty);
      expect(offline.gaps, isEmpty);
      expect(offline.supply.exp.runs, 2);
      // The plan's own LMD, without that of recipes.
      expect(offline.supply.lmd.runs, 3);
      expect(offline.sanity, 5 * 36);
    }
  });

  test('a covered plan has nothing to farm', () {
    expect(route({'30012': 3}, owned: {'30012': 3}).isEmpty, isTrue);
  });
}
