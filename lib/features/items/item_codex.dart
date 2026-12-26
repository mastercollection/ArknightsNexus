import '../../domain/building_formula.dart';
import '../../domain/item.dart';
import '../../domain/packs/events.dart';
import '../../domain/packs/item_extras.dart';
import '../../domain/region_snapshot.dart';
import '../../domain/stage.dart';
import 'item_format.dart';

/// An operator as the item pages name one.
typedef ItemOperatorInfo = ({
  String name,
  int rarity,
  String? unreleasedSource,
});

/// Every item of a region with what the item pages look up, built once per
/// snapshot.
class ItemCodex {
  ItemCodex({
    required this.items,
    List<StageSummary> stages = const [],
    this.formulas = const BuildingFormulaBundle(),
    this.operators = const {},
    this.roomNames = const {},
  })  : byId = {for (final item in items) item.itemId: item},
        stages = {for (final stage in stages) stage.stageId: stage},
        _stageOrder = {
          for (final (index, stage) in stages.indexed) stage.stageId: index,
        };

  factory ItemCodex.ofSnapshot(RegionSnapshot snapshot) {
    return ItemCodex(
      items: snapshot.items,
      stages: snapshot.stages,
      formulas: snapshot.buildingFormulas,
      operators: {
        for (final operator in snapshot.operators)
          operator.id: (
            name: operator.name,
            rarity: operator.rarity,
            unreleasedSource: operator.unreleasedSource,
          ),
      },
      roomNames: {
        for (final MapEntry(:key, :value) in snapshot.reference.rooms.entries)
          key.toUpperCase(): value,
      },
    );
  }

  final List<ItemEntry> items;
  final Map<String, ItemEntry> byId;
  final Map<String, StageSummary> stages;
  final Map<String, int> _stageOrder;
  final BuildingFormulaBundle formulas;
  final Map<String, ItemOperatorInfo> operators;

  /// The game's names of the base rooms, by id in capitals.
  final Map<String, String> roomNames;

  /// [items] with the versions of one item together; see [ItemGroup].
  late final List<ItemGroup> groups = groupItemVersions(items);

  late final Map<String, ItemGroup> _groupOf = {
    for (final group in groups)
      for (final item in group.versions) item.itemId: group,
  };

  /// The other items that are [itemId] under another id.
  List<ItemEntry> otherVersionsOf(String itemId) => [
        for (final item in _groupOf[itemId]?.versions ?? const <ItemEntry>[])
          if (item.itemId != itemId) item,
      ];

  /// The stages the game lists as sources of [item] (`stageDropList`). For
  /// an item without that list, the stages whose own reward list has it:
  /// the tokens of a few events are only named there.
  List<ItemStageSource> stageSourcesOf(ItemEntry item) {
    if (item.stageDropList.isNotEmpty) {
      return [
        for (final drop in item.stageDropList)
          if (stages[drop.stageId] case final stage?)
            _source(stage, drop.occPer),
      ];
    }
    return _rewardStages[item.itemId] ?? const [];
  }

  /// Items by the reward lists of the stages: what a clear can give again,
  /// not the rewards of a first clear.
  late final Map<String, List<ItemStageSource>> _rewardStages = () {
    final byItem = <String, List<ItemStageSource>>{};
    for (final stage in stages.values) {
      final seen = <String>{};
      for (final reward in stage.rewards) {
        if (_repeatedDrops.contains(reward.dropType) && seen.add(reward.id)) {
          (byItem[reward.id] ??= []).add(_source(stage, reward.occPercent));
        }
      }
    }
    return byItem;
  }();

  ItemStageSource _source(StageSummary stage, String frequency) =>
      ItemStageSource(
        stage: stage,
        frequency: frequency,
        order: _stageOrder[stage.stageId] ?? 0,
      );

  static const _repeatedDrops = {'NORMAL', 'SPECIAL', 'ADDITIONAL'};
}

/// A stage that drops an item, with the game's frequency word (`OFTEN`).
class ItemStageSource {
  const ItemStageSource({
    required this.stage,
    required this.frequency,
    this.order = 0,
  });

  final StageSummary stage;
  final String frequency;

