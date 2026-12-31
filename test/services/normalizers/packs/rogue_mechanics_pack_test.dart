import 'dart:convert';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/packs/rogue_mechanics.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/normalizers/packs/rogue_mechanics_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/rogue_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/rogue/rogue_fixture.dart';
import '../../../support/padded_texts.dart';

RogueMechanics _theme(int theme, {RogueFixture? of}) =>
    (of ?? rogueFixture).mechanics['rogue_$theme']!;

RogueMechanicSection _section(int theme, String id, {RogueFixture? of}) =>
    _theme(theme, of: of).section(id)!;

/// The entry of a section that has the id [entry].
RogueMechanic _entry(int theme, String id, String entry, {RogueFixture? of}) =>
    _section(theme, id, of: of).entries.singleWhere((row) => row.id == entry);

void main() {
  test('reads the one table, of the regions ahead too', () {
    expect(rogueMechanicsPack.enabled, isTrue);
    expect(rogueMechanicsPack.id, 'rogue_mechanics');
    expect(rogueMechanicsPack.tables, [rogueTable]);
    for (final region in RegionCode.values) {
      expect(rogueMechanicsPack.sourceRegions(region), aheadRegionsOf(region));
    }
  });

  test('fails without the table', () {
    final input = rogueFixtureInput();
    expect(
      () => rogueMechanicsPack.normalize(
        PackInput(
          region: input.region,
          version: input.version,
          tables: const {},
        ),
      ),
      throwsA(isA<ParseFailure>()),
    );
  });

  test('space around a text does not reach the pages', () {
    final input = rogueFixtureInput(
      withPaddedTexts(
        rogueFixtureTable(),
        const {'name', 'Name', 'desc', 'Des', 'title', 'usage', 'description'},
      ),
    );
    for (final MapEntry(:key, :value)
        in rogueMechanicsPack.normalize(input).entries) {
      expect(
        jsonEncode(rogueMechanicsPack.encode(value)),
        jsonEncode(rogueMechanicsPack.encode(rogueFixture.mechanics[key]!)),
        reason: key,
      );
    }
    for (final MapEntry(:key, :value)
        in rogueGuidePack.normalize(input).entries) {
      expect(
        jsonEncode(rogueGuidePack.encode(value)),
        jsonEncode(rogueGuidePack.encode(rogueFixture.guides[key]!)),
        reason: key,
      );
    }
  });

  test('has a shard for every theme with the sections of that theme', () {
    expect(
      {
        for (final MapEntry(:key, :value) in rogueFixture.mechanics.entries)
          key: [for (final section in value.sections) section.id],
      },
      {
        'rogue_1': [
          ...['plays', 'hallucinations', 'fusions'],
          ...['vouchers', 'tools', 'monthly', 'challenges'],
        ],
        'rogue_2': [
          ...['light', 'dice', 'rolls', 'rejections', 'enlightenment'],
          ...['echoes', 'commissions'],
          ...['vouchers', 'tools', 'monthly', 'challenges'],
        ],
        'rogue_3': [
          ...['foldartals', 'flairs', 'paradigms', 'collapse', 'sight'],
          'sightChoices',
          ...['vouchers', 'tools', 'monthly', 'challenges'],
        ],
        'rogue_4': [
          ...['ages', 'thoughts', 'interpretation', 'formulas', 'upgrades'],
          ...['vouchers', 'tools', 'monthly', 'challenges'],
        ],
        'rogue_5': [
          ...['coins', 'gildings', 'luck', 'tosses', 'hours'],
          ...['vouchers', 'tools', 'monthly', 'challenges'],
        ],
        'rogue_6': [
          ...['weather', 'policies', 'parts', 'legacy', 'variations'],
          ...['vouchers', 'tools', 'monthly'],
        ],
      },
    );
  });

  test('every section, value and code has a string in every language', () {
    final keys = <String>{
      for (final mechanics in rogueFixture.mechanics.values)
        for (final section in mechanics.sections) ...[
          'rogue.mech.${section.id}',
          for (final entry in section.entries) ...[
            for (final fact in entry.facts.keys) 'rogue.mech.fact.$fact',
            for (final text in [
              entry.group,
              ...entry.facts.values,
              for (final level in entry.levels) ...[
                level.label,
                ...level.facts.values,
              ],
            ])
              if (text.startsWith('@')) 'rogue.mech.code.${text.substring(1)}',
            for (final level in entry.levels)
              for (final fact in level.facts.keys) 'rogue.mech.fact.$fact',
          ],
        ],
    };
    expect(keys.length, greaterThan(60));
    for (final region in RegionCode.values) {
      final i18n = NexusI18n(region);
      expect(keys.where((key) => i18n.t(key) == key), isEmpty);
    }
  });

  test('a theme it has no mechanics of gets none', () {
    final table = rogueFixtureTable();
    final details = table['details']! as Map;
    final topics = table['topics']! as Map;
    details['rogue_7'] = details['rogue_6'];
    topics['rogue_7'] = {...topics['rogue_6'] as Map, 'id': 'rogue_7'};
    final shards = rogueMechanicsPack.normalize(rogueFixtureInput(table));
    expect(shards['rogue_7']!.isEmpty, isTrue);
    expect(shards['rogue_6']!.isEmpty, isFalse);
  });

  test('survives a theme without modules or lists', () {
    final table = rogueFixtureTable()..remove('modules');
    for (final detail in (table['details']! as Map).values) {
      (detail as Map)
        ..remove('capsuleDict')
        ..remove('charBuffData')
        ..['monthSquad'] = <Object?>[]
        ..['variationData'] = <Object?>[]
        ..remove('challenges');
    }
    final shards = rogueMechanicsPack.normalize(rogueFixtureInput(table));
    expect(shards, hasLength(6));
    expect(shards['rogue_3']!.section('foldartals'), isNull);
    expect(shards['rogue_3']!.section('vouchers'), isNotNull);
  });

  group('theme 1', () {
    test('has the plays and the hallucinations', () {
      final play = _entry(1, 'plays', 'rogue_1_capsule_1');
      expect(play.name, '《개선의 노래》');
      expect(play.effect, contains('임시 목표 HP 5'));
      expect(play.text, isNotEmpty);

      final hallucination = _entry(1, 'hallucinations', 'variation_1');
      expect(hallucination.name, '막연');
      expect(hallucination.group, '@area.MAP');
      expect(_section(1, 'fusions').entries.single.name, '신중예민증');
    });
  });

  group('theme 2', () {
    test('has a light per range, with what the roll in it leads to', () {
      final lights = _section(2, 'light').entries;
      expect(lights.map((light) => light.facts['light']), [
        ...['100', '50–99', '1–49', '0'],
      ]);
      expect(lights.map((light) => light.name), [
        ...['밝음', '흔들림', '희미함', '꺼짐'],
      ]);
      expect(lights.first.text, '불빛이 반짝이고 그림자가 물러간다');
      expect(lights.first.levels.map((level) => level.label), ['6–12', '1–5']);
      expect(lights.first.levels.first.facts, {'result': '@result.BEST'});
      expect(lights[1].facts['goodFrom'], '4+');
      expect(lights.last.facts, {'light': '0'});
    });

    test('a result never shows a placeholder', () {
      for (final section in ['light', 'rolls']) {
        for (final entry in _section(2, section).entries) {
          for (final level in entry.levels) {
            expect(level.effect, isNotEmpty);
            expect(level.effect, isNot(contains('{')));
          }
        }
      }
      // The table's own text for the end of a run is off by one row here.
      final roll = _entry(2, 'rolls', 'rogue_2_dicegroup_22');
      expect(roll.levels.map((level) => level.effect), [
        '고난 속에서 계시 획득',
        '오퍼레이터 1명이 거부반응 발동',
        '오퍼레이터 2명이 거부반응 발동',
      ]);
    });

    test('a roll has the name of its choice, and none without one', () {
      expect(_entry(2, 'rolls', 'rogue_2_dicegroup_11').name, '고함');
      expect(_entry(2, 'rolls', 'rogue_2_dicegroup_22').name, isEmpty);
      expect(_entry(2, 'rolls', 'rogue_2_dicegroup_22').facts, {
        'scene': '심해 진입',
        'goodFrom': '8+',
      });
    });

    test('dice that say the same are listed once', () {
      expect(_section(2, 'dice').entries.map((die) => die.facts), [
        {'faces': '6', 'upgradedFaces': '8'},
        {'faces': '8', 'upgradedFaces': '12'},
        {'faces': '8'},
        {'faces': '12'},
      ]);
    });
  });

  group('theme 3', () {
    test('has the foldartals by place, with the concords', () {
      final first = _section(3, 'foldartals').entries.first;
      expect(first.name, '배척');
      expect(first.group, '@place.LOCATION');
      expect(first.facts, {'color': '@color.RED'});
      final effect = _entry(3, 'foldartals', 'rogue_3_totem_R_E1');
      expect(effect.group, '@place.EFFECT');
      expect(effect.effect, contains('조합어: '));
      expect(
        _entry(3, 'foldartals', 'rogue_3_totem_boss2_b').facts,
        isEmpty,
      );
    });

    test('a paradigm has the worse one it turns into as its second step', () {
      final paradigm = _section(3, 'paradigms').entries.single;
      expect(paradigm.levels, hasLength(2));
      expect(paradigm.levels.first.label, paradigm.name);
      expect(paradigm.levels.last.label, isNot(paradigm.name));
    });

    test('the collapse levels have the values up to the next one', () {
      final levels = _section(3, 'collapse').entries.single.levels;
      expect(levels.map((level) => (level.label, level.facts['collapse'])), [
        ('0', '0–7'),
        ('1', '8–13'),
        ('2', '14–16'),
        ('3', '17'),
        ('4', '18'),
        ('5', '19'),
        ('6', '20'),
        ('7', '21'),
        ('8', '22+'),
      ]);
    });

    test('a choice that needs the index says so in the words of the game', () {
      final choice = _section(3, 'sightChoices').entries.first;
      expect(choice.name, '그녀가 버린 카드를 선택');
      expect(choice.facts, {'sightAbove': '3'});
    });
  });

  group('theme 4', () {
    test('an age has its three steps and their common text once', () {
      final age = _section(4, 'ages').entries.single;
      expect(age.name, '재앙 시대');
      expect(age.text, isNotEmpty);
      expect(age.levels, hasLength(3));
      expect(age.levels.first.label, '형성기');
      expect(age.levels.first.text, isEmpty);
    });

    test('a thought has its kind, its rarity and its toil', () {
      final thought = _entry(4, 'thoughts', 'rogue_4_fragment_D_01');
      expect(thought.group, '염원');
      expect(thought.facts, {'rarity': '4', 'toil': '5'});
      expect(_section(4, 'thoughts').text, contains('염원: 소장품 획득 확률 상승'));
    });

    test('an interpretation has the chances of each tier', () {
      final [pure, mixed] = _section(4, 'interpretation').entries;
      expect(pure.name, '염원 + 염원');
      expect(pure.levels.map((level) => level.label), [
        '@rarity.SUPER_RARE',
        '@rarity.RARE',
        '@rarity.NORMAL',
      ]);
      expect(pure.levels.first.facts, {
        'raritySquares': '≥ 18',
        'relicChance': '100%',
      });
      expect(pure.facts, isEmpty);
      expect(mixed.levels[1].facts, {
        'raritySquares': '≥ 8',
        'relicChance': '30%',
        'shieldChance': '10%',
        'hopeChance': '60%',
      });
      expect(mixed.facts['instead'], endsWith('→ 염원 + 염원, ≥ 18'));
    });

    test('a combination leads to a collectible or another thought', () {
      final [relic, thought] = _section(4, 'formulas').entries;
      expect(relic.name, '바벨의 서약');
      expect(relic.facts, {'from': '순백의 꽃잎 + 이름 없는 계약서'});
      expect(relic.relicIds, ['rogue_4_relic_final_1']);
      expect(thought.relicIds, isEmpty);
    });

    test('the upgrades of a node have their cost', () {
      final [permanent, thisRun] = _section(4, 'upgrades').entries;
      expect(permanent.group, '@upgrade.permanent');
      expect(permanent.name, thisRun.name);
      expect(permanent.levels.first.facts, {'cost': '구상 ×1'});
      expect(thisRun.group, '@upgrade.thisRun');
    });
  });

  group('theme 5', () {
    test('a Tongbao is one entry whatever is stamped on it', () {
      final coin = _entry(5, 'coins', 'rogue_5_copper_B_01');
      expect(coin.name, '대염통보');
      expect(coin.group, '일반 주화');
      expect(coin.effect, '평범한 주화, 아무런 효과도 없다');
      expect(coin.levels, isEmpty);
      expect(coin.facts, {'luck': '균형 주화'});
    });

    test('one that is only there gilded has its text without the gilding', () {
      final coin = _entry(5, 'coins', 'rogue_5_copper_U_2');
      expect(coin.effect, isNotEmpty);
      expect(coin.effect, isNot(contains('<color')));
      expect(coin.effect, isNot(contains('집광')));
    });

    test('one that changes has its states as steps', () {
      final coin = _entry(5, 'coins', 'rogue_5_copper_U_1');
      expect(coin.effect, isEmpty);
      expect(coin.levels, hasLength(2));
      expect(coin.levels.map((level) => level.label).toSet(), hasLength(2));
    });

    test('has the results of a toss, and the hours with their calm last', () {
      final [divination, toss] = _section(5, 'tosses').entries;
      expect(divination.group, '@toss.DIVINE');
      expect(divination.levels.map((level) => level.label), [
        '@result.GOOD',
        '@result.NORMAL',
        '@result.BAD',
      ]);
      expect(toss.group, '@toss.EVENT');
      expect(toss.levels.single.effect.split('\n'), hasLength(6));
      final hour = _section(5, 'hours').entries.single;
      expect(hour.name, '인·시');
      expect(hour.levels, hasLength(4));
      expect(hour.levels.first.label, '몽롱');
      expect(hour.levels.last.label, '각성');
      expect(hour.text, isNotEmpty);
      expect(hour.levels.first.text, isEmpty);
      expect(hour.levels.last.text, isNot(hour.text));
    });
  });

  test('a toss with the results of another is not listed again', () {
    final table = rogueFixtureTable();
    final copper =
        ((table['modules']! as Map)['rogue_5'] as Map)['copper'] as Map;
    final rows = (copper['copperDivineData'] as Map).cast<String, Map>();
    final tosses = {for (final row in rows.values) row['groupId']};
    copper['copperDivineData'] = {
      ...rows,
      for (final MapEntry(key: id, value: row) in rows.entries) ...{
        '${id}_same': {...row, 'groupId': '${row['groupId']}_same'},
        '${id}_other': {
          ...row,
          'groupId': '${row['groupId']}_other',
          'showDesc': '${row['showDesc']}!',
        },
      },
    };
    final entries = rogueMechanicsPack
        .normalize(rogueFixtureInput(table))['rogue_5']!
        .section('tosses')!
        .entries;
    expect(
      {for (final toss in entries) toss.id},
      {
        for (final id in tosses) ...[id, '${id}_other'],
      },
    );
  });

  group('theme 6', () {
    test('has the weather, its policies and the parts', () {
      final weather = _section(6, 'weather').entries.single;
      expect(weather.name, "'흑류 지맥'");
      expect(weather.levels.map((level) => level.label), ['초기', '중기', '말기']);
      expect(_section(6, 'policies').entries.single.name, '개량');
      final part = _entry(6, 'parts', 'rogue_6_scrap_M_01');
      expect(part.group, '가공품');
      expect(part.facts, {'rarity': '@rarity.NORMAL', 'value': '1'});
    });

    test('what is carried over is listed once however it is got', () {
      expect(
        _section(6, 'legacy').entries.map((item) => item.name),
        ['강보 속 고양이', '강보 속 개'],
      );
    });

    test('marks what only CN has, under the region\'s name for its kind', () {
      const id = 'rogue_6_scrap_M_13';
      final part = _entry(6, 'parts', id, of: rogueAheadFixture);
      expect(part.unreleasedSource, 'cn');
      expect(part.group, '가공품');
      expect(
        _section(6, 'monthly', of: rogueAheadFixture)
            .entries
            .map((squad) => squad.unreleasedSource),
        [null, 'cn'],
      );
      // CN's months are not when the squads come to KR.
      expect(
        _section(6, 'monthly', of: rogueAheadFixture)
            .entries
            .map((squad) => squad.facts['month']),
        ['2026-12', null],
      );
      // The region's own entries stay as they are, and nothing is twice.
      expect(
        _theme(6, of: rogueAheadFixture).released().toJson(),
        _theme(6).toJson(),
      );
    });
  });

  test('a voucher is listed once, and a challenge has its goal', () {
    for (var theme = 1; theme <= 6; theme++) {
      final vouchers = _section(theme, 'vouchers').entries;
      expect(
        {for (final voucher in vouchers) (voucher.name, voucher.effect)},
        hasLength(vouchers.length),
      );
      expect(vouchers.last.group, '@voucher.promote');
    }
    final challenge = _section(1, 'challenges').entries.single;
    expect(challenge.name, '긴급 사태');
    expect(challenge.effect.split('\n'), hasLength(3));
    expect(challenge.facts, {'goal': '전투 노드 6회 진입'});
    final squad = _section(1, 'monthly').entries.single;
    expect(squad.facts, {'month': '2022-07'});
    expect(squad.operatorIds, hasLength(3));
  });

  group('rewards', () {
    List<(String, String, int)> rewardsOf(RogueMechanic entry) => [
          for (final reward in entry.rewards)
            (reward.type, reward.id, reward.count),
        ];

    test('a challenge and a monthly squad have theirs', () {
      expect(rewardsOf(_section(1, 'challenges').entries.single), [
        ('MATERIAL', '30115', 1),
        ('MATERIAL', '30074', 2),
        ('CARD_EXP', '2003', 10),
        ('GOLD', '4001', 10000),
        ('MATERIAL', '3301', 15),
      ]);
      expect(rewardsOf(_section(6, 'monthly').entries.single), [
        ('MATERIAL', 'mod_unlock_token', 1),
        ('MATERIAL', '32001', 1),
        ('MATERIAL', '3212', 4),
        ('CARD_EXP', '2004', 15),
        ('GOLD', '4001', 30000),
        // The squad's own number of the theme's tokens.
        ('MATERIAL', 'rogue_6_token_bp', 1000),
      ]);
    });

    test('nothing else has any, and what CN adds keeps its own', () {
      for (var theme = 1; theme <= 6; theme++) {
        for (final section in _theme(theme).sections) {
          final hasRewards = {'monthly', 'challenges'}.contains(section.id);
          for (final entry in section.entries) {
            expect(entry.rewards.isNotEmpty, hasRewards, reason: entry.id);
          }
        }
      }
      expect(
        _section(6, 'monthly', of: rogueAheadFixture).entries.last.rewards,
        hasLength(6),
      );
    });

    test('a table without them, or with an odd row, gives none', () {
      final table = rogueFixtureTable();
      final detail = (table['details']! as Map)['rogue_1'] as Map
        ..remove('detailConst');
      ((detail['monthSquad'] as Map).values.single as Map).remove('items');
      ((detail['challenges'] as Map).values.single as Map)['rewards'] = [
        {'id': '', 'count': 1, 'type': 'MATERIAL'},
        {'id': '4001', 'count': 0, 'type': 'GOLD'},
        null,
      ];
      final mechanics =
          rogueMechanicsPack.normalize(rogueFixtureInput(table))['rogue_1']!;
      for (final id in ['monthly', 'challenges']) {
        expect(mechanics.section(id)!.entries.single.rewards, isEmpty);
      }
    });
  });
}
