import 'package:arknight_nexus/domain/packs/medals.dart';
import 'package:arknight_nexus/features/medals/medals_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures/packs/medals/medals_fixture.dart';

/// In the rerun of `act43side`, 2026-12-26.
const _now = 1798300000;

bool _covered(Medal medal) => medal.isHidden;
bool _open(Medal medal) => false;

List<String> _ids(
  MedalsCatalog catalog,
  MedalsFilter filter, {
  bool Function(Medal) isCovered = _covered,
}) =>
    [
      for (final medal
          in catalog.search(filter, now: _now, isCovered: isCovered))
        medal.id,
    ];

void main() {
  final data = medalsFixtureData();
  final catalog = MedalsCatalog(data: data, includeUnreleased: true);
  final own = MedalsCatalog(data: data, includeUnreleased: false);

  test(
      "counts what the region lacks apart, and leaves it out on the user's "
      'wish', () {
    expect(catalog.ownCount, 39);
    expect(catalog.unreleasedCount, greaterThan(0));
    expect(catalog.medals.length, catalog.ownCount + catalog.unreleasedCount);

    expect(own.ownCount, 39);
    expect(own.unreleasedCount, 0);
    expect(own.medal('medal_activity_55side_01'), isNull);
    expect(own.set('medalGroupActivity55side'), isNull);
    expect(own.setOfEvent('act55side'), isNull);
    expect(
      own.sections(own.medals).every((s) => s.set?.unreleasedSource == null),
      isTrue,
    );
    // Nor the rerun CN had of a set the region has.
    final set = own.set('medalGroupActivity44side')!;
    expect([for (final e in own.events(set.eventIds)) e.id], ['act44side']);
    expect(
      [for (final e in catalog.events(set.eventIds)) e.id],
      ['act44side', 'act44sre'],
    );
  });

  group('search', () {
    test('looks at the name, the condition, the set and the event', () {
      expect(
        _ids(catalog, const MedalsFilter(query: '미스의 허락')),
        ['medal_activity_43side_02'],
      );
      expect(
        _ids(catalog, const MedalsFilter(query: '합성옥 1800')),
        ['medal_camp_diamondshd_01'],
      );
      // Every medal of the set, in whose texts the name does not stand.
      expect(
        _ids(catalog, const MedalsFilter(query: '붉게 물든')),
        hasLength(11),
      );
      expect(
        _ids(catalog, const MedalsFilter(query: '밀림의 화근')),
        ['medal_activity_21mini_01', 'medal_activity_21mini_02'],
      );
      expect(_ids(catalog, const MedalsFilter(query: '铁流')), [
        'medal_activity_55side_01',
      ]);
    });

    test('does not give away a covered medal', () {
      const filter = MedalsFilter(query: '불길의 수렵창');
      expect(_ids(catalog, filter), isEmpty);
      expect(
        _ids(catalog, filter, isCovered: _open),
        ['medal_hidden_24side_02'],
      );
      // Without a search it has its place, covered.
      expect(
        _ids(catalog, const MedalsFilter(types: {'hiddenMedal'})),
        contains('medal_hidden_24side_02'),
      );
    });
  });

  group('filters', () {
    test('match any value of a group and all of the groups', () {
      expect(
        _ids(
          catalog,
          const MedalsFilter(
            types: {'activityMedal'},
            grades: {MedalGrade.advanced},
          ),
        ),
        ['medal_activity_43side_105', 'medal_activity_18d5_035'],
      );
      expect(
        _ids(
          catalog,
          const MedalsFilter(
            types: {'campMedal', 'towerMedal'},
            traits: {MedalTrait.unreleased},
          ),
        ),
        ['medal_camp_rotate_33', 'medal_tower_complete_21'],
      );
    });

    test('tell what can be earned now from what cannot', () {
      final running = _ids(
        catalog,
        const MedalsFilter(traits: {MedalTrait.running}),
        isCovered: _open,
      );
      expect(running, contains('medal_activity_43side_01'));
      expect(running, isNot(contains('medal_player_lv_01')));
      final closed = _ids(
        catalog,
        const MedalsFilter(traits: {MedalTrait.closed}),
        isCovered: _open,
      );
      expect(closed, contains('medal_activity_1lock_01'));
      expect(closed, contains('medal_activity_18d5_01'));
      expect(closed.toSet().intersection(running.toSet()), isEmpty);
      // What the region lacks is neither: the dates would be another's.
      expect(running.followedBy(closed), isNot(contains(contains('55side'))));
    });

    test("count the region's own medals only", () {
      final counts =
          catalog.counts(const MedalsFilter(), now: _now, isCovered: _covered);
      expect(
        counts.types.values.reduce((a, b) => a + b),
        catalog.ownCount,
      );
      expect(counts.types['campMedal'], 2);
      expect(counts.grades[MedalGrade.advanced], 2);
      expect(counts.traits[MedalTrait.unreleased], catalog.unreleasedCount);
      expect(
        own
            .counts(const MedalsFilter(), now: _now, isCovered: _covered)
            .traits
            .keys,
        [MedalTrait.running, MedalTrait.closed],
      );
      // Unless the user asks for the others.
      expect(
        catalog
            .counts(
              const MedalsFilter(traits: {MedalTrait.unreleased}),
              now: _now,
              isCovered: _covered,
            )
            .types['campMedal'],
        1,
      );
    });
  });

  group('sections', () {
    final sections = catalog.sections(catalog.medals);

    test('go page by page and set by set, the rest last', () {
      expect(
        [
          for (final section in sections)
            if (section.type.id == 'activityMedal') section.set?.id,
        ],
        [
          'medalGroupActivity44side',
          'medalGroupActivity43side',
          'medalGroupActivityRune05',
          'medalGroupActivity55side',
          'medalGroupActivity56side',
          null,
        ],
      );
      final starts = sections.where((section) => section.startsType);
      expect(
        [for (final section in starts) section.type.id],
        [for (final type in catalog.types) type.id],
      );
      expect(
        starts
            .map((section) => section.typeMedals.length)
            .reduce((a, b) => a + b),
        catalog.medals.length,
      );
    });

    test('keep the order of a set, an advanced medal after its own', () {
      final medals = sections
          .firstWhere((s) => s.set?.id == 'medalGroupActivity43side')
          .medals;
      expect(
        [for (final medal in medals) medal.id],
        data.set('medalGroupActivity43side')!.medalIds,
      );
    });
  });

  test('a filter knows whether it does anything', () {
    expect(const MedalsFilter(query: '  ').isEmpty, isTrue);
    expect(const MedalsFilter(query: 'a').isEmpty, isFalse);
    expect(const MedalsFilter(types: {'a'}).activeCount, 1);
    expect(
      const MedalsFilter(query: 'a', types: {'a'}).cleared(),
      const MedalsFilter(query: 'a'),
    );
  });
}
