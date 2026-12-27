import 'package:arknight_nexus/features/search/sources/search_sources.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/tool_test_support.dart';
import '../search_test_support.dart';

void main() {
  group('enemies', () {
    test('by name and archive code; hidden copies come last', () async {
      final duck = await searchHits(searchContainer(), 'enemies', '덕로드');
      expect(
        hitIds(duck),
        ['enemy_2001_duckmi', 'enemy_2001_duckmi_2', 'enemy_5062_yrduck'],
      );
      expect(duck.map((hit) => hit.subtitle).toSet(), hasLength(3));
      expect(
        hitIds(await searchHits(searchContainer(), 'enemies', 'b2')),
        ['enemy_1007_slime_2'],
      );
    });

    test('by race, which the row then names', () async {
      final found = await searchHits(searchContainer(), 'enemies', '감염 생물');
      expect(hitIds(found), contains('enemy_1007_slime'));
      expect(found.first.subtitle, contains('감염 생물'));
    });

    test('only with the enemy pages', () async {
      final without = searchContainer(tools: [fakeTool('x')]);
      expect(await searchHits(without, 'enemies', '덕로드'), isEmpty);
      expect(
        without.read(availableSearchSourcesProvider).map((s) => s.id),
        isNot(contains('enemies')),
      );
    });
  });
}
