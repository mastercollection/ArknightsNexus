import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/penguin_matrix.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/events/events_providers.dart';
import 'package:arknight_nexus/features/events/events_tool.dart';
import 'package:arknight_nexus/features/farm/farm_providers.dart';
import 'package:arknight_nexus/features/farm/farm_sources_sheet.dart';
import 'package:arknight_nexus/features/farm/farm_tool.dart';
import 'package:arknight_nexus/features/farm/farm_widgets.dart';
import 'package:arknight_nexus/features/items/item_codex.dart';
import 'package:arknight_nexus/features/items/item_detail_drops.dart';
import 'package:arknight_nexus/features/items/item_format.dart';
import 'package:arknight_nexus/features/items/item_tile.dart';
import 'package:arknight_nexus/features/items/item_usage.dart';
import 'package:arknight_nexus/features/items/items_filter_panel.dart';
import 'package:arknight_nexus/features/items/items_providers.dart';
import 'package:arknight_nexus/features/items/items_screen.dart';
import 'package:arknight_nexus/features/plan/plan_shortage.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/repositories/memory_region_cache_repository.dart';
import 'package:arknight_nexus/services/farming_service.dart';
import 'package:arknight_nexus/services/item_service.dart';
import 'package:arknight_nexus/services/normalizers/packs/events_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/item_extras_pack.dart';
import 'package:arknight_nexus/services/plan_cost_service.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/fake_penguin_stats_service.dart';
import '../../support/fixtures/packs/item_extras/item_extras_fixture.dart';
import '../../support/tool_test_support.dart';
import '../home/home_test_support.dart';
import 'items_test_support.dart';

const _phone = Size(390, 844);
const _pc = Size(1440, 900);

