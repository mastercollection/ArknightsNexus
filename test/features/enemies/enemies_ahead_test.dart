import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/preview.dart';
import 'package:arknight_nexus/features/enemies/enemies_tool.dart';
import 'package:arknight_nexus/features/enemies/enemy_detail_screen.dart';
import 'package:arknight_nexus/features/enemies/enemy_providers.dart';
import 'package:arknight_nexus/features/enemies/enemy_widgets.dart';
import 'package:arknight_nexus/features/operators/operators_common.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/enemy_service.dart';
import 'package:arknight_nexus/services/normalizers/packs/preview_pack.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/tool_test_support.dart';
import 'enemy_test_support.dart';

/// The enemies of the regions ahead in the list and on their pages. The pack
/// of TW stands for the one of KR: only it has two regions.
void main() {
  final fixture = EnemyFixture.load();
  final total = fixture.codex.entries.length;
  const aheadCount = 8;

  late FakePackService packs;

  setUp(() {
    packs = FakePackService()
      ..put(
        RegionCode.kr,
        previewPack,
        loadEnemiesAhead(),
        shard: PreviewShard.enemies,
      );
  });

  Future<void> pump(
    WidgetTester tester,
    Size size, {
    String? location,
    List<Override> overrides = const [],
    bool settle = true,
  }) =>
      pumpTool(
        tester,
        settle: settle,
        tool: enemiesTool,
        size: size,
        location: location,
        overrides: [
          ...enemyOverrides(fixture),
          packServiceProvider.overrideWithValue(packs),
          ...overrides,
        ],
      );

  String countText(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const Key('enemy-count'))).data!;

  Finder card(String id) => find.byKey(ValueKey(id));
  Finder section(String id) => find.byKey(Key('enemy-section-$id'));

  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      300,
      scrollable: find.descendant(
        of: find.byKey(const Key('enemy-grid')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> search(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
  }

  for (final (name, size) in enemyTestSizes) {
    final wide = size.width >= 1000;
    String joined(List<String> parts) => parts.join(wide ? ' · ' : '\n');

    group(name, () {
      testWidgets('they stand after the archive, counted apart',
          (tester) async {
        await pump(tester, size);
        expect(countText(tester), joined(['적 $total종', '미실장 $aheadCount종']));
        expect(find.byKey(const Key('enemy-ahead')), findsNothing);

        await scrollTo(tester, find.byKey(const Key('enemy-ahead')));
        expect(find.text('미실장 적'), findsOneWidget);
        // Both regions the block takes them from.
        expect(find.text('미실장 · EN'), findsOneWidget);
        expect(find.text('미실장 · CN'), findsOneWidget);
        expect(
          find.descendant(
            of: card('enemy_2142_shsggd'),
            matching: find.widgetWithText(UnreleasedBadge, 'EN'),
          ),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(RegExp('^GB Pure Gold Bar, 미실장 · EN')),
          findsOneWidget,
        );
        // One the region has carries none.
        expect(
          find.descendant(
            of: card('enemy_9018_actrpa'),
            matching: find.byType(UnreleasedBadge),
          ),
          findsNothing,
        );
        await scrollTo(tester, card('enemy_1602_blksnk'));
        expect(find.byType(EnemyCard), findsWidgets);
        expect(card('enemy_19001_akshep'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a card without a picture keeps its size', (tester) async {
        await pump(tester, size);
        // No picture ever loads here: the number stands in for it.
        final own = tester.getSize(
          find
              .descendant(
                of: card('enemy_1007_slime'),
                matching: find.byType(EnemyPortrait),
              )
              .first,
        );
        await scrollTo(tester, card('enemy_10184_pppsbr'));
        final portrait = find.descendant(
          of: card('enemy_10184_pppsbr'),
          matching: find.byType(EnemyPortrait),
        );
        expect(tester.getSize(portrait), own);
        expect(
          find.descendant(of: portrait, matching: find.text('SD1')),
          findsOneWidget,
        );
      });

      testWidgets('the search finds them after the region\'s own',
          (tester) async {
        await pump(tester, size);
        await search(tester, '滴答');
        expect(
          countText(tester),
          joined(['$total종 중 0종', '미실장 1종']),
        );
        expect(card('enemy_10184_pppsbr'), findsOneWidget);
        expect(find.text('조건에 맞는 적이 없습니다'), findsNothing);
      });

      testWidgets('a filter leaves only them', (tester) async {
        await pump(tester, size);
        if (!wide) {
          await tester.tap(find.byKey(const Key('enemy-filter-button')));
          await tester.pumpAndSettle();
        }
        final chip = find.descendant(
          of: find.byKey(const Key('enemy-ahead-only')),
          matching: find.byType(RdChip),
        );
        await tester.ensureVisible(chip);
        await tester.pumpAndSettle();
        await tester.tap(chip);
        await tester.pumpAndSettle();
        expect(countText(tester), '미실장 $aheadCount종');
        // The numbers of the other filters are theirs then.
        expect(
          tester
              .widget<RdFacetChips<String>>(
                find.byKey(const Key('enemy-facet-rank')),
              )
              .facet
              .options
              .map((option) => option.count),
          [4, 1, 3],
        );
        if (!wide) {
          await tester.tapAt(const Offset(10, 10));
          await tester.pumpAndSettle();
        }
        expect(card('enemy_1007_slime'), findsNothing);
        expect(card('enemy_2142_shsggd'), findsOneWidget);

        // Without unreleased content there is no way to switch it off again.
        final container = ProviderScope.containerOf(
          tester.element(find.byKey(const Key('enemy-count'))),
        );
        await container
            .read(userPrefsProvider.notifier)
            .setIncludeUnreleased(false);
        await tester.pumpAndSettle();
        expect(countText(tester), '적 $total종');
        expect(card('enemy_1007_slime'), findsOneWidget);
      });

      testWidgets('without unreleased content nothing of them is there',
          (tester) async {
        final off = includeUnreleasedProvider.overrideWithValue(false);
        await pump(tester, size, overrides: [off]);
        expect(countText(tester), '적 $total종');
        expect(find.byKey(const Key('enemy-ahead-only')), findsNothing);
        await search(tester, '滴答');
        expect(find.byType(EnemyCard), findsNothing);
        expect(packs.loads.where((load) => load.contains('preview')), isEmpty);

        await tester.pumpWidget(const SizedBox());
        await pump(
          tester,
          size,
          location: enemyPath('enemy_10184_pppsbr'),
          overrides: [off],
        );
        expect(find.text('이 적을 찾을 수 없습니다'), findsOneWidget);
        expect(find.text('滴答冰淇淋'), findsNothing);
      });

      testWidgets('a pack that fails leaves the archive and says so',
          (tester) async {
        packs.fail(
          RegionCode.kr,
          previewPack.id,
          PackUnavailableReason.network,
        );
        await pump(tester, size, location: '/tools/enemies?q=slime');
        await search(tester, '원석충');
        expect(countText(tester), '$total종 중 1종');
        expect(card('enemy_1007_slime'), findsOneWidget);
        expect(find.text('미실장 콘텐츠를 불러오지 못했습니다.'), findsOneWidget);

        final before = packs.loads.length;
        await tester.tap(find.byKey(const Key('ahead-retry')));
        await tester.pumpAndSettle();
        expect(packs.loads.length, greaterThan(before));
      });

      testWidgets('while they load it does not say that nothing matches',
          (tester) async {
        final held = HeldPreviewPackService()
          ..put(
            RegionCode.kr,
            previewPack,
            loadEnemiesAhead(),
            shard: PreviewShard.enemies,
          );
        packs = held;
        await pump(
          tester,
          size,
          location: '/tools/enemies?q=SD1',
          settle: false,
        );
        await pumpToolFrames(tester);
        expect(find.byKey(const Key('enemy-ahead-loading')), findsOneWidget);
        expect(find.text('미실장 콘텐츠를 불러오는 중…'), findsOneWidget);
        expect(find.text('조건에 맞는 적이 없습니다'), findsNothing);
        expect(countText(tester), '$total종 중 0종');

        // Only them, none of which is there to be counted.
        final list = ProviderScope.containerOf(
          tester.element(find.byKey(const Key('enemy-count'))),
        ).read(enemiesListControllerProvider)
          ..setAheadOnly(true);
        await pumpToolFrames(tester);
        expect(countText(tester), isEmpty);
        expect(find.byKey(const Key('enemy-ahead-loading')), findsOneWidget);

        // The region's own do not wait.
        list
          ..setAheadOnly(false)
          ..setQuery('원석충');
        await pumpToolFrames(tester);
        expect(card('enemy_1007_slime'), findsOneWidget);
        expect(find.byKey(const Key('enemy-ahead-loading')), findsNothing);

        list.setQuery('SD1');
        held.release();
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('enemy-ahead-loading')), findsNothing);
        expect(card('enemy_10184_pppsbr'), findsOneWidget);

        // Now it is known.
        list.setQuery('nobody has this');
        await tester.pumpAndSettle();
        expect(find.text('조건에 맞는 적이 없습니다'), findsOneWidget);
      });

      testWidgets('the page of one says where it is from', (tester) async {
        await pump(tester, size, location: enemyPath('enemy_1602_blksnk'));
        final detail = find.byType(EnemyDetailView);
        Finder inDetail(Finder matching) =>
            find.descendant(of: detail, matching: matching);

        expect(inDetail(find.text('不死的黑蛇')), findsOneWidget);
        expect(inDetail(find.text('미실장 · CN')), findsOneWidget);
        // Its abilities stay in the language of its region.
        expect(
          inDetail(find.textContaining('怨怒的煽动', findRichText: true)),
          findsWidgets,
        );
        // Compared with the region's own archive, which it is not in.
        await tester.ensureVisible(section('stats'));
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: section('stats'),
            matching: find.textContaining('적 $total종과 비교한 것이며'),
          ),
          findsOneWidget,
        );
        // No stage of the region, and no search for one.
        await tester.ensureVisible(section('appearances'));
        await tester.pumpAndSettle();
        // Some are in no level of their region, so it names none.
        expect(
          tester.widget<Text>(find.byKey(const Key('enemy-stages-ahead'))).data,
          startsWith('스테이지는 이 서버에 실장된 뒤에 표시합니다.'),
        );
        expect(
          packs.loads.where((load) => load.contains('level_index')),
          isEmpty,
        );

        // The enemy its archive shows with it is one of them too.
        final link = find.byKey(const Key('enemy-link-enemy_10263_dsjblk'));
        await tester.ensureVisible(link);
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: link,
            matching: find.widgetWithText(UnreleasedBadge, 'CN'),
          ),
          findsOneWidget,
        );
        await tester.tap(link);
        await tester.pumpAndSettle();
        expect(toolTopLocation(tester), enemyPath('enemy_10263_dsjblk'));
        expect(tester.takeException(), isNull);
      });

      testWidgets('an enemy that does not count is marked on its page',
          (tester) async {
        await pump(tester, size, location: enemyPath('enemy_10231_agpack'));
        expect(find.byKey(const Key('enemy-not-counted')), findsOneWidget);
        expect(find.textContaining('적 수에 넣지 않는 적입니다'), findsOneWidget);

        toolRouter(tester).go(enemyPath('enemy_1007_slime'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('enemy-not-counted')), findsNothing);
        expect(find.byType(UnreleasedBadge), findsNothing);
      });

      testWidgets('one its archive does not list has a page as well',
          (tester) async {
        await pump(tester, size, location: enemyPath('enemy_19001_akshep'));
        expect(
          find.descendant(
            of: find.byType(EnemyDetailView),
            matching: find.text('星术绒绒'),
          ),
          findsOneWidget,
        );
        expect(find.textContaining('게임 도감에 실리지 않은 적'), findsOneWidget);
        expect(find.text('미실장 · CN'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('an id nobody knows waits for the pack, then says so',
          (tester) async {
        await pump(tester, size, location: enemyPath('enemy_0000_nobody'));
        expect(find.text('이 적을 찾을 수 없습니다'), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
        packs.fail(
          RegionCode.kr,
          previewPack.id,
          PackUnavailableReason.network,
        );
        await pump(tester, size, location: enemyPath('enemy_10184_pppsbr'));
        // It may well be one of them: not "not found".
        expect(find.text('이 적을 찾을 수 없습니다'), findsNothing);
        expect(find.text('다시 시도'), findsOneWidget);
      });
    });
  }

  testWidgets('an enemy of the region does not ask for them', (tester) async {
    await pump(
      tester,
      const Size(390, 844),
      location: enemyPath('enemy_1007_slime'),
    );
    expect(
      packs.loads.where((load) => load.contains('|preview|')),
      isEmpty,
    );
  });

  test('another region starts without the switch', () {
    final container = ProviderContainer(
      overrides: [includeUnreleasedProvider.overrideWithValue(true)],
    );
    addTearDown(container.dispose);
    final list = container.read(enemiesListControllerProvider)
      ..setAheadOnly(true);
    expect(list.filters, const EnemyFilters(aheadOnly: true));
    container.read(regionProvider.notifier).state = RegionCode.cn;
    expect(list.filters, const EnemyFilters());
  });

  test('their terms add to the region\'s and never replace one', () async {
    packs.put(
      RegionCode.kr,
      previewPack,
      const PreviewData(
        bySource: {
          'cn': PreviewContent(
            terms: {'ba.new': '新的说明', 'ba.stun': '无法行动'},
          ),
        },
      ),
      shard: PreviewShard.terms,
    );
    final container = ProviderContainer(
      overrides: [
        ...enemyOverrides(fixture),
        packServiceProvider.overrideWithValue(packs),
        includeUnreleasedProvider.overrideWithValue(true),
      ],
    );
    addTearDown(container.dispose);
    container.listen(enemyAheadTermsProvider, (_, __) {});
    await container.read(enemyTermsOfProvider(RegionCode.kr).future);
    await pumpEventQueue();
    final terms = container.read(enemyAheadTermsProvider);
    expect(terms['ba.new'], '新的说明');
    for (final MapEntry(:key, :value) in fixture.terms.entries) {
      expect(terms[key], value);
    }
  });
}
