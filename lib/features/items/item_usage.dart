import 'dart:math' as math;

import '../../domain/building_formula.dart';
import '../../domain/item.dart';
import '../../domain/operator.dart';
import '../../domain/packs/events.dart';
import 'item_codex.dart';

/// What one operator needs of an item to be raised all the way: every
/// promotion, every skill to its highest mastery and every module.
class ItemOperatorUse {
  const ItemOperatorUse({
    required this.operatorId,
    this.level = 0,
    this.promotion = 0,
    this.skill = 0,
    this.mastery = 0,
    this.module = 0,
  });

  final String operatorId;

  /// LMD for the levels.
  final int level;
  final int promotion;

  /// Skill levels 2 to 7, which all skills share.
  final int skill;

  /// Masteries 1 to 3 of every skill.
  final int mastery;
  final int module;

  int get total => level + promotion + skill + mastery + module;
}

/// The operators that need an item, by item id.
class ItemUses {
  const ItemUses(this._byItem);

  static const empty = ItemUses({});

  /// Counts the costs of [operators]. Pure and free of shared state, so it
  /// can run on another isolate.
  factory ItemUses.of(List<OperatorDetail> operators) {
    final byItem = <String, List<ItemOperatorUse>>{};
    for (final operator in operators) {
      final tallies = <String, _Tally>{};
      _Tally tally(String itemId) => tallies[itemId] ??= _Tally();

      for (final (elite, row) in operator.eliteUpgradeGoldCosts.indexed) {
        // One cost per level below the cap; the table can hold more.
        final cap = operator.eliteCaps.elementAtOrNull(elite) ?? 0;
        final cost = row
            .take(math.max(0, cap - 1))
            .where((cost) => cost > 0)
            .fold(0, (sum, cost) => sum + cost);
        if (cost > 0) {
          tally(lmdItemId).level += cost;
        }
      }
      for (final cost in operator.eliteEvolveGoldCosts) {
        if (cost > 0) {
          tally(lmdItemId).promotion += cost;
        }
      }
      for (final costs in operator.eliteEvolveCosts) {
        for (final cost in costs) {
          tally(cost.id).promotion += cost.count.round();
        }
      }
      for (final stage in operator.allSkillLevelUpCosts) {
        for (final cost in stage.costs) {
          tally(cost.id).skill += cost.count.round();
        }
      }
      for (final skill in operator.skills) {
        for (final stage in skill.upgradeCosts) {
          for (final cost in stage.costs) {
            tally(cost.id).mastery += cost.count.round();
          }
        }
      }
      for (final module in operator.modules) {
        for (final costs in module.itemCost?.values ??
            const Iterable<List<OperatorCost>>.empty()) {
          for (final cost in costs) {
            tally(cost.id).module += cost.count.round();
          }
        }
      }
      for (final MapEntry(key: itemId, value: tally) in tallies.entries) {
        (byItem[itemId] ??= []).add(
          ItemOperatorUse(
            operatorId: operator.id,
            level: tally.level,
            promotion: tally.promotion,
            skill: tally.skill,
            mastery: tally.mastery,
            module: tally.module,
          ),
        );
      }
    }
    for (final uses in byItem.values) {
      // The largest need first; equal ones keep the operators' own order.
      final indexed = uses.indexed.toList()
        ..sort((left, right) {
          final byTotal = right.$2.total.compareTo(left.$2.total);
          return byTotal != 0 ? byTotal : left.$1.compareTo(right.$1);
        });
      uses.setAll(0, [for (final (_, use) in indexed) use]);
    }
    return ItemUses(byItem);
  }

  final Map<String, List<ItemOperatorUse>> _byItem;

  /// The largest need first.
  List<ItemOperatorUse> of(String itemId) => _byItem[itemId] ?? const [];
}

class _Tally {
  int level = 0;
  int promotion = 0;
  int skill = 0;
  int mastery = 0;
  int module = 0;
}

/// A by-product of the workshop with its share of the draws.
class ItemByproduct {
  const ItemByproduct({
    required this.itemId,
    required this.count,
    required this.share,
  });

