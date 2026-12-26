import 'package:arknight_nexus/domain/packs/tower.dart';
import 'package:arknight_nexus/features/sss/sss_view.dart';
import 'package:arknight_nexus/i18n/extra/sss.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures/packs/tower/tower_fixture.dart';
import 'sss_test_support.dart';

void main() {
  late TowerData data;

  setUpAll(() {
    data = towerFixtureData();
  });

  SssView view({int now = sssTestNow, bool includeUnreleased = true}) {
    return SssView.of(
      data,
      now: now,
      includeUnreleased: includeUnreleased,
      zoneIds: {'tower_n_01', 'tower_n_03', 'tower_n_09', 'tower_n_30'},
    );
  }

  List<String> ids(List<Tower> towers) => [for (final t in towers) t.id];

  test('groups the areas by the running season', () {
    final result = view();

    expect(result.running!.number, 11);
    expect(result.next, isNull);
    expect(ids(result.current), ['tower_n_09', 'tower_n_11']);
    expect(ids(result.others), ['tower_n_05']);
    expect(ids(result.unreleased), ['tower_n_21']);
    expect(ids(result.training), ['tower_tr_01']);
    expect(result.retired, ['tower_n_01', 'tower_n_03']);
    expect([for (final s in result.history) s.number], [12, 3, 1]);
  });

  test('leaves unreleased content out when asked to', () {
    final result = view(includeUnreleased: false);

    expect(result.unreleased, isEmpty);
    expect([for (final s in result.history) s.number], [3, 1]);
    expect(
      result.seasonCards.every((card) => card.unreleasedSource == null),
      isTrue,
    );
  });

  test('between seasons every area is in one group and the next is known', () {
    final result = view(now: 1792090800 - 1);

    expect(result.running, isNull);
    expect(result.next!.number, 11);
    expect(result.current, isEmpty);
    expect(ids(result.others), ['tower_n_05', 'tower_n_09', 'tower_n_11']);
  });

  test('the season of a region ahead is never the next one', () {
    expect(view(now: 1802717999 + 1).next, isNull);
  });

  test('adds up what the floors give', () {
    final tower = data.tower('tower_n_09')!;
    Object sums({required bool emergency}) => [
          for (final drop in sumOfDrops(tower, emergency: emergency))
            (drop.itemId, drop.min, drop.max),
        ];

    expect(sums(emergency: false), [
      ('mod_update_token_1', 20, 20),
      ('mod_update_token_2', 10, 10),
    ]);
    expect(sums(emergency: true), [
      ('mod_update_token_1', 40, 40),
      ('mod_update_token_2', 20, 20),
    ]);
    expect(
      sumOfDrops(data.tower('tower_tr_01')!, emergency: true),
      isEmpty,
    );
  });

  test('reads the number of a retired area from its id', () {
    expect(towerNumberOf('tower_n_01'), 1);
    expect(towerNumberOf('tower_n_12'), 12);
  });

  test('every string is there in five locales with the same placeholders', () {
    final placeholder = RegExp(r'\{\w+\}');
    Set<String> placeholders(String text) =>
        {for (final match in placeholder.allMatches(text)) match[0]!};

    final kr = sssExtraMessages['kr']!;
    expect(sssExtraMessages.keys, ['kr', 'cn', 'jp', 'tw', 'en']);
    for (final MapEntry(key: locale, value: messages)
        in sssExtraMessages.entries) {
      expect(messages.keys, kr.keys, reason: locale);
      for (final MapEntry(:key, :value) in messages.entries) {
        expect(value, isNotEmpty, reason: '$locale $key');
        expect(
          placeholders(value),
          placeholders(kr[key]!),
          reason: '$locale $key',
        );
      }
    }
  });
}
