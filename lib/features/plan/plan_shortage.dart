import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/item.dart';
import '../../domain/operator.dart';
import '../../services/item_service.dart';
import '../../services/operator_service.dart';
import '../../services/plan_cost_service.dart';
import '../shared/region_async.dart';
import 'plan_totals.dart';

/// How [planShortageProvider] treats items the workshop can make.
enum PlanShortageMode {
  /// Need minus owned of exactly the items the plan lists (the "short by N"
  /// of an item page).
  planned,

  /// The missing part of a craftable item is passed down to its ingredients,
  /// owned stock first at every tier: what is left to farm.
  expanded,
}

/// Counts the saves of the operator plan page. The page autosaves, also
/// while it closes, so a page under it cannot tell when its plan went
/// stale: it listens to this instead.
final planSaveRevisionProvider = StateProvider<int>((ref) => 0);

/// What the saved plan still lacks in the selected region, per item: need,
/// owned and shortage ([PlanShortage.shortOf] for a badge), plus the EXP
/// against the owned battle records. Empty while nothing is planned.
///
/// Recomputed whenever a screen starts to watch it, and with the region,
/// `dataRevisionProvider` and the saves of the plan pages. A screen that
/// changes owned counts or the plan while another one may be showing the
/// shortage calls `ref.invalidate(planShortageOfProvider)`.
final planShortageOfProvider = FutureProvider.autoDispose
    .family<PlanShortage, (RegionCode, PlanShortageMode)>((ref, key) async {
  final (region, mode) = key;
  ref.watch(dataRevisionProvider);
  ref.watch(planSaveRevisionProvider);
  final operatorService = ref.watch(operatorServiceProvider);
  final itemService = ref.watch(itemServiceProvider);
  final costService = ref.watch(planCostServiceProvider);

  final plan = await ref.watch(userDataServiceProvider).getUserPlan();
  if (plan.selectedOperatorIds.isEmpty) {
    return const PlanShortage();
  }

  // The same operators as the plan page and the home summary count: ids the
  // region does not know are skipped.
  final operators =
      await operatorService.listOperators(OperatorQuery(region: region));
  final known = {for (final operator in operators) operator.id};
  final ids = plan.selectedOperatorIds.where(known.contains).toList();
  if (ids.isEmpty) {
    return const PlanShortage();
  }

  final detailsFuture = Future.wait([
    for (final id in ids) operatorService.getOperatorDetail(region, id),
  ]);
  final itemsFuture = itemService.listItems(ItemQuery(region: region));
  final formulasFuture = mode == PlanShortageMode.expanded
      ? itemService.listBuildingFormulas(region)
      : null;
  // Together: a future that fails while an earlier one is still being
  // awaited would report its error as unhandled.
  await Future.wait<void>([
    detailsFuture,
    itemsFuture,
    if (formulasFuture != null) formulasFuture,
  ]);
  final details = (await detailsFuture).whereType<OperatorDetail>().toList();
  final itemsById = <String, ItemEntry>{
    for (final item in await itemsFuture) item.itemId: item,
  };

  final entries = resolvePlanEntries(costService, details, plan);
  return costService.computeShortage(
    costService.aggregatePlanCostsWithItems(entries, itemsById),
    itemsById,
    formulas: await formulasFuture,
  );
});

/// [planShortageOfProvider] of the selected region.
final planShortageProvider =
    ofSelectedRegionFamilyAutoDispose(planShortageOfProvider);
