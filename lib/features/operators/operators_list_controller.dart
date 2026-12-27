import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/errors/app_failure.dart';
import '../../data_sources/region_code.dart';
import '../../domain/account_profile.dart';
import '../../domain/operator.dart';
import '../../domain/packs/operator_forms.dart';
import '../../domain/region_reference.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/operator_service.dart';
import '../../ui/redesign/rd_widgets.dart' show failureText;
import '../shared/app_prefs.dart';
import '../shared/number_format.dart';
import '../shared/operator_favorites.dart';
import '../shared/operator_lookup.dart';
import '../shared/operator_obtain.dart';
import '../shared/operator_search.dart';
import '../shared/region_async.dart';
import '../shared/region_operator_counts.dart';
import '../shared/region_snapshot_providers.dart';
import 'operator_list_extras.dart';

/// `useInfiniteSlice` options used by the Vue page.
const operatorsInitialCount = 36;
const operatorsBatchSize = 24;

/// What the operators list filters by. Each holds a set of values; an
/// operator passes a dimension when it has one of them, or all of them for
/// the tag-like dimensions ([OperatorFilterDimensionInfo.matchAll]).
///
/// The values are the game's own ids where the data has them (rarity as a
/// digit, the raw profession, the branch id, `MELEE`, `PHYSICAL`, faction
/// ids), so a link to a filtered list works in every region; recruitment
/// tags and status terms are names, as the snapshot carries them.
enum OperatorFilterDimension {
  rarity,
  profession,

  /// Narrows a picked profession: see [OperatorFilters.matchesClass]. It has
  /// no group of its own; the profession group shows its values.
  subProfession,
  position,
  damage,
  recruitTags,
  affiliation,
  obtain,
  module,
  mechanics,
  baTags,
}

/// Values of [OperatorFilterDimension.obtain].
const operatorObtainRecruit = 'recruit';
const operatorObtainRecruitOnly = 'recruitOnly';
const operatorObtainKernel = 'kernel';
const operatorObtainLimited = 'limited';

/// Values of [OperatorFilterDimension.module] next to the type letters.
const operatorModuleAny = 'any';
const operatorModuleNone = 'none';

/// Values of [OperatorFilterDimension.mechanics]: tags this app derives
/// from the data by rule (the game has no such list).
const operatorMechanicSummoner = 'summoner';
const operatorMechanicAmmo = 'ammo';
const operatorMechanicSpecialModule = 'special';

extension OperatorFilterDimensionInfo on OperatorFilterDimension {
  String title(NexusI18n i18n) => switch (this) {
        OperatorFilterDimension.rarity =>
          i18n.t('operatorsList.filters.rarity'),
        OperatorFilterDimension.profession =>
          i18n.t('operatorsList.filters.profession'),
        OperatorFilterDimension.subProfession =>
          i18n.t('rd.operators.list2.dim.subProfession'),
        OperatorFilterDimension.position =>
          i18n.t('rd.operators.list2.dim.position'),
        OperatorFilterDimension.damage =>
          i18n.t('rd.operators.list2.dim.damage'),
        OperatorFilterDimension.recruitTags =>
          i18n.t('rd.operators.list2.dim.recruitTags'),
        OperatorFilterDimension.affiliation =>
          i18n.t('operatorsList.filters.affiliation'),
        OperatorFilterDimension.obtain =>
          i18n.t('rd.operators.list2.dim.obtain'),
        OperatorFilterDimension.module =>
          i18n.t('rd.operators.list2.dim.module'),
        OperatorFilterDimension.mechanics =>
          i18n.t('rd.operators.list2.dim.mechanics'),
        // `operatorsList.filters.baTags` has no cn, jp or tw text.
        OperatorFilterDimension.baTags =>
          i18n.t('rd.operators.list2.dim.baTags'),
      };

  /// Key fragment of the dimension's chips and groups.
  String get keyName => switch (this) {
        OperatorFilterDimension.rarity => 'rarity',
        OperatorFilterDimension.profession => 'profession',
        OperatorFilterDimension.subProfession => 'sub-profession',
        OperatorFilterDimension.position => 'position',
        OperatorFilterDimension.damage => 'damage',
        OperatorFilterDimension.recruitTags => 'recruit-tags',
        OperatorFilterDimension.affiliation => 'affiliation',
        OperatorFilterDimension.obtain => 'obtain',
        OperatorFilterDimension.module => 'module',
        OperatorFilterDimension.mechanics => 'mechanics',
        OperatorFilterDimension.baTags => 'ba-tags',
      };

  /// Name of the dimension in the address of a filtered list
  /// (`/operators?class=Guard&rarity=6`).
  String get param => switch (this) {
        OperatorFilterDimension.rarity => 'rarity',
        OperatorFilterDimension.profession => 'class',
        OperatorFilterDimension.subProfession => 'branch',
        OperatorFilterDimension.position => 'position',
        OperatorFilterDimension.damage => 'damage',
        OperatorFilterDimension.recruitTags => 'tag',
        OperatorFilterDimension.affiliation => 'power',
        OperatorFilterDimension.obtain => 'obtain',
        OperatorFilterDimension.module => 'module',
        OperatorFilterDimension.mechanics => 'mech',
        OperatorFilterDimension.baTags => 'term',
      };

  /// An operator needs every picked value (tags), not just one of them.
  bool get matchAll =>
      this == OperatorFilterDimension.recruitTags ||
      this == OperatorFilterDimension.mechanics ||
      this == OperatorFilterDimension.baTags;

  /// Long option lists get a search box.
  bool get searchable =>
      this == OperatorFilterDimension.affiliation ||
      this == OperatorFilterDimension.baTags;

  /// The values are this app's own classification, which the group says.
  bool get derived => this == OperatorFilterDimension.mechanics;
}

/// The filter groups, in the order the panel and the chip row list them.
/// [OperatorFilterDimension.subProfession] sits inside the profession group.
const operatorFilterGroups = [
  OperatorFilterDimension.rarity,
  OperatorFilterDimension.profession,
  OperatorFilterDimension.position,
  OperatorFilterDimension.damage,
  OperatorFilterDimension.recruitTags,
  OperatorFilterDimension.affiliation,
  OperatorFilterDimension.obtain,
  OperatorFilterDimension.module,
  OperatorFilterDimension.mechanics,
  OperatorFilterDimension.baTags,
];

/// What the list is ordered by.
enum OperatorSort {
  release,
  rarity,
  name,
  profession,
  maxHp,
  maxAtk,
  maxDef,
  cost,

  /// Elite phase and level of the imported account; offered only with one.
  level,
}

extension OperatorSortInfo on OperatorSort {
  String label(NexusI18n i18n) => switch (this) {
        OperatorSort.release => i18n.t('rd.operators.list2.sort.release'),
        OperatorSort.rarity => i18n.t('operatorsList.filters.rarity'),
        OperatorSort.name => i18n.t('rd.operators.list2.sort.name'),
        OperatorSort.profession => i18n.t('operatorsList.filters.profession'),
        // The stat names of the detail page; the list says under its
        // header which numbers these are ([isStat]).
        OperatorSort.maxHp => i18n.statLabel('hp'),
        OperatorSort.maxAtk => i18n.statLabel('atk'),
        OperatorSort.maxDef => i18n.statLabel('def'),
        OperatorSort.cost => i18n.statLabel('cost'),
        OperatorSort.level => i18n.t('rd.operators.list2.sort.level'),
      };

  /// Value of `sort=` in the address of a list.
  String get param => name;

  /// Names and classes read from A; everything else starts at the top
  /// (newest, highest).
  bool get ascendingByDefault =>
      this == OperatorSort.name || this == OperatorSort.profession;

  /// A stat at the last level of the last elite phase, without trust,
  /// potential or module (`OperatorFacets.maxHp`): the list says so.
  bool get isStat =>
      this == OperatorSort.maxHp ||
      this == OperatorSort.maxAtk ||
      this == OperatorSort.maxDef ||
      this == OperatorSort.cost;
}

/// One selectable value of a [OperatorFilterDimension].
class OperatorFilterOption {
  const OperatorFilterOption({
    required this.dimension,
    required this.value,
    required this.label,
    required this.selected,
    this.count = 0,
    this.depth = 0,
    this.parent,
    this.hasChildren = false,
    this.unreleasedSource,
  });

  final OperatorFilterDimension dimension;
  final String value;
  final String label;
  final bool selected;

  /// Set when only operators the region has not released have the value:
  /// their source region(s), upper case ("CN"). The label is then the
  /// source's own text and is shown with the unreleased badge.
  final String? unreleasedSource;

  /// Operators that have the value among those passing every other filter.
  final int count;

  /// Affiliations: 0 for a root, 1 for a group or team under a nation, 2
  /// for a team under a group.
  final int depth;

  /// Affiliations: the value of the node above; branches: their profession.
  final String? parent;

  /// Affiliations: the node has groups or teams under it.
  final bool hasChildren;
}

/// An applied filter as a chip that removes it.
class OperatorActiveChip {
  const OperatorActiveChip({
    required this.id,
    required this.label,
    required this.onRemove,
    this.unreleasedSource,
  });

