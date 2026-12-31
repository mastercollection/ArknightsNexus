import '../../domain/building_formula.dart';
import '../../domain/item.dart';
import '../../services/farming_service.dart';
import '../../services/plan_cost_service.dart';
import '../farm/farm_providers.dart' show FarmFilters;

/// What one missing material takes on the stage that gives it for the least
/// Sanity.
class PlanFarmRow {
  const PlanFarmRow({
    required this.item,
    required this.need,
    required this.short,
    required this.stage,
    required this.sanityPerItem,
  });

  final ItemEntry item;

  /// What the plan and its recipes use, owned stock included.
  final int need;

  /// How many are left to farm, after owned stock.
  final int short;
  final FarmStageRow stage;
  final double sanityPerItem;

  /// Clears it takes on average, at the measured drop rate.
  int get runs => (short / stage.dropRate).ceil();

  double get sanity => short * sanityPerItem;
}

/// A missing material no open stage drops.
class PlanFarmGap {
  const PlanFarmGap({
    required this.item,
    required this.need,
    required this.short,
  });

  final ItemEntry item;
  final int need;
  final int short;
}

/// How to farm what a plan lacks, and what that costs at most.
///
/// An upper bound: every material is farmed on its own stage, so what else
/// drops there is not taken off the other rows, and neither are the LMD and
/// the by-products of the workshop.
class PlanFarmRoute {
  const PlanFarmRoute({
    required this.rows,
    required this.gaps,
    required this.supply,
    required this.hasMatrix,
  });

  /// [breakdown] against the inventory in [itemsById] and the stages of
  /// [table].
  ///
  /// Whether a missing item is crafted or farmed itself is decided by the
  /// Sanity: skill books and most tier 2 and 3 materials drop for a
  /// fraction of what their ingredients cost, and taking every recipe down
  /// to tier 1 would give a bound that says nothing.
  ///
  /// Without drop statistics only the supply stages are left, for the LMD
  /// and EXP the plan itself asks for.
  factory PlanFarmRoute.of(
    PlanCostService costService, {
    required PlanCostBreakdown breakdown,
    required Map<String, ItemEntry> itemsById,
    required BuildingFormulaBundle formulas,
    required FarmingTable? table,
  }) {
    if (table == null || table.matrix == null) {
      final farming =
          costService.estimatePlanFarming(breakdown, itemsById: itemsById);
      return PlanFarmRoute(
        rows: const [],
        gaps: const [],
        supply: PlanSupplyRuns(exp: farming.expStage, lmd: farming.lmdStage),
        hasMatrix: false,
      );
    }

    final prices = _SanityPrices(costService, table, formulas);
    final shortage = costService.computeShortage(
      breakdown,
      itemsById,
      formulas: prices.worthwhile(formulas),
    );
    final rows = <PlanFarmRow>[];
    final gaps = <PlanFarmGap>[];
    for (final entry in shortage.entries.values) {
      final short = entry.toObtain.ceil();
      final item = itemsById[entry.itemId];
      if (short <= 0 || item == null || entry.itemId == lmdItemId) {
        continue;
      }
      final stage = bestFarmStage(table.material(entry.itemId));
      final sanity = stage?.sanityPerItem;
      if (stage == null || sanity == null) {
        gaps.add(
          PlanFarmGap(
            item: item,
            need: entry.need.ceil(),
            short: short,
          ),
        );
      } else {
        rows.add(
          PlanFarmRow(
            item: item,
            need: entry.need.ceil(),
            short: short,
            stage: stage,
            sanityPerItem: sanity,
          ),
        );
      }
    }
    rows.sort((a, b) {
      final bySanity = b.sanity.compareTo(a.sanity);
      return bySanity != 0 ? bySanity : a.item.itemId.compareTo(b.item.itemId);
    });
    return PlanFarmRoute(
      rows: rows,
      gaps: gaps,
      supply: costService.estimateSupplyRuns(
        exp: shortage.exp.shortage,
        lmd: shortage.shortOf(lmdItemId),
      ),
      hasMatrix: true,
    );
  }

  /// Materials with a stage, the most expensive first.
  final List<PlanFarmRow> rows;

