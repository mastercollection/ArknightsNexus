import 'package:arknight_nexus/features/farm/farm_format.dart';
import 'package:arknight_nexus/features/farm/farm_providers.dart';
import 'package:arknight_nexus/services/farming_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'farm_test_support.dart';

void main() {
  group('farm numbers', () {
    test('sanity per item keeps the digits that mean something', () {
      expect(formatSanityPerItem(4.8168), '4.82');
      expect(formatSanityPerItem(9), '9.00');
      expect(formatSanityPerItem(27.631), '27.6');
      expect(formatSanityPerItem(99.96), '100.0');
      expect(formatSanityPerItem(408.42), '408');
      expect(formatSanityPerItem(12345.6), '12,346');
    });

    test('drop rates are percentages, above 100% for several per clear', () {
      expect(formatDropRate(0.0514), '5.14%');
      expect(formatDropRate(0.543), '54.3%');
      expect(formatDropRate(1.25), '125%');
      expect(formatDropRate(4), '400%');
    });

    test('table chances and counts', () {
      expect(formatChance(0.1), '10%');
      expect(formatChance(0.125), '12.5%');
      expect(formatFarmCount(3413318), '3,413,318');
      expect(formatFarmCount(0), '0');
    });

    test('times are shown in the device\'s zone', () {
      final time = DateTime(2026, 12, 5, 9, 7);
      expect(formatFarmTime(time), '2026-12-05 09:07');
      expect(formatFarmTime(time.toUtc()), '2026-12-05 09:07');
    });
  });

  group('FarmFilters', () {
    final table = buildFarmTable();
    FarmMaterial material(String id) => table.material(id)!;

    test('the defaults list everything and hide thin rows', () {
      const filters = FarmFilters();

      expect(filters.activeCount, 0);
      expect(table.materials.every(filters.matches), isTrue);
      // RI-6 has 105 reports, S2-5 only 90.
      expect(filters.stagesOf(material('30013')).first.stage.code, 'RI-6');
      expect(
        [for (final row in filters.stagesOf(material('30011'))) row.samples]
            .every((samples) => samples >= 100),
        isTrue,
      );
      expect(
        const FarmFilters(minSamples: 0)
            .stagesOf(material('30011'))
            .any((row) => row.samples < 100),
        isTrue,
      );
    });

    test('kinds, tiers and the search narrow the materials', () {
      final chips = const FarmFilters(kinds: {FarmMaterialKind.chip});
      expect(chips.matches(material('3252')), isTrue);
      expect(chips.matches(material('30013')), isFalse);

      final tier3 = const FarmFilters(tiers: {3});
      expect(tier3.matches(material('30013')), isTrue);
      expect(tier3.matches(material('30012')), isFalse);

      // A name in any case, or the exact item id.
      bool found(String query, String itemId) =>
          FarmFilters(query: query).matches(material(itemId));
      expect(found(' 큐브 ', '30012'), isTrue);
      expect(found('큐브', '30011'), isFalse);
      expect(found('30011', '30011'), isTrue);
      expect(found('3001', '30011'), isFalse);
    });

    test('counts the filters away from their defaults', () {
      expect(
        const FarmFilters(
          query: 'x',
          sort: FarmSort.dropRate,
        ).activeCount,
        0,
      );
      expect(
        const FarmFilters(
          kinds: {FarmMaterialKind.exp},
          tiers: {4, 5},
          permanentOnly: true,
          minSamples: 0,
        ).activeCount,
        4,
      );
    });

    test('the order follows the chosen sort', () {
      final bySanity = const FarmFilters().stagesOf(material('30013'));
      final byRate = const FarmFilters(sort: FarmSort.dropRate)
          .stagesOf(material('30013'));

      expect(bySanity.first.stage.code, 'RI-6');
      expect(byRate.first.stage.stageId, 'tough_10-05');
      expect(
        byRate.map((row) => row.penguinStageId).toSet(),
        bySanity.map((row) => row.penguinStageId).toSet(),
      );
    });
  });
}
