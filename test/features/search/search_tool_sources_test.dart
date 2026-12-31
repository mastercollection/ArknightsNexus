import 'dart:async';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/level_index.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/enemies/enemies_tool.dart';
import 'package:arknight_nexus/features/gallery/gallery_tool.dart';
import 'package:arknight_nexus/features/operators/operators_common.dart';
import 'package:arknight_nexus/features/ra/anchor/ra_anchor_items_tab.dart';
import 'package:arknight_nexus/features/ra/anchor/ra_anchor_paths.dart';
import 'package:arknight_nexus/features/ra/anchor/ra_anchor_providers.dart';
import 'package:arknight_nexus/features/ra/anchor/ra_anchor_season.dart';
import 'package:arknight_nexus/features/ra/ra_browse.dart';
import 'package:arknight_nexus/features/ra/ra_tool.dart';
import 'package:arknight_nexus/features/search/search_entry.dart';
import 'package:arknight_nexus/features/search/search_palette.dart';
import 'package:arknight_nexus/features/search/search_rows.dart';
import 'package:arknight_nexus/features/skins/skins_tool.dart';
import 'package:arknight_nexus/features/sss/sss_tool.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/level_index_service.dart';
import 'package:arknight_nexus/services/normalizers/packs/gallery_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/level_index_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/ra_anchor_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/ra_sand_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/skins_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/tower_pack.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/fake_pack_service.dart';
import '../../support/fixtures/packs/gallery/gallery_fixture.dart';
import '../../support/fixtures/packs/ra_anchor/ra_anchor_fixture.dart';
import '../../support/fixtures/packs/ra_sand/ra_sand_fixture.dart';
import '../../support/fixtures/packs/skins/skins_fixture.dart';
import '../../support/fixtures/packs/tower/tower_fixture.dart';
import '../../support/tool_test_support.dart';
import '../home/home_test_support.dart';
import 'search_test_support.dart';

// The palette over the tools whose data is in packs, with all of them on.

const _kr = NexusI18n(RegionCode.kr);

FakePackService _packs({bool anchor = true, bool levels = true}) {
  final packs = raSandFixturePacks()
    ..put(RegionCode.kr, skinsPack, skinsFixtureData())
    ..put(RegionCode.kr, galleryPack, galleryFixtureData())
    ..put(RegionCode.kr, towerPack, towerFixtureData());
  if (levels) {
    packs.put(
      RegionCode.kr,
      levelIndexPack,
      const LevelIndexShard(),
      shard: 'obt_sandbox',
    );
  }
  if (anchor) {
    packs.put(
      RegionCode.kr,
      raAnchorPack,
      raAnchorFixtureGuide(RegionCode.kr),
    );
  }
  return packs;
}

final _field = find.byKey(const Key('search-field'));

Future<void> _open(
  WidgetTester tester,
  FakePackService packs, {
  Size size = const Size(1440, 900),
  String location = '/tools/x',
  UserData userData = const UserData(),
}) async {
  await pumpTool(
    tester,
    tool: fakeTool('x'),
    otherTools: [
      raTool,
      skinsTool,
      galleryTool,
      sssTool,
      fakeTool(enemiesTool.id),
    ],
    location: location,
    size: size,
    overrides: [
      userDataServiceProvider.overrideWithValue(
        UserDataService(HomeMemoryUserDataRepository(userData)),
      ),
      ...searchOverrides(),
      packServiceProvider.overrideWithValue(packs),
      levelIndexServiceProvider.overrideWithValue(LevelIndexService(packs)),
    ],
  );
  unawaited(openSearch(tester.element(find.byType(Navigator).last)));
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(
    find.descendant(of: _field, matching: find.byType(EditableText)),
    text,
  );
  await tester.pump(searchDebounce);
  await tester.pumpAndSettle();
}

List<String> _groups(WidgetTester tester) => [
      for (final header in tester.widgetList<SearchGroupHeader>(
        find.byType(SearchGroupHeader),
      ))
        header.title,
    ];

/// The address of the page on top, with its query.
String _topAddress(WidgetTester tester) =>
    switch (toolRouter(tester).routerDelegate.currentConfiguration.last) {
      final ImperativeRouteMatch match => match.matches.uri.toString(),
      _ => toolLocation(tester),
    };

