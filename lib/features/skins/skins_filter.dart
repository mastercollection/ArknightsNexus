import 'package:flutter/foundation.dart';

import '../../domain/packs/skins.dart';
import '../../services/skin_service.dart';
import '../shared/operator_search.dart';

/// What the outfit pages need to know about an operator.
@immutable
class SkinOperator {
  const SkinOperator({required this.name, this.codename = ''});

  final String name;
  final String codename;
}

/// How the gallery is ordered.
enum SkinsGrouping { series, newest }

/// Properties of an outfit the gallery filters by.
enum SkinTrait {
  /// In the store now.
  onSale,

  /// Sold more than once, or about to be ([Outfit.hasRerun]).
  rerun,
  dynamicArt,
  ownVoice,
}

/// The search and the filters of the gallery. Within one group any chosen
/// value matches; the groups all have to. Traits are the exception: an
/// outfit needs every chosen one.
@immutable
class SkinsFilter {
  const SkinsFilter({
    this.query = '',
    this.brands = const {},
    this.obtain = const {},
    this.traits = const {},
  });

  final String query;

  /// Series by `brandId`.
  final Set<String> brands;

  /// [Outfit.obtainGroup] values.
  final Set<String> obtain;
  final Set<SkinTrait> traits;

  /// Filters set, the search not counted.
  int get activeCount => brands.length + obtain.length + traits.length;

  SkinsFilter copyWith({
    String? query,
    Set<String>? brands,
    Set<String>? obtain,
    Set<SkinTrait>? traits,
  }) =>
      SkinsFilter(
        query: query ?? this.query,
        brands: brands ?? this.brands,
        obtain: obtain ?? this.obtain,
        traits: traits ?? this.traits,
      );

  /// Without the filters; the search text stays.
  SkinsFilter cleared() => SkinsFilter(query: query);

  @override
  bool operator ==(Object other) =>
      other is SkinsFilter &&
      other.query == query &&
      setEquals(other.brands, brands) &&
      setEquals(other.obtain, obtain) &&
      setEquals(other.traits, traits);

  @override
  int get hashCode => Object.hash(
        query,
        Object.hashAllUnordered(brands),
        Object.hashAllUnordered(obtain),
        Object.hashAllUnordered(traits),
      );
}

/// Whether [outfit] has [trait] at [now] (seconds since 1970). The sales of
/// an unreleased outfit are those of another region.
bool outfitHasTrait(Outfit outfit, SkinTrait trait, int now) => switch (trait) {
      SkinTrait.onSale => !outfit.isUnreleased && outfit.saleAt(now) != null,
      SkinTrait.rerun => !outfit.isUnreleased && outfit.hasRerun,
      SkinTrait.dynamicArt => outfit.dynamicArt,
      SkinTrait.ownVoice => outfit.ownVoice,
    };

/// A headed part of the gallery: a series, a year, or what the region does
/// not have yet.
class SkinsSection {
  const SkinsSection({this.brand, this.year, required this.outfits});

  final SkinBrand? brand;
  final int? year;
  final List<Outfit> outfits;

  bool get isUnreleased => brand == null && year == null;
}

/// How many outfits each filter value would leave, with the other groups as
/// they are set.
class SkinsFacetCounts {
  const SkinsFacetCounts({
    required this.brands,
    required this.obtain,
    required this.traits,
  });

  final Map<String, int> brands;

  /// Commonest way first, whatever is set now.
  final Map<String, int> obtain;
  final Map<SkinTrait, int> traits;
}

/// The outfits the gallery can show and what it needs to search them.
class SkinsCatalog {
  SkinsCatalog({
    required this.data,
    required this.operators,
    required bool includeUnreleased,
    required this.now,
  }) : outfits = [
          for (final outfit in data.outfits)
            if (includeUnreleased || !outfit.isUnreleased) outfit,
        ];

  final SkinsData data;
  final Map<String, SkinOperator> operators;

  /// Seconds since 1970.
  final int now;

  /// Newest first.
  final List<Outfit> outfits;

  late final Map<String, String> _haystacks = {
    for (final outfit in outfits) outfit.id: _haystack(outfit),
  };

  String operatorName(String operatorId) =>
      operators[operatorId]?.name ?? operatorId;

  String _haystack(Outfit outfit) {
    final brand = data.brand(outfit.brandId);
    final operator = operators[outfit.operatorId];
    // A line per field: a word of the search never contains a line break, so
    // none can match across two of them.
    return [
      outfit.name,
      operator?.name ?? outfit.operatorId,
      operator?.codename ?? '',
      outfit.series,
      brand?.name ?? '',
      brand?.latinName ?? '',
      outfit.artist,
    ].map(operatorSearchNeedle).join('\n');
  }

