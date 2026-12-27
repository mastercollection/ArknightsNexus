import 'dart:convert';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/gacha.dart';
import 'package:arknight_nexus/raw_models/events_activity_table.dart';
import 'package:arknight_nexus/services/normalizers/packs/events_delay.dart';
import 'package:arknight_nexus/services/normalizers/packs/gacha_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/gacha/gacha_fixture.dart';

void main() {
  late GachaData data;

  setUpAll(() => data = gachaFixtureData());

  GachaPool pool(String id) => data.pool(id)!;

  /// The fixture with one table changed.
  Map<String, Map<String, Object?>> changed(
    String region,
    String table,
    Map<String, Object?> Function(Map<String, Object?> json) change,
  ) {
    final tables = gachaFixtureTables(region);
    return {
      ...tables,
      table: change({...tables[table]!}),
    };
  }

  group('the gacha spec', () {
    test('reads CN alone for the banners a region has not had', () {
      expect(gachaPack.id, 'gacha');
      expect(gachaPack.enabled, isTrue);
      expect(gachaPack.sourceRegions(RegionCode.cn), isEmpty);
      for (final region in RegionCode.values) {
        if (region != RegionCode.cn) {
          expect(gachaPack.sourceRegions(region), [RegionCode.cn]);
        }
      }
    });

    test('gives one unsharded pack that survives its own encoding', () {
      final shards = gachaPack.normalize(gachaFixtureInput());
      expect(shards.keys, ['']);

      final json = jsonEncode(gachaPack.encode(shards['']!));
      final decoded =
          gachaPack.decode(jsonDecode(json) as Map<String, Object?>);
      expect(jsonEncode(gachaPack.encode(decoded)), json);
    });

    test('fails on a missing table and on one without banners', () {
      for (final table in gachaPack.tables) {
        expect(
          () => gachaPack.normalize(
            gachaFixtureInput(tables: gachaFixtureTables('kr')..remove(table)),
          ),
          throwsA(isA<ParseFailure>()),
          reason: table,
        );
      }
      expect(
        () => gachaPack.normalize(
          gachaFixtureInput(
            tables: changed(
              'kr',
              'gacha_table.json',
              (json) => json..remove('gachaPoolClient'),
            ),
          ),
        ),
        throwsA(isA<ParseFailure>()),
      );
    });

    test('keeps the other banners when one has odd fields', () {
      final odd = gachaPack.normalize(
        gachaFixtureInput(
          tables: changed('kr', 'gacha_table.json', (json) {
            json['gachaPoolClient'] = [
              ...json['gachaPoolClient']! as List,
              {
                'gachaPoolId': 'ODD_1',
                'gachaRuleType': 42,
                'openTime': '1500000000',
                'dynMeta': [],
                'limitParam': 'x',
                'linkageParam': {'loopTarget6Count': null},
              },
              'no pool',
            ];
            return json;
          }),
        ),
      )['']!;

      final entry = odd.pool('ODD_1')!;
      expect(entry.kind, GachaBannerKind.other);
      expect(entry.ruleType, '42');
      expect(entry.openTime, 1500000000);
      expect(entry.featured6, isEmpty);
      expect(entry.guarantee, isNull);
      expect(odd.pool('LIMITED_KR_42_0_1')!.guarantee!.pulls, 300);
    });
  });

  group('banners', () {
    test('are listed newest first, the missing ones after the own ones', () {
      final own = [
        for (final entry in data.pools)
          if (!entry.isUnreleased) entry.openTime,
      ];
      expect(own, [...own]..sort((a, b) => b.compareTo(a)));
      expect(data.pools.first.id, 'DOUBLE_KR_43_0_4');
      expect(
        data.pools.skip(own.length).every((entry) => entry.isUnreleased),
        isTrue,
      );
    });

    test('have a kind for every rule type, the number 11 included', () {
      expect(
        {
          for (final id in [
            'DOUBLE_KR_43_0_4',
            'SINGLE_KR_43_0_1',
            'LIMITED_KR_42_0_1',
            'LINKAGE_KR_42_0_7',
            'CLASSIC_KR_34_0_6',
            'CLASSIC_DOUBLE_KR_43_0_1',
            'FESCLASSIC_KR_42_0_1',
            'SPECIAL_KR_42_0_3',
            'RETURN_KR_41_0_1',
            'ATTAIN_KR_40_0_2',
            'CLASSIC_ATTAIN_KR_40_0_1',
            'NORM_79_0_3',
          ])
            id: pool(id).kind,
        },
        {
          'DOUBLE_KR_43_0_4': GachaBannerKind.standard,
          'SINGLE_KR_43_0_1': GachaBannerKind.standard,
          'LIMITED_KR_42_0_1': GachaBannerKind.limited,
          'LINKAGE_KR_42_0_7': GachaBannerKind.collaboration,
          'CLASSIC_KR_34_0_6': GachaBannerKind.kernel,
          'CLASSIC_DOUBLE_KR_43_0_1': GachaBannerKind.kernel,
          'FESCLASSIC_KR_42_0_1': GachaBannerKind.kernelLocating,
          'SPECIAL_KR_42_0_3': GachaBannerKind.orienteering,
          'RETURN_KR_41_0_1': GachaBannerKind.returning,
          'ATTAIN_KR_40_0_2': GachaBannerKind.celebration,
          'CLASSIC_ATTAIN_KR_40_0_1': GachaBannerKind.kernelCelebration,
          'NORM_79_0_3': GachaBannerKind.other,
        },
      );
      // An unknown type keeps its string and has no rate-ups.
      expect(pool('NORM_79_0_3').ruleType, 'GACHAWITHSPECIFIED6');
      expect(pool('NORM_79_0_3').featured6, isEmpty);
    });

    test('carry the rate-ups and choices the table names', () {
      final kernel = pool('CLASSIC_DOUBLE_KR_43_0_1');
      expect(kernel.featured6, ['char_188_helage', 'char_311_mudrok']);
      expect(
        kernel.featured5,
        ['char_218_cuttle', 'char_195_glassb', 'char_128_plosis'],
      );
      expect(kernel.inferred, isEmpty);
      expect(kernel.selectionName, '커널 셀렉션');

      final special = pool('SPECIAL_KR_42_0_3');
      expect(special.featured6, isEmpty);
      expect(special.choices6, contains('char_4133_logos'));
      expect(special.choices5, hasLength(6));
      expect((special.share6, special.share5), (1.0, 0.6));
      expect(pool('RETURN_KR_41_0_1').share5, 0.6);

      final locating = pool('FESCLASSIC_KR_42_0_1');
      expect(locating.choices6, isNotEmpty);
      expect(locating.share6, isNull);

      expect(pool('ATTAIN_KR_40_0_2').only6, contains('char_377_gdglow'));
    });

    test('say what they make certain', () {
      final free = pool('LIMITED_KR_42_0_1').guarantee!;
      expect(
        (free.pulls, free.operatorId, free.repeats),
        (300, 'char_1052_kalts2', false),
      );
      // `freeCount` 0: no such rule.
      expect(pool('LIMITED_KR_4_3_1').guarantee, isNull);

      final first = pool('LINKAGE_KR_9_2_1').guarantee!;
      expect(
        (first.pulls, first.operatorId, first.repeats),
        (120, null, false),
      );
      final loop = pool('LINKAGE_KR_42_0_7').guarantee!;
      expect(
        (loop.pulls, loop.operatorId, loop.repeats),
        (120, 'char_1029_yato2', true),
      );
      expect(pool('DOUBLE_KR_43_0_4').guarantee, isNull);
    });

    test('infer who joined the game with them', () {
      // Aphrissa joined with it; Mechanist only got his module that day.
      final single = pool('SINGLE_KR_43_0_1');
      expect(single.featured6, ['char_4229_aphris']);
      expect(single.featured6, isNot(contains('char_4230_mcnist')));
      expect(single.inferred, single.featured6.toSet());

      // Narantuya, an older operator, got her module with Mantra's banner.
      final frequency = pool('SINGLE_KR_38_0_7');
      expect(frequency.featured6, ['char_4204_mantra']);
      expect(frequency.featured5, hasLength(1));

      // The limited one is named by the table, the others are inferred.
      final limited = pool('LIMITED_KR_42_0_1');
      expect(limited.featured6.first, 'char_1052_kalts2');
      expect(limited.featured6, hasLength(2));
      expect(limited.inferred, isNot(contains('char_1052_kalts2')));
      expect(limited.inferred, containsAll(limited.featured6.skip(1)));

      final collaboration = pool('LINKAGE_KR_38_0_1');
      expect(collaboration.featured6, ['char_4182_oblvns']);
      expect(
        collaboration.featured5,
        ['char_4184_dolris', 'char_4183_mortis'],
      );

      // A banner that is no one's first has nothing.
      expect(pool('SINGLE_KR_43_0_3').featured6, isEmpty);
      expect(pool('DOUBLE_KR_43_0_4').featured6, isEmpty);
    });
  });

  group('banners of the region ahead', () {
    List<GachaPool> ahead() => [
          for (final entry in data.pools)
            if (entry.isUnreleased) entry,
        ];

    test('are those that fall after the newest one here', () {
      final ids = {for (final entry in ahead()) entry.id};

      expect(
        ids,
        {
          'LIMITED_76_0_1',
          'LIMITED_79_0_1',
          'LINKAGE_77_0_1',
          'SINGLE_80_0_1',
          'DOUBLE_80_0_5',
          'NORM_79_0_3',
          'CLASSIC_DOUBLE_80_0_1',
          'ATTAIN_80_0_6',
        },
      );
      // Announced here already, and a kernel pair that came back.
      expect(ids, isNot(contains('SINGLE_75_0_1')));
      expect(ids, isNot(contains('CLASSIC_DOUBLE_71_0_1')));
    });

    test('leave out one that opened here sooner than the delay says', () {
      Map<String, Object?> raw(String id, String rule, int openTime) => {
            'gachaPoolId': id,
            'gachaPoolName': id,
            'gachaRuleType': rule,
            'openTime': openTime,
            'endTime': openTime + 14 * 86400,
          };
      final newest = data.pools
          .where((entry) => !entry.isUnreleased)
          .map((entry) => entry.openTime)
          .reduce((a, b) => a > b ? a : b);
      // The newest match says CN is 168 days ahead; the banner came here
      // after 160.
      final theirs = newest - 160 * 86400;
      final result = gachaPack.normalize(
        gachaFixtureInput(
          tables: changed('kr', 'gacha_table.json', (json) {
            json['gachaPoolClient'] = [
              ...json['gachaPoolClient']! as List,
              raw('OWN', 'NEW_RULE', newest + 1),
            ];
            return json;
          }),
          sourceTables: changed('cn', 'gacha_table.json', (json) {
            json['gachaPoolClient'] = [
              ...json['gachaPoolClient']! as List,
              raw('SAME', 'NEW_RULE', theirs),
              raw('NEXT', 'NEW_RULE', theirs + 14 * 86400),
            ];
            return json;
          }),
        ),
      )['']!;
      final ids = {
        for (final entry in result.pools)
          if (entry.isUnreleased) entry.id,
      };
      expect(ids, isNot(contains('SAME')));
      expect(ids, contains('NEXT'));
    });

    test('never include one whose limited operator had a banner here', () {
      final had = {
        for (final entry in data.pools)
          if (!entry.isUnreleased &&
              (entry.kind == GachaBannerKind.limited ||
                  entry.kind == GachaBannerKind.collaboration))
            ...entry.featured6,
      };
      for (final entry in ahead()) {
        expect(entry.featured6.where(had.contains), isEmpty, reason: entry.id);
      }
    });

    test('keep the CN dates and estimate ours by the median delay', () {
      final entry = pool('LIMITED_79_0_1');
      expect(entry.unreleasedSource, 'cn');
      expect(entry.name, '将雪投火');
      expect(entry.openTime, 1793487600);
      expect(entry.featured6, ['char_4247_oxi']);
      // The median of the twelve newest stage events both regions had.
      final days = (entry.estimatedOpenTime! - entry.openTime) / 86400;
      expect(days, closeTo(161.2, 0.1));
      expect(entry.isOpenAt(entry.openTime), isFalse);
    });

    test('are expected when an event of the same day is', () {
      Map<String, Object?> events(String region) =>
          gachaFixtureTables(region)['activity_table.json']!;
      final delay = usualEventDelay(
        RawEventsActivityTable.fromJson(events('kr')),
        RawEventsActivityTable.fromJson(events('cn')),
      );
      expect(delay, isNotNull);
      for (final entry in ahead()) {
        expect(entry.estimatedOpenTime, entry.openTime + delay!);
      }
    });

    test('have no estimate on fewer than three shared events', () {
      final few = gachaPack.normalize(
        gachaFixtureInput(
          sourceTables: changed('cn', 'activity_table.json', (json) {
            final events = (json['basicInfo']! as Map).cast<String, Object?>();
            return {
              'basicInfo': {
                for (final id in events.keys.take(2)) id: events[id],
              },
            };
          }),
        ),
      )['']!;

      final missing = [
        for (final entry in few.pools)
          if (entry.isUnreleased) entry,
      ];
      expect(missing, isNotEmpty);
      expect(
        missing.every((entry) => entry.estimatedOpenTime == null),
        isTrue,
      );
    });

    test('are none without a source, and for a source without a match', () {
      expect(
        gachaFixtureData(withSource: false).pools.any((p) => p.isUnreleased),
        isFalse,
      );
      final none = gachaPack.normalize(
        gachaFixtureInput(
          sourceTables: changed('cn', 'gacha_table.json', (json) {
            json['gachaPoolClient'] = [
              for (final entry in json['gachaPoolClient']! as List)
                if ((entry as Map)['limitParam'] == null &&
                    entry['linkageParam'] == null)
                  entry,
            ];
            return json;
          }),
        ),
      )['']!;
      expect(none.pools.any((p) => p.isUnreleased), isFalse);
    });
  });

  group('operators', () {
    test('only recruitment gives are the green names of its rules', () {
      expect(
        data.recruitOnlyIds,
        {
          'char_285_medic2',
          'char_286_cast3',
          'char_376_therex',
          'char_4000_jnight',
          'char_4093_frston',
          'char_4136_phonor',
          'char_4188_confes',
          'char_4227_gallus',
          'char_502_nblade',
          'char_500_noirc',
          'char_503_rang',
          'char_501_durin',
          'char_009_12fce',
          'char_211_adnach',
          'char_127_estell',
          'char_385_finlpp',
          'char_155_tiger',
          'char_163_hpsts',
        },
      );
    });

    test('are found when the rules spell a name or a line break otherwise', () {
      Set<String> of(String detail) => gachaPack
          .normalize(
            gachaFixtureInput(
              withSource: false,
              tables: changed(
                'kr',
                'gacha_table.json',
                (json) => json..['recruitDetail'] = detail,
              ),
            ),
          )['']!
          .recruitOnlyIds;

      // CN writes the break after the stars as a literal `\n`; EN prints
      // Justice Knight in quotation marks in one of its tables.
      expect(
        of(
          "<@rc.eml>Legend '인드라'</>\n\n"
          r'★\n<@rc.eml>Lancet-2</> / <@rc.eml>‘저스티스 나이트’</>'
          '\n-----\n★★★★★\n<@rc.eml>벌컨</> / 텍사스',
        ),
        {'char_285_medic2', 'char_4000_jnight', 'char_163_hpsts'},
      );
      expect(of(''), isEmpty);
    });

    test('of headhunting are neither limited nor recruit-only', () {
      final all = {for (final ids in data.headhunting.values) ...ids};

      expect(all, isNotEmpty);
      expect(all.intersection(data.recruitOnlyIds), isEmpty);
      expect(all.intersection(data.limitedIds), isEmpty);
      // Indra, Vulcan and Adnachiel have the same obtain text as the rest.
      expect(all, isNot(contains('char_155_tiger')));
      expect(all, isNot(contains('char_163_hpsts')));
      expect(all, isNot(contains('char_211_adnach')));
      // Event and story operators have another one.
      expect(all, isNot(contains('char_002_amiya')));
      expect(all, isNot(contains('char_4226_veen')));
      // `인재 채용, 인턴 임무`
      expect(all, contains('char_102_texas'));
      expect(data.headhunting.keys, [6, 5, 4, 3]);
    });

    test('are split by kernel at five and six stars only', () {
      final kernel = data.poolOf(6, kernel: true);
      final standard = data.poolOf(6, kernel: false);

      expect(kernel, contains('char_103_angel'));
      expect(standard, contains('char_4133_logos'));
      expect(standard, isNot(contains('char_103_angel')));
      expect(
        kernel.length + standard.length,
        data.headhunting[6]!.length,
      );
      expect(data.poolOf(5, kernel: true), contains('char_102_texas'));
      expect(data.poolOf(5, kernel: false), isNot(contains('char_102_texas')));
      expect(data.poolOf(4, kernel: true), data.poolOf(4, kernel: false));
      expect(data.poolOf(3, kernel: true), contains('char_124_kroos'));
    });

    test('that are limited include the festivals and unreleased ones', () {
      expect(data.festivalIds, contains('char_1052_kalts2'));
      expect(data.festivalIds, contains('char_4247_oxi'));
      expect(data.collaborationIds, contains('char_1029_yato2'));
      expect(data.collaborationIds, contains('char_4217_makoto'));
      expect(data.limitedIds, containsAll(data.festivalIds));
    });

    test('of the region ahead are listed when they are regular ones', () {
      expect(data.aheadIds, contains('char_4152_morphs'));
      expect(data.aheadIds.intersection(data.limitedIds), isEmpty);
      expect(gachaFixtureData(withSource: false).aheadIds, isEmpty);
    });
  });

  test('free pulls and tickets name their banner', () {
    final free = data.freePulls
        .singleWhere((entry) => entry.poolId == 'LIMITED_KR_42_0_1');
    expect(
      (free.count, free.openTime, free.endTime),
      (1, 1791943200, 1793127599),
    );

    GachaTicket ticket(String itemId) =>
        data.tickets.singleWhere((entry) => entry.itemId == itemId);
    // The table gives this one no banner, only the day it ends.
    final limited = ticket('LIMITED_TKT_GACHA_10_7301');
    expect((limited.poolId, limited.pulls), ('LIMITED_KR_42_0_1', 10));
    final collaboration = ticket('LINKAGE_TKT_GACHA_10_7401');
    expect(
      (collaboration.poolId, collaboration.pulls),
      ('LINKAGE_KR_42_0_5', 10),
    );
    final single = ticket('SINGLE_75_0_1_GACHA');
    expect((single.poolId, single.pulls), ('SINGLE_KR_43_0_1', 1));
    expect(ticket('SINGLE_75_0_1_GACHA_10').pulls, 10);
    // One whose banner is not in the table.
    expect(ticket('LIMITED_TKT_GACHA_10_2301').poolId, isNull);
  });

  test('CN calls the list of collaboration tickets otherwise', () {
    final cn = gachaPack.normalize(
      gachaFixtureInput(withSource: false, tables: gachaFixtureTables('cn')),
    )['']!;

    expect(
      [
        for (final ticket in cn.tickets)
          if (ticket.itemId.startsWith('LINKAGE'))
            (ticket.poolId, ticket.pulls),
      ],
      contains(('LINKAGE_77_0_1', 10)),
    );
    expect(cn.recruitOnlyIds, hasLength(18));
  });

  test('a collaboration ticket for one pull counts as one', () {
    // cn has both kinds since LINKAGE_77_0_1; tw writes `isTen: false` on
    // every ten-pull ticket.
    final single = gachaPack.normalize(
      gachaFixtureInput(
        withSource: false,
        tables: changed('kr', 'gacha_table.json', (json) {
          json['linkageTenGachaItem'] = [
            for (final id in const [
              'LINKAGE_TKT_GACHA_7701',
              'LINKAGE_TKT_GACHA_10_7701',
            ])
              {
                'itemId': id,
                'endTime': 1795978799,
                'gachaPoolId': 'LINKAGE_KR_42_0_5',
                'isTen': false,
              },
          ];
          return json;
        }),
      ),
    )['']!;
    expect(
      {
        for (final ticket in single.tickets)
          if (ticket.poolId == 'LINKAGE_KR_42_0_5') ticket.itemId: ticket.pulls,
      },
      {'LINKAGE_TKT_GACHA_7701': 1, 'LINKAGE_TKT_GACHA_10_7701': 10},
    );
  });

  test('free pulls of unreleased banners stay apart from the own ones', () {
    final unreleased = {
      for (final entry in data.pools)
        if (entry.isUnreleased) entry.id,
    };
    expect(data.aheadFreePulls, isNotEmpty);
    expect(
      data.aheadFreePulls.map((entry) => entry.poolId),
      everyElement(isIn(unreleased)),
    );
    expect(
      data.freePulls.map((entry) => entry.poolId),
      isNot(contains(isIn(unreleased))),
    );
    expect(gachaFixtureData(withSource: false).aheadFreePulls, isEmpty);
  });

  group('the income block', () {
    GachaIncome? incomeOf(
      String table,
      Map<String, Object?> Function(Map<String, Object?> json) change,
    ) =>
        gachaPack
            .normalize(
              gachaFixtureInput(
                withSource: false,
                tables: changed('kr', table, change),
              ),
            )['']!
            .income;

    test('has what the tables give, the same in KR and CN', () {
      for (final region in const ['kr', 'cn']) {
        final income = gachaPack
            .normalize(
              gachaFixtureInput(
                withSource: false,
                tables: gachaFixtureTables(region),
              ),
            )['']!
            .income!;
        expect(
          income.toJson(),
          {
            'pull': 600,
            'prime': 180,
            'daily': 100,
            'weekly': 500,
            // 1,200, 500 of the operations and 4 missions of 25.
            'annihilation': 1800,
            'card': 200,
            'permits': 1,
          },
          reason: region,
        );
      }
    });

    test('is read from the region alone', () {
      expect(gachaPack.sourceTables, hasLength(5));
      expect(gachaPack.tables, containsAll(gachaPack.sourceTables));
      expect(gachaPack.sourceTables, isNot(contains('mission_table.json')));
    });

    test('takes the newest lists', () {
      final income = incomeOf('mission_table.json', (json) {
        json['weeklyRewards'] = {
          'old': {
            'groupId': 'g_old',
            'beginTime': 100,
            'rewards': [
              {'id': '4003', 'count': 900},
            ],
          },
          'new': {
            'groupId': 'g_new',
            'beginTime': 200,
            'rewards': [
              {'id': '4001', 'count': 1000},
              {'id': '4003', 'count': 300},
            ],
          },
          'newer reward': {
            'groupId': 'g_new',
            'beginTime': 200,
            'rewards': [
              {'id': '4003', 'count': 50},
            ],
          },
        };
        return json;
      });
      expect(income!.weeklyMissions, 350);
      expect(income.dailyMissions, 100);
    });

    test('is zero where a list is missing, and none without the costs', () {
      final empty = incomeOf('checkin_table.json', (_) => {})!;
      expect((empty.monthlyCard, empty.monthlyPermits), (0, 0));
      expect(empty.pullOrundum, 600);
      expect(incomeOf('gamedata_const.json', (_) => {}), isNull);
    });

    test('is not needed to read an older pack', () {
      final json = gachaPack.encode(data)..remove('income');
      expect(gachaPack.decode(json).income, isNull);
    });
  });
}
