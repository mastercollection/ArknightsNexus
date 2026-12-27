import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/features/operators/operator_list_extras.dart';
import 'package:arknight_nexus/features/shared/operator_search.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:flutter_test/flutter_test.dart';

import '../operators/operator_forms_fixture.dart';
import '../operators/operators_list_fixture_test.dart';

void main() {
  const i18n = NexusI18n(RegionCode.kr);
  final operators = fixtureOperators();
  final names = fixtureSearchNames();
  final index = OperatorSearchIndex(operators, i18n, names: names);

  OperatorSummary byId(String id) =>
      operators.firstWhere((operator) => operator.id == id);

  /// Names of the operators a search for [query] lists.
  List<String> search(String query, {bool withNames = true}) {
    final needle = operatorSearchNeedle(query);
    return [
      for (final operator in operators)
        if (operatorMatchesQuery(
          operator,
          needle,
          i18n,
          names: withNames ? names[operator.id] : null,
        ))
          operator.name,
    ];
  }

  group('operatorSearchNeedle', () {
    test('trims, lowers and folds white space', () {
      expect(operatorSearchNeedle('  LaNcEt-2 '), 'lancet-2');
      expect(operatorSearchNeedle('느와르   코르네'), '느와르 코르네');
      // Some names of the game carry a no-break space.
      expect(operatorSearchNeedle('Ave\u00a0Mujica'), 'ave mujica');
      expect(operatorSearchNeedle(' \t '), '');
    });
  });

  group('operatorMatchesQuery', () {
    test('an empty needle matches every operator', () {
      expect(search(''), hasLength(operators.length));
    });

    test('matches the name and the code name', () {
      expect(search('켈시'), ['켈시']);
      // The KR list names her 켈시; the code name is the game's "appellation".
      expect(search("kal'tsit"), ['켈시']);
      expect(search('exusiai'), ['엑시아']);
      // An unreleased operator carries its source region's name.
      expect(search('renature'), ['初旬']);
    });

    test('matches the profession in the raw and the translated form', () {
      expect(search('medic'), containsAll(['켈시', 'Lancet-2', '初旬']));
      expect(search('스나이퍼'), ['罗兰', '위셔델', 'Ash', '엑시아']);
    });

    test('matches the branch', () {
      expect(search('명사수'), ['Ash', '엑시아']);
      expect(search('프로텍터'), ['니엔', '느와르 코르네']);
    });

    test('matches recruitment tags and status terms', () {
      expect(search('쾌속부활'), ['리']);
      expect(search('로봇'), ['Lancet-2']);
      expect(search('빙결'), ['리']);
      expect(search('신경 손상'), ['쏜즈']);
    });

    test('matches nations, groups and teams', () {
      expect(search('펭귄'), ['엑시아', '텍사스', '소라']);
      expect(search('이베리아'), ['쏜즈']);
      expect(search('레인보우'), ['Ash']);
    });

    test('matches skill and talent names once they are known', () {
      expect(search('데스트레자'), ['쏜즈']);
      expect(search('mon3tr'), ['켈시']);
      expect(search('데스트레자', withNames: false), isEmpty);
      expect(search('mon3tr', withNames: false), isEmpty);
    });

    test('every word of the needle has to match something', () {
      // Sniper + the stun term: Roland (no stun) and Exusiai drop out.
      expect(search('스나이퍼 기절'), ['위셔델', 'Ash']);
      expect(search('메딕 로봇'), ['Lancet-2']);
      expect(search('스나이퍼 빙결'), isEmpty);
    });

    test('a name with a space matches as a whole', () {
      expect(search('느와르 코르네'), ['느와르 코르네']);
      expect(search('noir corne'), ['느와르 코르네']);
    });
  });

  group('operatorSearchHit', () {
    OperatorSearchHit? hit(String id, String query) => operatorSearchHit(
          byId(id),
          operatorSearchNeedle(query),
          i18n,
          names: names[id],
        );

    test('ranks a whole name, a start and a part of a name', () {
      final exact = hit('char_322_lmlee', '리')!;
      expect(exact.isName, isTrue);
      expect(exact.exact, isTrue);
      expect(exact.rank, 0);

      final prefix = hit('char_2014_nian', '니')!;
      expect(prefix.prefix, isTrue);
      expect(prefix.rank, 1);

      final part = hit('char_500_noirc', '코르네')!;
      expect(part.field, OperatorSearchField.name);
      expect(part.rank, 2);
    });

    test('names the field that matched, the name first', () {
      expect(hit('char_003_kalts', 'kal')!.field, OperatorSearchField.codename);
      expect(
        hit('char_003_kalts', '메딕')!.field,
        OperatorSearchField.profession,
      );
      expect(hit('char_103_angel', '명사수')!.field, OperatorSearchField.branch);
      expect(hit('char_322_lmlee', '쾌속부활')!.field, OperatorSearchField.tag);
      expect(hit('char_322_lmlee', '빙결')!.field, OperatorSearchField.term);
      expect(
        hit('char_322_lmlee', '탐정사무소')!.field,
        OperatorSearchField.affiliation,
      );
      expect(hit('char_293_thorns', '데스트레자')!.field, OperatorSearchField.skill);
      expect(
        hit('char_003_kalts', 'mon3tr')!.field,
        OperatorSearchField.talent,
      );
      expect(hit('char_003_kalts', '빙결'), isNull);
      expect(hit('char_003_kalts', ''), isNull);
    });

    test('a non-name hit ranks after every name hit', () {
      final byTag = hit('char_322_lmlee', '쾌속부활')!;
      final byName = hit('char_500_noirc', '코르네')!;
      expect(byTag.isName, isFalse);
      expect(byTag.rank, greaterThan(byName.rank));
    });

    test('several words report the weakest field', () {
      final words = hit('char_1035_wisdel', '스나이퍼 기절')!;
      expect(words.field, OperatorSearchField.term);
      expect(words.isName, isFalse);
    });
  });

  group('OperatorSearchIndex', () {
    test('hit agrees with operatorMatchesQuery', () {
      for (final query in ['리', '메딕', '기절', '스나이퍼 기절', 'mon3tr', 'zzz']) {
        final needle = operatorSearchNeedle(query);
        expect(
          [
            for (final operator in operators)
              if (index.hit(operator.id, needle) != null) operator.name,
          ],
          search(query),
          reason: query,
        );
      }
      expect(index.hit('char_003_kalts', ''), isNull);
      expect(index.hit('char_missing', '리'), isNull);
    });

    test('suggests operators by name, a whole name first', () {
      final lines = index.suggestions(operatorSearchNeedle('리'));
      final operatorLines = [
        for (final line in lines)
          if (line.kind == OperatorSuggestionKind.operator) line.label,
      ];
      // "리" is Lee's whole name; no other name of the fixture has it.
      expect(operatorLines, ['리']);
      expect(lines.first.operator?.id, 'char_322_lmlee');
      // The same text is also in a team name.
      final team = lines.firstWhere(
        (line) => line.kind == OperatorSuggestionKind.affiliation,
      );
      expect(team.label, '리 탐정사무소');
      expect(team.value, 'lee');
      expect(team.operatorCount, 1);
    });

    test('ranks operator lines by how the text matched', () {
      // "a" starts the name Ash and the code name Amiya, and is inside the
      // name Lancet-2 and inside most code names.
      final lines = index.suggestions(operatorSearchNeedle('a'));
      final operatorLines = [
        for (final line in lines)
          if (line.kind == OperatorSuggestionKind.operator) line.label,
      ];
      expect(operatorLines, hasLength(4));
      // A name starting with it, a code name starting with it, then a name
      // containing it.
      expect(operatorLines.take(3), ['Ash', '아미야', 'Lancet-2']);
    });

    test('suggests filter values with the value the list filters by', () {
      final branch = index
          .suggestions(operatorSearchNeedle('명사수'))
          .singleWhere((line) => line.kind == OperatorSuggestionKind.branch);
      expect(branch.label, '명사수');
      expect(branch.value, 'fastshot');
      expect(branch.operatorCount, 2);
      expect(branch.operator, isNull);

      final profession =
          index.suggestions(operatorSearchNeedle('스나이퍼')).singleWhere(
                (line) => line.kind == OperatorSuggestionKind.profession,
              );
      expect(profession.value, 'Sniper');
      expect(profession.operatorCount, 4);

      final group = index.suggestions(operatorSearchNeedle('펭귄')).singleWhere(
            (line) => line.kind == OperatorSuggestionKind.affiliation,
          );
      expect(group.label, '펭귄 로지스틱스');
      expect(group.value, 'penguin');
      expect(group.operatorCount, 3);

      final term = index
          .suggestions(operatorSearchNeedle('기절'))
          .firstWhere((line) => line.kind == OperatorSuggestionKind.term);
      expect(term.value, '기절');
      expect(term.operatorCount, greaterThan(1));
    });

    test('suggests skills and talents with their operator', () {
      final skill = index
          .suggestions(operatorSearchNeedle('데스트레자'))
          .singleWhere((line) => line.kind == OperatorSuggestionKind.skill);
      expect(skill.label, '데스트레자');
      expect(skill.operator?.id, 'char_293_thorns');

      final talent = index
          .suggestions(operatorSearchNeedle('mon3'))
          .singleWhere((line) => line.kind == OperatorSuggestionKind.talent);
      expect(talent.label, 'Mon3tr');
      expect(talent.operator?.id, 'char_003_kalts');
    });

    test('keeps to the limit and leaves hidden operators out', () {
      expect(index.suggestions(''), isEmpty);
      expect(index.suggestions('a', limit: 3), hasLength(3));
      expect(index.suggestions(operatorSearchNeedle('zzz')), isEmpty);

      bool released(OperatorSummary operator) => !operator.isUnreleased;
      expect(
        index.suggestions(operatorSearchNeedle('renature')),
        hasLength(1),
      );
      expect(
        index.suggestions(operatorSearchNeedle('renature'), include: released),
        isEmpty,
      );
      // The CN branch name only an unreleased operator has goes with it.
      expect(
        index.suggestions(operatorSearchNeedle('阵地'), include: released),
        isEmpty,
      );
    });
  });

  group('forms of an operator', () {
    final extras = OperatorListExtras.of(formsFixtureData, operators);
    final index = OperatorSearchIndex(
      extras.withForms(operators),
      i18n,
      names: {...names, ...extras.names},
      forms: extras.baseOf.keys.toSet(),
    );
    final withoutForms = OperatorSearchIndex(operators, i18n, names: names);

    test('are lines of their own, right after their operator', () {
      final lines = index.suggestions(operatorSearchNeedle('아미야'));
      expect(
        [
          for (final line in lines)
            if (line.kind == OperatorSuggestionKind.operator) line.value,
        ],
        ['char_002_amiya', 'char_1001_amiya2', 'char_1037_amiya3'],
      );
    });

    test('change no count and offer no filter', () {
      for (final text in ['가드', '아츠 파이터', '딜러', '로도스', '주술']) {
        final needle = operatorSearchNeedle(text);
        List<(String, String, int)> filters(OperatorSearchIndex index) => [
              for (final line in index.suggestions(needle, limit: 50))
                (line.kind.name, line.value, line.operatorCount),
            ];
        expect(filters(index), filters(withoutForms), reason: text);
      }
    });

    test('are named with a skill only they have', () {
      final line = index
          .suggestions(operatorSearchNeedle('영소·분야'))
          .singleWhere((line) => line.kind == OperatorSuggestionKind.skill);
      expect(line.operator?.id, 'char_1001_amiya2');
      expect(line.operatorCount, 1);
    });
  });

  test('OperatorSearchNames.of lists each skill and talent name once', () {
    OperatorSkill skill(String id, String name) => OperatorSkill(
          id: id,
          name: name,
          recoveryType: 'auto_recovery',
          activationType: 'manual_trigger',
          description: '',
        );
    // A talent has one entry per elite phase and potential, all named alike.
    OperatorTalent talent(String name, int elite, [int potential = 0]) =>
        OperatorTalent(
          groupKey: name,
          name: name,
          description: '',
          elite: elite,
          level: 1,
          requiredPotentialRank: potential,
        );
    final detail = OperatorDetail(
      id: 'char_293_thorns',
      name: '쏜즈',
      codename: 'Thorns',
      rarity: 6,
      profession: 'Guard',
      branch: '로드',
      thumbnailHue: 0,
      quote: '',
      archetypeDescription: '',
      skills: [
        skill('skcom_atk_up[3]', '공격 강화 γ'),
        skill('skchr_thorns_2', '호신용 가시'),
        skill('skchr_thorns_3', '데스트레자'),
      ],
      talents: [
        talent('신경 부식', 1),
        talent('신경 부식', 2),
        talent('신경 부식', 2, 4),
        talent('고향 땅의 파도소리', 2),
      ],
    );
    final names = OperatorSearchNames.of(detail);
    expect(names.skills, ['공격 강화 γ', '호신용 가시', '데스트레자']);
    expect(names.talents, ['신경 부식', '고향 땅의 파도소리']);
  });
}
