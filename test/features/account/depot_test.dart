import 'package:arknight_nexus/features/account/depot.dart';
import 'package:flutter_test/flutter_test.dart';

import 'account_fixtures.dart';

void main() {
  Map<DepotGroup, List<(String, int)>> contents(Depot depot) => {
        for (final MapEntry(:key, :value) in depot.groups.entries)
          key: [for (final item in value) (item.itemId, item.ownedCount)],
      };

  test('groups the stored items in the order of the game', () {
    final depot = Depot.of(accountItems, accountItemCounts);
    expect(contents(depot), {
      DepotGroup.currency: [('4003', 5400), ('4006', 210), ('7001', 31)],
      DepotGroup.material: [('2001', 12), ('30012', 345)],
      DepotGroup.token: [('p_char_103_angel', 1)],
      DepotGroup.other: [('act34side_token_chip_rep_1', 7)],
    });
    expect(depot.groups.keys, orderedEquals(contents(depot).keys));
    expect(depot.kinds, 7);
    expect(depot.unknown, 1);
  });

  test('takes the currencies the counts lack from the profile', () {
    final depot = Depot.of(
      accountItems,
      accountItemCounts,
      profile: accountProfile,
    );
    expect(contents(depot)[DepotGroup.currency], [
      ('4002', 42),
      // The stored amount wins over the profile's 6000.
      ('4003', 5400),
      ('4001', 1234567),
      ('4006', 210),
      ('7001', 31),
    ]);
  });

  test('leaves out what is used up', () {
    final depot = Depot.of(accountItems, const {'30012': 0, '3003': 5});
    expect(contents(depot), {
      DepotGroup.general: [('3003', 5)],
    });
    expect(Depot.of(accountItems, const {'30012': 0}).isEmpty, isTrue);
  });
}