  /// Stable per filter value, for keys.
  final String id;
  final String label;
  final VoidCallback onRemove;

  /// See [OperatorFilterOption.unreleasedSource].
  final String? unreleasedSource;
}

class OperatorFilters {
  const OperatorFilters({
    this.query = '',
    this.selected = const {},
    this.owned,
    this.favoritesOnly = false,
    this.reserve = false,
  });

  final String query;

  /// The picked values per dimension; a dimension without picks is absent
  /// or empty.
  final Map<OperatorFilterDimension, Set<String>> selected;

  /// Only owned (true) or only not owned (false) operators of the imported
  /// account; null lists both.
  final bool? owned;

  /// Only the operators marked as favourites.
  final bool favoritesOnly;

  /// Also list the operators nobody can obtain. Unlike the others this adds
  /// to the list; what it adds has a place of its own and is not counted.
  final bool reserve;

  Set<String> of(OperatorFilterDimension dimension) =>
      selected[dimension] ?? const {};

  /// Whether a profession or a branch narrows the list.
  bool get hasClass =>
      of(OperatorFilterDimension.profession).isNotEmpty ||
      of(OperatorFilterDimension.subProfession).isNotEmpty;

  /// Any filter of the panel (the search text is not one of them).
  bool get hasDimension => activeCount > 0;

  /// Number of filters in effect: dimensions with a pick, the ownership
  /// filter, the favourites filter and the switch for the operators nobody
  /// can obtain.
  int get activeCount {
    var count = 0;
    for (final dimension in operatorFilterGroups) {
      if (of(dimension).isNotEmpty ||
          (dimension == OperatorFilterDimension.profession &&
              of(OperatorFilterDimension.subProfession).isNotEmpty)) {
        count += 1;
      }
    }
    return count +
        (owned == null ? 0 : 1) +
        (favoritesOnly ? 1 : 0) +
        (reserve ? 1 : 0);
  }

  /// The profession and branch rule. A picked branch narrows its own
  /// profession and leaves the other picked professions whole: with Guard
  /// and Caster picked, picking the Lord branch lists the Lords and every
  /// Caster. Branches without a picked profession (a link) list just
  /// themselves. [branchesByProfession] says which branches a profession
  /// has.
  bool matchesClass(
    String profession,
    String branch,
    Map<String, Set<String>> branchesByProfession,
  ) {
    final professions = of(OperatorFilterDimension.profession);
    final branches = of(OperatorFilterDimension.subProfession);
    if (professions.isEmpty && branches.isEmpty) {
      return true;
    }
    if (branches.contains(branch)) {
      return true;
    }
    if (!professions.contains(profession)) {
      return false;
    }
    final own = branchesByProfession[profession] ?? const <String>{};
    return !branches.any(own.contains);
  }

  OperatorFilters copyWith({
    String? query,
    Map<OperatorFilterDimension, Set<String>>? selected,
    bool? Function()? owned,
    bool? favoritesOnly,
    bool? reserve,
  }) {
    return OperatorFilters(
      query: query ?? this.query,
      selected: selected ?? this.selected,
      owned: owned == null ? this.owned : owned(),
      favoritesOnly: favoritesOnly ?? this.favoritesOnly,
      reserve: reserve ?? this.reserve,
    );
  }

  /// These filters with [dimension] set to [values].
  OperatorFilters withSelection(
    OperatorFilterDimension dimension,
    Set<String> values,
  ) {
    return copyWith(
      selected: {
        for (final MapEntry(:key, :value) in selected.entries)
          if (key != dimension && value.isNotEmpty) key: value,
        if (values.isNotEmpty) dimension: Set.unmodifiable(values),
      },
    );
  }
}

/// What the address of the list asks for (`/operators?class=Guard&sort=
/// maxAtk`), so other pages can link to a filtered list. Dimension values
/// repeat their parameter (`tag=a&tag=b`).
class OperatorsListLink {
  const OperatorsListLink({
    this.query,
    this.filters,
    this.sort,
    this.ascending,
  });

  /// Reads the query part of a list address. Unknown parameters are
  /// ignored, and the list drops the values no operator has once it is
  /// loaded.
  factory OperatorsListLink.parse(Map<String, List<String>> parameters) {
    String? first(String name) {
      final values = parameters[name];
      return values == null || values.isEmpty ? null : values.first;
    }

    final selected = <OperatorFilterDimension, Set<String>>{};
    for (final dimension in OperatorFilterDimension.values) {
      final values = {
        for (final value in parameters[dimension.param] ?? const <String>[])
          if (value.trim().isNotEmpty) value.trim(),
      };
      if (values.isNotEmpty) {
        selected[dimension] = values;
      }
    }
    final owned = switch (first(_ownedParam)) {
      '1' => true,
      '0' => false,
      _ => null,
    };
    final favoritesOnly = first(_favoritesParam) == '1';
    final reserve = first(_reserveParam) == '1';
    final hasFilters =
        selected.isNotEmpty || owned != null || favoritesOnly || reserve;
    final sort = OperatorSort.values
        .where((sort) => sort.param == first(_sortParam))
        .firstOrNull;
    final ascending = switch (first(_directionParam)) {
      'asc' => true,
      'desc' => false,
      _ => null,
    };
    final query = first(_queryParam);
    return OperatorsListLink(
      query: query,
      filters: hasFilters
          ? OperatorFilters(
              query: query ?? '',
              selected: selected,
              owned: owned,
              favoritesOnly: favoritesOnly,
              reserve: reserve,
            )
          : null,
      sort: sort,
      ascending: ascending,
    );
  }

  /// A link to the list with [filters] and [sort] applied.
  factory OperatorsListLink.of({
    OperatorFilters filters = const OperatorFilters(),
    OperatorSort? sort,
    bool? ascending,
  }) {
    return OperatorsListLink(
      query: filters.query.trim().isEmpty ? null : filters.query.trim(),
      filters: filters.hasDimension ? filters : null,
      sort: sort,
      ascending: ascending,
    );
  }

  static const _queryParam = 'q';
  static const _ownedParam = 'owned';
  static const _favoritesParam = 'fav';
  static const _reserveParam = 'reserve';
  static const _sortParam = 'sort';
  static const _directionParam = 'dir';

  /// `q=`; null when the address has none.
  final String? query;

  /// The filters the address names, with [query] as their search; null
  /// when it names none (the list then keeps the ones it has).
  final OperatorFilters? filters;
  final OperatorSort? sort;

  /// `dir=asc` or `dir=desc`; null leaves the sort's own direction.
  final bool? ascending;

  bool get isEmpty =>
      query == null && filters == null && sort == null && ascending == null;

  /// `/operators` with the query this link stands for.
  String get location {
    final filters = this.filters;
    final parameters = <String, List<String>>{
      if (query case final query?) _queryParam: [query],
      if (filters != null) ...{
        for (final dimension in OperatorFilterDimension.values)
          if (filters.of(dimension).isNotEmpty)
            dimension.param: filters.of(dimension).toList(),
        if (filters.owned case final owned?) _ownedParam: [owned ? '1' : '0'],
        if (filters.favoritesOnly) _favoritesParam: ['1'],
        if (filters.reserve) _reserveParam: ['1'],
      },
      if (sort case final sort?) _sortParam: [sort.param],
      if (ascending case final ascending?)
        _directionParam: [ascending ? 'asc' : 'desc'],
    };
    return Uri(
      path: '/operators',
      queryParameters: parameters.isEmpty ? null : parameters,
    ).toString();
  }
}

/// A node of the affiliation tree: a nation, a group or a team.
class OperatorAffiliationNode {
  const OperatorAffiliationNode({
    required this.id,
    required this.name,
    required this.depth,
    this.parent,
    this.hasChildren = false,
  });

  /// The faction id; the name for data without ids.
  final String id;
  final String name;
  final int depth;
  final String? parent;
  final bool hasChildren;
}

/// The option lists of the filters for a list of operators, and what each
/// operator has per dimension.
class OperatorFilterOptions {
  OperatorFilterOptions._({
    required Map<String, Map<OperatorFilterDimension, Set<String>>> byOperator,
    required this.values,
    required this.branchNames,
    required this.branchesByProfession,
    required this.affiliations,
    required this.unreleasedCount,
    required this.unreleasedSources,
    required Map<OperatorFilterDimension, Map<String, String>> unreleasedOnly,
  })  : _valuesByOperator = byOperator,
        _unreleasedOnly = unreleasedOnly;

