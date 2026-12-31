import 'dart:convert';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/item_extras.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/services/normalizers/packs/item_extras_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/item_extras/item_extras_fixture.dart';

void main() {
  late ItemExtras extras;

  setUpAll(() => extras = itemExtrasFixtureData());

  PackInput withTables(Map<String, Map<String, Object?>> tables) {
    final input = itemExtrasFixtureInput();
    return PackInput(
      region: input.region,
      version: input.version,
      tables: tables,
    );
  }

  test('is one enabled pack of the region itself', () {
    expect(itemExtrasPack.id, 'item_extras');
    expect(itemExtrasPack.enabled, isTrue);
    for (final region in RegionCode.values) {
      expect(itemExtrasPack.sourceRegions(region), isEmpty);
    }
    final shards = itemExtrasPack.normalize(itemExtrasFixtureInput());
    expect(shards.keys, ['']);

    final json = jsonEncode(itemExtrasPack.encode(shards['']!));
    final decoded =
        itemExtrasPack.decode(jsonDecode(json) as Map<String, Object?>);
    expect(jsonEncode(itemExtrasPack.encode(decoded)), json);
  });

  test('names the certificate shops of an item and since when', () {
    final offers = extras.shops['31104']!;
    expect(
      [for (final offer in offers) offer.shopId],
      ['EPGS_SHOP', 'REP_SHOP'],
    );
    expect(extras.shopName('REP_SHOP'), '정보증명서');
    expect(offers.last.startTime, 1801422000);
    expect(offers.last.isOpenAt(1801421999), isFalse);
    expect(offers.last.isOpenAt(1801422000), isTrue);
    expect(extras.shops, isNot(contains('4001')));
    expect(extras.shopName('NEW_SHOP'), 'NEW_SHOP');
  });

  test('lists the vouchers of an item and the choices of a voucher', () {
    expect(extras.vouchers['3211'], contains('voucher_chip'));
    expect(extras.choicesOf('voucher_chip'), ['3211']);
    expect(extras.choicesOf('4001'), isEmpty);
  });

  test('gives the contents of a pack and the packs of an item', () {
    final contents = extras.packs['itempack_mod_7']!;
    expect(contents.items, isNotEmpty);
    expect(contents.otherCount, 0);
    expect(extras.packsWith('4001'), ['itempack_gold_1']);
    expect(extras.packsWith('30012'), isEmpty);
  });

  test('counts the rewards no item row names, without their ids', () {
    final gacha = extras.packs['itempack_gacha_1']!;
    expect(gacha.items.single.itemId, 'LINKAGE_TKT_GACHA_10_3602');
    expect(gacha.otherCount, 1);

    final stickers = extras.packs['itempack_stickers_rog1']!;
    expect(stickers.items, isEmpty);
    expect(stickers.otherCount, greaterThan(0));
  });

  test('tells how much sanity an item restores', () {
    expect(extras.sanity['ap_supply_lt_100']!.sanity, 100);
    expect(extras.sanity['ap_supply_lt_100']!.expires, isTrue);
    expect(extras.sanity['ap_supply_lt_60']!.sanity, 60);
  });

  test('names the pieces of the furniture sets that have an item', () {
    final pieces = extras.furniture['uni_set_guitar']!;
    expect(pieces, hasLength(3));
    expect([for (final piece in pieces) piece.count], [1, 2, 1]);
    expect(pieces.every((piece) => piece.name.isNotEmpty), isTrue);
    expect(extras.furniture, isNot(contains('uni_set_dreamCastle')));
  });

  test('keeps the validity and the operator of an item', () {
    expect(extras.validDays, {'renamingCard_0_018': 180});
    expect(extras.operators, {
      'voucher_full_ceylon': 'char_348_ceylon',
      'voucher_vigil': 'char_427_vigil',
      'favor_add_ulika': 'char_4091_ulika',
    });
  });

  test('takes a table without the optional parts', () {
    final only = itemExtrasPack.normalize(
      withTables({
        'item_table.json': {
          'items': {
            '4001': {'itemId': '4001'},
          },
        },
        'building_data.json': const {},
      }),
    )['']!;
    expect(itemExtrasPack.encode(only), isEmpty);
  });

  test('fails without the items or without a table', () {
    final tables = itemExtrasFixtureInput().tables;
    expect(
      () => itemExtrasPack.normalize(
        withTables({...tables, 'item_table.json': const {}}),
      ),
      throwsA(isA<ParseFailure>()),
    );
    expect(
      () => itemExtrasPack.normalize(
        withTables({'item_table.json': tables['item_table.json']!}),
      ),
      throwsA(isA<ParseFailure>()),
    );
  });
}
