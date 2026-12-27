import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/packs/operator_forms.dart';
import 'package:arknight_nexus/domain/packs/preview.dart';
import 'package:arknight_nexus/features/shared/operator_lookup.dart';
import 'package:arknight_nexus/services/plan_cost_service.dart';

import 'plan_fixture.dart';

/// Real data of an operator with forms and of one with a module of a region
/// ahead (`fixtures/plan_forms_kr.json`): Amiya with the six modules the KR
/// table lists under her, her two forms, and Shu, who has a module in CN that
/// KR lacks. With the items of [PlanKrFixture] and those these cost.
class PlanFormsFixture {
  PlanFormsFixture._(
      this.base, this.operators, this.forms, this.ahead, this._items);

  static const amiya = 'char_002_amiya';
  static const guard = 'char_1001_amiya2';
  static const medic = 'char_1037_amiya3';
  static const shu = 'char_2025_shu';

  /// Shu's module of CN.
  static const aheadModule = 'uniequip_003_shu';

  /// The modules of Amiya's forms, which the region's table lists under her.
  static const formModules = [
    'uniequip_001_amiya2',
    'uniequip_002_amiya2',
    'uniequip_001_amiya3',
    'uniequip_002_amiya3',
  ];

  factory PlanFormsFixture.load() {
    final base = PlanKrFixture.load();
    final json = jsonDecode(
      File('test/features/plan/fixtures/plan_forms_kr.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final tables = jsonDecode(
      File('test/features/plan/fixtures/plan_costs_kr.json').readAsStringSync(),
    ) as Map<String, Object?>;
    OperatorDetail operator(Object? value) => OperatorDetail.fromJson({
          ...(value! as Map).cast<String, Object?>(),
          'eliteExpCosts': tables['eliteExpCosts'],
          'eliteUpgradeGoldCosts': tables['eliteUpgradeGoldCosts'],
        });
    return PlanFormsFixture._(
      base,
      [for (final value in json['operators']! as List) operator(value)],
      OperatorFormsData(
        forms: [
          for (final value in json['forms']! as List)
            OperatorForm(
              operator: operator((value as Map)['operator']),
              baseId: value['baseId'] as String,
              unlockStageIds: [
                for (final id in value['unlockStageIds'] as List) id as String,
              ],
            ),
        ],
      ),
      PreviewData.fromJson({
        'sources': {
          for (final MapEntry(:key, :value)
              in (json['ahead']! as Map<String, Object?>).entries)
            key: {'modules': value},
        },
      }),
      [
        for (final item in json['items']! as List)
          ItemEntry.fromJson((item as Map).cast<String, Object?>()),
      ],
    );
  }

  final PlanKrFixture base;

  /// Amiya and Shu as the snapshot has them.
  final List<OperatorDetail> operators;
  final OperatorFormsData forms;

  /// The shard `modules` of the preview pack.
  final PreviewData ahead;
  final List<ItemEntry> _items;

  late final List<ItemEntry> items = [...base.items, ..._items];
  late final Map<String, ItemEntry> itemsById = {
    for (final item in items) item.itemId: item,
  };

  /// The operator as the plan gets it from the lookup; without the modules
  /// of a region ahead when their pack [failed].
  PlanOperatorDetail detail(String id, {bool failed = false}) {
    final ahead = failed ? const PreviewData() : this.ahead;
    for (final form in forms.forms) {
      if (form.operator.id == id) {
        return PlanOperatorDetail.of(
          withAheadModules(form.operator, ahead),
          baseId: form.baseId,
          extrasFailed: failed,
        );
      }
    }
    final operator = operators.firstWhere((operator) => operator.id == id);
    final own = ownModulesOf(operator);
    return PlanOperatorDetail.of(
      withAheadModules(operator.copyWith(modules: own), ahead),
      formModuleIds: {
        for (final module in operator.modules)
          if (!own.contains(module)) module.uniEquipId,
      },
      extrasFailed: failed,
    );
  }
}