  final String itemId;
  final int count;

  /// 0 to 1, among the by-products of the recipe.
  final double share;
}

/// A way to make an item in the base.
class ItemRecipe {
  const ItemRecipe({
    required this.formulaId,
    required this.itemId,
    required this.roomId,
    required this.roomLevel,
    required this.count,
    required this.costs,
    this.lmdCost = 0,
    this.byproductRate = 0,
    this.byproducts = const [],
  });

  final String formulaId;

  /// What it makes.
  final String itemId;

  /// `WORKSHOP` or `MANUFACTURE`.
  final String roomId;

  /// The level the room needs; 0 when the table names none.
  final int roomLevel;

  /// How many one craft gives.
  final int count;
  final List<FormulaCost> costs;
  final int lmdCost;

  /// The base chance of a by-product, without an operator's skill.
  final double byproductRate;

  /// The likeliest first.
  final List<ItemByproduct> byproducts;

  /// How many of [itemId] one craft takes; 0 when it takes none.
  num usesOf(String itemId) {
    final cost = costs
        .where((cost) => cost.id == itemId)
        .fold<num>(0, (sum, cost) => sum + cost.count);
    return itemId == lmdItemId ? cost + lmdCost : cost;
  }
}

/// Every recipe of the region.
class ItemRecipes {
  ItemRecipes(BuildingFormulaBundle formulas)
      : all = [
          for (final formula in formulas.workshopFormulas) _workshop(formula),
          for (final formula in formulas.manufactFormulas)
            ItemRecipe(
              formulaId: formula.formulaId,
              itemId: formula.itemId,
              roomId: _manufactureRoom,
              roomLevel: _levelOf(formula.requireRooms, _manufactureRoom),
              count: formula.count,
              costs: formula.costs,
            ),
        ];

  static const _workshopRoom = 'WORKSHOP';
  static const _manufactureRoom = 'MANUFACTURE';

  final List<ItemRecipe> all;

  /// The recipes that make [itemId].
  List<ItemRecipe> making(String itemId) => [
        for (final recipe in all)
          if (recipe.itemId == itemId) recipe,
      ];

  /// The recipes that take [itemId].
  List<ItemRecipe> using(String itemId) => [
        for (final recipe in all)
          if (recipe.usesOf(itemId) > 0) recipe,
      ];

  static int _levelOf(List<FormulaRoomRequirement> rooms, String roomId) {
    for (final room in rooms) {
      if (room.roomId.toUpperCase() == roomId) {
        return room.roomLevel;
      }
    }
    return 0;
  }

  static ItemRecipe _workshop(WorkshopFormula formula) {
    final outcomes = formula.extraOutcomeGroup;
    final weight =
        outcomes.fold<int>(0, (sum, outcome) => sum + outcome.weight);
    final byproducts = [
      if (weight > 0)
        for (final outcome in outcomes)
          ItemByproduct(
            itemId: outcome.itemId,
            count: outcome.itemCount,
            share: outcome.weight / weight,
          ),
    ]..sort((left, right) => right.share.compareTo(left.share));
    return ItemRecipe(
      formulaId: formula.formulaId,
      itemId: formula.itemId,
      roomId: _workshopRoom,
      roomLevel: _levelOf(formula.requireRooms, _workshopRoom),
      count: formula.count,
      costs: formula.costs,
      lmdCost: formula.goldCost,
      byproductRate: byproducts.isEmpty ? 0 : formula.extraOutcomeRate,
      byproducts: byproducts,
    );
  }
}

/// The parts of the game the drop stages of an item are listed by, in the
/// order they are shown: what is always open first.
enum ItemDropArea { supplies, mainStory, event, annihilation, sss, other }

/// The drop stages of one event, chapter, tower or supply zone.
class ItemDropZone {
  const ItemDropZone({
    required this.title,
    required this.stages,
    this.event,
    this.closedTower,
  });

  /// The zone id when the tables have no name.
  final String title;

