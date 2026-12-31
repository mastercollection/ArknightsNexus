import '../../i18n/nexus_i18n.dart';
import '../operators/operators_list_controller.dart';
import 'account_widgets.dart';
import 'stat_tile.dart';

/// Names of the values a stat tile's conditions have.
class StatTileLabels {
  const StatTileLabels(this.i18n, this.branchNames);

  final NexusI18n i18n;

  /// `OperatorFilterOptions.branchNames` of `StatTileMatcher.all`.
  final Map<String, String> branchNames;

  String value(OperatorFilterDimension dimension, String value) {
    String named(String group, {String? otherwise}) {
      for (final name in {value, value.toLowerCase()}) {
        final key = 'rd.operators.list2.$group.$name';
        if (i18n.has(key)) {
          return i18n.t(key);
        }
      }
      return otherwise == null ? value : i18n.t(otherwise, {'value': value});
    }

    return switch (dimension) {
      OperatorFilterDimension.rarity => '$value★',
      OperatorFilterDimension.profession => i18n.profession(value),
      OperatorFilterDimension.subProfession => branchNames[value] ?? value,
      OperatorFilterDimension.obtain => named('obtain'),
      OperatorFilterDimension.module =>
        named('module', otherwise: 'rd.operators.list2.module.type'),
      _ => value,
    };
  }

  String elite(int value) => i18n.t('account.stats.elite', {'value': value});

  String level(int value) => i18n.t('account.tiles.level', {'value': value});

  String potential(int value) => potentialLabel(i18n, value);

  String mastery(int value) => value == 0
      ? i18n.t('rd.plan.masteryNone')
      : i18n.t('account.stats.mastery', {'value': value});

  String moduleStage(int value) => value == 0
      ? i18n.t('account.tiles.moduleLocked')
      : i18n.t('account.stats.moduleStage', {'value': value});

  /// Every condition of [tile], such as `6★ · 가드 · 정예화 2`; alternatives
  /// are joined by a slash.
  String of(StatTile tile) {
    final filters = tile.filters;
    String numbers(Set<int> values, String Function(int) label) =>
        (values.toList()..sort()).map(label).join('/');
    return [
      for (final dimension in statTileDimensions)
        if (filters.of(dimension).isNotEmpty)
          _ordered(dimension, filters.of(dimension))
              .map((entry) => value(dimension, entry))
              .join('/'),
      if (filters.owned case final owned?)
        i18n.t(owned ? 'account.owned' : 'account.notOwned'),
      if (tile.elites.isNotEmpty) numbers(tile.elites, elite),
      if (tile.minLevel case final minLevel?) level(minLevel),
      if (tile.potentials.isNotEmpty) numbers(tile.potentials, potential),
      if (tile.masteries.isNotEmpty) numbers(tile.masteries, mastery),
      if (tile.moduleStages.isNotEmpty) numbers(tile.moduleStages, moduleStage),
    ].join(' · ');
  }

  /// Rarities from the highest; the rest by its id, as it is stored.
  List<String> _ordered(
    OperatorFilterDimension dimension,
    Set<String> values,
  ) {
    final sorted = values.toList()..sort();
    return dimension == OperatorFilterDimension.rarity
        ? sorted.reversed.toList()
        : sorted;
  }
}