  /// The options [operators] give. With [includeUnreleased] off (the
  /// preference hides them) the unreleased operators offer no option: a
  /// value only they have would be a chip that lists nothing. [obtain] adds
  /// what the list itself does not know about how operators are obtained.
  ///
  /// [extras] are operators the list can show without having them (see
  /// [OperatorListExtras]): the filters read their values too, but they
  /// offer no option and are in no number.
  factory OperatorFilterOptions.from(
    List<OperatorSummary> operators, {
    List<OperatorSummary> extras = const [],
    RegionReference reference = const RegionReference(),
    OperatorObtainFlags obtain = const OperatorObtainFlags(),
    bool includeUnreleased = true,
  }) {
    final byOperator = <String, Map<OperatorFilterDimension, Set<String>>>{};
    final counts = <OperatorFilterDimension, Map<String, int>>{};
    final branchNames = <String, String>{};
    final branchesByProfession = <String, Set<String>>{};
    final nodes = <String, _AffiliationDraft>{};
    // Per value: whether a released operator has it, and the sources of the
    // unreleased ones that do.
    final released = <OperatorFilterDimension, Set<String>>{};
    final sources = <OperatorFilterDimension, Map<String, Set<String>>>{};

    for (final (index, operator) in operators.followedBy(extras).indexed) {
      final facets = operator.facets;
      final listed = index < operators.length &&
          (includeUnreleased || !operator.isUnreleased);
      final branch = facets.subProfessionId.isEmpty
          ? operator.branch
          : facets.subProfessionId;
      if (branch.isNotEmpty && listed) {
        // The region's own name wins over the one an unreleased operator
        // brought from its source region.
        if (!operator.isUnreleased || !branchNames.containsKey(branch)) {
          branchNames[branch] = operator.branch;
        }
        branchesByProfession.putIfAbsent(operator.profession, () => {}).add(
              branch,
            );
      }

      final powers = <String>{};
      String? add(String? id, List<String> names, int level, String? parent) {
        // Data without faction ids (an old cache, a test) lists flat names.
        final key = id ?? names.firstOrNull;
        if (key == null) {
          return parent;
        }
        powers.add(key);
        if (listed) {
          nodes.putIfAbsent(
            key,
            () => _AffiliationDraft(
              id: key,
              name: reference.powers[key]?.name ?? names.firstOrNull ?? key,
              level: reference.powers[key]?.level ?? level,
              order: reference.powers[key]?.order,
              parent: id == null ? null : parent,
            ),
          );
        }
        return id == null ? parent : key;
      }

      final nation = add(facets.nationId, operator.nations, 0, null);
      final group = add(facets.groupId, operator.groups, 1, nation);
      add(facets.teamId, operator.teams, 2, group);
      // Further names of a list (not in today's data) stay searchable as
      // flat nodes.
      for (final names in [operator.nations, operator.groups, operator.teams]) {
        for (final name in names.skip(1)) {
          add(null, [name], 0, null);
        }
      }

      final values = <OperatorFilterDimension, Set<String>>{
        OperatorFilterDimension.rarity: {'${operator.rarity}'},
        OperatorFilterDimension.profession: {operator.profession},
        OperatorFilterDimension.subProfession: {if (branch.isNotEmpty) branch},
        OperatorFilterDimension.position: {
          if (facets.position.isNotEmpty) facets.position,
        },
        OperatorFilterDimension.damage: {
          if (facets.damageKind.isNotEmpty) facets.damageKind,
        },
        OperatorFilterDimension.recruitTags: operator.tags.toSet(),
        OperatorFilterDimension.affiliation: powers,
        OperatorFilterDimension.obtain: {
          if (facets.recruitable) operatorObtainRecruit,
          if (obtain.recruitOnly.contains(operator.id))
            operatorObtainRecruitOnly,
          if (facets.kernel) operatorObtainKernel,
          if (facets.limited || obtain.limited.contains(operator.id))
            operatorObtainLimited,
        },
        OperatorFilterDimension.module: {
          if (facets.moduleTypes.isEmpty)
            operatorModuleNone
          else
            operatorModuleAny,
          ...facets.moduleTypes,
        },
        OperatorFilterDimension.mechanics: {
          if (facets.isSummoner) operatorMechanicSummoner,
          if (facets.hasAmmoSkill) operatorMechanicAmmo,
          if (facets.hasSpecialModule) operatorMechanicSpecialModule,
        },
        OperatorFilterDimension.baTags: operator.baTags.toSet(),
      };
      byOperator[operator.id] = values;
      if (!listed) {
        continue;
      }
      final source = operator.unreleasedSource?.toUpperCase();
      for (final MapEntry(key: dimension, value: set) in values.entries) {
        final tally = counts.putIfAbsent(dimension, () => {});
        for (final value in set) {
          tally[value] = (tally[value] ?? 0) + 1;
          if (source == null) {
            released.putIfAbsent(dimension, () => {}).add(value);
          } else {
            sources
                .putIfAbsent(dimension, () => {})
                .putIfAbsent(value, () => {})
                .add(source);
          }
        }
      }
    }

    Map<String, int> tally(OperatorFilterDimension dimension) =>
        counts[dimension] ?? const {};
    List<String> byFrequency(OperatorFilterDimension dimension) {
      final entries = tally(dimension).entries.toList()
        ..sort((a, b) {
          final byCount = b.value.compareTo(a.value);
          return byCount != 0 ? byCount : a.key.compareTo(b.key);
        });
      return [for (final entry in entries) entry.key];
    }

    List<String> inOrder(
      OperatorFilterDimension dimension,
      List<String> order,
    ) {
      final present = tally(dimension).keys.toSet();
      return [
        for (final value in order)
          if (present.remove(value)) value,
        ...present.toList()..sort(),
      ];
    }

    final professionOrder = {
      for (final profession in tally(OperatorFilterDimension.profession).keys)
        profession: _professionRank(profession),
    };
    final branchOrder = {
      for (final (index, id) in reference.subProfessions.keys.indexed)
        id: index,
    };
    final module = tally(OperatorFilterDimension.module);

    return OperatorFilterOptions._(
      byOperator: byOperator,
      values: {
        OperatorFilterDimension.rarity:
            tally(OperatorFilterDimension.rarity).keys.toList()
              ..sort((a, b) => b.compareTo(a)),
        OperatorFilterDimension.profession: professionOrder.keys.toList()
          ..sort((a, b) {
            final byRank = professionOrder[a]!.compareTo(professionOrder[b]!);
            return byRank != 0 ? byRank : a.compareTo(b);
          }),
        OperatorFilterDimension.subProfession: branchNames.keys.toList()
          ..sort((a, b) {
            final byOrder = (branchOrder[a] ?? branchOrder.length)
                .compareTo(branchOrder[b] ?? branchOrder.length);
            return byOrder != 0
                ? byOrder
                : branchNames[a]!.compareTo(branchNames[b]!);
          }),
        OperatorFilterDimension.position: inOrder(
          OperatorFilterDimension.position,
          const ['MELEE', 'RANGED'],
        ),
        OperatorFilterDimension.damage: inOrder(
          OperatorFilterDimension.damage,
          const ['PHYSICAL', 'MAGICAL', 'HEAL', 'NONE'],
        ),
        OperatorFilterDimension.recruitTags:
            byFrequency(OperatorFilterDimension.recruitTags),
        OperatorFilterDimension.affiliation: const [],
        OperatorFilterDimension.obtain: inOrder(
          OperatorFilterDimension.obtain,
          const [
            operatorObtainRecruit,
            operatorObtainRecruitOnly,
            operatorObtainKernel,
            operatorObtainLimited,
          ],
        ),
        // Nothing to choose between while no operator has a module.
        OperatorFilterDimension.module: module.containsKey(operatorModuleAny)
            ? inOrder(
                OperatorFilterDimension.module,
                const [operatorModuleAny, operatorModuleNone, 'X', 'Y', 'D'],
              )
            : const [],
        OperatorFilterDimension.mechanics: inOrder(
          OperatorFilterDimension.mechanics,
          const [
            operatorMechanicSummoner,
            operatorMechanicAmmo,
            operatorMechanicSpecialModule,
          ],
        ),
        OperatorFilterDimension.baTags:
            byFrequency(OperatorFilterDimension.baTags),
      },
      branchNames: {
        for (final MapEntry(:key, :value) in branchNames.entries)
          key: reference.subProfessions[key]?.name ?? value,
      },
      branchesByProfession: branchesByProfession,
      affiliations: _affiliationTree(nodes),
      unreleasedCount:
          operators.where((operator) => operator.isUnreleased).length,
      unreleasedSources: {
        for (final operator in operators)
          if (operator.unreleasedSource case final source?)
            source.toUpperCase(),
      }.toList(),
      unreleasedOnly: {
        for (final MapEntry(key: dimension, value: byValue) in sources.entries)
          dimension: {
            for (final MapEntry(key: value, value: from) in byValue.entries)
              if (!(released[dimension]?.contains(value) ?? false))
                value: from.join(' · '),
          },
      },
    );
  }

  final Map<String, Map<OperatorFilterDimension, Set<String>>>
      _valuesByOperator;
  final Map<OperatorFilterDimension, Map<String, String>> _unreleasedOnly;

  /// The option values per dimension, in display order. Affiliations are in
  /// [affiliations] instead.
  final Map<OperatorFilterDimension, List<String>> values;

  /// Branch names by branch value.
  final Map<String, String> branchNames;

  /// The branch values each raw profession has.
  final Map<String, Set<String>> branchesByProfession;

  /// The affiliation tree, flattened: each nation followed by its groups
  /// and teams, then the groups and teams without a nation.
  final List<OperatorAffiliationNode> affiliations;

