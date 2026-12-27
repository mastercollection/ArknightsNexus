import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/packs/preview.dart';
import 'package:arknight_nexus/domain/penguin_matrix.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/events/events_providers.dart';
import 'package:arknight_nexus/features/farm/farm_providers.dart';
import 'package:arknight_nexus/features/farm/farm_tool.dart';
import 'package:arknight_nexus/features/items/item_codex.dart';
import 'package:arknight_nexus/features/items/item_detail_drops.dart';
import 'package:arknight_nexus/features/items/item_detail_sections.dart';
import 'package:arknight_nexus/features/items/item_detail_widgets.dart';
import 'package:arknight_nexus/features/items/item_format.dart';
import 'package:arknight_nexus/features/items/item_tile.dart';
import 'package:arknight_nexus/features/items/item_usage.dart';
import 'package:arknight_nexus/features/items/items_providers.dart';
import 'package:arknight_nexus/features/operators/operators_common.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/shared/preview_content.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/repositories/memory_region_cache_repository.dart';
import 'package:arknight_nexus/services/farming_service.dart';
import 'package:arknight_nexus/services/item_service.dart';
import 'package:arknight_nexus/services/normalizers/packs/events_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/item_extras_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/preview_pack.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:arknight_nexus/ui/nexus_ui.dart' show ItemIcon;
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/fake_penguin_stats_service.dart';
import '../../support/fixtures/packs/item_extras/item_extras_fixture.dart';
import '../../support/tool_test_support.dart';
import '../enemies/enemy_test_support.dart' show HeldPreviewPackService;
import '../home/home_test_support.dart';
import 'items_test_support.dart';

