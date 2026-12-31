import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/domain/building_formula.dart';
import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/operator.dart';

/// Real plan costs, trimmed from the KR tables
/// (`fixtures/plan_costs_kr.json`): Exusiai (6 stars, three skills, two
/// modules with costs), Windscoot (4 stars, two skills), Popukar (3 stars,
/// one skill and no Elite 2), 12F (2 stars) and Lancet-2 (1 star), neither
/// of which has a skill; the items they cost and the recipes of those items.
class PlanKrFixture {
  PlanKrFixture._(this.operators, this.items, this.formulas);

  static const exusiai = 'char_103_angel';
  static const windscoot = 'char_445_wscoot';
  static const popukar = 'char_281_popka';
  static const twelveF = 'char_009_12fce';
  static const lancet2 = 'char_285_medic2';

  /// [owned] sets the owned count of items by id.
  factory PlanKrFixture.load({Map<String, int> owned = const {}}) {
    final json = jsonDecode(
      File('test/features/plan/fixtures/plan_costs_kr.json').readAsStringSync(),
    ) as Map<String, Object?>;
    return PlanKrFixture._(
      [
        for (final operator in json['operators'] as List<Object?>)
          OperatorDetail.fromJson({
            ...(operator as Map).cast<String, Object?>(),
            // The same tables for every operator; the file has them once.
            'eliteExpCosts': json['eliteExpCosts'],
            'eliteUpgradeGoldCosts': json['eliteUpgradeGoldCosts'],
          }),
      ],
      [
        for (final item in json['items'] as List<Object?>)
          ItemEntry.fromJson({
            ...(item as Map).cast<String, Object?>(),
            'ownedCount': owned[item['itemId']] ?? 0,
          }),
      ],
      BuildingFormulaBundle.fromJson(
        (json['buildingFormulas'] as Map).cast<String, Object?>(),
      ),
    );
  }

  final List<OperatorDetail> operators;
  final List<ItemEntry> items;
  final BuildingFormulaBundle formulas;

  late final Map<String, ItemEntry> itemsById = {
    for (final item in items) item.itemId: item,
  };

  OperatorDetail operator(String id) =>
      operators.firstWhere((operator) => operator.id == id);
}