  /// Unreleased operators in the list and their source regions (upper
  /// case), for the switch that hides them. These count every operator,
  /// also while the options leave the unreleased ones out.
  final int unreleasedCount;
  final List<String> unreleasedSources;

  /// The list has unreleased operators, so the switch hiding them is shown.
  bool get hasUnreleased => unreleasedCount > 0;

  /// What [operatorId] has for [dimension].
  Set<String> valuesOf(String operatorId, OperatorFilterDimension dimension) =>
      _valuesByOperator[operatorId]?[dimension] ?? const {};

  /// The source region(s), upper case, of a [value] only unreleased
  /// operators have; null for a value a released operator has too.
  String? unreleasedSourceOf(OperatorFilterDimension dimension, String value) =>
      _unreleasedOnly[dimension]?[value];

  /// Every value [dimension] offers.
  Iterable<String> allValues(OperatorFilterDimension dimension) =>
      dimension == OperatorFilterDimension.affiliation
          ? affiliations.map((node) => node.id)
          : values[dimension] ?? const [];

  /// The profession that has [branch], or null.
  String? professionOf(String branch) {
    for (final MapEntry(:key, :value) in branchesByProfession.entries) {
      if (value.contains(branch)) {
        return key;
      }
    }
    return null;
  }

  static List<OperatorAffiliationNode> _affiliationTree(
    Map<String, _AffiliationDraft> nodes,
  ) {
    int compare(_AffiliationDraft a, _AffiliationDraft b) {
      // Nations first, then the game's display order.
      final byLevel = a.level.compareTo(b.level);
      if (byLevel != 0) {
        return byLevel;
      }
      final byOrder = (a.order ?? 1 << 30).compareTo(b.order ?? 1 << 30);
      return byOrder != 0 ? byOrder : a.name.compareTo(b.name);
    }

    final children = <String?, List<_AffiliationDraft>>{};
    for (final node in nodes.values) {
      // A parent the data never lists on its own cannot hold the node.
      final parent = nodes.containsKey(node.parent) ? node.parent : null;
      children.putIfAbsent(parent, () => []).add(node);
    }
    final result = <OperatorAffiliationNode>[];
    void visit(String? parent, int depth) {
      final list = children[parent];
      if (list == null) {
        return;
      }
      list.sort(compare);
      for (final node in list) {
        result.add(
          OperatorAffiliationNode(
            id: node.id,
            name: node.name,
            depth: depth,
            parent: parent,
            hasChildren: children.containsKey(node.id),
          ),
        );
        visit(node.id, depth + 1);
      }
    }

    visit(null, 0);
    return result;
  }
}

class _AffiliationDraft {
  _AffiliationDraft({
    required this.id,
    required this.name,
    required this.level,
    required this.order,
    required this.parent,
  });

  final String id;
  final String name;
  final int level;
  final int? order;
  final String? parent;
}

/// The order the game lists the professions in.
const _professionOrder = [
  'vanguard',
  'guard',
  'defender',
  'sniper',
  'caster',
  'medic',
  'supporter',
  'specialist',
];

int _professionRank(String profession) {
  final index = _professionOrder.indexOf(profession.toLowerCase());
  return index < 0 ? _professionOrder.length : index;
}

/// State of the operators list (`src/pages/operators.vue`).
///
/// In the Vue app the detail page is a child route rendered inside the list
/// page, so filters survive opening an operator and reset when leaving to
/// home. Here the PC master-detail renders the same workspace for
/// `/operators` and `/operators/:id`, which are different go_router pages, so
/// the state lives in an auto-disposed provider instead of a widget: it
/// stays alive while any operators page is mounted and resets once the user
/// leaves the section.
class OperatorsListController extends ChangeNotifier {
  OperatorsListController(this._ref);

  final Ref _ref;

  List<OperatorSummary> _allOperators = const [];

  /// The further classes of an operator and the operators nobody can
  /// obtain, once their pack is there.
  OperatorListExtras _extras = const OperatorListExtras();

  /// Released operators matching the filters: the grid, in the chosen
  /// order. With a class filter or a search the matching forms of an
  /// operator (Amiya's other classes) are rows of it as well; [counts]
  /// leaves them out.
  List<OperatorSummary> operatorList = const [];

  /// The operators nobody can obtain that match the filters, shown apart
  /// from the grid; empty unless [OperatorFilters.reserve] asks for them.
  List<OperatorSummary> reserveList = const [];

  /// Unreleased operators matching the filters, shown in their own strip
  /// above the grid; empty while [hideUnreleased] is on.
  List<OperatorSummary> unreleasedList = const [];
  OperatorFilterOptions options = OperatorFilterOptions.from(const []);
  OperatorFilters _filters = const OperatorFilters();
  OperatorSort _sort = OperatorSort.release;
  bool _sortAscending = false;
  bool isLoading = true;
  String errorMessage = '';
  int visibleCount = operatorsInitialCount;

  /// Last list scroll offset, restored when the list widget is rebuilt on
  /// another route (PC master-detail selection).
  double scrollOffset = 0;

  /// The user's choice for the unreleased strip; `null` follows
  /// [isFiltering] (open while a search or filter is active, so matches
  /// are visible). Cleared whenever the filters change.
  bool? _unreleasedExpanded;

  /// Whether the group of the operators nobody can obtain is open. Whoever
  /// switched it on wants to see it, so it starts open.
  bool reserveExpanded = true;

  /// The switch's value when storing the preference failed, so the switch
  /// still works for the session.
  bool? _includeUnreleasedFallback;

  /// Changes whenever the filters, the order, the data or what they are
  /// matched against change: the option counts are computed once per value.
  int _revision = 0;
  int _countsRevision = -1;
  final _counts = <OperatorFilterDimension, Map<String, int>>{};

  OperatorSearchIndex? _searchIndex;
  OperatorSearchIndex? _reserveIndex;
  Object? _searchIndexKey;

  int _loadToken = 0;
  bool _disposed = false;
  bool _started = false;

  OperatorFilters get filters => _filters;

  /// A number that changes with everything the filter widgets show (see
  /// [_revision]); paging the list does not change it.
  int get revision => _revision;

  OperatorSort get sort => _sort;

  bool get sortAscending => _sortAscending;

  int get operatorCount => _allOperators.length;

  bool get hasMore => visibleCount < operatorList.length;

  /// Released and unreleased operators matching the filters, for the
  /// "415명 · 미실장 17명" count next to the search.
  RegionOperatorCounts get counts => RegionOperatorCounts(
        native: operatorList.where((operator) => !isForm(operator.id)).length,
        unreleased: unreleasedList.length,
      );

  /// A search text or a filter narrows the list.
  bool get isFiltering =>
      _filters.query.trim().isNotEmpty ||
      _filters.favoritesOnly ||
      _filters.selected.values.any((values) => values.isNotEmpty);

  /// Whether the unreleased strip shows its operators (collapsed by
  /// default, open while filtering).
  bool get unreleasedExpanded => _unreleasedExpanded ?? isFiltering;

  /// Unreleased operators are left out. This is the app-wide preference
  /// (`UserPrefs.includeUnreleased`), not a filter of this list: the reset
  /// button does not touch it.
  bool get hideUnreleased =>
      !(_includeUnreleasedFallback ?? _ref.read(includeUnreleasedProvider));

  AccountProfile? get _account => _ref.read(accountProfileProvider).valueOrNull;

  /// The user file was read and holds no account. False while it is still
  /// being read: a link applied as the page opens may ask for the account's
  /// order or ownership filter before the account is there.
  bool get _accountAbsent {
    final account = _ref.read(accountProfileProvider);
    return !account.isLoading && account.valueOrNull == null;
  }

  /// Names compare by their character codes, which reads as alphabetical
  /// for Latin, Hangul and kana. Chinese names would come out in an order
  /// nobody looks a name up by, and the snapshot carries no pinyin or stroke
  /// table: those regions get no name order.
  bool get _hasNameOrder {
    final region = _ref.read(regionProvider);
    return region != RegionCode.cn && region != RegionCode.tw;
  }

  Set<String> get _favorites =>
      _ref.read(operatorFavoritesProvider).valueOrNull ?? const {};

  AsyncValue<OperatorFormsData> get _formsPack =>
      _ref.read(operatorFormsProvider);

  /// Whether [operatorId] is a further class of an operator of the list.
  bool isForm(String operatorId) => _extras.isForm(operatorId);

  /// The other classes of [operatorId], which its row names.
  List<OperatorSummary> formsOf(String operatorId) =>
      _extras.formsOf(operatorId);

  /// The id a star on the row of [operatorId] marks: a form is no operator
  /// of its own, so it is the one it belongs to.
  String favoriteIdOf(String operatorId) =>
      _extras.baseOf[operatorId] ?? operatorId;

  /// Whether the panel offers the switch for the operators nobody can
  /// obtain. Also after a failed load, and while the switch is on: it says
  /// then what is missing.
  bool get offersReserve =>
      _filters.reserve || _extras.reserve.isNotEmpty || reserveFailed;

