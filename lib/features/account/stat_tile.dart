import 'dart:convert';

import '../../domain/operator.dart';
import '../operators/operators_list_controller.dart';
import '../shared/operator_obtain.dart';
import 'roster.dart';

/// Key of the account page in `UserData.toolState`.
const accountToolId = 'account';

/// Most stat tiles one user keeps.
const maxStatTiles = 12;

/// The dimensions of the operator list a tile can use.
const statTileDimensions = [
  OperatorFilterDimension.rarity,
  OperatorFilterDimension.profession,
  OperatorFilterDimension.subProfession,
  OperatorFilterDimension.obtain,
  OperatorFilterDimension.module,
];

/// Levels a tile can ask for.
const statTileLevels = [40, 50, 60, 70, 80, 90];

/// The conditions of one stat tile: what the operator list can filter by
/// ([filters]) and what only the account knows. Values of one condition are
/// alternatives; an operator needs every condition that has any.
class StatTile {
  const StatTile({
    this.filters = const OperatorFilters(),
    this.elites = const {},
    this.minLevel,
    this.potentials = const {},
    this.masteries = const {},
    this.moduleStages = const {},
  });

  /// Only [statTileDimensions] and the ownership.
  final OperatorFilters filters;

  /// 0 to 2.
  final Set<int> elites;

  /// At this level or above, in whatever elite phase.
  final int? minLevel;

  /// As stored: 0 without extra potential, 5 for full.
  final Set<int> potentials;

  /// The highest mastery of any skill, 0 to 3.
  final Set<int> masteries;

  /// The stage of the best unlocked module; 0 is an operator who has modules
  /// and none of them unlocked.
  final Set<int> moduleStages;

  /// Whether a condition needs the account's training. The operator list has
  /// no such filters.
  bool get usesTraining =>
      elites.isNotEmpty ||
      minLevel != null ||
      potentials.isNotEmpty ||
      masteries.isNotEmpty ||
      moduleStages.isNotEmpty;

  bool get isEmpty => !usesTraining && !filters.hasDimension;

  StatTile copyWith({
    OperatorFilters? filters,
    Set<int>? elites,
    int? Function()? minLevel,
    Set<int>? potentials,
    Set<int>? masteries,
    Set<int>? moduleStages,
  }) {
    return StatTile(
      filters: filters ?? this.filters,
      elites: elites ?? this.elites,
      minLevel: minLevel == null ? this.minLevel : minLevel(),
      potentials: potentials ?? this.potentials,
      masteries: masteries ?? this.masteries,
      moduleStages: moduleStages ?? this.moduleStages,
    );
  }

  /// These conditions without the ones on training.
  StatTile get withoutTraining => StatTile(filters: filters);

  /// Null for what is no tile, or one without a condition this version knows.
  static StatTile? fromJson(Object? json) {
    if (json is! Map) {
      return null;
    }
    Set<int> numbers(String key, int max) => {
          if (json[key] case final List<Object?> values)
            for (final value in values)
              if (value is int && value >= 0 && value <= max) value,
        };
    var filters = OperatorFilters(
      owned: switch (json['owned']) { final bool owned => owned, _ => null },
    );
    for (final dimension in statTileDimensions) {
      if (json[dimension.param] case final List<Object?> values) {
        filters = filters.withSelection(dimension, {
          for (final value in values)
            if (value is String && value.isNotEmpty && value.length <= 64)
              value,
        });
      }
    }
    final level = json['level'];
    final tile = StatTile(
      filters: filters,
      elites: numbers('elite', 2),
      minLevel: level is int && level > 0 && level <= 120 ? level : null,
      potentials: numbers('potential', 5),
      masteries: numbers('mastery', 3),
      moduleStages: numbers('moduleStage', RosterCounts.moduleLastStage),
    );
    // Only owned operators are trained.
    final checked = tile.usesTraining && filters.owned == false
        ? tile.withoutTraining
        : tile;
    return checked.isEmpty ? null : checked;
  }

  /// Sorted, so that equal conditions give equal JSON.
  Map<String, Object?> toJson() {
    List<int> sorted(Set<int> values) => values.toList()..sort();
    return {
      for (final dimension in statTileDimensions)
        if (filters.of(dimension).isNotEmpty)
          dimension.param: filters.of(dimension).toList()..sort(),
      if (filters.owned case final owned?) 'owned': owned,
      if (elites.isNotEmpty) 'elite': sorted(elites),
      if (minLevel != null) 'level': minLevel,
      if (potentials.isNotEmpty) 'potential': sorted(potentials),
      if (masteries.isNotEmpty) 'mastery': sorted(masteries),
      if (moduleStages.isNotEmpty) 'moduleStage': sorted(moduleStages),
    };
  }