/// The items of the regions ahead in the list and on their pages. The pack of
/// TW stands for the one of KR: only it has two regions.
void main() {
  final snapshot = loadItemsSnapshot();
  final entries = previewEntries(
    loadItemsAhead(),
    (content) => content.items,
  ).toList();

  group('the codex', () {
    final codex = ItemCodex.ofSnapshot(snapshot, ahead: entries);

    test('knows them by id, with their region and without its drops', () {
      expect(entries.map((entry) => entry.$2.stageDropList.length).toSet(), {
        0,
        8,
      });
      final scope = codex.byId['act52side_token_scope']!;
      expect(scope.unreleasedSource, 'cn');
      expect(scope.stageDropList, isEmpty);
      expect(codex.stageSourcesOf(scope), isEmpty);
      expect(codex.byId['emoticon_building_basic']!.unreleasedSource, 'en');
      expect(codex.isAhead('act52side_token_scope'), isTrue);
      expect(codex.isAhead('30012'), isFalse);
      expect(codex.isAhead('nobody'), isFalse);
    });

    test('keeps them out of the items of the region', () {
      final own = ItemCodex.ofSnapshot(snapshot);
      expect(codex.items, hasLength(snapshot.items.length));
      expect(codex.groups, hasLength(own.groups.length));
      expect(own.aheadGroups, isEmpty);
      expect(
        [for (final group in codex.aheadGroups) group.item.itemId],
        [
          // EN, then CN, each by category.
          'ap_supply_lt_100_2026_4',
          'emoticon_building_basic',
          'LMTGS_COIN_7601',
          'p_char_4244_tocka',
          'itempack_material_t1',
          'act3break_milestone_point',
          'act52side_token_scope',
          'autochess_mission_point',
          'emoticon_foolsday_amiya',
        ],
      );
      // Two versions of one item are one group here too.
      expect(
        codex.aheadGroups
            .firstWhere((group) => group.item.itemId == 'LMTGS_COIN_7601')
            .versions,
        hasLength(2),
      );
    });

    test('leaves out what the region has by now', () {
      final released = ItemCodex(
        items: [entries.last.$2],
        ahead: entries,
      );
      final id = entries.last.$2.itemId;
      expect(released.isAhead(id), isFalse);
      expect(released.byId[id]!.unreleasedSource, isNull);
      expect(
        released.aheadGroups.expand((group) => group.versions),
        hasLength(entries.length - 1),
      );
    });

    test('finds a version the region has', () {
      // TW has the slippery floor of two former events, the third is ahead.
      final sign = entries
          .firstWhere((e) => e.$2.itemId == 'act3break_milestone_point')
          .$2;
      final own = ItemEntry.fromJson({
        ...sign.toJson(),
        'itemId': 'act1break_milestone_point',
      });
      final both = ItemCodex(items: [own], ahead: entries);
      expect(
        [
          for (final item in both.otherVersionsOf(own.itemId)) item.itemId,
        ],
        ['act3break_milestone_point'],
      );
      expect(both.groups.single.versions, hasLength(1));
    });

    test('filters them apart from the region\'s own', () {
      ItemListResult result(ItemFilters filters) => filterItemGroups(
            codex.groups,
            filters,
            ahead: codex.aheadGroups,
            sourcesOf: (group) => itemSourcesOf(
              group,
              codex: codex,
              events: ItemEventIndex.empty,
            ),
          );
      final own = filterItemGroups(
        codex.groups,
        const ItemFilters(),
        sourcesOf: (group) => itemSourcesOf(
          group,
          codex: codex,
          events: ItemEventIndex.empty,
        ),
      );
      final all = result(const ItemFilters());
      expect(all.groups, hasLength(own.groups.length));
      expect(all.total, own.total);
      expect(all.ahead, hasLength(9));
      expect(all.aheadTotal, 9);
      for (final MapEntry(:key, :value) in own.kindCounts.entries) {
        expect(all.kindCounts[key], value);
      }

      final events = result(const ItemFilters(kinds: {ItemKind.event}));
      expect(
        [for (final group in events.ahead) group.item.itemId],
        containsAll(['act52side_token_scope', 'act3break_milestone_point']),
      );

      const only = ItemFilters(aheadOnly: true);
      final alone = result(only);
      expect(alone.groups, isEmpty);
      expect(alone.ahead, hasLength(9));
      // The numbers of the filters are theirs then.
      expect(alone.kindCounts.values.reduce((a, b) => a + b), 9);
      expect(only.activeCount, 1);
      expect(only.cleared().aheadOnly, isFalse);
      expect(only.copyWith(query: 'x').aheadOnly, isTrue);
    });
  });

  late FakePackService packs;
  setUp(() {
    packs = FakePackService()
      ..put(RegionCode.kr, eventsPack, loadItemsEvents())
      ..put(RegionCode.kr, itemExtrasPack, itemExtrasFixtureData())
      ..put(
        RegionCode.kr,
        previewPack,
        loadItemsAhead(),
        shard: PreviewShard.items,
      );
  });

  Future<void> pump(
    WidgetTester tester,
    String location, {
    required Size size,
    ItemFilters? filters,
    bool unreleased = true,
    RegionSnapshot? data,
    bool settle = true,
  }) async {
    final region = data ?? snapshot;
    final cache = MemoryRegionCacheRepository();
    await cache.writeSnapshot(region);
    final userData = HomeMemoryUserDataRepository(const UserData());
    await pumpTool(
      tester,
      settle: settle,
      tool: farmTool,
      location: location,
      size: size,
      overrides: [
        regionCacheRepositoryProvider.overrideWithValue(cache),
        userDataRepositoryProvider.overrideWithValue(userData),
        userDataServiceProvider.overrideWithValue(UserDataService(userData)),
        itemServiceProvider.overrideWithValue(
          CachedItemService(cache, userDataRepository: userData),
        ),
        packServiceProvider.overrideWithValue(packs),
        farmingServiceProvider.overrideWithValue(
          FakeFarmingService({PenguinServer.kr: loadItemsMatrix()}),
        ),
        farmClockProvider.overrideWithValue(() => itemsFixtureNow),
        eventsClockProvider.overrideWithValue(() => itemsFixtureNow),
        itemUsesOfProvider
            .overrideWith((ref, _) => ItemUses.of(region.operators)),
        if (!unreleased) includeUnreleasedProvider.overrideWithValue(false),
        if (filters != null) itemFiltersProvider.overrideWith((ref) => filters),
      ],
    );
  }

  const all = ItemFilters(scope: ItemScope.all);
  final own = ItemCodex.ofSnapshot(snapshot).groups.length;
  Finder tile(String itemId) => find.byKey(ValueKey(itemId));
  String count(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const Key('items-count'))).data!;
  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      300,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
  }

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    final wide = size.width >= 1000;

    group('${size.width.toInt()}px', () {
      testWidgets('the list ends with them, counted apart', (tester) async {
        await pump(tester, '/items', size: size, filters: all);
        expect(count(tester), '$own개 · 미실장 9개');
        await scrollTo(tester, find.byKey(const Key('items-ahead')));
        expect(find.text('미실장 아이템'), findsOneWidget);
        expect(find.text('미실장 · EN'), findsOneWidget);
        expect(find.text('미실장 · CN'), findsOneWidget);

        await scrollTo(tester, tile('autochess_mission_point'));
        final point = tile('autochess_mission_point');
        expect(
          find.descendant(
            of: point,
            matching: find.widgetWithText(UnreleasedBadge, 'CN'),
          ),
          findsOneWidget,
        );
        // No count to edit: nobody can own one.
        expect(tester.widget<ItemTile>(point).onEditCount, isNull);
        expect(tester.takeException(), isNull);
      });

      testWidgets('one without a picture keeps its place', (tester) async {
        // The pictures of most of them are missing; none loads here.
        await pump(tester, '/items', size: size, filters: all);
        final other = tester.getSize(
          find.descendant(
            of: find.byType(ItemTile).first,
            matching: find.byType(ItemIcon),
          ),
        );
        final ahead = tile('emoticon_foolsday_amiya');
        await scrollTo(tester, ahead);
        expect(
          tester.getSize(
            find.descendant(of: ahead, matching: find.byType(ItemIcon)),
          ),
          other,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('a filter leaves only them', (tester) async {
        await pump(tester, '/items', size: size);
        // The depot has none.
        expect(find.byKey(const Key('items-ahead-only')), findsNothing);
        await tester.tap(find.byKey(const ValueKey('items-scope-all')));
        await tester.pumpAndSettle();
        if (!wide) {
          await tester.tap(find.byTooltip('필터').first);
          await tester.pumpAndSettle();
        }
        final chip = find.descendant(
          of: find.byKey(const Key('items-ahead-only')),
          matching: find.byType(RdChip),
        );
        await tester.ensureVisible(chip);
        await tester.pumpAndSettle();
        await tester.tap(chip);
        await tester.pumpAndSettle();
        if (!wide) {
          await tester.tapAt(const Offset(10, 10));
          await tester.pumpAndSettle();
        }
        expect(count(tester), '미실장 9개');
        expect(find.byType(ItemTile), findsNWidgets(9));

        final container = ProviderScope.containerOf(
          tester.element(find.byKey(const Key('items-count'))),
        );
        // Back in the depot there is no chip to take it back.
        await tester.tap(find.byKey(const ValueKey('items-scope-depot')));
        await tester.pumpAndSettle();
        expect(container.read(itemFiltersProvider).aheadOnly, isFalse);
        expect(find.byType(ItemTile), findsWidgets);
      });

      testWidgets('without unreleased content nothing of them is there',
          (tester) async {
        await pump(
          tester,
          '/items',
          size: size,
          filters: all.copyWith(query: '小心地滑'),
          unreleased: false,
        );
        expect(count(tester), '0개');
        expect(find.byType(ItemTile), findsNothing);
        expect(packs.loads.where((load) => load.contains('preview')), isEmpty);

        await tester.pumpWidget(const SizedBox());
        await pump(
          tester,
          '/items/act52side_token_scope',
          size: size,
          unreleased: false,
        );
        expect(find.byType(RdStatePanel), findsOneWidget);
        expect(find.byKey(const Key('item-ahead')), findsNothing);
        expect(find.text('“未来瞻望镜”'), findsNothing);
      });

      testWidgets('a pack that fails leaves the items and says so',
          (tester) async {
        packs.fail(
          RegionCode.kr,
          previewPack.id,
          PackUnavailableReason.network,
        );
        await pump(
          tester,
          '/items',
          size: size,
          filters: all.copyWith(kinds: {ItemKind.exp}),
        );
        expect(find.byType(ItemTile), findsWidgets);
        expect(find.text('미실장 콘텐츠를 불러오지 못했습니다.'), findsOneWidget);
        final before = packs.loads.length;
        await tester.tap(find.byKey(const Key('ahead-retry')));
        await tester.pumpAndSettle();
        expect(packs.loads.length, greaterThan(before));

        // On a page it may be the reason the item is unknown.
        await tester.pumpWidget(const SizedBox());
        await pump(tester, '/items/act52side_token_scope', size: size);
        expect(find.text('다시 시도'), findsOneWidget);
      });

      testWidgets('while they load it does not say that nothing matches',
          (tester) async {
        final held = HeldPreviewPackService()
          ..put(
            RegionCode.kr,
            previewPack,
            loadItemsAhead(),
            shard: PreviewShard.items,
          );
        packs = held;
        await pump(
          tester,
          '/items',
          size: size,
          filters: all.copyWith(query: '未来瞻望镜'),
          settle: false,
        );
        await pumpToolFrames(tester);
        final loading = find.byKey(const Key('items-ahead-loading'));
        expect(loading, findsOneWidget);
        expect(find.text('조건에 맞는 아이템이 없습니다.'), findsNothing);
        expect(count(tester), '0개');

        final filters = ProviderScope.containerOf(
          tester.element(find.byKey(const Key('items-count'))),
        ).read(itemFiltersProvider.notifier);
        filters.state = all.copyWith(aheadOnly: true);
        await pumpToolFrames(tester);
        expect(loading, findsOneWidget);
        expect(count(tester), isEmpty);

        // The depot has none of them, and the region's own do not wait.
        filters.state = const ItemFilters(query: '未来瞻望镜');
        await pumpToolFrames(tester);
        expect(loading, findsNothing);
        expect(find.text('조건에 맞는 아이템이 없습니다.'), findsOneWidget);
        filters.state = all;
        await pumpToolFrames(tester);
        expect(find.byType(ItemTile), findsWidgets);

        filters.state = all.copyWith(query: '未来瞻望镜');
        await pumpToolFrames(tester);
        expect(loading, findsOneWidget);
        held.release();
        // Not for a frame either, while the list takes them in.
        for (var frame = 0; frame < 10; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(find.text('조건에 맞는 아이템이 없습니다.'), findsNothing);
        }
        await tester.pumpAndSettle();
        expect(tile('act52side_token_scope'), findsOneWidget);
      });

      testWidgets('another version that is ahead has its badge',
          (tester) async {
        await pump(tester, '/items/LMTGS_COIN_7601', size: size);
        final versions = find.byKey(const Key('item-versions'));
        await tester.ensureVisible(versions);
        await tester.pumpAndSettle();
        final row = find.descendant(
          of: versions,
          matching: find.byType(ItemLinkRow),
        );
        expect(row, findsOneWidget);
        expect(
          find.descendant(
            of: row,
            matching: find.widgetWithText(UnreleasedBadge, '미실장 · CN'),
          ),
          findsOneWidget,
        );
        // Named once: the note under it says something else.
        expect(
          find.descendant(of: row, matching: find.text('미실장 · CN')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('the page has the text and no drops or uses', (tester) async {
        await pump(tester, '/items/act52side_token_scope', size: size);
        expect(find.text('“未来瞻望镜”'), findsWidgets);
        expect(find.text('미실장 · CN'), findsOneWidget);
        expect(find.byKey(const Key('item-ahead')), findsOneWidget);
        expect(find.byType(ItemDescriptionSection), findsOneWidget);
        expect(find.byType(ItemDropStagesSection), findsNothing);
        expect(find.byType(ItemPenguinSection), findsNothing);
        expect(find.byType(ItemUsesSection), findsNothing);
        expect(find.byKey(const Key('item-farm')), findsNothing);
        expect(tester.takeException(), isNull);

        // A token is a material, and the region's operators may need one.
        await tester.pumpWidget(const SizedBox());
        await pump(tester, '/items/p_char_4244_tocka', size: size);
        expect(find.text('冻河的信物'), findsWidgets);
        expect(find.byType(ItemPenguinSection), findsNothing);
        expect(find.byType(ItemUsesSection), findsNothing);

        // One the region has shows neither the badge nor the line.
        await tester.pumpWidget(const SizedBox());
        await pump(tester, '/items/30012', size: size);
        expect(find.byKey(const Key('item-ahead')), findsNothing);
        expect(find.byType(UnreleasedBadge), findsNothing);
        expect(find.byType(ItemUsesSection), findsOneWidget);
      });
    });
  }

  test('the switch falls with the setting and with the region', () {
    final on = StateProvider<bool>((ref) => true);
    final container = ProviderContainer(
      overrides: [
        includeUnreleasedProvider.overrideWith((ref) => ref.watch(on)),
      ],
    );
    addTearDown(container.dispose);
    container.listen(itemFiltersProvider, (_, __) {});
    void set() => container
        .read(itemFiltersProvider.notifier)
        .update((filters) => filters.copyWith(aheadOnly: true));
    bool value() => container.read(itemFiltersProvider).aheadOnly;

    set();
    expect(value(), isTrue);
    container.read(regionProvider.notifier).state = RegionCode.jp;
    expect(value(), isFalse);
    set();
    container.read(on.notifier).state = false;
    container.read(includeUnreleasedProvider);
    expect(value(), isFalse);
  });
}