  /// The operators nobody can obtain are asked for and on their way.
  bool get reserveLoading => _filters.reserve && _formsPack.orLoading.isLoading;

  /// Their pack could not be loaded; [retryReserve] asks again.
  bool get reserveFailed {
    final pack = _formsPack.orLoading;
    return pack.hasError && !_notPublished(pack.error);
  }

  void retryReserve() => _ref.invalidate(operatorFormsOfProvider);

  static bool _notPublished(Object? error) =>
      error is PackUnavailableFailure &&
      error.reason == PackUnavailableReason.notPublished;

  RegionReference get _reference =>
      _ref.read(regionReferenceProvider).valueOrNull ?? const RegionReference();

  Map<String, OperatorSearchNames> get _searchNames =>
      _ref.read(operatorSearchNamesProvider).valueOrNull ?? const {};

  /// Open groups of the filter panel: rarity and profession start open, the
  /// others folded. Kept here so selecting an operator (another route) does
  /// not fold them again.
  final Set<OperatorFilterDimension> openFilterGroups = {
    OperatorFilterDimension.rarity,
    OperatorFilterDimension.profession,
  };

  /// Nations of the affiliation tree whose groups and teams are shown.
  final Set<String> openAffiliations = {};

  void toggleFilterGroup(OperatorFilterDimension dimension) {
    if (!openFilterGroups.remove(dimension)) {
      openFilterGroups.add(dimension);
    }
    _notify();
  }

  void toggleAffiliationOpen(String id) {
    if (!openAffiliations.remove(id)) {
      openAffiliations.add(id);
    }
    _notify();
  }

  void toggleUnreleasedExpanded() {
    _unreleasedExpanded = !unreleasedExpanded;
    _notify();
  }

  void toggleReserveExpanded() {
    reserveExpanded = !reserveExpanded;
    _notify();
  }

  /// Starts the first load once; later calls are no-ops.
  ///
  /// When the list was already loaded this session for the current region
  /// and data revision, it is used at once (without notifying: this runs
  /// while the page builds), so reopening the section shows the operators in
  /// its first frame instead of a frame of loading tiles first.
  void ensureLoaded() {
    if (_started) {
      return;
    }
    _started = true;
    final loaded = _ref.read(_loadedOperatorsProvider).lookup(
          _ref.read(regionProvider),
          _ref.read(dataRevisionProvider),
        );
    if (loaded == null) {
      load();
      return;
    }
    _allOperators = loaded;
    _rebuildOptions();
    _normalizeFilters();
    _applyLocalFilters();
    isLoading = false;
  }

  Future<void> load({bool reset = false}) async {
    _started = true;
    final token = ++_loadToken;
    final region = _ref.read(regionProvider);
    // The first load starts while widgets build; it is already "loading",
    // so only later reloads need to notify.
    final changed = !isLoading || errorMessage.isNotEmpty || reset;
    isLoading = true;
    errorMessage = '';
    if (reset) {
      _allOperators = const [];
      operatorList = const [];
      unreleasedList = const [];
      reserveList = const [];
    }
    if (changed) {
      _notify();
    }

    try {
      var operators = _allOperators;
      if (operators.isEmpty) {
        // `listOperators` -> `ensureRegionReady` -> `ensure_region_fresh`
        // (done by the service; a failed check shows the error state).
        operators = await _ref
            .read(operatorServiceProvider)
            .listOperators(OperatorQuery(region: region));
      }
      if (_disposed || token != _loadToken) {
        return;
      }
      _allOperators = operators;
      _ref.read(_loadedOperatorsProvider).store(
            region,
            _ref.read(dataRevisionProvider),
            operators,
          );
      _rebuildOptions();
      _normalizeFilters();
      _applyLocalFilters();
    } catch (error) {
      if (_disposed || token != _loadToken) {
        return;
      }
      errorMessage = failureText(_ref.read(i18nProvider), error);
      operatorList = const [];
      unreleasedList = const [];
      reserveList = const [];
    } finally {
      if (!_disposed && token == _loadToken) {
        isLoading = false;
        _notify();
      }
    }
  }

  set filters(OperatorFilters next) {
    _filters = next;
    _applyLocalFilters();
    _notify();
  }

  /// [notify] is false when called while widgets build (route `?q=`).
  void setQuery(String query, {bool notify = true}) {
    if (query == _filters.query) {
      return;
    }
    _filters = _filters.copyWith(query: query);
    _applyLocalFilters();
    if (notify) {
      _notify();
    }
  }

  /// Applies what a list address asks for. A link without filters keeps
  /// the current ones; its `q=` replaces the search. [notify] is false when
  /// called while widgets build.
  void applyLink(OperatorsListLink link, {bool notify = true}) {
    if (link.isEmpty) {
      return;
    }
    final filters = link.filters;
    if (filters != null) {
      _filters = filters;
    } else if (link.query case final query?) {
      _filters = _filters.copyWith(query: query);
    }
    final sort = link.sort;
    if (sort != null) {
      _sort = sort;
      _sortAscending = sort.ascendingByDefault;
    }
    final ascending = link.ascending;
    if (ascending != null) {
      _sortAscending = ascending;
    }
    if (!isLoading) {
      _normalizeFilters();
    }
    _applyLocalFilters();
    if (notify) {
      _notify();
    }
  }

  /// `clearFilters`: resets the panel's filters and keeps the search.
  void clearFilters() {
    filters = OperatorFilters(query: _filters.query);
  }

  /// Shows or hides the unreleased operators by storing the app-wide
  /// preference.
  Future<void> toggleHideUnreleased() async {
    final include = hideUnreleased;
    try {
      await _ref.read(userPrefsProvider.notifier).setIncludeUnreleased(include);
      _includeUnreleasedFallback = null;
    } catch (_) {
      // The user file could not be read or written: the switch still
      // works until the app closes.
      _includeUnreleasedFallback = include;
    }
    // The page may have closed while the file was written.
    unreleasedPreferenceChanged();
  }

  /// Cycles the ownership filter: all → owned → not owned → all.
  void cycleOwned() {
    final next = switch (_filters.owned) {
      null => true,
      true => false,
      false => null,
    };
    filters = _filters.copyWith(owned: () => next);
  }

  void toggleFavoritesOnly() {
    filters = _filters.copyWith(favoritesOnly: !_filters.favoritesOnly);
  }

  void toggleReserve() {
    reserveExpanded = true;
    filters = _filters.copyWith(reserve: !_filters.reserve);
  }

  /// The address of the list as it is now: its search, every filter, the
  /// order and the direction. What is as it starts is left out.
  OperatorsListLink get link => OperatorsListLink.of(
        filters: _filters,
        sort: _sort == OperatorSort.release ? null : _sort,
        ascending:
            _sortAscending == _sort.ascendingByDefault ? null : _sortAscending,
      );

  void setSort(OperatorSort sort) {
    if (sort == _sort) {
      return;
    }
    _sort = sort;
    _sortAscending = sort.ascendingByDefault;
    _applyLocalFilters();
    _notify();
  }

  void toggleSortDirection() {
    _sortAscending = !_sortAscending;
    _applyLocalFilters();
    _notify();
  }

  /// The orders on offer: the account's levels only with an account (or
  /// while a link's level order waits for the account to load), names only
  /// where their order reads as one ([_hasNameOrder]).
  List<OperatorSort> get sortOptions => [
        for (final sort in OperatorSort.values)
          if (switch (sort) {
            OperatorSort.level => _account != null || _sort == sort,
            OperatorSort.name => _hasNameOrder,
            _ => true,
          })
            sort,
      ];

  /// Applies the filters again after the imported account changed.
  void refilter() {
    if (!isLoading && !_disposed) {
      _applyLocalFilters();
      _notify();
    }
  }

  /// The user file was read and the account is what it was before, mostly
  /// none. That only matters to an order or a filter that waited for it (a
  /// link); otherwise the list keeps its place.
  void accountRead() {
    if (_sort == OperatorSort.level || _filters.owned != null) {
      refilter();
    }
  }

  /// The preference for unreleased operators changed: the options are the
  /// ones of the operators it lets through, and a pick that only the hidden
  /// operators had goes with them.
  void unreleasedPreferenceChanged() {
    if (!isLoading && !_disposed) {
      _rebuildOptions();
      _normalizeFilters();
      _applyLocalFilters();
      _notify();
    }
  }

  /// The favourites changed. Only the favourites filter reads them; the
  /// list keeps its place, since the change came from a star on a tile.
  void favoritesChanged() {
    if (!isLoading && _filters.favoritesOnly) {
      _applyLocalFilters(keepPosition: true);
      _notify();
    }
  }

  /// The region's reference names arrived or changed: the options take
  /// their names and order from them.
  void referenceChanged() {
    if (!isLoading) {
      _rebuildOptions();
      _revision += 1;
      _notify();
    }
  }