  /// The number of a Stationary Security Service area that is closed: the
  /// tower table drops its name, its stages stay in the drop lists.
  final int? closedTower;
  final EventEntry? event;
  final List<ItemStageSource> stages;
}

/// [sources] by area and zone. A stage that is listed in several forms with
/// one code (its six-star variant) is one entry. The Annihilation maps of a
/// zone are all different ones: their code is the name of the country.
///
/// Stages stand in the order of the stage table, and so do the zones, but
/// for events: their zones are put together under the event, running events
/// first, then the newest. Without [events] each zone stands for itself.
Map<ItemDropArea, List<ItemDropZone>> groupDropStages(
  List<ItemStageSource> sources, {
  EventsData? events,
  int now = 0,
}) {
  final zones = <ItemDropArea, Map<String, _ZoneDraft>>{};
  final ordered = [...sources]
    ..sort((left, right) => left.order.compareTo(right.order));
  for (final source in ordered) {
    final stage = source.stage;
    final area = _areaOf(stage.zoneType);
    final event =
        area == ItemDropArea.event ? events?.eventOfZone(stage.zoneId) : null;
    final draft = (zones[area] ??= {}).putIfAbsent(
      event?.id ?? stage.zoneId,
      () {
        // The stage table leaves the towers and regions nameless.
        final name = event?.name ??
            _nonEmpty(stage.zoneName) ??
            events?.zoneTitle(stage.zoneId) ??
            (area == ItemDropArea.annihilation ? _nonEmpty(stage.code) : null);
        final tower = name == null && events != null
            ? _towerPattern.firstMatch(stage.zoneId)?.group(1)
            : null;
        return _ZoneDraft(
          name ?? stage.zoneId,
          event,
          closedTower: tower == null ? null : int.parse(tower),
        );
      },
    );
    final form = area == ItemDropArea.annihilation || stage.code.isEmpty
        ? stage.stageId
        : stage.code;
    if (draft.seen.add((form, stage.diffGroup == 'TOUGH'))) {
      draft.stages.add(source);
    }
  }
  return {
    for (final area in ItemDropArea.values)
      if (zones[area] case final drafts?)
        area: _orderedZones(drafts.values.toList(), now),
  };
}

final _towerPattern = RegExp(r'^tower_n_(\d+)$');

List<ItemDropZone> _orderedZones(List<_ZoneDraft> drafts, int now) {
  int startOf(_ZoneDraft draft) => draft.event?.startTime ?? -1;
  bool isOpen(_ZoneDraft draft) => draft.event?.isOpenAt(now) ?? false;
  final indexed = drafts.indexed.toList()
    ..sort((left, right) {
      if (isOpen(left.$2) != isOpen(right.$2)) {
        return isOpen(left.$2) ? -1 : 1;
      }
      final byStart = startOf(right.$2).compareTo(startOf(left.$2));
      return byStart != 0 ? byStart : left.$1.compareTo(right.$1);
    });
  return [
    for (final (_, draft) in indexed)
      ItemDropZone(
        title: draft.title,
        event: draft.event,
        stages: draft.stages,
        closedTower: draft.closedTower,
      ),
  ];
}

class _ZoneDraft {
  _ZoneDraft(this.title, this.event, {this.closedTower});

  final String title;
  final EventEntry? event;
  final int? closedTower;
  final stages = <ItemStageSource>[];
  final seen = <(String, bool)>{};
}

String? _nonEmpty(String? text) => text == null || text.isEmpty ? null : text;

ItemDropArea _areaOf(String? zoneType) => switch (zoneType) {
      'MAINLINE' || 'MAINLINE_ACTIVITY' => ItemDropArea.mainStory,
      'WEEKLY' => ItemDropArea.supplies,
      'ACTIVITY' || 'SIDESTORY' || 'BRANCHLINE' => ItemDropArea.event,
      'CAMPAIGN' => ItemDropArea.annihilation,
      'CLIMB_TOWER' => ItemDropArea.sss,
      _ => ItemDropArea.other,
    };
