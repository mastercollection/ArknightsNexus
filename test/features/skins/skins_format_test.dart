import 'package:arknight_nexus/domain/packs/skins.dart';
import 'package:arknight_nexus/features/skins/skins_format.dart';
import 'package:arknight_nexus/services/skin_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Local times: the pages show dates in the device's own zone, whichever
  // that is.
  final start = skinSecondsOf(DateTime(2026, 4, 14, 16));

  test('a date is written year first', () {
    expect(formatSkinDate(start), '2026-04-14');
  });

  test('a sale repeats the year only when it ends in another', () {
    expect(
      formatOutfitSale(
        OutfitSale(start: start, end: skinSecondsOf(DateTime(2026, 5, 4, 4))),
      ),
      '2026-04-14 – 05-04',
    );
    expect(
      formatOutfitSale(
        OutfitSale(start: start, end: skinSecondsOf(DateTime(2027, 1, 4, 4))),
      ),
      '2026-04-14 – 2027-01-04',
    );
  });
}