  /// The headhunting data arrived, changed or turned out to be missing. It
  /// only moves the list when the user filters by it.
  void obtainChanged() {
    if (isLoading || _disposed) {
      return;
    }
    final filtering = _filters.of(OperatorFilterDimension.obtain).isNotEmpty;
    _rebuildOptions();
    _normalizeFilters();
    if (filtering) {
      _applyLocalFilters(keepPosition: true);
    } else {
      _revision += 1;
    }
    _notify();
  }

  /// The pack with the forms and the operators nobody can obtain arrived,
  /// changed or turned out to be missing.
  void formsChanged() {
    if (isLoading || _disposed) {
      return;
    }
    _rebuildOptions();
    _normalizeFilters();
    _applyLocalFilters(keepPosition: true);
    _notify();
  }

  /// The skill and talent names arrived or changed; they only matter to a
  /// search.
  void searchNamesChanged() {
    _searchIndex = null;
    if (!isLoading && _filters.query.trim().isNotEmpty) {
      _applyLocalFilters(keepPosition: true);
      _notify();
    }
  }

  /// Picks or drops [value] of [dimension].
  void toggleFilterValue(OperatorFilterDimension dimension, String value) {
    final current = _filters.of(dimension);
    setFilterValues(
      dimension,
      current.contains(value)
          ? ({...current}..remove(value))
          : {...current, value},
    );
  }

  /// Replaces the picks of [dimension]. Dropping a profession drops the
  /// branches picked under it.
  void setFilterValues(OperatorFilterDimension dimension, Set<String> values) {
    var next = _filters.withSelection(dimension, values);
    if (dimension == OperatorFilterDimension.profession) {
      final branches = next.of(OperatorFilterDimension.subProfession);
      final kept = {
        for (final branch in branches)
          if (values.contains(options.professionOf(branch))) branch,
      };
      if (kept.length != branches.length) {
        next = next.withSelection(OperatorFilterDimension.subProfession, kept);
      }
    }
    filters = next;
  }

  /// Options of [dimension] for the current data, with their labels,
  /// whether each is picked and how many operators it would list. Branches
  /// come for the picked professions only (all of them when [allBranches]).
  List<OperatorFilterOption> filterOptions(
    OperatorFilterDimension dimension,
    NexusI18n i18n, {
    bool allBranches = false,
  }) {
    final picked = _filters.of(dimension);
    final counts = _optionCounts(dimension);
    OperatorFilterOption option(
      String value,
      String label, {
      int depth = 0,
      String? parent,
      bool hasChildren = false,
    }) =>
        OperatorFilterOption(
          dimension: dimension,
          value: value,
          label: label,
          selected: picked.contains(value),
          count: counts[value] ?? 0,
          depth: depth,
          parent: parent,
          hasChildren: hasChildren,
          unreleasedSource: options.unreleasedSourceOf(dimension, value),
        );

    if (dimension == OperatorFilterDimension.affiliation) {
      return [
        for (final node in options.affiliations)
          option(
            node.id,
            node.name,
            depth: node.depth,
            parent: node.parent,
            hasChildren: node.hasChildren,
          ),
      ];
    }
    final professions = _filters.of(OperatorFilterDimension.profession);
    return [
      for (final value in options.values[dimension] ?? const <String>[])
        if (dimension != OperatorFilterDimension.subProfession)
          option(value, optionLabel(dimension, value, i18n))
        else if (allBranches ||
            picked.contains(value) ||
            professions.contains(options.professionOf(value)))
          option(
            value,
            optionLabel(dimension, value, i18n),
            parent: options.professionOf(value),
          ),
    ];
  }

  /// The name of [value] of [dimension] in the current language; the raw
  /// value when the app has no name for it.
  String optionLabel(
    OperatorFilterDimension dimension,
    String value,
    NexusI18n i18n,
  ) {
    String named(String group, {String? otherwise}) {
      final key = 'rd.operators.list2.$group.${value.toLowerCase()}';
      if (i18n.has(key)) {
        return i18n.t(key);
      }
      return otherwise == null ? value : i18n.t(otherwise, {'value': value});
    }

    return switch (dimension) {
      OperatorFilterDimension.rarity => '$value ★',
      OperatorFilterDimension.profession => i18n.profession(value),
      OperatorFilterDimension.subProfession =>
        options.branchNames[value] ?? value,
      OperatorFilterDimension.position => named('position'),
      OperatorFilterDimension.damage => named('damage'),
      OperatorFilterDimension.obtain => value == operatorObtainRecruitOnly
          ? i18n.t('rd.operators.list2.obtain.recruitOnly')
          : named('obtain'),
      // The type letters (X, Y, D, ...) read "X 모듈".
      OperatorFilterDimension.module =>
        named('module', otherwise: 'rd.operators.list2.module.type'),
      OperatorFilterDimension.mechanics => named('mech'),
      OperatorFilterDimension.affiliation => options.affiliations
              .where((node) => node.id == value)
              .firstOrNull
              ?.name ??
          value,
      OperatorFilterDimension.recruitTags ||
      OperatorFilterDimension.baTags =>
        value,
    };
  }

  /// Picked value(s) of the [dimension] group as one label, or null when
  /// unset. The profession group also names its branches.
  String? shownFilterValue(OperatorFilterDimension dimension, NexusI18n i18n) {
    final labels = [
      for (final value in _orderedPicks(dimension))
        optionLabel(dimension, value, i18n),
      if (dimension == OperatorFilterDimension.profession)
        for (final value
            in _orderedPicks(OperatorFilterDimension.subProfession))
          optionLabel(OperatorFilterDimension.subProfession, value, i18n),
    ];
    if (labels.isEmpty) {
      return null;
    }
    return labels.length == 1
        ? labels.first
        : i18n.t('rd.operators.chip.more', {
            'value': labels.first,
            'count': labels.length - 1,
          });
  }

  /// The picks of [dimension] in option order (the set keeps tap order).
  List<String> _orderedPicks(OperatorFilterDimension dimension) {
    final picked = _filters.of(dimension);
    if (picked.isEmpty) {
      return const [];
    }
    return [
      for (final value in options.allValues(dimension))
        if (picked.contains(value)) value,
      // A value from a link that no operator has.
      for (final value in picked)
        if (!options.allValues(dimension).contains(value)) value,
    ];
  }

  /// Clears the [dimension] group (a profession with its branches).
  void clearFilterDimension(OperatorFilterDimension dimension) {
    var next = _filters.withSelection(dimension, const {});
    if (dimension == OperatorFilterDimension.profession) {
      next = next.withSelection(
        OperatorFilterDimension.subProfession,
        const {},
      );
    }
    filters = next;
  }

  /// Turns a dropdown line that names a filter value into that filter (the
  /// search text is then cleared), and a skill or talent into a search for
  /// its name. Operator lines are opened by the page.
  void applySuggestion(OperatorSuggestion suggestion) {
    final dimension = _suggestionDimension(suggestion.kind);
    if (dimension == null) {
      if (suggestion.kind != OperatorSuggestionKind.operator) {
        setQuery(suggestion.label);
      }
      return;
    }
    var next = _filters.copyWith(query: '').withSelection(
      dimension,
      {..._filters.of(dimension), suggestion.value},
    );
    if (dimension == OperatorFilterDimension.subProfession) {
      // A branch is picked under its profession, as in the panel.
      final profession = options.professionOf(suggestion.value);
      if (profession != null) {
        next = next.withSelection(
          OperatorFilterDimension.profession,
          {...next.of(OperatorFilterDimension.profession), profession},
        );
      }
    }
    filters = next;
  }

  /// The filter a dropdown line of [kind] picks; null for the lines that
  /// open an operator or search for a name.
  static OperatorFilterDimension? _suggestionDimension(
    OperatorSuggestionKind kind,
  ) =>
      switch (kind) {
        OperatorSuggestionKind.profession => OperatorFilterDimension.profession,
        OperatorSuggestionKind.branch => OperatorFilterDimension.subProfession,
        OperatorSuggestionKind.tag => OperatorFilterDimension.recruitTags,
        OperatorSuggestionKind.term => OperatorFilterDimension.baTags,
        OperatorSuggestionKind.affiliation =>
          OperatorFilterDimension.affiliation,
        OperatorSuggestionKind.operator ||
        OperatorSuggestionKind.skill ||
        OperatorSuggestionKind.talent =>
          null,
      };

  /// The source region(s), upper case, of a dropdown line that stands for
  /// unreleased operators only (an unreleased operator, its skill, a term
  /// only such operators have); null otherwise. Such a line is in the
  /// source's language and gets the unreleased badge.
  String? suggestionUnreleasedSource(OperatorSuggestion suggestion) {
    final dimension = _suggestionDimension(suggestion.kind);
    return dimension == null
        ? suggestion.operator?.unreleasedSource?.toUpperCase()
        : options.unreleasedSourceOf(dimension, suggestion.value);
  }

  /// Dropdown lines for the text in the search box.
  List<OperatorSuggestion> suggestions(String text, NexusI18n i18n) {
    final needle = operatorSearchNeedle(text);
    if (needle.isEmpty || isLoading) {
      return const [];
    }
    final hide = hideUnreleased;
    return _index(i18n).suggestions(
      needle,
      include: hide ? (operator) => !operator.isUnreleased : null,
    );
  }

