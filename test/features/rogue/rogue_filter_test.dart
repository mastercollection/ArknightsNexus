import 'package:arknight_nexus/domain/packs/rogue_events.dart';
import 'package:arknight_nexus/domain/packs/rogue_guide.dart';
import 'package:arknight_nexus/features/rogue/rogue_filter.dart';
import 'package:arknight_nexus/features/rogue/rogue_tool.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures/packs/rogue/rogue_fixture.dart';

RogueEvent _event(String id, String title, {String kind = ''}) => RogueEvent(
      id: id,
      title: title,
      text: '',
      kind: kind,
      choices: const [],
      scenes: const [],
    );

void main() {
  final relics = rogueFixtureGuides['rogue_1']!.relics;

  group('The collectible filter', () {
    test('without anything chosen shows every collectible', () {
      final view = applyRogueRelicFilter(relics, const RogueRelicFilter());

      expect(view.relics, relics);
      expect(
        view.rarityCounts.values.fold(0, (sum, count) => sum + count),
        relics.length,
      );
    });

    test('finds a collectible by name, number and effect', () {
      final doll = relics.singleWhere((relic) => relic.name == '망가진 인형');
      List<RogueRelic> search(String query) =>
          applyRogueRelicFilter(relics, RogueRelicFilter(query: query)).relics;

      expect(search('  인형 '), contains(doll));
      expect(search(doll.number), [doll]);
      final effect = stripRogueMarkup(doll.effect);
      expect(search(effect.substring(0, effect.length ~/ 2)), contains(doll));
      expect(search('없는 소장품'), isEmpty);
    });

    test('takes a number as the tile prints it or without its zeros', () {
      List<String> numbers(String query) => [
            for (final relic in applyRogueRelicFilter(
              relics,
              RogueRelicFilter(query: query),
            ).relics)
              relic.number,
          ];

      expect(numbers('PCS01'), ['PCS01']);
      expect(numbers('pcs01'), ['PCS01']);
      expect(numbers('001'), ['001']);
      // No effect has these digits, so the number alone is found.
      expect(numbers('01'), ['001']);
    });

    test('does not find the tags of the markup', () {
      expect(rogueSearchText('<@ro1.get>희망</> +1 <장애물>'), '희망 +1 <장애물>');
    });

    test('finds a graded collectible by the effect of one of its versions', () {
      final graded = rogueFixtureGuides['rogue_3']!
          .relics
          .firstWhere((relic) => relic.grades.isNotEmpty);
      final last = graded.grades.last.effect;
      expect(last, isNot(graded.effect));

      final view = applyRogueRelicFilter(
        [graded],
        RogueRelicFilter(query: stripRogueMarkup(last)),
      );
      expect(view.relics, [graded]);
    });

    test('rarities are alternatives, traits add up', () {
      final view = applyRogueRelicFilter(
        relics,
        const RogueRelicFilter(
          rarities: {RogueRarity.superRare, RogueRarity.rare},
          traits: {RogueRelicTrait.swap},
        ),
      );

      expect(view.relics, isNotEmpty);
      for (final relic in view.relics) {
        expect(relic.swaps, isNotEmpty);
        expect(relic.rarity, isNot(RogueRarity.normal));
      }
      expect(view.traitCounts[RogueRelicTrait.swap], view.relics.length);
      final both = applyRogueRelicFilter(
        relics,
        const RogueRelicFilter(
          traits: {RogueRelicTrait.swap, RogueRelicTrait.graded},
        ),
      );
      expect(both.relics.length, lessThanOrEqualTo(view.relics.length));
    });
  });

  group('The event filter', () {
    test('groups the versions of a title and keeps the order', () {
      final groups = groupRogueEvents([
        _event('a_1', '가', kind: 'REST'),
        _event('b', '나', kind: 'REST'),
        _event('a_2', '가', kind: 'REST'),
      ]);

      expect(
        [
          for (final group in groups) [for (final e in group.events) e.id],
        ],
        [
          ['a_1', 'a_2'],
          ['b'],
        ],
      );
      expect(groups.first.kind, 'REST');
    });

    test('a title whose versions differ in kind has none', () {
      final group = groupRogueEvents([
        _event('a_1', '가', kind: 'REST'),
        _event('a_2', '가', kind: 'INCIDENT'),
      ]).single;

      expect(group.kind, isEmpty);
    });

    test('searches titles, choices and effects, and narrows to a kind', () {
      final groups = groupRogueEvents(rogueFixtureEvents['rogue_1']!.events);
      List<RogueEventGroup> run(RogueEventFilter filter) =>
          applyRogueEventFilter(groups, filter);

      final music = groups.singleWhere((group) => group.first.id == '3');
      expect(run(const RogueEventFilter(query: '음악 도전')), [music]);
      expect(
        run(RogueEventFilter(query: music.first.choices.first.title)),
        contains(music),
      );
      expect(run(RogueEventFilter(kind: music.kind)), contains(music));
      expect(
        run(const RogueEventFilter(kind: '')).map((group) => group.kind),
        everyElement(isEmpty),
      );
    });
  });

  test('a shared first line is said once', () {
    void check(List<String> texts, String shared, List<String> rest) {
      final (first, others) = splitSharedFirstLine(texts);
      expect(first, shared);
      expect(others, rest);
    }

    check(const [], '', const []);
    check(const ['가'], '가', const []);
    check(const ['가\n나', '가\n다', '가'], '가', const ['나', '다']);
    check(const ['가', '나'], '', const ['가', '나']);
  });

  test('the rule of a briefing is its highlighted lines', () {
    expect(
      rogueBriefingRule('동작 그만!\n<@rolv.rem>재배치 시간 감소</>'),
      '재배치 시간 감소',
    );
    expect(rogueBriefingRule('동작 그만!'), isEmpty);
  });

  test('paths name the theme, the tab and the entry', () {
    expect(roguePath('rogue_1'), '/tools/rogue/rogue_1');
    expect(
      roguePath('rogue_1', tab: RogueTab.relics),
      '/tools/rogue/rogue_1?tab=relics',
    );
    expect(
      rogueOperationPath('rogue_1', 'ro1_e_1_1'),
      '/tools/rogue/rogue_1/op/ro1_e_1_1',
    );
    expect(RogueTab.parse('relics'), RogueTab.relics);
    expect(RogueTab.parse('nothing'), RogueTab.overview);
    expect(RogueTab.parse(null), RogueTab.overview);
  });
}
