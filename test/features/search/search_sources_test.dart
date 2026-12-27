import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/enemies/enemies_tool.dart';
import 'package:arknight_nexus/features/events/events_providers.dart';
import 'package:arknight_nexus/features/search/search_match.dart';
import 'package:arknight_nexus/features/search/sources/search_source.dart';
import 'package:arknight_nexus/features/search/sources/search_sources.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/features/tools/tool_registry.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/i18n/nexus_messages_extra.dart';
import 'package:arknight_nexus/i18n/extra/search.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/noop_app_logger.dart';
import '../../support/tool_test_support.dart';
import '../home/home_test_support.dart';
import 'search_test_support.dart';

const _kr = NexusI18n(RegionCode.kr);

void main() {
  late RegionSnapshot snapshot;
  setUpAll(() => snapshot = searchFixture());

  ProviderContainer container({
    List<Override> overrides = const [],
    List<NexusTool>? tools,
    UserData userData = const UserData(),
  }) {
    final result = ProviderContainer(
      overrides: [
        appLoggerProvider.overrideWithValue(NoopAppLogger()),
        packServiceProvider.overrideWithValue(FakePackService()),
        userDataServiceProvider.overrideWithValue(
          UserDataService(HomeMemoryUserDataRepository(userData)),
        ),
        nexusToolsProvider.overrideWithValue(
          tools ?? [fakeTool(enemiesTool.id)],
        ),
        ...searchOverrides(snapshot: snapshot),
        ...overrides,
      ],
    );
    addTearDown(result.dispose);
    return result;
  }

  Future<List<SearchHit>> hits(
    ProviderContainer container,
    String sourceId,
    String text,
  ) async {
    final provider = searchResultsProvider(
      (sourceId: sourceId, needle: searchFold(text)),
    );
    final subscription = container.listen(provider, (_, __) {});
    addTearDown(subscription.close);
    // What a source reads on the side (skill names, zone names) may arrive
    // after its first answer.
    var result = await container.read(provider.future);
    for (var turn = 0; turn < 5; turn++) {
      await Future<void>.delayed(Duration.zero);
      result = await container.read(provider.future);
    }
    return result;
  }

  List<String> ids(List<SearchHit> hits) => [for (final hit in hits) hit.id];

  group('operators', () {
    test('by name: the whole name first', () async {
      final found = await hits(container(), 'operators', '텍사스');
      expect(ids(found), ['char_102_texas', 'char_1028_texas2']);
      expect(found.first.rank, SearchRank.exact);
      expect(found.first.subtitle, '★5 · 뱅가드 · 척후병');
      expect(found.first.art, SearchArt.operator);
    });

    test('by code name, without marks', () async {
      expect(
        ids(await hits(container(), 'operators', 'pozemka')),
        ['char_4055_bgsnow'],
      );
      expect(
        ids(await hits(container(), 'operators', "ch'en")).first,
        'char_010_chen',
      );
    });

    test('by code name, typed without the apostrophe', () async {
      final chen = await hits(container(), 'operators', 'chen');
      expect(ids(chen), ['char_010_chen', 'char_1013_chen2']);
      expect(chen.first.rank, SearchRank.exact);
      expect(
        ids(await hits(container(), 'operators', 'kaltsit')),
        ['char_003_kalts'],
      );
    });

    test('by class, in Korean and in English, and by branch', () async {
      const medics = {
        'char_003_kalts',
        'char_181_flower',
        'char_128_plosis',
        'char_108_silent',
      };
      final korean = await hits(container(), 'operators', '메딕');
      expect(ids(korean).toSet(), medics);
      // A branch named like its class is written once.
      expect(
        korean.firstWhere((hit) => hit.id == 'char_003_kalts').subtitle,
        '★6 · 메딕',
      );
      final english = await hits(container(), 'operators', 'medic');
      expect(ids(english).toSet(), medics);
      expect(english.map((hit) => hit.subtitle), everyElement(contains('메딕')));
      expect(
        english.map((hit) => hit.subtitle),
        everyElement(isNot(contains('Medic'))),
      );
      expect(
        ids(await hits(container(), 'operators', '헤비슈터')),
        ['char_4055_bgsnow', 'char_340_shwaz'],
      );
    });

    test('by skill and talent, which the row then names', () async {
      final skill = await hits(container(), 'operators', '진은참');
      expect(ids(skill), ['char_172_svrash']);
      expect(skill.single.subtitle, '★6 · 가드 · 로드 · 진은참');
      final talent = await hits(container(), 'operators', 'mon3tr');
      expect(ids(talent), ['char_003_kalts']);
    });

    test('unreleased ones follow the preference', () async {
      final shown = await hits(container(), 'operators', '罗兰');
      expect(shown.single.unreleasedSource, 'cn');
      expect(
        await hits(
          container(
            overrides: [includeUnreleasedProvider.overrideWithValue(false)],
          ),
          'operators',
          '罗兰',
        ),
        isEmpty,
      );
    });
  });

  group('items', () {
    test('materials before tokens of past modes, tokens included', () async {
      expect(
        ids(await hits(container(), 'items', '원암')),
        ['30011', '30013', '30012', '30014'],
      );
      expect(
        ids(await hits(container(), 'items', '실버애쉬')),
        ['p_char_172_svrash'],
      );
      expect(
        ids(await hits(container(), 'items', '감사 축제')),
        ['voucher_item_pick1401'],
      );
    });

    test('by id', () async {
      expect(ids(await hits(container(), 'items', '30012')), ['30012']);
    });

    test('rows that would read the same carry the id', () async {
      final contracts = await hits(container(), 'items', '헤드헌팅 데이터 계약');
      expect(contracts, hasLength(3));
      expect(contracts.first.subtitle, startsWith('LMTGS_COIN_601 · '));
      final cube = await hits(container(), 'items', '원암 큐브');
      expect(cube.first.subtitle, isNot(contains('30012')));
    });
  });

  group('stages', () {
    test('by code: the stage, its variant after it, then longer codes',
        () async {
      final found = await hits(container(), 'stages', '1-1');
      expect(ids(found), ['main_01-01', 'main_01-10', 'main_01-12']);
      final seven = await hits(container(), 'stages', '1-7');
      expect(ids(seven), ['main_01-07', 'main_01-07#f#']);
      expect(seven[0].label, '');
      expect(seven[1].label, _kr.t('stages.difficulty.challenge'));
      expect(seven[0].code, '1-7');
      expect(seven[0].subtitle, '에피소드 1 암흑 시대·하');
    });

    test('full-width digits work, story copies are left out', () async {
      final found = await hits(container(), 'stages', '１０－１７');
      expect(ids(found), ['main_10-15', 'tough_10-15']);
      expect(found[1].label, _kr.t('stages.difficulty.tough'));
    });

    test('by name, by zone, and code with name', () async {
      expect(
        ids(await hits(container(), 'stages', '폭군')),
        ['main_01-07', 'main_01-07#f#'],
      );
      expect(
        ids(await hits(container(), 'stages', '섀터')),
        ['main_10-15', 'tough_10-15'],
      );
      expect(
        ids(await hits(container(), 'stages', '1-7 폭군')).first,
        'main_01-07',
      );
    });

    test('the versions of a boss stage are told apart', () async {
      final found = await hits(container(), 'stages', 'TN-1');
      expect(found, hasLength(3));
      expect(found.map((hit) => hit.subtitle).toSet(), hasLength(3));
    });

    test('a code without its hyphen is another text', () async {
      expect(await hits(container(), 'stages', '1017'), isEmpty);
    });

    test('a nameless zone takes its name from the events', () async {
      expect(
        (await hits(container(), 'stages', 'LT-8')).single.subtitle,
        '',
      );
      final named = container(
        overrides: [
          eventsDataOfProvider.overrideWith(
            (ref, _) async => EventsData(
              events: const [],
              zoneNames: const {'tower_n_04': '어느 탑'},
            ),
          ),
        ],
      );
      expect((await hits(named, 'stages', 'LT-8')).single.subtitle, '어느 탑');
      // The name its row shows finds it as well.
      final byZone = await hits(named, 'stages', '어느');
      expect(ids(byZone), ['lt_04_08']);
      expect(byZone.single.subtitle, '어느 탑');
      expect(await hits(container(), 'stages', '어느'), isEmpty);
    });

    test('events that fail to load leave the stages usable', () async {
      final without = container(
        overrides: [
          eventsDataOfProvider.overrideWith(
            (ref, _) async => throw StateError('test'),
          ),
        ],
      );
      expect(ids(await hits(without, 'stages', 'LT-8')), ['lt_04_08']);
    });
  });

  group('enemies', () {
    test('by name and archive code; hidden copies come last', () async {
      final duck = await hits(container(), 'enemies', '덕로드');
      expect(
        ids(duck),
        ['enemy_2001_duckmi', 'enemy_2001_duckmi_2', 'enemy_5062_yrduck'],
      );
      expect(duck.map((hit) => hit.subtitle).toSet(), hasLength(3));
      expect(
        ids(await hits(container(), 'enemies', 'b2')),
        ['enemy_1007_slime_2'],
      );
    });

    test('by race, which the row then names', () async {
      final found = await hits(container(), 'enemies', '감염 생물');
      expect(ids(found), contains('enemy_1007_slime'));
      expect(found.first.subtitle, contains('감염 생물'));
    });

    test('only with the enemy pages', () async {
      final without = container(tools: [fakeTool('x')]);
      expect(await hits(without, 'enemies', '덕로드'), isEmpty);
      expect(
        without.read(availableSearchSourcesProvider).map((s) => s.id),
        isNot(contains('enemies')),
      );
    });
  });

  test('tools: every available one with nothing typed, in the hub order',
      () async {
    final tools = [
      fakeTool('calc', group: NexusToolGroup.calculators),
      fakeTool('hidden', available: false),
      fakeTool('b', order: 2),
      fakeTool('a', order: 2),
    ];
    final all = await hits(container(tools: tools), 'tools', '');
    expect(ids(all), ['a', 'b', 'calc']);
    expect(
      ids(await hits(container(tools: tools), 'tools', 'calc')),
      ['calc'],
    );
    expect(
      await hits(container(tools: [tools[1]]), 'tools', ''),
      isEmpty,
    );
  });

  test('actions: the sync and the pages, by name and by English id', () async {
    final all = await hits(container(), 'actions', '');
    expect(ids(all), [
      'sync',
      'home',
      'operators',
      'plan',
      'items',
      'stages',
      'tools',
      'account',
      'settings',
    ]);
    expect(ids(await hits(container(), 'actions', '설정')), ['settings']);
    expect(ids(await hits(container(), 'actions', 'settings')), ['settings']);
    expect(ids(await hits(container(), 'actions', '동기화')), ['sync']);
    final noHub = container(tools: const []);
    expect(ids(await hits(noHub, 'actions', '')), isNot(contains('tools')));
  });

  test('sources that need the region offer nothing before a word is typed',
      () async {
    for (final id in ['operators', 'items', 'stages', 'enemies']) {
      expect(await hits(container(), id, ''), isEmpty, reason: id);
    }
  });

  test('the registered sources are complete', () {
    expect(
      {for (final s in searchSources) s.id},
      hasLength(searchSources.length),
    );
    for (final region in RegionCode.values) {
      for (final source in searchSources) {
        expect(
          nexusExtraMessages.any(
            (extra) =>
                extra[region.value]?.containsKey(source.titleKey) ?? false,
          ),
          isTrue,
          reason: '${region.value} ${source.titleKey}',
        );
      }
    }
  });

  test('every string is there in all five locales', () {
    final keys = searchExtraMessages['kr']!.keys.toSet();
    expect(searchExtraMessages.keys.toSet(), {'kr', 'cn', 'jp', 'tw', 'en'});
    for (final MapEntry(key: locale, value: messages)
        in searchExtraMessages.entries) {
      expect(messages.keys.toSet(), keys, reason: locale);
      for (final MapEntry(:key, :value) in messages.entries) {
        expect(value.trim(), isNotEmpty, reason: '$locale $key');
        final placeholder = RegExp(r'\{\w+\}');
        expect(
          placeholder.allMatches(value).map((m) => m[0]).toSet(),
          placeholder
              .allMatches(searchExtraMessages['kr']![key]!)
              .map((m) => m[0])
              .toSet(),
          reason: '$locale $key',
        );
      }
    }
  });
}