  void loadMore() {
    if (!hasMore) {
      return;
    }
    visibleCount =
        math.min(visibleCount + operatorsBatchSize, operatorList.length);
    _notify();
  }

  /// What a tile shows in place of the profession for the current order:
  /// the stat the list is sorted by, or the branch when sorted by
  /// profession. Null keeps the tile's own line.
  String? sortValueLabel(OperatorSummary operator, NexusI18n i18n) {
    final facets = operator.facets;
    String stat(String key, int value) =>
        '${i18n.statLabel(key)} ${formatWholeNumber(value)}';
    return switch (_sort) {
      OperatorSort.maxHp => stat('hp', facets.maxHp),
      OperatorSort.maxAtk => stat('atk', facets.maxAtk),
      OperatorSort.maxDef => stat('def', facets.maxDef),
      OperatorSort.cost => stat('cost', facets.maxCost),
      OperatorSort.profession =>
        operator.branch.isEmpty ? null : operator.branch,
      OperatorSort.release ||
      OperatorSort.rarity ||
      OperatorSort.name ||
      OperatorSort.level =>
        null,
    };
  }

  /// Applied filters as removable chips (`activeFilterChips`).
  List<OperatorActiveChip> activeChips(NexusI18n i18n) {
    final query = _filters.query.trim();
    String titled(OperatorFilterDimension dimension, String label) =>
        i18n.t('rd.operators.list2.chip.value', {
          'title': dimension.title(i18n),
          'value': label,
        });
    return [
      if (query.isNotEmpty)
        OperatorActiveChip(
          id: 'query',
          label: i18n.t('rd.operators.chip.query', {'value': query}),
          onRemove: () => setQuery(''),
        ),
      if (_filters.favoritesOnly)
        OperatorActiveChip(
          id: 'favorites',
          label: i18n.t('rd.operators.list2.favoritesOnly'),
          onRemove: toggleFavoritesOnly,
        ),
      for (final dimension in OperatorFilterDimension.values)
        for (final value in _orderedPicks(dimension))
          OperatorActiveChip(
            id: '${dimension.keyName}-$value',
            label: switch (dimension) {
              // These say what they are by themselves.
              OperatorFilterDimension.rarity ||
              OperatorFilterDimension.profession ||
              OperatorFilterDimension.subProfession ||
              OperatorFilterDimension.position =>
                optionLabel(dimension, value, i18n),
              OperatorFilterDimension.affiliation =>
                i18n.t('rd.operators.chip.affiliation', {
                  'value': optionLabel(dimension, value, i18n),
                }),
              _ => titled(dimension, optionLabel(dimension, value, i18n)),
            },
            unreleasedSource: options.unreleasedSourceOf(dimension, value),
            onRemove: () => toggleFilterValue(dimension, value),
          ),
      if (_filters.reserve)
        OperatorActiveChip(
          id: 'reserve',
          label: i18n.t('rd.operators.list2.reserve'),
          onRemove: toggleReserve,
        ),
      if (_filters.owned case final owned?)
        OperatorActiveChip(
          id: 'owned',
          label: i18n.t(owned ? 'account.owned' : 'account.notOwned'),
          onRemove: () => filters = _filters.copyWith(owned: () => null),
        ),
    ];
  }

  void _rebuildOptions() {
    final pack = _formsPack.valueOrNull;
    _extras = pack == null
        ? const OperatorListExtras()
        : OperatorListExtras.of(pack, _allOperators);
    options = OperatorFilterOptions.from(
      _allOperators,
      extras: [..._extras.forms, ..._extras.reserve],
      reference: _reference,
      obtain: _ref.read(operatorObtainFlagsProvider),
      includeUnreleased: !hideUnreleased,
    );
    _searchIndex = null;
  }

  /// Matches the picked values to the loaded data: a value spelled in
  /// another case (a hand-written link) becomes the data's own, and a value
  /// no operator has is dropped. Without this a link to another region's
  /// tag, or the tags picked before the region changed, would leave an empty
  /// list behind a filter nothing in the panel shows. A value whose data is
  /// still on its way stays ([_awaitsObtain]).
  void _normalizeFilters() {
    if (_allOperators.isEmpty) {
      return;
    }
    var next = _filters;
    for (final MapEntry(key: dimension, value: picked)
        in _filters.selected.entries) {
      final byLowerCase = {
        for (final value in options.allValues(dimension))
          value.toLowerCase(): value,
        if (dimension == OperatorFilterDimension.obtain && _obtainPending)
          operatorObtainRecruitOnly.toLowerCase(): operatorObtainRecruitOnly,
      };
      final known = {
        for (final value in picked)
          if (byLowerCase[value.toLowerCase()] case final match?) match,
      };
      if (known.length != picked.length || !known.containsAll(picked)) {
        next = next.withSelection(dimension, known);
      }
    }
    if (next.reserve && _notPublished(_formsPack.error)) {
      // The region's data has no such operators, nor the switch for them.
      next = next.copyWith(reserve: false);
    }
    _filters = next;
  }

  bool get _obtainPending => _ref.read(operatorObtainPendingProvider);

  /// Whether [picked] has a value the headhunting data still has to bring.
  /// Until then the group lets everyone pass rather than nobody.
  bool _awaitsObtain(OperatorFilterDimension dimension, Set<String> picked) =>
      dimension == OperatorFilterDimension.obtain &&
      picked.contains(operatorObtainRecruitOnly) &&
      _obtainPending;

  OperatorSearchIndex _index(NexusI18n i18n) {
    final names = _searchNames;
    final key = (_allOperators, _extras, names, i18n.region);
    final cached = _searchIndex;
    if (cached != null && key == _searchIndexKey) {
      return cached;
    }
    _searchIndexKey = key;
    _reserveIndex = null;
    return _searchIndex = OperatorSearchIndex(
      _extras.withForms(_allOperators),
      i18n,
      names: _extras.names.isEmpty ? names : {...names, ..._extras.names},
      forms: _extras.baseOf.keys.toSet(),
    );
  }

  /// The operators nobody can obtain have an index of their own, so that no
  /// suggestion names one.
  OperatorSearchIndex _reserveIndexOf(NexusI18n i18n) {
    _index(i18n);
    return _reserveIndex ??= OperatorSearchIndex(
      _extras.reserve,
      i18n,
      names: _extras.names,
    );
  }

  /// Whether [operator] passes every filter but the search, leaving out the
  /// [skip] group (for the option counts).
  bool _passes(
    OperatorSummary operator,
    OperatorFilters filters, {
    OperatorFilterDimension? skip,
    required AccountProfile? account,
    required Set<String> favorites,
  }) {
    if (filters.favoritesOnly &&
        !favorites.contains(favoriteIdOf(operator.id))) {
      return false;
    }
    final owned = filters.owned;
    if (owned != null &&
        account != null &&
        (account.operator(operator.id) != null) != owned) {
      return false;
    }
    for (final MapEntry(key: dimension, value: picked)
        in filters.selected.entries) {
      if (picked.isEmpty ||
          dimension == skip ||
          dimension == OperatorFilterDimension.profession ||
          dimension == OperatorFilterDimension.subProfession ||
          _awaitsObtain(dimension, picked)) {
        continue;
      }
      final values = options.valuesOf(operator.id, dimension);
      if (dimension.matchAll
          ? !values.containsAll(picked)
          : !picked.any(values.contains)) {
        return false;
      }
    }
    if (skip != OperatorFilterDimension.profession && filters.hasClass) {
      return filters.matchesClass(
        operator.profession,
        options
                .valuesOf(operator.id, OperatorFilterDimension.subProfession)
                .firstOrNull ??
            '',
        options.branchesByProfession,
      );
    }
    return true;
  }

  /// How many operators have each value of [dimension] among those passing
  /// the search and every other group. Professions and branches count as
  /// one group.
  Map<String, int> _optionCounts(OperatorFilterDimension dimension) {
    if (_countsRevision != _revision) {
      _counts.clear();
      _countsRevision = _revision;
    }
    return _counts.putIfAbsent(dimension, () {
      // A value of an all-of group is counted among the operators that
      // have the group's other picks too: that is what picking it leaves.
      final group = dimension.matchAll
          ? null
          : dimension == OperatorFilterDimension.subProfession
              ? OperatorFilterDimension.profession
              : dimension;
      final needle = operatorSearchNeedle(_filters.query);
      final index = needle.isEmpty ? null : _index(_ref.read(i18nProvider));
      final account = _account;
      final favorites = _favorites;
      final hide = hideUnreleased;
      final tally = <String, int>{};
      for (final operator in _allOperators) {
        if (hide && operator.isUnreleased) {
          continue;
        }
        if (!_passes(
          operator,
          _filters,
          skip: group,
          account: account,
          favorites: favorites,
        )) {
          continue;
        }
        if (index != null && index.hit(operator.id, needle) == null) {
          continue;
        }
        for (final value in options.valuesOf(operator.id, dimension)) {
          tally[value] = (tally[value] ?? 0) + 1;
        }
      }
      return tally;
    });
  }

