import 'package:arknight_nexus/features/search/search_match.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('searchFold', () {
    test('writes texts the way a keyboard types them', () {
      expect(searchFold('  Texas  the\u00a0Omertosa '), 'texas the omertosa');
      expect(searchFold('Pozëmka'), 'pozemka');
      expect(searchFold('Młynar'), 'mlynar');
      expect(searchFold('Ægir'), 'aegir');
      expect(searchFold('Позёмка'), 'pozemka');
      expect(searchFold('GALLUS²'), 'gallus2');
      expect(searchFold('Ch’en'), "ch'en");
      expect(searchFold('“战术家”'), '"战术家"');
      expect(searchFold('１－７'), '1-7');
      expect(searchFold('ＴＮ－１'), 'tn-1');
      expect(searchFold('てきさす'), 'テキサス');
      expect(searchFold('실버애쉬'), '실버애쉬');
    });
  });

  group('searchRankOf', () {
    test('a whole text, its start, a word start, anywhere', () {
      expect(searchRankOf('texas', 'texas'), SearchRank.exact);
      expect(searchRankOf('texas the omertosa', 'texas'), SearchRank.prefix);
      expect(searchRankOf('texas the omertosa', 'omer'), SearchRank.wordStart);
      expect(searchRankOf('tn-1', '1'), SearchRank.wordStart);
      expect(searchRankOf('texas', 'xa'), SearchRank.contained);
      expect(searchRankOf('texas', 'lap'), isNull);
      expect(searchRankOf('texas', ''), isNull);
    });

    test('takes the best of several places', () {
      expect(searchRankOf('banana an', 'an'), SearchRank.wordStart);
    });
  });

  group('SearchIndex', () {
    SearchIndex<String> index(List<SearchEntry<String>> entries) =>
        SearchIndex(entries);
    SearchEntry<String> entry(
      String id,
      List<String> names, {
      List<String> details = const [],
      List<String> keywords = const [],
    }) =>
        SearchEntry(
          id,
          id: id,
          names: names,
          details: details,
          keywords: keywords,
        );
    List<String> ids(SearchIndex<String> index, String text) =>
        [for (final (entry, _) in index.search(searchFold(text))) entry.id];

    test('lists by rank and keeps the order of equal matches', () {
      final list = index([
        entry('contained', ['xtexas']),
        entry('detail', ['b'], details: ['Texas']),
        entry('word', ['the texas']),
        entry('prefix2', ['Texas z']),
        entry('prefix1', ['Texas a']),
        entry('exact', ['Texas']),
        entry('none', ['Lappland']),
      ]);
      expect(ids(list, 'texas'), [
        'exact',
        'prefix2',
        'prefix1',
        'word',
        'contained',
        'detail',
      ]);
    });

    test('names the detail that matched, never a keyword or a name', () {
      final list = index([
        entry('a', ['Shu'], details: ['Defender', 'Taunt'], keywords: ['tank']),
      ]);
      expect(list.search('taunt').single.$2.detail, 'Taunt');
      expect(list.search('tank').single.$2.detail, isNull);
      expect(list.search('shu').single.$2.detail, isNull);
    });

    test('needs every word and rates by the weakest', () {
      final list = index([
        entry('both', ['Texas'], details: ['Executor']),
        entry('one', ['Texas']),
      ]);
      final (found, match) = list.search('texas exec').single;
      expect(found.id, 'both');
      expect(match.rank, SearchRank.detailPrefix);
      expect(match.detail, 'Executor');
      // The name's own words in another order are still a name match.
      final named = index([
        entry('a', ['Texas the Omertosa']),
      ]);
      expect(
        named.search('omertosa texas').single.$2.rank,
        SearchRank.wordStart,
      );
    });

    test('an id is found whole, or by a needle that looks like one', () {
      final list = index([
        entry('enemy_1007_slime', ['원석충']),
        entry('30012', ['원암 큐브']),
        entry('30012_x', ['x']),
        entry('main_01-07', ['1-7']),
      ]);
      expect(ids(list, 'enemy'), isEmpty);
      expect(ids(list, 'enemy_1007'), ['enemy_1007_slime']);
      expect(ids(list, '30012'), ['30012', '30012_x']);
      expect(ids(list, '1007'), isEmpty);
      expect(ids(list, 'main_01-07'), ['main_01-07']);
      expect(list['30012']!.value, '30012');
    });

    test('nothing typed finds nothing', () {
      expect(
        index([
          entry('a', ['a']),
        ]).search(''),
        isEmpty,
      );
    });
  });
}