  /// The place of the stage in the region's stage table.
  final int order;
}

/// The versions of one item: the game gives the token of a rerun, the yearly
/// permit or the renaming card of a season a new id with the same name.
class ItemGroup {
  ItemGroup(this.versions) : assert(versions.isNotEmpty);

  /// In table order, at least one.
  final List<ItemEntry> versions;

  /// The version that stands for all.
  ItemEntry get item => versions.first;

  late final ItemKind kind = itemKindOf(item);

  /// The tier the list shows and filters by.
  late final int tier = itemShownTierOf(item, kind);

  /// Set when no version is out in the region.
  String? get unreleasedSource =>
      versions.every((item) => item.unreleasedSource != null)
          ? item.unreleasedSource
          : null;

  late final String _text = [
    for (final item in versions) ...[
      item.name,
      item.itemId,
      item.itemType,
      item.classifyType,
      item.description,
      item.usage,
      item.obtainApproach,
    ],
  ].where((text) => text.isNotEmpty).toSet().join('\n').toLowerCase();

  /// Whether [needle] (lower case) is in a text of a version or in the name
  /// of an event that has one.
  bool matches(String needle, ItemEventIndex events) =>
      needle.isEmpty ||
      _text.contains(needle) ||
      versions.any(
        (item) => events
            .eventsOf(item.itemId)
            .any((event) => event.name.toLowerCase().contains(needle)),
      );
}

/// Puts items of the same name and type together, each group where its
/// first item stands. The packs of one name with different contents are
/// one group too: their pages tell them apart.
List<ItemGroup> groupItemVersions(Iterable<ItemEntry> items) {
  final groups = <(String, String, String), List<ItemEntry>>{};
  for (final item in items) {
    (groups[(item.name, item.itemType, item.classifyType)] ??= []).add(item);
  }
  return [for (final versions in groups.values) ItemGroup(versions)];
}

/// The events that use an item as their currency, by item id.
class ItemEventIndex {
  const ItemEventIndex(this._events);

  factory ItemEventIndex.of(EventsData data) {
    final events = <String, List<EventEntry>>{};
    for (final event in data.events) {
      for (final currency in event.currencies) {
        (events[currency.itemId] ??= []).add(event);
      }
    }
    return ItemEventIndex(events);
  }

  static const empty = ItemEventIndex({});

  final Map<String, List<EventEntry>> _events;

  /// Newest first, as [EventsData.events] has them.
  List<EventEntry> eventsOf(String itemId) => _events[itemId] ?? const [];
}

/// Where an item can come from.
enum ItemSource { stage, craft, shop, event }

/// The sources of [group]. [extras] knows the shops: without the pack no
/// item has one. [codex] knows the stages of the few items whose own row
/// names none.
Set<ItemSource> itemSourcesOf(
  ItemGroup group, {
  required ItemCodex? codex,
  required ItemEventIndex events,
  ItemExtras? extras,
}) {
  final versions = group.versions;
  return {
    if (versions.any(
      (item) => codex == null
          ? item.stageDropList.isNotEmpty
          : codex.stageSourcesOf(item).isNotEmpty,
    ))
      ItemSource.stage,
    if (versions.any((item) => item.buildingProductList.isNotEmpty))
      ItemSource.craft,
    if (extras != null &&
        versions.any((item) => extras.shops.containsKey(item.itemId)))
      ItemSource.shop,
    // The events pack names the event; the item type says it without.
    if (group.kind == ItemKind.event ||
        versions.any((item) => events.eventsOf(item.itemId).isNotEmpty))
      ItemSource.event,
  };
}

/// Which items the list is about.
enum ItemScope {
  /// What a plan can need: the items of the depot, with their owned counts.
  depot,

  /// Everything the item table has.
  all,
}

/// How the item list is narrowed. Kept for the session.
class ItemFilters {
  const ItemFilters({
    this.scope = ItemScope.depot,
    this.kinds = const {},
    this.tiers = const {},
    this.sources = const {},
    this.query = '',
  });

  final ItemScope scope;
  final Set<ItemKind> kinds;
  final Set<int> tiers;
  final Set<ItemSource> sources;
  final String query;