  /// `applyLocalFilters`, then the order: with a search, operators whose
  /// name or code name matches come first (a whole name, then names
  /// starting with the text, then names containing it); the chosen order
  /// applies within each of those and to the rest.
  ///
  /// [keepPosition] is for changes the user did not make in the filters
  /// (a star tapped on a tile, names that arrived late): the list keeps its
  /// paging and scroll position.
  void _applyLocalFilters({bool keepPosition = false}) {
    final account = _account;
    final accountAbsent = _accountAbsent;
    if ((_sort == OperatorSort.level && accountAbsent) ||
        (_sort == OperatorSort.name && !_hasNameOrder)) {
      // An order this list cannot give (a link, an account that was
      // removed, another region's order): back to the list's own.
      _sort = OperatorSort.release;
      _sortAscending = false;
    }
    if (accountAbsent && _filters.owned != null) {
      // Without an account nothing is owned or not owned, and the panel
      // has no control that would show or clear the filter.
      _filters = _filters.copyWith(owned: () => null);
    }
    final filters = _filters;
    final i18n = _ref.read(i18nProvider);
    final needle = operatorSearchNeedle(filters.query);
    final favorites = _favorites;
    final hide = hideUnreleased;
    final compare = _comparator(account);

    List<OperatorSummary> matching(
      List<OperatorSummary> operators,
      OperatorSearchIndex? index,
    ) {
      final matching = <(OperatorSummary, int)>[];
      for (final operator in operators) {
        if (hide && operator.isUnreleased) {
          continue;
        }
        if (!_passes(
          operator,
          filters,
          account: account,
          favorites: favorites,
        )) {
          continue;
        }
        var nameRank = 0;
        if (index != null) {
          final hit = index.hit(operator.id, needle);
          if (hit == null) {
            continue;
          }
          nameRank = hit.isName ? hit.rank : 3;
        }
        matching.add((operator, nameRank));
      }
      // Stable, so equal operators keep the snapshot's order (newest
      // first).
      mergeSort(
        matching,
        compare: (a, b) {
          final byName = a.$2.compareTo(b.$2);
          return byName != 0 ? byName : compare(a.$1, b.$1);
        },
      );
      return [for (final (operator, _) in matching) operator];
    }

    // The other classes of an operator are only worth a row where the class
    // is what is looked for, or the search names one.
    final listed = matching(
      needle.isNotEmpty || filters.hasClass
          ? _extras.withForms(_allOperators)
          : _allOperators,
      needle.isEmpty ? null : _index(i18n),
    );
    operatorList = [
      for (final operator in listed)
        if (!operator.isUnreleased) operator,
    ];
    unreleasedList = [
      for (final operator in listed)
        if (operator.isUnreleased) operator,
    ];
    reserveList = filters.reserve
        ? matching(
            _extras.reserve,
            needle.isEmpty ? null : _reserveIndexOf(i18n),
          )
        : const [];
    _revision += 1;
    if (keepPosition) {
      visibleCount = math.min(
        math.max(visibleCount, operatorsInitialCount),
        operatorList.length,
      );
      return;
    }
    _unreleasedExpanded = null;
    // `useInfiniteSlice` resets whenever the source list changes.
    visibleCount = math.min(operatorsInitialCount, operatorList.length);
    scrollOffset = 0;
  }

  Comparator<OperatorSummary> _comparator(AccountProfile? account) {
    final direction = _sortAscending ? 1 : -1;
    int newestFirst(OperatorSummary a, OperatorSummary b) =>
        b.releaseOrder.compareTo(a.releaseOrder);
    int rarestFirst(OperatorSummary a, OperatorSummary b) {
      final byRarity = b.rarity.compareTo(a.rarity);
      return byRarity != 0 ? byRarity : newestFirst(a, b);
    }

    Comparator<OperatorSummary> by(
      int Function(OperatorSummary operator) key,
      Comparator<OperatorSummary> tieBreak,
    ) {
      return (a, b) {
        final primary = key(a).compareTo(key(b)) * direction;
        return primary != 0 ? primary : tieBreak(a, b);
      };
    }

    switch (_sort) {
      case OperatorSort.release:
        return by((operator) => operator.releaseOrder, (a, b) => 0);
      case OperatorSort.rarity:
        return by((operator) => operator.rarity, newestFirst);
      case OperatorSort.name:
        return (a, b) {
          final primary =
              a.name.toLowerCase().compareTo(b.name.toLowerCase()) * direction;
          return primary != 0 ? primary : newestFirst(a, b);
        };
      case OperatorSort.profession:
        final branchRank = {
          for (final (index, value)
              in (options.values[OperatorFilterDimension.subProfession] ??
                      const <String>[])
                  .indexed)
            value: index,
        };
        int rank(OperatorSummary operator) =>
            _professionRank(operator.profession) * 1000 +
            (branchRank[options
                    .valuesOf(
                      operator.id,
                      OperatorFilterDimension.subProfession,
                    )
                    .firstOrNull] ??
                999);
        return by(rank, rarestFirst);
      case OperatorSort.maxHp:
        return by((operator) => operator.facets.maxHp, rarestFirst);
      case OperatorSort.maxAtk:
        return by((operator) => operator.facets.maxAtk, rarestFirst);
      case OperatorSort.maxDef:
        return by((operator) => operator.facets.maxDef, rarestFirst);
      case OperatorSort.cost:
        return by((operator) => operator.facets.maxCost, rarestFirst);
      case OperatorSort.level:
        return (a, b) {
          final ownedA = account?.operator(a.id);
          final ownedB = account?.operator(b.id);
          if (ownedA == null || ownedB == null) {
            // Operators the account lacks come last in either direction.
            if (ownedA == null && ownedB == null) {
              return rarestFirst(a, b);
            }
            return ownedA == null ? 1 : -1;
          }
          final primary = (ownedA.elite * 1000 + ownedA.level)
                  .compareTo(ownedB.elite * 1000 + ownedB.level) *
              direction;
          return primary != 0 ? primary : rarestFirst(a, b);
        };
    }
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// The operator list last loaded this session.
///
/// [OperatorsListController] is disposed when the user leaves the section;
/// this keeps the loaded list for the next visit. The list only changes with
/// the region or a sync (which bumps [dataRevisionProvider]), so both are
/// part of the key; the region's freshness check runs once per session.
class _LoadedOperators {
  RegionCode? _region;
  int? _revision;
  List<OperatorSummary>? _value;

  List<OperatorSummary>? lookup(RegionCode region, int revision) {
    return region == _region && revision == _revision ? _value : null;
  }

  void store(RegionCode region, int revision, List<OperatorSummary> operators) {
    _region = region;
    _revision = revision;
    _value = operators;
  }
}

/// Recreated with the operator service, so a different data source never
/// serves a list loaded from another one.
final _loadedOperatorsProvider = Provider<_LoadedOperators>((ref) {
  ref.watch(operatorServiceProvider);
  return _LoadedOperators();
});

final operatorsListControllerProvider =
    ChangeNotifierProvider.autoDispose<OperatorsListController>((ref) {
  final controller = OperatorsListController(ref);
  ref.listen(regionProvider, (previous, next) {
    if (previous != next) {
      controller.load(reset: true);
    }
  });
  ref.listen(dataRevisionProvider, (previous, next) {
    if (previous != next) {
      controller.load(reset: true);
    }
  });
  ref.listen(accountProfileProvider, (previous, next) {
    if (previous?.valueOrNull != next.valueOrNull) {
      controller.refilter();
    } else if (!next.isLoading) {
      controller.accountRead();
    }
  });
  // The list itself comes from the small summary file. These read
  // more (the whole snapshot, a pack, the user file) and may arrive after it; the
  // controller reads what they have when it filters.
  ref.listen(regionReferenceProvider, (previous, next) {
    if (!identical(previous?.valueOrNull, next.valueOrNull)) {
      controller.referenceChanged();
    }
  });
  ref.listen(operatorObtainFlagsProvider, (previous, next) {
    if (!identical(previous, next)) {
      controller.obtainChanged();
    }
  });
  ref.listen(operatorObtainPendingProvider, (previous, next) {
    if (previous != next) {
      controller.obtainChanged();
    }
  });
  ref.listen(operatorFormsProvider, (previous, next) {
    // The value stays while the pack loads again; a failure and a retry of
    // it show in the group of the operators nobody can obtain.
    if (previous?.valueOrNull != next.valueOrNull ||
        previous?.hasError != next.hasError ||
        previous?.isLoading != next.isLoading) {
      controller.formsChanged();
    }
  });
  ref.listen(operatorSearchNamesProvider, (previous, next) {
    if (!identical(previous?.valueOrNull, next.valueOrNull)) {
      controller.searchNamesChanged();
    }
  });
  ref.listen(operatorFavoritesProvider, (previous, next) {
    if (previous?.valueOrNull != next.valueOrNull) {
      controller.favoritesChanged();
    }
  });
  ref.listen(includeUnreleasedProvider, (previous, next) {
    if (previous != next) {
      controller.unreleasedPreferenceChanged();
    }
  });
  return controller;
});
