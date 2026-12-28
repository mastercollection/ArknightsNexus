import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/features/search/sources/search_sources.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/i18n/nexus_messages_extra.dart';
import 'package:arknight_nexus/i18n/extra/search.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/tool_test_support.dart';
import 'search_test_support.dart';

void main() {
  test('tools: found by the words players use', () async {
    final tools = [
      for (final id in ['skins', 'skin_planner', 'gacha', 'recruit'])
        fakeTool(id),
    ];
    Future<Set<String>> found(String text, RegionCode region) async => hitIds(
          await searchHits(
            searchContainer(tools: tools, region: region),
            'tools',
            text,
          ),
        ).toSet();
    expect(await found('스킨', RegionCode.kr), {'skins', 'skin_planner'});
    expect(await found('공채', RegionCode.kr), {'recruit'});
    expect(await found('皮肤', RegionCode.cn), {'skins', 'skin_planner'});
    expect(await found('ガチャ', RegionCode.jp), {'gacha'});
    expect(await found('costume', RegionCode.en), {'skins', 'skin_planner'});
  });

  test('tools: every available one with nothing typed, in the hub order',
      () async {
    final tools = [
      fakeTool('calc', group: NexusToolGroup.calculators),
      fakeTool('hidden', available: false),
      fakeTool('b', order: 2),
      fakeTool('a', order: 2),
    ];
    final all = await searchHits(searchContainer(tools: tools), 'tools', '');
    expect(hitIds(all), ['a', 'b', 'calc']);
    expect(
      hitIds(await searchHits(searchContainer(tools: tools), 'tools', 'calc')),
      ['calc'],
    );
    expect(
      await searchHits(searchContainer(tools: [tools[1]]), 'tools', ''),
      isEmpty,
    );
  });

  test('actions: the sync and the pages, by name and by English id', () async {
    final all = await searchHits(searchContainer(), 'actions', '');
    expect(hitIds(all), [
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
    expect(
      hitIds(await searchHits(searchContainer(), 'actions', '설정')),
      ['settings'],
    );
    expect(
      hitIds(await searchHits(searchContainer(), 'actions', 'settings')),
      ['settings'],
    );
    expect(
      hitIds(await searchHits(searchContainer(), 'actions', '동기화')),
      ['sync'],
    );
    final noHub = searchContainer(tools: const []);
    expect(
      hitIds(await searchHits(noHub, 'actions', '')),
      isNot(contains('tools')),
    );
  });

  test('sources that need the region offer nothing before a word is typed',
      () async {
    final tools = [for (final source in searchSources) fakeTool(source.id)];
    for (final source in searchSources) {
      if (!const {'tools', 'actions'}.contains(source.id)) {
        final container = searchContainer(tools: tools);
        expect(
          await searchHits(container, source.id, ''),
          isEmpty,
          reason: source.id,
        );
      }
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
