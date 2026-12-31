import 'package:arknight_nexus/domain/region_reference.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/shared/preview_content.dart';
import 'package:arknight_nexus/services/enemy_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/enemies/enemy_test_support.dart';

final Matcher isSortedDescending = predicate<Iterable<int>>(
  (values) {
    final list = values.toList();
    return [
      for (var i = 1; i < list.length; i++) list[i - 1] >= list[i],
    ].every((sorted) => sorted);
  },
  'sorted, highest first',
);

void main() {
  final fixture = EnemyFixture.load();
  final codex = fixture.codex;

  EnemyFilters facet(EnemyFacet facet, Set<String> values) =>
      const EnemyFilters().withFacet(facet, values);

  group('the archive', () {
    test('lists its enemies in its own order', () {
      expect(enemyIds(codex.entries), [
        'enemy_1007_slime',
        'enemy_1000_gopro',
        'enemy_1002_nsabr',
        'enemy_1011_wizard_2',
        'enemy_1041_lazerd',
        'enemy_1107_uoffcr',
        'enemy_1113_empace',
        'enemy_3001_upeopl',
        'enemy_3002_ftrtal',
        'enemy_1164_bmbmot_3',
        'enemy_1195_sfyin',
        'enemy_1196_msfyin',
        'enemy_1238_ltmob',
        'enemy_1276_telex',
        'enemy_1289_dubmb',
        'enemy_1318_wdsmgc',
        'enemy_1351_yhhshp',
        'enemy_1434_dsshel',
        'enemy_2129_dylong',
        'enemy_1506_patrt',
        'enemy_1522_captan',
        'enemy_1587_ubbplwq',
        'enemy_9018_actrpa',
      ]);
    });

    test('leaves out hidden enemies and those without a place, but knows them',
        () {
      final listed = enemyIds(codex.entries);
      for (final id in [
        'enemy_10082_mpweak',
        'enemy_7502_rslm',
        'enemy_1324_wdsdw',
      ]) {
        expect(listed, isNot(contains(id)));
        expect(codex[id], isNotNull);
      }
      expect(codex['enemy_0000_nobody'], isNull);
    });

    test('links only to enemies it lists', () {
      expect(
        enemyIds(codex.linked(fixture.enemy('enemy_1107_uoffcr'))),
        ['enemy_3001_upeopl', 'enemy_3002_ftrtal'],
      );
      // Its one link is to an enemy without a place in the archive.
      expect(codex.linked(fixture.enemy('enemy_1318_wdsmgc')), isEmpty);
      expect(codex.linked(fixture.enemy('enemy_1007_slime')), isEmpty);
    });

    test('names races, falling back to the id', () {
      expect(codex.raceName('sarkaz'), '살카즈');
      expect(codex.raceName('newrace'), 'newrace');
    });
  });

  group('search', () {
    List<String> find(String query) =>
        enemyIds(codex.search(EnemyFilters(query: query)));

    test('reads names, codes and ability text', () {
      expect(find('패트리'), ['enemy_1506_patrt']);
      expect(find('du29'), ['enemy_1289_dubmb']);
      // The term markup inside the word (`손상</>을`) is not in the way.
      expect(find('손상을'), contains('enemy_1164_bmbmot_3'));
      // The boss names the boat in an ability of its own.
      expect(
        find('폭발선 손상을'),
        ['enemy_1164_bmbmot_3', 'enemy_1522_captan'],
      );
      expect(find('사망 손상을 침식'), ['enemy_1164_bmbmot_3']);
      // A name in angle brackets is text: the watcher's ability and the
      // civilian's own name.
      expect(
        find('우르수스 평민'),
        ['enemy_1107_uoffcr', 'enemy_3001_upeopl'],
      );
    });

    test('wants every word, in any order and case', () {
      expect(find('리더 캐스터'), ['enemy_1011_wizard_2']);
      expect(find('  U1  감시관 '), ['enemy_1107_uoffcr']);
      expect(find('캐스터 패트리'), isEmpty);
      expect(find(''), hasLength(23));
    });

    test('a facet takes any of its values', () {
      expect(
        enemyIds(
          codex.search(facet(EnemyFacet.race, {'infection', 'drone'})),
        ),
        ['enemy_1007_slime', 'enemy_1000_gopro', 'enemy_1041_lazerd'],
      );
      expect(
        enemyIds(
          codex.search(facet(EnemyFacet.immunity, {'feared', 'palsy'})),
        ),
        ['enemy_3002_ftrtal', 'enemy_2129_dylong', 'enemy_1587_ubbplwq'],
      );
      // An enemy with two damage types answers to either.
      expect(
        enemyIds(codex.search(facet(EnemyFacet.damage, {'HEAL'}))),
        ['enemy_1351_yhhshp'],
      );
      expect(
        enemyIds(codex.search(facet(EnemyFacet.damage, {'MAGIC'}))),
        containsAll(['enemy_1238_ltmob', 'enemy_1351_yhhshp']),
      );
      expect(
        enemyIds(codex.search(facet(EnemyFacet.attack, {'ALL'}))),
        ['enemy_1113_empace', 'enemy_1522_captan'],
      );
      expect(
        enemyIds(codex.search(facet(EnemyFacet.motion, {'FLY'}))),
        ['enemy_1041_lazerd'],
      );
    });

    test('facets, the switch and the text all have to hold', () {
      final bosses = facet(EnemyFacet.rank, {'BOSS'});
      expect(enemyIds(codex.search(bosses)), [
        'enemy_3002_ftrtal',
        'enemy_1276_telex',
        'enemy_1506_patrt',
        'enemy_1522_captan',
        'enemy_1587_ubbplwq',
      ]);
      expect(
        enemyIds(
          codex.search(bosses.withFacet(EnemyFacet.race, {'sarkaz'})),
        ),
        ['enemy_1276_telex', 'enemy_1506_patrt'],
      );
      expect(
        enemyIds(codex.search(bosses.withReinforcedOnly(true))),
        ['enemy_1506_patrt', 'enemy_1522_captan', 'enemy_1587_ubbplwq'],
      );
      expect(
        enemyIds(
          codex.search(bosses.withReinforcedOnly(true).withQuery('살라스')),
        ),
        ['enemy_1522_captan'],
      );
    });

    test('the switch keeps enemies with a level above the base one', () {
      expect(
        enemyIds(
          codex.search(const EnemyFilters().withReinforcedOnly(true)),
        ),
        [
          'enemy_1007_slime',
          'enemy_1000_gopro',
          'enemy_1002_nsabr',
          'enemy_1011_wizard_2',
          'enemy_1164_bmbmot_3',
          'enemy_1506_patrt',
          'enemy_1522_captan',
          'enemy_1587_ubbplwq',
        ],
      );
    });
  });

  group('order', () {
    test('codes read naturally', () {
      expect(compareEnemyCodes('B2', 'B10'), isNegative);
      expect(compareEnemyCodes('U13', 'U2'), isPositive);
      expect(compareEnemyCodes('1', 'A4'), isNegative);
      expect(compareEnemyCodes('PT', 'PT'), 0);
      expect(compareEnemyCodes(null, 'A1'), isPositive);
      expect(compareEnemyCodes(null, null), 0);

      final codes = [
        for (final entry
            in codex.search(const EnemyFilters(), sort: EnemySort.code))
          entry.enemyIndex,
      ];
      expect(codes, [
        '1',
        'A4',
        'AN1',
        'AN3',
        'B1',
        'CPS',
        'D7',
        'DH15',
        'DU29',
        'FF15',
        'LE1',
        'O1',
        'PAV',
        'PT',
        'SHD3',
        'SM35',
        'SP13',
        'THE',
        'U1',
        'U13',
        'U16',
        'U17',
        'YH',
      ]);
    });

    test('names are ordered without the quotes and spaces they start with', () {
      expect(enemySortName(" '황제의 칼날', 추격자"), "황제의 칼날', 추격자");
      expect(enemySortName('“明定”'), '明定”');
      expect(enemySortName('「ミンディン」'), 'ミンディン」');
      expect(enemySortName('"The Singer"'), 'the singer"');
      expect(enemySortName('원석충'), '원석충');

      final names = [
        for (final entry
            in codex.search(const EnemyFilters(), sort: EnemySort.name))
          entry.name,
      ];
      expect(names.first, isNot(startsWith("'")));
      // Among the names around it, not before all of them.
      final quoted = names.indexOf("'총을 부수는 리드'");
      expect(names[quoted - 1].compareTo('총'), isNegative);
      expect(names[quoted + 1].compareTo('총'), isPositive);
    });

    test('by a stat, either way, equal values in archive order', () {
      final strongest = codex.search(
        const EnemyFilters(),
        sort: EnemySort.hp,
        descending: true,
      );
      expect(enemyIds(strongest.take(5)), [
        'enemy_9018_actrpa',
        'enemy_1587_ubbplwq',
        'enemy_1276_telex',
        'enemy_1506_patrt',
        'enemy_2129_dylong',
      ]);
      final weakest = codex.search(const EnemyFilters(), sort: EnemySort.hp);
      expect(enemyIds(weakest.take(3)), [
        'enemy_1196_msfyin',
        'enemy_1351_yhhshp',
        'enemy_1007_slime',
      ]);

      // DEF 500 three times: the archive's order both ways.
      List<String> tied(bool descending) => [
            for (final entry in codex.search(
              const EnemyFilters(),
              sort: EnemySort.def,
              descending: descending,
            ))
              if (entry.levels[0]!.def == 500) entry.enemyId,
          ];
      const inArchiveOrder = [
        'enemy_1434_dsshel',
        'enemy_2129_dylong',
        'enemy_1506_patrt',
      ];
      expect(tied(true), inArchiveOrder);
      expect(tied(false), inArchiveOrder);
    });

    test('the archive order can be turned around', () {
      final newest = codex.search(const EnemyFilters(), descending: true);
      expect(newest.first.enemyId, 'enemy_9018_actrpa');
      expect(newest.last.enemyId, 'enemy_1007_slime');
    });

    test('stat orders start with the highest value', () {
      expect(EnemySort.archive.startsDescending, isFalse);
      expect(EnemySort.code.startsDescending, isFalse);
      expect(EnemySort.hp.startsDescending, isTrue);
      expect(EnemySort.weight.startsDescending, isTrue);
    });
  });

  group('facet chips', () {
    test('offer the values the archive has, races in the game order', () {
      expect(codex.options(EnemyFacet.rank), ['NORMAL', 'ELITE', 'BOSS']);
      expect(
        codex.options(EnemyFacet.race),
        [
          'infection',
          'drone',
          'sarkaz',
          'seamonster',
          'animated',
          'machine',
          'origen',
        ],
      );
      expect(
        codex.options(EnemyFacet.attack),
        ['MELEE', 'RANGED', 'ALL', 'NONE'],
      );
      expect(codex.options(EnemyFacet.motion), ['WALK', 'FLY']);
      expect(
        codex.options(EnemyFacet.damage),
        ['PHYSIC', 'MAGIC', 'HEAL', 'NO_DAMAGE'],
      );
      // Nobody in the fixture is immune to disarming.
      expect(
        codex.options(EnemyFacet.immunity),
        [
          'stun',
          'silence',
          'sleep',
          'frozen',
          'levitate',
          'feared',
          'palsy',
          'attract',
        ],
      );
    });

    test('count what a value would give, whatever the facet has chosen', () {
      final bosses = facet(EnemyFacet.rank, {'BOSS'});
      expect(
        codex.counts(bosses, EnemyFacet.rank),
        {'NORMAL': 14, 'ELITE': 4, 'BOSS': 5},
      );
      expect(codex.counts(bosses, EnemyFacet.race), {'sarkaz': 2});
      expect(
        codex.counts(bosses.withQuery('패트리'), EnemyFacet.rank),
        {'BOSS': 1},
      );
    });

    test('filters know what is set', () {
      const none = EnemyFilters();
      expect(none.isEmpty, isTrue);
      expect(none.activeCount, 0);
      final some = none
          .withFacet(EnemyFacet.rank, {'BOSS', 'ELITE'})
          .withFacet(EnemyFacet.race, {'sarkaz'})
          .withReinforcedOnly(true)
          .withQuery('x');
      expect(some.activeCount, 3);
      expect(some.isEmpty, isFalse);
      expect(some.withFacet(EnemyFacet.race, const {}).activeCount, 2);
      expect(some.cleared(), const EnemyFilters(query: 'x'));
      expect(
        none.withFacet(EnemyFacet.rank, {'ELITE', 'BOSS'}),
        none.withFacet(EnemyFacet.rank, {'BOSS', 'ELITE'}),
      );
      expect(none.withQuery('x').isEmpty, isFalse);
    });
  });

  group('the enemies of the regions ahead', () {
    final data = previewEntries(
      loadEnemiesAhead(),
      (content) => content.enemies,
    );
    final ahead = EnemyAhead.build(codex, data);

    test('are those their archives list, one region after the other', () {
      expect(enemyIds(ahead.entries), [
        // EN, by the places in its archive.
        'enemy_2142_shsggd',
        'enemy_2138_shdbjg',
        'enemy_2153_shcan',
        // CN, though its first places are lower.
        'enemy_10231_agpack',
        'enemy_10184_pppsbr',
        'enemy_10218_klxl',
        'enemy_10263_dsjblk',
        'enemy_1602_blksnk',
      ]);
      expect(ahead.sourceOf('enemy_2153_shcan'), 'en');
      expect(ahead.sourceOf('enemy_1602_blksnk'), 'cn');
      expect(ahead.sourceOf('enemy_1007_slime'), isNull);
    });

    test('know the others by their id', () {
      for (final id in [
        'enemy_2156_shsmok',
        'enemy_19001_akshep',
        'enemy_2157_shadvr_1',
      ]) {
        expect(ahead[id]?.enemyId, id);
        expect(ahead.sourceOf(id), isNotNull);
      }
      expect(ahead['enemy_1007_slime'], isNull);
    });

    test('leave out what the region has by now', () {
      final released = EnemyCodex.build(
        [...fixture.enemies, ahead['enemy_1602_blksnk']!],
        fixture.reference,
      );
      final rest = EnemyAhead.build(released, data);
      expect(rest['enemy_1602_blksnk'], isNull);
      expect(rest.sourceOf('enemy_1602_blksnk'), isNull);
      expect(rest.entries, hasLength(ahead.entries.length - 1));
    });

    test('are searched and ordered like the archive', () {
      expect(
        enemyIds(ahead.search(const EnemyFilters(query: 'sd1'))),
        ['enemy_10184_pppsbr'],
      );
      expect(
        enemyIds(ahead.search(const EnemyFilters(), descending: true)),
        enemyIds(ahead.entries.reversed),
      );
      expect(
        ahead
            .search(const EnemyFilters(), sort: EnemySort.hp, descending: true)
            .map((enemy) => enemyBaseStats(enemy).maxHp),
        isSortedDescending,
      );
      final bosses = facet(EnemyFacet.rank, {'BOSS'});
      expect(
        ahead.search(bosses),
        hasLength(ahead.counts(bosses, EnemyFacet.rank)['BOSS']!),
      );
    });

    test('never enter the archive, its counts or its shares', () {
      const only = EnemyFilters(aheadOnly: true);
      expect(codex.search(only), isEmpty);
      expect(codex.counts(only, EnemyFacet.rank), isEmpty);
      expect(ahead.search(only), hasLength(ahead.entries.length));
      expect(only.activeCount, 1);
      expect(only.isEmpty, isFalse);
      expect(only.cleared(), const EnemyFilters());
      expect(
        only.withQuery('x').withReinforcedOnly(true).withFacet(
          EnemyFacet.rank,
          {'BOSS'},
        ).aheadOnly,
        isTrue,
      );
      expect(only, isNot(const EnemyFilters()));
    });

    test('link to each other and to the enemies of the region', () {
      final snake = ahead['enemy_1602_blksnk']!;
      expect(enemyIds(ahead.linked(snake, codex)), ['enemy_10263_dsjblk']);
      final both = EnemyEntry(
        enemyId: 'enemy_x',
        name: '',
        levelType: 'NORMAL',
        linkEnemies: const [
          'enemy_1007_slime',
          'enemy_10263_dsjblk',
          // Neither of these is in an archive.
          'enemy_10082_mpweak',
          'enemy_2157_shadvr_1',
        ],
      );
      expect(
        enemyIds(ahead.linked(both, codex)),
        ['enemy_1007_slime', 'enemy_10263_dsjblk'],
      );
    });
  });

  group('standing of a stat', () {
    test('is the share of the archive it beats', () {
      // 23 enemies; only the seal (2) and the buddy (500) have less HP.
      expect(codex.shareBeaten(EnemyStat.hp, 550), closeTo(2 / 23, 1e-9));
      expect(codex.shareBeaten(EnemyStat.hp, 50000), closeTo(20 / 23, 1e-9));
      expect(codex.shareBeaten(EnemyStat.hp, 1), 0);
      // RES 0 beats nobody however many share it.
      expect(codex.shareBeaten(EnemyStat.res, 0), 0);
    });

    test('a shorter attack interval beats a longer one', () {
      // 22 enemies attack; 20 of them are slower than one attack a second.
      expect(
        codex.shareBeaten(EnemyStat.attackInterval, 1.0),
        closeTo(20 / 22, 1e-9),
      );
      expect(codex.shareBeaten(EnemyStat.attackInterval, 5.0), 0);
    });

    test('an enemy that never attacks has no interval', () {
      final civilian = fixture.enemy('enemy_3001_upeopl').levels[0]!;
      expect(civilian.baseAttackTime, 0);
      expect(enemyAttackInterval(civilian), isNull);
      expect(EnemyStat.attackInterval.of(civilian), isNull);

      final slug = fixture.enemy('enemy_1007_slime').levels[0]!;
      expect(enemyAttackInterval(slug), closeTo(1.7, 1e-9));
    });

    test('gets the letter of the bracket that holds it', () {
      expect(codex.grade(EnemyStat.hp, 550), 'E');
      expect(codex.grade(EnemyStat.hp, 45000), 'A+');
      // A bracket holds its lower bound.
      expect(codex.grade(EnemyStat.hp, 5000), 'B');
      expect(codex.grade(EnemyStat.hp, 4999), 'C');
      expect(codex.grade(EnemyStat.hp, 500000), 'SS');
      expect(codex.grade(EnemyStat.atk, 1600), 'A+');
      expect(codex.grade(EnemyStat.def, 0), 'E');
      expect(codex.grade(EnemyStat.res, 0), 'E');
      expect(codex.grade(EnemyStat.res, 90), 'SS');
      expect(codex.grade(EnemyStat.moveSpeed, 1.9), 'S+');
      // The interval brackets run the other way: short is high.
      expect(codex.grade(EnemyStat.attackInterval, 1.0), 'A+');
      expect(codex.grade(EnemyStat.attackInterval, 0.5), 'S+');
      expect(codex.grade(EnemyStat.attackInterval, 7), 'E');
    });

    test('has no letter without the grade table', () {
      final bare = EnemyCodex.build(fixture.enemies, const RegionReference());
      expect(bare.grade(EnemyStat.hp, 550), isNull);
      expect(bare.options(EnemyFacet.race), isNotEmpty);
    });
  });

  group('damage floor', () {
    test('the ATK up to which a physical hit deals the minimum', () {
      expect(minimumDamageAtk(1000), 1052);
      expect(minimumDamageAtk(95), 100);
      expect(minimumDamageAtk(3000), 3157);
      expect(minimumDamageAtk(0), isNull);
    });

    test('the share of Arts damage RES lets through', () {
      expect(artsDamageShare(0), 1);
      expect(artsDamageShare(50), 0.5);
      expect(artsDamageShare(90), closeTo(0.1, 1e-9));
      expect(artsDamageShare(100), 0.05);
    });
  });

  group('range', () {
    test('reaches the tiles whose centre is inside the radius', () {
      expect(enemyRangeTiles(0), isEmpty);
      expect(enemyRangeTiles(-1), isEmpty);
      expect(enemyRangeTiles(0.5), [(0, 0)]);
      expect(enemyRangeTiles(1), hasLength(5));
      // The diagonal neighbours are 1.41 away.
      expect(enemyRangeTiles(1.4), hasLength(5));
      expect(enemyRangeTiles(1.5), hasLength(9));
      expect(enemyRangeTiles(2), hasLength(13));
      expect(enemyRangeTiles(2.5), hasLength(21));
      expect(enemyRangeTiles(2), contains((0, -2)));
      expect(enemyRangeTiles(2), isNot(contains((2, 1))));
    });
  });

  group('levels and text', () {
    test('levels come lowest first', () {
      expect(enemyLevels(fixture.enemy('enemy_1011_wizard_2')), [0, 1, 2]);
      expect(enemyLevels(fixture.enemy('enemy_1041_lazerd')), [0]);
      expect(
        enemyBaseStats(fixture.enemy('enemy_1011_wizard_2')).maxHp,
        2400,
      );
    });

    test('ability lines keep their styles; plain lines stand in', () {
      final lines = enemyAbilityLines(fixture.enemy('enemy_1506_patrt'));
      expect(lines, hasLength(9));
      expect(
        [
          for (final line in lines)
            if (line.format == 'TITLE') line.text,
        ],
        ['행군 모드', '섬멸 모드'],
      );
      expect(
        enemyAbilityLines(fixture.enemy('enemy_1164_bmbmot_3')).single.format,
        'SILENCE',
      );

      const old = EnemyEntry(
        enemyId: 'enemy_old',
        name: 'Old',
        levelType: 'NORMAL',
        abilities: ['First', 'Second'],
      );
      expect(
        [for (final line in enemyAbilityLines(old)) (line.text, line.format)],
        [('First', 'NORMAL'), ('Second', 'NORMAL')],
      );
      expect(enemyBaseStats(old).applyWay, 'NONE');
    });

    test('plain text drops the marks and keeps bracketed names', () {
      expect(
        plainEnemyText(r'물리 대미지와 <$ba.dt.erosion>침식 손상</>을 입힘'),
        '물리 대미지와 침식 손상을 입힘',
      );
      expect(plainEnemyText('<@eb.key>증식 갑각</> 생성'), '증식 갑각 생성');
      expect(plainEnemyText('<우르수스 평민> 공격'), '<우르수스 평민> 공격');
    });
  });

  group('raw values', () {
    test('group by the part of the key before the first dot', () {
      final talents = fixture.enemy('enemy_1506_patrt').levels[0]!.talents;
      final groups = groupEnemyValues(talents);
      expect(
        [for (final group in groups) (group.name, group.values.length)],
        [
          ('strength', 2),
          ('shield', 3),
          ('taunt', 1),
          ('reborn', 2),
          ('immo_trigger[rage]', 5),
        ],
      );
      expect(
        [for (final value in groups[3].values) value.key],
        ['duration', 'patrt_t_state_2[reborn_invincible].duration'],
      );
    });

    test('keys without a dot share the unnamed group', () {
      final groups = groupEnemyValues(const [
        EnemyValue(key: 'delay', value: 1),
        EnemyValue(key: 'Boom.atk_scale', value: 2),
        EnemyValue(key: 'range_id', text: 'x-5'),
      ]);
      expect(
        [for (final group in groups) (group.name, group.values.length)],
        [('', 2), ('Boom', 1)],
      );
    });

    test('a level is completed with what only the base level lists', () {
      // Patriot's reinforced row names one of his three skills.
      final patriot = fixture.enemy('enemy_1506_patrt');
      final level = EnemyLevelParameters.of(
        patriot.levels[1]!,
        patriot.levels[0],
      );
      expect(
        [for (final skill in level.skills) skill.key],
        ['Immo[Rage]', 'throwspear[Rage]', 'immo_trigger[reborning]'],
      );
      expect(level.skills.first.values.single.value, 0.05);
      expect(level.skillOrigins, [
        EnemyValueOrigin.same,
        EnemyValueOrigin.inherited,
        EnemyValueOrigin.inherited,
      ]);
      expect(level.skillValueOrigins.first, [EnemyValueOrigin.changed]);
      expect(level.skillValueOrigins[1], isNotEmpty);
      expect(
        level.skillValueOrigins[1],
        everyElement(EnemyValueOrigin.inherited),
      );
      // His talent values are the base level's.
      expect(level.talents.length, patriot.levels[0]!.talents.length);
      expect(level.talentOrigins, hasLength(level.talents.length));
      expect(level.talentOrigins, everyElement(EnemyValueOrigin.same));
      expect(level.hasInherited, isTrue);
      expect(level.hasChanged, isTrue);

      // Pancho's reinforced row lists the one talent value it moves.
      final pancho = fixture.enemy('enemy_1522_captan');
      final reinforced = EnemyLevelParameters.of(
        pancho.levels[1]!,
        pancho.levels[0],
      );
      expect(
        [for (final value in reinforced.talents) value.key],
        [for (final value in pancho.levels[0]!.talents) value.key],
      );
      expect(
        reinforced.talents
            .firstWhere((value) => value.key == 'Reborn.location')
            .text,
        '(2,6)',
      );
      final origins = {
        for (final (index, value) in reinforced.talents.indexed)
          value.key: reinforced.talentOrigins[index],
      };
      expect(origins['Reborn.location'], EnemyValueOrigin.changed);
      expect(origins['Reborn.duration'], EnemyValueOrigin.inherited);
      final whirlwind =
          reinforced.skills.indexWhere((skill) => skill.key == 'Whirlwind');
      expect(reinforced.skillOrigins[whirlwind], EnemyValueOrigin.same);
    });

    EnemyStats stats(List<EnemySkill> skills, List<EnemyValue> talents) =>
        EnemyStats(
          maxHp: 1,
          atk: 1,
          def: 0,
          magicResistance: 0,
          moveSpeed: 1,
          attackSpeed: 100,
          baseAttackTime: 1,
          blockCnt: 1,
          massLevel: 0,
          rangeRadius: 0,
          lifePointReduce: 1,
          hpRecoveryPerSec: 0,
          applyWay: 'MELEE',
          motion: 'WALK',
          skills: skills,
          talents: talents,
        );

    test('a key the row repeats is paired by its place among the repeats', () {
      // KR enemy_1568_dirctr: the reinforced row lists the aura twice.
      final director = EnemyLevelParameters.of(
        stats(const [], const [
          EnemyValue(key: 'aura3.mult', value: 0.5),
          EnemyValue(key: 'aura3.mult', value: 0.2),
        ]),
        stats(const [], const [EnemyValue(key: 'aura3.mult', value: 0.2)]),
      );
      expect([for (final value in director.talents) value.value], [0.5, 0.2]);
      expect(director.talentOrigins, [
        EnemyValueOrigin.changed,
        EnemyValueOrigin.changed,
      ]);

      // KR enemy_1550_dhnzzh: the base row lists the mark twice, the
      // reinforced one once.
      const mark = 'PassiveM2.dhnzzh_passive_mark[host].value';
      final base = stats(const [], const [
        EnemyValue(key: mark, value: 40),
        EnemyValue(key: mark, value: 50),
      ]);
      final sui = EnemyLevelParameters.of(
        stats(const [], const [EnemyValue(key: mark, value: 40)]),
        base,
      );
      expect([for (final value in sui.talents) value.value], [40, 50]);
      expect(sui.talentOrigins, [
        EnemyValueOrigin.same,
        EnemyValueOrigin.inherited,
      ]);
      // The grouped values still find their origins by position.
      expect(groupEnemyValues(sui.talents).single.indexes, [0, 1]);

      // Skills repeat too (KR enemy_1574_xdagt).
      final skills = EnemyLevelParameters.of(
        stats(
          const [
            EnemySkill(key: 'triggerAoe', cooldown: 5, initCooldown: 0),
            EnemySkill(key: 'triggerAoe', cooldown: 9, initCooldown: 0),
          ],
          const [],
        ),
        stats(
          const [
            EnemySkill(key: 'triggerAoe', cooldown: 5, initCooldown: 0),
            EnemySkill(key: 'triggerAoe', cooldown: 7, initCooldown: 0),
          ],
          const [],
        ),
      );
      expect([for (final skill in skills.skills) skill.cooldown], [5, 9]);
      expect(skills.skillOrigins, [
        EnemyValueOrigin.same,
        EnemyValueOrigin.changed,
      ]);
    });

    test('a level adds what the base level lacks and marks new timings', () {
      final base = stats(
        const [EnemySkill(key: 'dash', cooldown: 10, initCooldown: 5)],
        const [EnemyValue(key: 'a', value: 1)],
      );
      final level = EnemyLevelParameters.of(
        stats(
          const [
            EnemySkill(key: 'slam', cooldown: 8, initCooldown: 8),
            EnemySkill(key: 'dash', cooldown: 6, initCooldown: 5),
          ],
          const [
            EnemyValue(key: 'b', value: 2),
            EnemyValue(key: 'a', value: 1),
          ],
        ),
        base,
      );
      expect([for (final skill in level.skills) skill.key], ['dash', 'slam']);
      expect(level.skills.first.cooldown, 6);
      expect(level.skillOrigins, [
        EnemyValueOrigin.changed,
        EnemyValueOrigin.changed,
      ]);
      expect([for (final value in level.talents) value.key], ['a', 'b']);
      expect(level.talentOrigins, [
        EnemyValueOrigin.same,
        EnemyValueOrigin.changed,
      ]);
      expect(level.hasInherited, isFalse);

      // The base level itself, or a stage's enemy: nothing to compare.
      final alone = EnemyLevelParameters.of(base);
      expect(alone.skills, same(base.skills));
      expect(alone.talentOrigins, [EnemyValueOrigin.same]);
      expect(alone.skillOrigins, [EnemyValueOrigin.same]);
      expect(alone.hasChanged, isFalse);
      expect(alone.hasInherited, isFalse);
    });

    test('show the text, the number, or both', () {
      expect(
        formatEnemyValue(const EnemyValue(key: 'k', value: 0, text: 'x-5')),
        'x-5',
      );
      expect(
        formatEnemyValue(const EnemyValue(key: 'k', value: 2, text: 'a')),
        '2 (a)',
      );
      expect(formatEnemyValue(const EnemyValue(key: 'k', value: 200)), '200');
      expect(
        formatEnemyValue(const EnemyValue(key: 'k', value: 0.0521)),
        '0.0521',
      );
      expect(formatEnemyValue(const EnemyValue(key: 'k', value: -0.4)), '-0.4');
      expect(formatEnemyValue(const EnemyValue(key: 'k')), '');
    });
  });
}