  /// Materials without one: they come from shops, missions or events.
  final List<PlanFarmGap> gaps;

  /// Runs for EXP and LMD, with [hasMatrix] including the LMD of the
  /// recipes.
  final PlanSupplyRuns supply;

  /// Whether drop statistics were there to look for stages with.
  final bool hasMatrix;

  /// Of [rows], rounded up.
  int get materialSanity =>
      rows.fold(0.0, (sum, row) => sum + row.sanity).ceil();

  int get sanity => materialSanity + supply.sanity;

  bool get isEmpty => rows.isEmpty && gaps.isEmpty && supply.sanity == 0;
}

/// The open stage that gives [material] for the least Sanity.
///
/// Stages with fewer reported clears than the farming page's default filter
/// come second to the others: a rare drop that fell in one of three clears
/// would lead every list. Our choice; the statistics name no such limit.
FarmStageRow? bestFarmStage(FarmMaterial? material) {
  if (material == null) {
    return null;
  }
  return [
    ...material.ranked(minSamples: FarmFilters.defaultMinSamples),
    ...material.stages,
  ].where((row) => row.sanityPerItem != null).firstOrNull;
}

/// What an item costs in Sanity, farmed itself or made.
class _SanityPrices {
  _SanityPrices(
    this.costService,
    this.table,
    BuildingFormulaBundle formulas,
  ) {
    // As `computeShortage` picks recipes: chip conversions (F_ASC of the
    // workshop) go both ways and are none.
    for (final formula in formulas.manufactFormulas) {
      if (formula.formulaType == 'F_ASC' && formula.costs.isNotEmpty) {
        _recipes[formula.itemId] = (formula.costs, formula.count, 0);
      }
    }
    for (final formula in formulas.workshopFormulas) {
      if (formula.formulaType != 'F_ASC' && formula.costs.isNotEmpty) {
        _recipes[formula.itemId] =
            (formula.costs, formula.count, formula.goldCost);
      }
    }
  }

  final PlanCostService costService;
  final FarmingTable table;
  final _recipes = <String, (List<FormulaCost>, int, int)>{};
  final _prices = <String, double?>{};

  /// Sanity of one LMD, on the stage the estimate uses for it.
  late final double _lmdPrice = () {
    const amount = 1000000.0;
    return costService.estimateSupplyRuns(exp: 0, lmd: amount).sanity / amount;
  }();

  double? _direct(String itemId) => itemId == lmdItemId
      ? _lmdPrice
      : bestFarmStage(table.material(itemId))?.sanityPerItem;

  double? _priceOf(String itemId) {
    if (_prices.containsKey(itemId)) {
      return _prices[itemId];
    }
    // A recipe loop ends at the direct price.
    final direct = _prices[itemId] = _direct(itemId);
    final crafted = _craftedPrice(itemId);
    return _prices[itemId] = switch ((direct, crafted)) {
      (final a?, final b?) => a < b ? a : b,
      (final a, final b) => a ?? b,
    };
  }

  /// Null without a recipe, or when an ingredient has no price.
  double? _craftedPrice(String itemId) {
    final recipe = _recipes[itemId];
    if (recipe == null) {
      return null;
    }
    final (costs, count, goldCost) = recipe;
    var sum = goldCost * _lmdPrice;
    for (final cost in costs) {
      final price = _priceOf(cost.id);
      if (price == null) {
        return null;
      }
      sum += price * cost.count;
    }
    return sum / (count < 1 ? 1 : count);
  }

  bool _isWorthwhile(String itemId) {
    final direct = _direct(itemId);
    if (direct == null) {
      return true;
    }
    final crafted = _craftedPrice(itemId);
    return crafted != null && crafted < direct;
  }

  /// [formulas] without the recipes of items that are cheaper to farm.
  BuildingFormulaBundle worthwhile(BuildingFormulaBundle formulas) {
    return BuildingFormulaBundle(
      workshopFormulas: [
        for (final formula in formulas.workshopFormulas)
          if (_isWorthwhile(formula.itemId)) formula,
      ],
      manufactFormulas: [
        for (final formula in formulas.manufactFormulas)
          if (_isWorthwhile(formula.itemId)) formula,
      ],
    );
  }
}