  /// Filter groups in use; the scope and the search are none.
  int get activeCount =>
      (kinds.isEmpty ? 0 : 1) +
      (tiers.isEmpty ? 0 : 1) +
      (sources.isEmpty ? 0 : 1);

  ItemFilters copyWith({
    ItemScope? scope,
    Set<ItemKind>? kinds,
    Set<int>? tiers,
    Set<ItemSource>? sources,
    String? query,
  }) {
    return ItemFilters(
      scope: scope ?? this.scope,
      kinds: kinds ?? this.kinds,
      tiers: tiers ?? this.tiers,
      sources: sources ?? this.sources,
      query: query ?? this.query,
    );
  }

  /// Without the category, tier and source choices.
  ItemFilters cleared() => ItemFilters(scope: scope, query: query);
}

/// The groups that pass [ItemFilters], and how many each choice of a filter
/// would show with the other filters as they are.
class ItemListResult {
  const ItemListResult({
    required this.groups,
    required this.kindCounts,
    required this.tierCounts,
    required this.sourceCounts,
    required this.total,
  });

  final List<ItemGroup> groups;

  /// Every kind, tier and source of the scope is a key, also with a count
  /// of 0.
  final Map<ItemKind, int> kindCounts;
  final Map<int, int> tierCounts;
  final Map<ItemSource, int> sourceCounts;

  /// Groups in the scope.
  final int total;
}

ItemListResult filterItemGroups(
  List<ItemGroup> groups,
  ItemFilters filters, {
  required Set<ItemSource> Function(ItemGroup group) sourcesOf,
  ItemEventIndex events = ItemEventIndex.empty,
}) {
  final needle = filters.query.trim().toLowerCase();
  final passed = <ItemGroup>[];
  final kinds = <ItemKind, int>{};
  final tiers = <int, int>{};
  final sources = <ItemSource, int>{};
  for (final group in groups) {
    final own = sourcesOf(group);
    kinds[group.kind] ??= 0;
    if (group.tier > 0) {
      tiers[group.tier] ??= 0;
    }
    for (final source in own) {
      sources[source] ??= 0;
    }
    if (!group.matches(needle, events)) {
      continue;
    }
    final byKind = filters.kinds.isEmpty || filters.kinds.contains(group.kind);
    final byTier = filters.tiers.isEmpty || filters.tiers.contains(group.tier);
    final bySource =
        filters.sources.isEmpty || filters.sources.any(own.contains);
    if (byTier && bySource) {
      kinds[group.kind] = kinds[group.kind]! + 1;
    }
    if (byKind && bySource && group.tier > 0) {
      tiers[group.tier] = tiers[group.tier]! + 1;
    }
    if (byKind && byTier) {
      for (final source in own) {
        sources[source] = sources[source]! + 1;
      }
    }
    if (byKind && byTier && bySource) {
      passed.add(group);
    }
  }
  return ItemListResult(
    groups: passed,
    kindCounts: {
      for (final kind in ItemKind.values)
        if (kinds[kind] case final count?) kind: count,
    },
    tierCounts: {
      for (final tier in tiers.keys.toList()..sort()) tier: tiers[tier]!,
    },
    sourceCounts: {
      for (final source in ItemSource.values)
        if (sources[source] case final count?) source: count,
    },
    total: groups.length,
  );
}

/// The order of the event items in the list: the newest event first, then
/// the items no event of the pack names.
List<ItemGroup> eventGroupsNewestFirst(
  List<ItemGroup> groups,
  ItemEventIndex events,
) {
  int startOf(ItemGroup group) {
    var latest = -1;
    for (final item in group.versions) {
      for (final event in events.eventsOf(item.itemId)) {
        if (event.startTime > latest) {
          latest = event.startTime;
        }
      }
    }
    return latest;
  }

  final starts = {for (final group in groups) group: startOf(group)};
  final indexed = groups.indexed.toList()
    ..sort((left, right) {
      final byStart = starts[right.$2]!.compareTo(starts[left.$2]!);
      return byStart != 0 ? byStart : left.$1.compareTo(right.$1);
    });
  return [for (final (_, group) in indexed) group];
}
