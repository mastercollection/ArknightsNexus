import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/packs/item_extras.dart';
import 'package:arknight_nexus/features/items/item_codex.dart';
import 'package:arknight_nexus/features/items/item_refs.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:flutter_test/flutter_test.dart';

import 'items_test_support.dart';

void main() {
  const i18n = NexusI18n(RegionCode.kr);

  /// The notes and counts of [ids], or of the other versions of [versionOf].
  List<(String, String?, int)> rows(
    List<ItemEntry> items, {
    String? versionOf,
    ItemExtras? extras,
    ItemEventIndex events = ItemEventIndex.empty,
  }) {
    final codex = ItemCodex(items: items);
    return [
      for (final ref in itemRefs(
        [
          for (final item in items)
            if (item.itemId != versionOf) item.itemId,
        ],
        codex: codex,
        factsOf: itemFactsOf(
          i18n: i18n,
          codex: codex,
          events: events,
          extras: extras,
        ),
        versionOf: codex.byId[versionOf],
      ))
        (ref.itemId, ref.note, ref.count),
    ];
  }

  test('one row stands for the versions nothing tells apart', () {
    final extras = ItemExtras(
      validDays: const {'card_1': 180, 'card_2': 180, 'card_3': 180},
    );
    final cards = [
      for (final id in ['card', 'card_1', 'card_2', 'card_3'])
        _item(id, 'ID 정보 갱신 카드', obtain: '구매센터, 증정'),
    ];
    final valid = startsWith('유효 기간 180일');
    final fromCard = rows(cards, versionOf: 'card', extras: extras).single;
    expect((fromCard.$1, fromCard.$3), ('card_1', 3));
    expect(fromCard.$2, valid);

    final fromDated = rows(cards, versionOf: 'card_1', extras: extras);
    expect(
      [for (final row in fromDated) (row.$1, row.$3)],
      [('card', 1), ('card_2', 2)],
    );
    // The card without a date has nothing to say but where it is from.
    expect(fromDated.first.$2, '구매센터, 증정');
    expect(fromDated.last.$2, valid);
  });

  test('packs of one name are told apart by their contents', () {
    final extras = ItemExtras(
      packs: const {
        'pack_1': ItemPackContents(
          items: [ItemPackEntry(itemId: 'rock', count: 1200)],
        ),
        'pack_2': ItemPackContents(
          items: [ItemPackEntry(itemId: 'gone', count: 2)],
          otherCount: 1,
        ),
      },
    );
    final codex = ItemCodex(
      items: [
        _item('rock', '원암'),
        _item('pack_1', '보급 상자', obtain: '이벤트 획득'),
        _item('pack_2', '보급 상자', obtain: '이벤트 획득'),
      ],
    );
    final refs = itemRefs(
      ['pack_1', 'pack_2'],
      codex: codex,
      factsOf: itemFactsOf(
        i18n: i18n,
        codex: codex,
        events: ItemEventIndex.empty,
        extras: extras,
      ),
    );
    expect(
      [for (final ref in refs) ref.note],
      ['원암 ×1,200', 'gone ×2, 그 밖의 보상 1개'],
    );
  });

  test('the region of an unreleased version is left to its badge', () {
    final here = _item('coin_1', '계약', obtain: '헤드헌팅');
    final ahead = _item('coin_2', '계약', obtain: '이벤트').asUnreleased('cn');
    // Alone it would tell them apart; the note says where each is from.
    expect(
      rows([here, ahead], versionOf: 'coin_1'),
      [('coin_2', '이벤트', 1)],
    );
    expect(
      rows([here, ahead], versionOf: 'coin_2'),
      [('coin_1', '헤드헌팅', 1)],
    );
    // One that is out and one that is not never share a row.
    expect(
      rows([
        _item('coin_1', '계약'),
        _item('coin_2', '계약').asUnreleased('cn'),
      ]),
      [('coin_1', null, 1), ('coin_2', null, 1)],
    );
  });

  test('a note leaves out the sentences all have', () {
    expect(
      rows([
        _item('a', '수령권', usage: '구매부에서 발행했다. 한정 기간 동안 쓸 수 있다.'),
        _item('b', '수령권', usage: '구매부에서 발행했다. 언제든 쓸 수 있다.'),
        // Alone with its name: the row keeps its tier and category.
        _item('c', '다른 수령권', usage: '구매부에서 발행했다.'),
      ]),
      [
        ('a', '한정 기간 동안 쓸 수 있다.', 1),
        ('b', '언제든 쓸 수 있다.', 1),
        ('c', null, 1),
      ],
    );
  });

  test('a note starts near the difference in a long sentence', () {
    const start = 'Allows you to select an Operator from a pool up to';
    expect(
      rows([
        _item('a', 'Permit', description: "$start 'Fractured Light.'"),
        _item('b', 'Permit', description: "$start 'Bearings And Sparks.'"),
      ]),
      [
        ('a', "…'Fractured Light.'", 1),
        ('b', "…'Bearings And Sparks.'", 1),
      ],
    );
  });

  test('takes as many facts as it needs', () {
    expect(
      rows([
        _item('a', '물자', usage: '재료.', obtain: '상점'),
        _item('b', '물자', usage: '재료.', obtain: '선물'),
        _item('c', '물자', usage: '작전.', obtain: '상점'),
      ]),
      [('a', '재료. · 상점', 1), ('b', '재료. · 선물', 1), ('c', '작전. · 상점', 1)],
    );
  });

  test('names the event first', () {
    final snapshot = loadItemsSnapshot();
    expect(
      rows(
        [
          for (final item in snapshot.items)
            if (item.itemId.startsWith('act43side_token_phantom')) item,
        ],
        versionOf: 'act43side_token_phantom_rep_1',
        events: ItemEventIndex.of(loadItemsEvents()),
      ),
      [('act43side_token_phantom', '붉게 물든 벨벳', 1)],
    );
  });
}

ItemEntry _item(
  String id,
  String name, {
  String usage = '',
  String description = '',
  String obtain = '',
}) =>
    ItemEntry(
      itemId: id,
      name: name,
      description: description,
      rarity: 'TIER_5',
      iconId: id,
      sortId: 0,
      usage: usage,
      obtainApproach: obtain,
      classifyType: 'CONSUME',
      itemType: 'ITEM_PACK',
    );
