import 'package:flutter_test/flutter_test.dart';

import '../search_test_support.dart';

void main() {
  group('items', () {
    test('materials before tokens of past modes, tokens included', () async {
      expect(
        hitIds(await searchHits(searchContainer(), 'items', '원암')),
        ['30011', '30013', '30012', '30014'],
      );
      expect(
        hitIds(await searchHits(searchContainer(), 'items', '실버애쉬')),
        ['p_char_172_svrash'],
      );
      expect(
        hitIds(await searchHits(searchContainer(), 'items', '감사 축제')),
        ['voucher_item_pick1401'],
      );
    });

    test('by id', () async {
      expect(
        hitIds(await searchHits(searchContainer(), 'items', '30012')),
        ['30012'],
      );
    });

    test('rows that would read the same carry the id', () async {
      final contracts =
          await searchHits(searchContainer(), 'items', '헤드헌팅 데이터 계약');
      expect(contracts, hasLength(3));
      expect(contracts.first.subtitle, startsWith('LMTGS_COIN_601 · '));
      final cube = await searchHits(searchContainer(), 'items', '원암 큐브');
      expect(cube.first.subtitle, isNot(contains('30012')));
    });
  });
}