void main() {
  late RegionSnapshot snapshot;
  late HomeMemoryUserDataRepository userData;
  late FakePackService packs;
  late FakeFarmingService farming;

  setUp(() {
    snapshot = loadItemsSnapshot();
    userData = HomeMemoryUserDataRepository(
      const UserData(itemCounts: {'30012': 125}),
    );
    packs = FakePackService()
      ..put(RegionCode.kr, eventsPack, loadItemsEvents())
      ..put(RegionCode.kr, itemExtrasPack, itemExtrasFixtureData());
    farming = FakeFarmingService({
      PenguinServer.kr: loadItemsMatrix(),
      PenguinServer.cn: loadItemsMatrix(server: PenguinServer.cn),
    });
  });

  Future<void> pump(
    WidgetTester tester,
    String location, {
    Size size = _pc,
    ItemFilters? filters,
    PlanShortage? shortage,
    bool toolsAvailable = true,
  }) async {
    final cache = MemoryRegionCacheRepository();
    await cache.writeSnapshot(snapshot);
    await pumpTool(
      tester,
      tool: toolsAvailable ? farmTool : _unavailable(farmTool),
      otherTools: [toolsAvailable ? eventsTool : _unavailable(eventsTool)],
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
        farmingServiceProvider.overrideWithValue(farming),
        farmClockProvider.overrideWithValue(() => itemsFixtureNow),
        eventsClockProvider.overrideWithValue(() => itemsFixtureNow),
        // The other isolate never answers under the test's clock.
        itemUsesOfProvider
            .overrideWith((ref, _) => ItemUses.of(snapshot.operators)),
        if (filters != null) itemFiltersProvider.overrideWith((ref) => filters),
        if (shortage != null)
          planShortageOfProvider.overrideWith((ref, _) async => shortage),
      ],
    );
  }

  /// Taps [finder] after scrolling to it.
  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder tile(String itemId) => find.byKey(ValueKey(itemId));

  test('counts the uses off the UI thread', () async {
    final cache = MemoryRegionCacheRepository();
    await cache.writeSnapshot(snapshot);
    final container = ProviderContainer(
      overrides: [regionCacheRepositoryProvider.overrideWithValue(cache)],
    );
    addTearDown(container.dispose);
    final uses = await container
        .read(itemUsesOfProvider(container.read(regionProvider)).future);
    expect(uses.of('30012'), isNotEmpty);
    expect(
      [for (final use in uses.of('30012')) (use.operatorId, use.total)],
      [
        for (final use in ItemUses.of(snapshot.operators).of('30012'))
          (use.operatorId, use.total),
      ],
    );
  });

  group('item list', () {
    for (final size in [_phone, _pc]) {
      final compact = size == _phone;
      final label = '${size.width.toInt()}px';

      testWidgets('switches from the depot to every item at $label',
          (tester) async {
        await pump(tester, '/items', size: size);
        expect(tile('4001'), findsOneWidget);
        expect(find.text('패키지·보급 상자'), findsNothing);

        await tap(tester, find.byKey(const ValueKey('items-scope-all')));
        expect(find.text('패키지·보급 상자'), findsWidgets);
        // The purchase certificate has no count to edit, LMD has.
        expect(tester.widget<ItemTile>(tile('4001')).onEditCount, isNotNull);
        expect(tester.widget<ItemTile>(tile('4006')).onEditCount, isNull);
        expect(tester.takeException(), isNull);
      });

      testWidgets('combines categories and sources at $label', (tester) async {
        await pump(
          tester,
          '/items',
          size: size,
          filters: const ItemFilters(scope: ItemScope.all),
        );
        if (compact) {
          await tester.tap(find.byKey(const Key('items-filters')));
          await tester.pumpAndSettle();
        }
        Finder choice(String text) => find.descendant(
              of: find.byType(ItemsFilterPanel),
              matching: find.text(text),
            );

        await tap(tester, choice('재료'));
        await tap(tester, choice('칩'));
        await tap(tester, choice('제작 가능'));
        final container = ProviderScope.containerOf(
          tester.element(find.byType(ItemsScreen, skipOffstage: false)),
        );
        final filters = container.read(itemFiltersProvider);
        expect(filters.kinds, {ItemKind.material, ItemKind.chip});
        expect(filters.sources, {ItemSource.craft});
        final result = container.read(itemListProvider).requireValue;
        expect(result.groups, isNotEmpty);
        expect(
          result.groups.every(
            (group) =>
                filters.kinds.contains(group.kind) &&
                group.item.buildingProductList.isNotEmpty,
          ),
          isTrue,
        );

        await tap(tester, choice('초기화'));
        expect(container.read(itemFiltersProvider).activeCount, 0);
        expect(
          container.read(itemFiltersProvider).scope,
          ItemScope.all,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('finds an event item by the name of its event at $label',
          (tester) async {
        await pump(tester, '/items', size: size);
        await tester.enterText(find.byType(TextField), '스툴티페라');
        await tester.pumpAndSettle();
        expect(find.byType(ItemTile), findsNothing);

        // Not in the depot: the empty list offers the others.
        await tap(tester, find.text('모든 아이템에서 찾기 (1)'));
        expect(find.byType(ItemTile), findsOneWidget);
        expect(tile('act17side_token_compass_rep_1'), findsOneWidget);
      });

      testWidgets('marks what the plan lacks at $label', (tester) async {
        await pump(
          tester,
          '/items',
          size: size,
          filters: const ItemFilters(kinds: {ItemKind.skill}),
          shortage: _shortage({'3303': (7, 0)}),
        );
        expect(
          find.text(compact ? '-7' : '7개 부족'),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel(RegExp('7개 부족')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('shows a shortage in the millions whole at $label',
          (tester) async {
        await pump(
          tester,
          '/items',
          size: size,
          filters: const ItemFilters(kinds: {ItemKind.currency}),
          shortage: _shortage({'4001': (9000000, 1234567)}),
        );
        final mark = find.descendant(
          of: tile('4001'),
          matching: find.textContaining('7.8M'),
        );
        expect(mark, findsOneWidget);
        expect(
          tester.renderObject<RenderParagraph>(mark).didExceedMaxLines,
          isFalse,
        );
        final bounds = tester.getRect(tile('4001'));
        final own = tester.getRect(mark);
        expect(own.left, greaterThanOrEqualTo(bounds.left));
        expect(own.right, lessThanOrEqualTo(bounds.right));
        expect(find.bySemanticsLabel(RegExp('7,765,433개 부족')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('marks an unreleased item at $label', (tester) async {
        snapshot = _withUnreleased(snapshot, '3303');
        await pump(
          tester,
          '/items',
          size: size,
          filters: const ItemFilters(
            scope: ItemScope.all,
            kinds: {ItemKind.skill},
          ),
        );
        expect(
          find.descendant(of: tile('3303'), matching: find.text('CN')),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel(RegExp('미실장 · CN')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('fits a low window and a tablet', (tester) async {
      await pump(
        tester,
        '/items',
        size: const Size(1200, 560),
        filters: const ItemFilters(scope: ItemScope.all),
      );
      expect(find.byType(ItemsFilterPanel), findsOneWidget);
      expect(tester.takeException(), isNull);

      tester.view.physicalSize = const Size(800, 1000);
      await tester.pumpAndSettle();
      expect(find.byType(ItemsFilterPanel), findsNothing);
      expect(find.byKey(const Key('items-filters')), findsOneWidget);
      toolRouter(tester).go('/items/30013');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('puts the versions of an item together', (tester) async {
      await pump(
        tester,
        '/items',
        filters: const ItemFilters(
          scope: ItemScope.all,
          kinds: {ItemKind.event},
        ),
      );
      expect(find.text('촬영장 검은 그림자'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('이름이 같은 아이템 2종')),
        findsOneWidget,
      );
    });

    testWidgets('leaves unreleased items out when the setting says so',
        (tester) async {
      snapshot = _withUnreleased(snapshot, '3303');
      userData.data = const UserData(
        prefs: UserPrefs(includeUnreleased: false),
      );
      await pump(
        tester,
        '/items',
        filters: const ItemFilters(scope: ItemScope.all),
      );
      expect(tile('3303'), findsNothing);
      expect(tile('4001'), findsOneWidget);
      // A link still opens the page.
      toolRouter(tester).go('/items/3303');
      await tester.pumpAndSettle();
      expect(find.text('스킬개론 제3권'), findsWidgets);
      expect(find.text('미실장 · CN'), findsOneWidget);
    });

    testWidgets('says why there is no shop filter', (tester) async {
      packs.fail(
        RegionCode.kr,
        itemExtrasPack.id,
        PackUnavailableReason.network,
      );
      await pump(tester, '/items');
      expect(find.text('자격증명서 상점'), findsNothing);
      expect(
        find.text('상점 데이터를 불러오지 못해 상점 필터를 쓸 수 없습니다.'),
        findsOneWidget,
      );
      expect(find.byType(ItemTile), findsWidgets);
    });

    testWidgets('drops choices the depot has no chip for', (tester) async {
      await pump(
        tester,
        '/items',
        filters: const ItemFilters(
          scope: ItemScope.all,
          kinds: {ItemKind.furniture},
          sources: {ItemSource.event},
        ),
      );
      await tap(tester, find.byKey(const ValueKey('items-scope-depot')));
      expect(find.byType(ItemTile), findsWidgets);
    });
  });

  group('item page', () {
    for (final size in [_phone, _pc]) {
      testWidgets('shows a material whole at ${size.width.toInt()}px',
          (tester) async {
        await pump(tester, '/items/30013', size: size);

        // The recipe: room, output, LMD and by-products with their shares.
        expect(find.text('가공소 Lv.2'), findsOneWidget);
        expect(find.text('1회 제작 시 1개'), findsOneWidget);
        expect(find.text('×200'), findsOneWidget);
        expect(find.text('부산물 기본 확률 10%'), findsOneWidget);
        expect(find.text('26.3%'), findsOneWidget);
        // What takes it, and who.
        expect(find.textContaining('오퍼레이터 '), findsWidgets);
        // The stages: measured, and as the game lists them.
        expect(find.byType(FarmStageTile), findsWidgets);
        expect(find.byType(FarmAttribution), findsOneWidget);
        expect(find.byType(ItemDropStagesSection), findsOneWidget);
        expect(find.text('메인 스토리'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets(
          'opens at ${size.width.toInt()}px without the packs and the '
          'matrix', (tester) async {
        packs = FakePackService();
        farming.error = const NetworkFailure('no network');
        await pump(tester, '/items/30013', size: size);

        expect(find.text('가공소 Lv.2'), findsOneWidget);
        expect(find.text('판매 상점'), findsOneWidget);
        expect(find.byType(ToolFailureView), findsOneWidget);
        expect(find.text('Penguin Stats 데이터를 불러오지 못했습니다.'), findsOneWidget);
        expect(find.byType(ItemDropStagesSection), findsOneWidget);
        expect(tester.takeException(), isNull);

        farming.error = null;
        await tap(
          tester,
          find.descendant(
            of: find.byType(ItemPenguinSection),
            matching: find.text('다시 시도'),
          ),
        );
        expect(find.byType(FarmStageTile), findsWidgets);
      });
    }

    for (final size in [_phone, _pc]) {
      testWidgets(
          'opens each Annihilation map by its name at '
          '${size.width.toInt()}px', (tester) async {
        await pump(tester, '/items/4003', size: size);
        expect(find.text('우르수스'), findsOneWidget);
        expect(find.text('체르노보그'), findsOneWidget);
        await tap(tester, find.text('북툰드라 얼어붙은 유령 도시'));
        expect(toolTopLocation(tester), '/stages/camp_r_02');
      });
    }

    for (final size in [_phone, _pc]) {
      testWidgets(
          'the header chips grow with the text at ${size.width.toInt()}px',
          (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.6;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pump(tester, '/items/30012', size: size);
        final label = find.text('재료').first;
        final chip =
            find.ancestor(of: label, matching: find.byType(Container)).first;
        expect(
          tester.getSize(chip).height,
          greaterThan(tester.getSize(label).height),
        );
      });
    }

    testWidgets('names a closed Security Service area', (tester) async {
      await pump(tester, '/items/mod_update_token_1');
      final all = find.text('전체 보기 (4)');
      if (all.evaluate().isNotEmpty) {
        await tap(tester, all);
      }
      expect(find.text('종료된 보안 파견 구역 1'), findsOneWidget);
      expect(find.textContaining('tower_n_'), findsNothing);
    });

    testWidgets('tells items of one name apart', (tester) async {
      await pump(tester, '/items/renamingCard');
      final row = find.descendant(
        of: find.byKey(const Key('item-versions')),
        matching: find.textContaining('유효 기간 180일'),
      );
      await tap(tester, row);
      expect(toolTopLocation(tester), '/items/renamingCard_0_018');
    });

    testWidgets('orders the measured stages by sanity per item',
        (tester) async {
      await pump(tester, '/items/30012');
      List<String> codes() => [
            for (final tile
                in tester.widgetList<FarmStageTile>(find.byType(FarmStageTile)))
              tile.row.penguinStageId,
          ];
      expect(codes().first, 'main_01-07');
      expect(codes()[1], 'tough_10-05');

      await tap(tester, find.byTooltip('정렬'));
      await tester.tap(find.text('이성 효율').last);
      await tester.pumpAndSettle();
      final rows = [
        for (final tile
            in tester.widgetList<FarmStageTile>(find.byType(FarmStageTile)))
          tile.row.sanityPerItem!,
      ];
      expect(rows, [...rows]..sort());
      expect(find.textContaining('추정치'), findsOneWidget);
    });

    testWidgets('keeps the server for every page that shows drops',
        (tester) async {
      await pump(tester, '/items/30012');
      Future<void> choose(String server) async {
        await tap(tester, find.byTooltip('서버'));
        await tester.tap(find.text(server).last);
        await tester.pumpAndSettle();
      }

      await choose('CN');
      expect(userData.data.prefs.penguinServer, PenguinServer.cn);
      expect(find.textContaining('· CN 서버 ·'), findsOneWidget);
      // The region's own server is stored as "follow the region".
      await choose('KR');
      expect(userData.data.prefs.penguinServer, isNull);
      expect(find.textContaining('· KR 서버 ·'), findsOneWidget);
    });

    testWidgets('opens the stage of a drop', (tester) async {
      await pump(tester, '/items/30013');
      await tap(tester, find.byKey(const ValueKey('item-stage-main_02-04')));
      expect(toolTopLocation(tester), '/stages/main_02-04');
    });

    testWidgets('opens the operator who needs it', (tester) async {
      await pump(tester, '/items/30012');
      final row = find.byWidgetPredicate(
        (widget) =>
            widget.key is ValueKey<String> &&
            (widget.key! as ValueKey<String>)
                .value
                .startsWith('item-operator-'),
      );
      await tap(tester, row.first);
      expect(toolTopLocation(tester), startsWith('/operators/char_'));
    });

    testWidgets('leads to the farming page and the sources of a shortage',
        (tester) async {
      await pump(
        tester,
        '/items/30012',
        shortage: _shortage({'30012': (200, 125)}),
      );
      expect(find.text('75개 부족'), findsOneWidget);
      await tap(tester, find.byKey(const Key('item-short')));
      expect(find.byType(FarmSourcesSheet), findsOneWidget);
      expect(
        tester.widget<FarmSourcesSheet>(find.byType(FarmSourcesSheet)).need,
        200,
      );
      expect(find.text('아이템 정보 보기'), findsNothing);
      Navigator.of(tester.element(find.byType(FarmSourcesSheet))).pop();
      await tester.pumpAndSettle();

      await tap(tester, find.byKey(const Key('item-farm')));
      expect(toolTopLocation(tester), '/tools/farm');
    });

    testWidgets('names the event of an event item and links to it',
        (tester) async {
      await pump(tester, '/items/act43side_token_phantom_rep_1');
      expect(find.text('등장 이벤트'), findsOneWidget);
      expect(find.text('진행 중'), findsOneWidget);
      // The other version, told apart by its event.
      expect(find.text('붉게 물든 벨벳'), findsOneWidget);
      // No depot item: nothing to count and nothing to farm.
      expect(find.text('보유'), findsNothing);
      expect(find.byKey(const Key('item-farm')), findsNothing);

      await tap(tester, find.byKey(const ValueKey('item-event-act43sre')));
      expect(toolTopLocation(tester), eventPath('act43sre'));
    });

    testWidgets('links to no tool that is not available', (tester) async {
      await pump(tester, '/items/30012', toolsAvailable: false);
      expect(find.byKey(const Key('item-farm')), findsNothing);
      toolRouter(tester).go('/items/act43side_token_phantom_rep_1');
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const ValueKey('item-event-act43sre')));
      expect(
        toolTopLocation(tester),
        '/items/act43side_token_phantom_rep_1',
      );
    });

    testWidgets('says when the events of an item are unknown', (tester) async {
      packs.fail(RegionCode.kr, eventsPack.id, PackUnavailableReason.network);
      await pump(tester, '/items/act43side_token_phantom');
      expect(find.text('등장 이벤트'), findsOneWidget);
      expect(find.byType(ToolFailureView), findsOneWidget);
    });

    testWidgets('dates a shop offer that has not started', (tester) async {
      await pump(tester, '/items/31104');
      expect(find.text('헤드헌팅 파라미터 모델'), findsOneWidget);
      expect(find.textContaining('정보증명서 · 2027-'), findsOneWidget);
    });

    testWidgets('lists the contents of a pack', (tester) async {
      await pump(tester, '/items/itempack_mod_7');
      expect(find.text('구성품'), findsOneWidget);
      expect(find.text('×8'), findsOneWidget);
      await tap(tester, find.text('뱅가드 칩셋'));
      expect(toolTopLocation(tester), '/items/3212');
    });

    testWidgets('counts the rewards without an item of their own',
        (tester) async {
      await pump(tester, '/items/itempack_gacha_1');
      expect(find.text('그 밖의 보상 1개'), findsOneWidget);
    });

    testWidgets('says when the contents of a pack are unknown', (tester) async {
      packs.fail(
        RegionCode.kr,
        itemExtrasPack.id,
        PackUnavailableReason.network,
      );
      await pump(tester, '/items/itempack_mod_7');
      expect(find.text('구성품'), findsOneWidget);
      expect(find.byType(ToolFailureView), findsOneWidget);
    });

    testWidgets('lists a furniture set, a voucher and a sanity potion',
        (tester) async {
      await pump(tester, '/items/uni_set_guitar');
      expect(find.text('가구 3종'), findsOneWidget);

      toolRouter(tester).go('/items/voucher_chip');
      await tester.pumpAndSettle();
      expect(find.text('선택할 수 있는 아이템'), findsOneWidget);
      expect(find.text('뱅가드 칩'), findsOneWidget);

      toolRouter(tester).go('/items/ap_supply_lt_100');
      await tester.pumpAndSettle();
      expect(find.text('이성 100 · 사용 기한 있음'), findsOneWidget);

      toolRouter(tester).go('/items/renamingCard_0_018');
      await tester.pumpAndSettle();
      expect(find.textContaining('180일 (추정'), findsOneWidget);
    });

    testWidgets('links an operator token to its operator', (tester) async {
      await pump(tester, '/items/p_char_285_medic2');
      await tap(
        tester,
        find.byKey(const ValueKey('item-operator-char_285_medic2')).first,
      );
      expect(toolTopLocation(tester), '/operators/char_285_medic2');
    });

    testWidgets('saves the owned count', (tester) async {
      await pump(tester, '/items/30012');
      await tester.tap(find.text('+'));
      await tester.pumpAndSettle();
      expect(userData.data.itemCounts['30012'], 126);
      expect(find.text('126'), findsOneWidget);
    });
  });
}

NexusTool _unavailable(NexusTool tool) => fakeTool(tool.id, available: false);

/// A plan that needs `(need, owned)` of each item.
PlanShortage _shortage(Map<String, (double, int)> items) => PlanShortage(
      entries: {
        for (final MapEntry(key: id, value: (need, owned)) in items.entries)
          id: PlanShortageEntry(itemId: id, need: need, owned: owned),
      },
    );

/// [snapshot] with [itemId] as content only China has.
RegionSnapshot _withUnreleased(RegionSnapshot snapshot, String itemId) {
  final json = snapshot.toJson();
  return RegionSnapshot.fromJson({
    ...json,
    'items': [
      for (final item in snapshot.items)
        item.itemId == itemId
            ? {...item.toJson(), 'unreleasedSource': 'cn'}
            : item.toJson(),
    ],
  });
}