  bool _matchesQuery(Outfit outfit, List<String> words) {
    final haystack = _haystacks[outfit.id]!;
    return words.every(haystack.contains);
  }

  static List<String> _wordsOf(String query) {
    final needle = operatorSearchNeedle(query);
    return needle.isEmpty ? const [] : needle.split(' ');
  }

  bool _matches(
    Outfit outfit,
    SkinsFilter filter,
    List<String> words, {
    bool brands = true,
    bool obtain = true,
  }) =>
      (!brands ||
          filter.brands.isEmpty ||
          filter.brands.contains(outfit.brandId)) &&
      (!obtain ||
          filter.obtain.isEmpty ||
          filter.obtain.contains(outfit.obtainGroup)) &&
      filter.traits.every((trait) => outfitHasTrait(outfit, trait, now)) &&
      _matchesQuery(outfit, words);

  /// The outfits [filter] leaves, newest first.
  List<Outfit> search(SkinsFilter filter) {
    final words = _wordsOf(filter.query);
    return [
      for (final outfit in outfits)
        if (_matches(outfit, filter, words)) outfit,
    ];
  }

  /// [search] in the parts the gallery shows: the series in the game's
  /// order, or the unreleased outfits and then a part per year of release
  /// on this device's calendar.
  List<SkinsSection> sections(SkinsFilter filter, SkinsGrouping grouping) {
    final found = search(filter);
    switch (grouping) {
      case SkinsGrouping.series:
        final byBrand = <String, List<Outfit>>{};
        for (final outfit in found) {
          (byBrand[outfit.brandId] ??= []).add(outfit);
        }
        return [
          for (final brand in data.brands)
            if (byBrand.remove(brand.id) case final outfits?)
              SkinsSection(brand: brand, outfits: outfits),
          // A series the table does not describe.
          for (final MapEntry(key: id, value: outfits) in byBrand.entries)
            SkinsSection(
              brand: SkinBrand(id: id, name: outfits.first.series),
              outfits: outfits,
            ),
        ];
      case SkinsGrouping.newest:
        final unreleased = <Outfit>[];
        final byYear = <int, List<Outfit>>{};
        for (final outfit in found) {
          if (outfit.isUnreleased) {
            unreleased.add(outfit);
          } else {
            (byYear[skinTimeOf(outfit.releasedAt).year] ??= []).add(outfit);
          }
        }
        return [
          if (unreleased.isNotEmpty) SkinsSection(outfits: unreleased),
          for (final MapEntry(key: year, value: outfits) in byYear.entries)
            SkinsSection(year: year, outfits: outfits),
        ];
    }
  }

  /// Every series and way to obtain the catalogue has, in a fixed order, so
  /// a value does not move or vanish while filters are set.
  SkinsFacetCounts counts(SkinsFilter filter) {
    final words = _wordsOf(filter.query);
    final brands = {for (final brand in data.brands) brand.id: 0};
    final totals = <String, int>{};
    for (final outfit in outfits) {
      totals.update(outfit.obtainGroup, (n) => n + 1, ifAbsent: () => 1);
    }
    final ways = [
      for (final way in totals.keys)
        if (way.isNotEmpty) way,
    ]..sort((a, b) {
        final byCount = totals[b]!.compareTo(totals[a]!);
        return byCount != 0 ? byCount : a.compareTo(b);
      });
    final obtain = {for (final way in ways) way: 0};
    final traits = {for (final trait in SkinTrait.values) trait: 0};
    for (final outfit in outfits) {
      if (_matches(outfit, filter, words, brands: false) &&
          brands.containsKey(outfit.brandId)) {
        brands[outfit.brandId] = brands[outfit.brandId]! + 1;
      }
      if (_matches(outfit, filter, words, obtain: false) &&
          obtain.containsKey(outfit.obtainGroup)) {
        obtain[outfit.obtainGroup] = obtain[outfit.obtainGroup]! + 1;
      }
      if (_matches(outfit, filter, words)) {
        for (final trait in SkinTrait.values) {
          if (outfitHasTrait(outfit, trait, now)) {
            traits[trait] = traits[trait]! + 1;
          }
        }
      }
    }
    return SkinsFacetCounts(brands: brands, obtain: obtain, traits: traits);
  }
}