void main() {
  testWidgets('no pack is read before something is typed', (tester) async {
    final packs = _packs();
    await _open(tester, packs);
    expect(packs.loads, isEmpty);

    await _type(tester, '바벨');
    expect(
      {for (final load in packs.loads) load.split('|')[1]},
      containsAll([
        skinsPack.id,
        galleryPack.id,
        towerPack.id,
        raSandPack.id,
        raAnchorPack.id,
      ]),
    );
    // Another word reads nothing anew.
    final loads = packs.loads.length;
    await _type(tester, '바벨탑');
    expect(packs.loads, hasLength(loads));
  });

  for (final (name, size) in searchTestSizes) {
    group(name, () {
      for (final (text, sourceId, hit, path) in [
        (
          '속세의',
          'skins',
          'skins-char_2015_dusk/char_2015_dusk@nian#7',
          skinsOperatorPath('char_2015_dusk'),
        ),
        (
          '바벨',
          'gallery',
          'gallery-setId_ssLine_act33side',
          galleryGroupPath('setId_ssLine_act33side'),
        ),
        ('건설부지', 'sss', 'sss-tower_n_05', sssTowerPath('tower_n_05')),
        (
          '순금 원석',
          'ra',
          'ra-anchor/item/sandbox_2_gold',
          raAnchorItemPath('sandbox_2_gold'),
        ),
      ]) {
        testWidgets('$sourceId: a hit opens its page', (tester) async {
          await _open(tester, _packs(), size: size);
          await _type(tester, text);
          expect(tester.takeException(), isNull);
          expect(_groups(tester), [_kr.t('$sourceId.tool.title')]);
          expect(shownHits(tester), contains(hit));

          await tester.tap(find.byKey(Key('search-hit-$hit')));
          await pumpToolFrames(tester);
          expect(tester.takeException(), isNull);
          expect(_field, findsNothing);
          expect(_topAddress(tester), path);
        });
      }

      testWidgets('a scene opens the events, narrowed to it', (tester) async {
        await _open(tester, _packs(), size: size);
        await _type(tester, '战后');
        await tester.tap(
          find.byKey(
            const Key('search-hit-ra-anchor/event/scene_afterparty_1_enter'),
          ),
        );
        await pumpToolFrames(tester);
        expect(tester.takeException(), isNull);
        expect(_topAddress(tester), raAnchorScenesPath('战后的欢庆'));
        // Its card, and the search field of the page.
        expect(find.text('战后的欢庆'), findsNWidgets(2));
        expect(find.text('树？虫！'), findsNothing);
      });

      testWidgets('unreleased content has its badge, and goes with the setting',
          (tester) async {
        await _open(tester, _packs(), size: size);
        await _type(tester, '雪覆伦城');
        expect(shownHits(tester), [
          'skins-char_1045_svash2/char_1045_svash2@sale#20',
        ]);
        expect(find.byType(UnreleasedBadge), findsOneWidget);
        await _type(tester, '日达诺夫');
        expect(shownHits(tester), ['sss-tower_n_21']);
        expect(find.byType(UnreleasedBadge), findsOneWidget);
      });

      testWidgets('with the setting off neither is there', (tester) async {
        await _open(
          tester,
          _packs(),
          size: size,
          userData: const UserData(prefs: UserPrefs(includeUnreleased: false)),
        );
        for (final text in ['雪覆伦城', '日达诺夫']) {
          await _type(tester, text);
          expect(shownHits(tester), isEmpty, reason: text);
          expect(find.byKey(const Key('search-none')), findsOneWidget);
        }
      });
    });
  }

  group("a scene leaves the season's page below as it was", () {
    const scene = Key('search-hit-ra-anchor/event/scene_afterparty_1_enter');
    final pageField = find.descendant(
      of: find.byKey(const ValueKey('ra-anchor-search')),
      matching: find.byType(EditableText),
    );
    String shownQuery(WidgetTester tester) =>
        tester.widget<EditableText>(pageField).controller.text;

    /// What the lists of the page on top are narrowed to.
    ProviderContainer page(WidgetTester tester) => ProviderScope.containerOf(
          tester.element(find.byKey(const ValueKey('ra-anchor-search'))),
        );

    /// The season's items with [query] typed in, then the scene over them.
    Future<void> openScene(
      WidgetTester tester, {
      String query = '',
    }) async {
      await _open(
        tester,
        _packs(),
        location: raAnchorTabPath(RaAnchorTab.items),
      );
      if (query.isNotEmpty) {
        Navigator.of(tester.element(_field)).pop();
        await tester.pumpAndSettle();
        await tester.enterText(pageField, query);
        unawaited(openSearch(tester.element(find.byType(Navigator).last)));
        await tester.pumpAndSettle();
      }
      await _type(tester, '战后');
      await tester.tap(find.byKey(scene));
      await pumpToolFrames(tester);
    }

    Future<void> back(WidgetTester tester) async {
      await tester.binding.handlePopRoute();
      await pumpToolFrames(tester);
      expect(tester.takeException(), isNull);
    }

    void expectItems(WidgetTester tester, {String query = ''}) {
      final container = page(tester);
      expect(_topAddress(tester), raAnchorTabPath(RaAnchorTab.items));
      expect(container.read(raAnchorQueryProvider), query);
      expect(
        container.read(raAnchorSectionProvider(RaAnchorTab.events)),
        0,
      );
      expect(shownQuery(tester), query);
      expect(find.byType(RaNoMatches), findsNothing);
      expect(find.byType(RaAnchorItemsTab), findsOneWidget);
    }

    for (final query in ['', '목재']) {
      final what = query.isEmpty ? 'nothing typed' : 'its own search';

      testWidgets('with $what', (tester) async {
        await openScene(tester, query: query);
        expect(shownQuery(tester), '战后的欢庆');
        await back(tester);
        expectItems(tester, query: query);
      });

      testWidgets('with $what, after other tabs', (tester) async {
        await openScene(tester, query: query);
        for (final tab in [RaAnchorTab.stages, RaAnchorTab.plans]) {
          await tester.tap(
            find.byKey(ValueKey('ra-${raAnchorSeason.id}-tab-${tab.name}')),
          );
          await pumpToolFrames(tester);
          expect(_topAddress(tester), raAnchorTabPath(tab));
          expect(page(tester).read(raAnchorQueryProvider), '战后的欢庆');
        }
        await back(tester);
        expectItems(tester, query: query);
      });
    }

    testWidgets('after an item opened from the scene', (tester) async {
      await openScene(tester);
      unawaited(
        toolRouter(tester).push<void>(raAnchorItemPath('sandbox_2_gold')),
      );
      await pumpToolFrames(tester);
      await back(tester);
      expect(_topAddress(tester), raAnchorScenesPath('战后的欢庆'));
      expect(shownQuery(tester), '战后的欢庆');
      expect(page(tester).read(raAnchorQueryProvider), '战后的欢庆');
      await back(tester);
      expectItems(tester);
    });

    Future<void> openTwo(WidgetTester tester) async {
      await openScene(tester, query: '목재');
      // The pictures of the page never stop loading.
      unawaited(openSearch(tester.element(find.byType(Navigator).last)));
      await pumpToolFrames(tester);
      await tester.enterText(
        find.descendant(of: _field, matching: find.byType(EditableText)),
        '树？虫！',
      );
      await pumpToolFrames(tester);
      await tester.tap(
        find.byWidgetPredicate(
          (widget) => switch (widget.key) {
            ValueKey(:final String value) =>
              value.startsWith('search-hit-ra-anchor/event/'),
            _ => false,
          },
        ),
      );
      await pumpToolFrames(tester);
      expect(page(tester).read(raAnchorQueryProvider), '树？虫！');
    }

    testWidgets('one page at a time from a second scene', (tester) async {
      await openTwo(tester);
      await back(tester);
      expect(page(tester).read(raAnchorQueryProvider), '战后的欢庆');
      expect(shownQuery(tester), '战后的欢庆');
      await back(tester);
      expectItems(tester, query: '목재');
    });

    testWidgets('with two scenes gone at once', (tester) async {
      await openTwo(tester);
      toolRouter(tester).go(raAnchorTabPath(RaAnchorTab.items));
      await pumpToolFrames(tester);
      expectItems(tester, query: '목재');
    });
  });

  testWidgets('a link to a scene opens it, and another one the next',
      (tester) async {
    final field = find.descendant(
      of: find.byKey(const ValueKey('ra-anchor-search')),
      matching: find.byType(EditableText),
    );
    await _open(
      tester,
      _packs(),
      location: raAnchorScenesPath('战后的欢庆'),
    );
    Navigator.of(tester.element(_field)).pop();
    await pumpToolFrames(tester);
    for (final title in ['战后的欢庆', '树？虫！']) {
      toolRouter(tester).go(raAnchorScenesPath(title));
      await pumpToolFrames(tester);
      expect(tester.widget<EditableText>(field).controller.text, title);
      expect(find.text(title), findsWidgets);
      expect(find.byType(RaNoMatches), findsNothing);
    }
  });

  testWidgets('a pack that fails is said, retried, and leaves the rest', (
    tester,
  ) async {
    final packs = _packs(anchor: false)
      ..fail(RegionCode.kr, raAnchorPack.id, PackUnavailableReason.network);
    await _open(tester, packs);
    await _type(tester, '순금 원석');
    expect(shownHits(tester), ['ra-sand/item/sandbox_1_gold']);
    int reads() =>
        packs.loads.where((load) => load.contains(raAnchorPack.id)).length;
    final before = reads();
    await tester.tap(find.byKey(const Key('search-retry')));
    await tester.pumpAndSettle();
    expect(reads(), greaterThan(before));
    expect(shownHits(tester), ['ra-sand/item/sandbox_1_gold']);
  });

  group('where the level index', () {
    testWidgets('is not published, nothing is said to have failed',
        (tester) async {
      final packs = _packs(levels: false);
      await _open(tester, packs);
      await _type(tester, '순금 원석');
      expect(shownHits(tester), contains('ra-anchor/item/sandbox_2_gold'));
      expect(packs.loads, contains(startsWith('kr|${levelIndexPack.id}|')));
      expect(find.byKey(const Key('search-failed')), findsNothing);
      expect(find.byKey(const Key('search-retry')), findsNothing);
    });

    testWidgets('cannot be downloaded, it can be tried again', (tester) async {
      final packs = _packs()
        ..fail(
          RegionCode.kr,
          levelIndexPack.id,
          PackUnavailableReason.network,
        );
      await _open(tester, packs);
      await _type(tester, '순금 원석');
      expect(shownHits(tester), contains('ra-anchor/item/sandbox_2_gold'));
      expect(find.byKey(const Key('search-retry')), findsOneWidget);
    });
  });
}