  @override
  bool operator ==(Object other) =>
      other is StatTile && jsonEncode(other.toJson()) == jsonEncode(toJson());

  @override
  int get hashCode => jsonEncode(toJson()).hashCode;
}

/// The stored tiles; what cannot be read is left out.
List<StatTile> statTilesOf(Map<String, Object?>? state) {
  final tiles = state?['tiles'];
  return [
    if (tiles is List)
      for (final entry in tiles)
        if (StatTile.fromJson(entry) case final tile?) tile,
  ].take(maxStatTiles).toList();
}

Map<String, Object?> statTilesToJson(List<StatTile> tiles) => {
      'tiles': [for (final tile in tiles) tile.toJson()],
    };

/// Finds the operators of a tile. [options], made of `operators` and
/// `includeUnreleased` (the preference), are what the operator list works on,
/// so that a tile and the list it opens agree.
class StatTileMatcher {
  factory StatTileMatcher({
    required Roster roster,
    required List<OperatorSummary> operators,
    OperatorObtainFlags obtain = const OperatorObtainFlags(),
    bool includeUnreleased = true,
  }) {
    final all = OperatorFilterOptions.from(operators, obtain: obtain);
    return StatTileMatcher._(
      roster: roster,
      options: includeUnreleased
          ? all
          : OperatorFilterOptions.from(
              operators,
              obtain: obtain,
              includeUnreleased: false,
            ),
      all: all,
    );
  }

  const StatTileMatcher._({
    required this.roster,
    required this.options,
    required this.all,
  });

  final Roster roster;
  final OperatorFilterOptions options;

  /// The options of every operator, also while the preference hides the
  /// unreleased ones: a stored tile can still name what only those have.
  final OperatorFilterOptions all;

  /// The source region(s), upper case, of the values in [tile] that only
  /// unreleased operators have; null without such a value.
  String? unreleasedSourceOf(StatTile tile) {
    final sources = {
      for (final dimension in statTileDimensions)
        for (final value in tile.filters.of(dimension))
          ...?all.unreleasedSourceOf(dimension, value)?.split(' · '),
    };
    return sources.isEmpty ? null : sources.join(' · ');
  }

  /// Whether [tile] opens the operator list: the list cannot filter by
  /// training, and it drops a value no operator of the region has.
  bool opensList(StatTile tile) =>
      !tile.usesTraining &&
      statTileDimensions.every(
        (dimension) => tile.filters
            .of(dimension)
            .every(options.allValues(dimension).contains),
      );

  /// The operators [tile] counts, newest first. Without a condition on the
  /// training no unreleased one counts: the operator list, which shows those
  /// tiles, keeps them in a strip outside its own count.
  List<RosterOperator> matches(StatTile tile) => [
        for (final operator in roster.operators)
          if (_matches(operator, tile)) operator,
      ];

  bool _matches(RosterOperator operator, StatTile tile) {
    final filters = tile.filters;
    final detail = operator.detail;
    if (detail.isUnreleased && !tile.usesTraining) {
      return false;
    }
    if (filters.owned != null && filters.owned != operator.isOwned) {
      return false;
    }
    for (final dimension in statTileDimensions) {
      if (dimension == OperatorFilterDimension.profession ||
          dimension == OperatorFilterDimension.subProfession) {
        continue;
      }
      final picked = filters.of(dimension);
      if (picked.isNotEmpty &&
          !picked.any(options.valuesOf(detail.id, dimension).contains)) {
        return false;
      }
    }
    final branch = options
            .valuesOf(detail.id, OperatorFilterDimension.subProfession)
            .firstOrNull ??
        '';
    if (!filters.matchesClass(
      detail.profession,
      branch,
      all.branchesByProfession,
    )) {
      return false;
    }
    if (!tile.usesTraining) {
      return true;
    }
    final training = operator.training;
    if (training == null) {
      return false;
    }
    bool passes(Set<int> picked, int value) =>
        picked.isEmpty || picked.contains(value);
    return passes(tile.elites, training.elite) &&
        training.level >= (tile.minLevel ?? 0) &&
        passes(tile.potentials, training.potential) &&
        passes(tile.masteries, operator.highestMastery) &&
        (tile.moduleStages.isEmpty ||
            (operator.modules.isNotEmpty &&
                tile.moduleStages.contains(operator.highestModuleStage)));
  }
}
