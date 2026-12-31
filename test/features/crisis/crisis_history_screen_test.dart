import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/crisis_history.dart';
import 'package:arknight_nexus/features/crisis/crisis_history_providers.dart';
import 'package:arknight_nexus/features/crisis/crisis_tool.dart';
import 'package:arknight_nexus/features/events/events_format.dart';
import 'package:arknight_nexus/features/events/events_providers.dart';
import 'package:arknight_nexus/features/medals/medals_tool.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/normalizers/packs/crisis_history_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/level_index_pack.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_image_cache_service.dart';
import '../../support/fake_pack_service.dart';
import '../../support/fixtures/packs/crisis_history/crisis_history_fixture.dart';
import '../../support/tool_test_support.dart';
import 'crisis_test_support.dart';

const _risk = 'rune_season_1_1';
const _scored = 'crisis_v2_season_3_1';

void main() {
  const kr = NexusI18n(RegionCode.kr);
  final history = crisisHistoryFixtureData(RegionCode.kr);

  Future<void> pump(
    WidgetTester tester, {
    required Size size,
    String location = crisisHistoryPath,
    FakePackService? packs,
    FakeContractStageService? stages,
    RegionCode region = RegionCode.kr,
    List<NexusTool> otherTools = const [],
    List<Override> overrides = const [],
  }) =>
      pumpCrisis(
        tester,
        size: size,
        location: location,
        region: region,
        packs: packs ?? contractPacks(region),
        stages: stages ?? FakeContractStageService(),
        otherTools: otherTools,
        overrides: overrides,
      );

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder text(String key, [Map<String, Object?> values = const {}]) =>
      find.text(kr.t(key, values), skipOffstage: false);

  for (final (label, size) in crisisSizes) {
    group(label, () {
      testWidgets('the tabs take each other\'s place', (tester) async {
        await pump(tester, size: size, location: '/tools');
        toolRouter(tester).go(crisisTool.path);
        await tester.pumpAndSettle();
        await tap(tester, find.byKey(const Key('crisis-tab-history')));
        expect(toolTopLocation(tester), crisisHistoryPath);
        await tap(tester, find.byKey(const Key('crisis-tab-matrix')));
        expect(toolTopLocation(tester), crisisTool.path);
        await tap(tester, find.byKey(const Key('crisis-tab-history')));

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(toolTopLocation(tester), '/tools');
        expect(tester.takeException(), isNull);
      });

      testWidgets('lists the seasons, and leads to a map and back',
          (tester) async {
        final stages = FakeContractStageService();
        await pump(tester, size: size, stages: stages);

        for (final season in history.seasons) {
          final tile = crisisKey('crisis-season-${season.id}');
          expect(
            find.descendant(
              of: tile,
              matching: find.text(season.code, skipOffstage: false),
              skipOffstage: false,
            ),
            findsOneWidget,
          );
          expect(
            find.text(
              formatEventDateRange(season.start, season.end),
              skipOffstage: false,
            ),
            findsOneWidget,
          );
        }
        expect(text('crisis.history.note'), findsOneWidget);

        await tap(tester, crisisKey('crisis-season-$_risk'));
        expect(toolTopLocation(tester), crisisHistorySeasonPath(_risk));
        expect(
          text('crisis.search.contract', {'code': '#1'}),
          findsOneWidget,
        );

        await tap(tester, crisisKey('crisis-map-level_rune_03-01'));
        expect(
          toolTopLocation(tester),
          crisisHistoryMapPath(_risk, 'level_rune_03-01'),
        );
        expect(stages.refs.single.levelId, 'Obt/Rune/level_rune_03-01');
        expect(text('crisis.history.map.note'), findsOneWidget);
        expect(find.byKey(const Key('crisis-map-returns')), findsNothing);

        for (final before in [
          crisisHistorySeasonPath(_risk),
          crisisHistoryPath,
        ]) {
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(toolTopLocation(tester), before);
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('an old season has risk levels, and no rating',
          (tester) async {
        final images = FakeImageCacheService();
        await pump(
          tester,
          size: size,
          location: crisisHistorySeasonPath(_risk),
          overrides: [imageCacheServiceProvider.overrideWithValue(images)],
        );

        for (final level in const [16, 18]) {
          expect(
            text('crisis.history.medal.risk', {'level': level}),
            findsOneWidget,
          );
        }
        expect(text('crisis.history.medal.advanced'), findsOneWidget);
        // The medal of the whole set has no condition of its own.
        expect(
          text('crisis.history.medal.all', {'count': 9}),
          findsOneWidget,
        );
        expect(text('crisis.history.ratings'), findsNothing);
        expect(text('crisis.history.map.main.risk'), findsOneWidget);

        // No picture has come: every medal is there with its placeholder.
        final medals = history.season(_risk)!.medals;
        expect(medals, hasLength(11));
        for (final medal in medals) {
          final row = find.byKey(
            ValueKey('crisis-medal-${medal.id}'),
            skipOffstage: false,
          );
          expect(row, findsOneWidget);
          expect(
            find.descendant(
              of: row,
              matching: find.byType(Icon, skipOffstage: false),
              skipOffstage: false,
            ),
            findsOneWidget,
          );
          expect(images.requestedIds, contains(medal.id));
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('a medal opens in the codex', (tester) async {
        final medal = history.season(_risk)!.medals.first;
        await pump(
          tester,
          size: size,
          location: crisisHistorySeasonPath(_risk),
        );
        await tap(tester, crisisKey('crisis-medal-${medal.id}'));
        // Without the codex there is nothing to open.
        expect(toolTopLocation(tester), crisisHistorySeasonPath(_risk));

        await tester.pumpWidget(const SizedBox());
        await pump(
          tester,
          size: size,
          location: crisisHistorySeasonPath(_risk),
          otherTools: const [medalsTool],
        );
        await tap(tester, crisisKey('crisis-medal-${medal.id}'));
        expect(toolTopLocation(tester), medalsTool.path);
      });

      testWidgets('a later season has the ratings of its scores',
          (tester) async {
        await pump(
          tester,
          size: size,
          location: crisisHistorySeasonPath(_scored),
        );
        expect(text('crisis.history.ratings'), findsOneWidget);
        expect(
          text('crisis.history.rating.from', {'score': 500}),
          findsOneWidget,
        );
        expect(
          text('crisis.history.rating.from', {'score': 0}),
          findsOneWidget,
        );
        expect(
            text('crisis.history.rating.below', {'score': 0}), findsOneWidget);
        expect(text('crisis.history.map.main.scored'), findsOneWidget);
        // Two of its maps are those of the later #1.
        expect(
          text(
            'crisis.history.map.returns',
            {'season': history.season('crisis_v2_season_1_1')!.name},
          ),
          findsNWidgets(2),
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('a map that comes back is the earlier season\'s',
          (tester) async {
        final stages = FakeContractStageService();
        final images = FakeImageCacheService();
        await pump(
          tester,
          size: size,
          location: crisisHistoryMapPath(_scored, 'level_crisis_v2_01-05_b'),
          stages: stages,
          overrides: [imageCacheServiceProvider.overrideWithValue(images)],
        );
        expect(
          stages.refs.single.levelId,
          'Obt/Crisis/V2/level_crisis_v2_01-05',
        );
        expect(images.requestedIds, contains('crisis_v2_01-05'));
        expect(
          text(
            'crisis.history.map.returnNote',
            {'season': history.season('crisis_v2_season_1_1')!.name},
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('season #0 says that nothing names its maps', (tester) async {
        await pump(
          tester,
          size: size,
          location: crisisHistorySeasonPath('rune_season_0_1'),
        );
        expect(text('crisis.history.maps.none'), findsOneWidget);
        expect(text('crisis.medals'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('the maps without a season open from the list',
          (tester) async {
        await pump(tester, size: size);
        expect(crisisKey('crisis-map-level_rune_01-01'), findsOneWidget);
        expect(crisisKey('crisis-map-level_rune_03-01'), findsNothing);
        await tap(tester, crisisKey('crisis-map-level_crisis_v2_01-06'));
        expect(
          toolTopLocation(tester),
          crisisHistoryMapPath(crisisLooseSeasonId, 'level_crisis_v2_01-06'),
        );
        expect(text('crisis.history.map.note'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('without the pack it says so and can try again',
          (tester) async {
        final packs = contractPacks(RegionCode.kr)
          ..fail(
            RegionCode.kr,
            'crisis_history',
            PackUnavailableReason.network,
          );
        await pump(tester, size: size, packs: packs);
        expect(find.byType(ToolFailureView), findsOneWidget);
        int loads() =>
            packs.loads.where((load) => load == 'kr|crisis_history|').length;
        final before = loads();
        await tap(
          tester,
          find.descendant(
            of: find.byType(ToolFailureView),
            matching: text('kit.retry'),
          ),
        );
        expect(loads(), greaterThan(before));
        expect(tester.takeException(), isNull);
      });
    });
  }

  for (final (name, location, found) in [
    (
      'a season',
      crisisHistorySeasonPath(_risk),
      'crisis-map-level_rune_03-01',
    ),
    (
      'a map of a season',
      crisisHistoryMapPath(_scored, 'level_crisis_v2_03-01'),
      null,
    ),
    (
      'the maps without a season',
      crisisHistorySeasonPath(crisisLooseSeasonId),
      'crisis-map-level_rune_01-01',
    ),
    (
      'a map without a season',
      crisisHistoryMapPath(crisisLooseSeasonId, 'level_rune_01-01'),
      null,
    ),
  ]) {
    testWidgets('a retry loads $name once the pack is there', (tester) async {
      final packs = contractPacks(RegionCode.kr, withHistory: false);
      await pump(
        tester,
        size: crisisSizes.first.$2,
        location: location,
        packs: packs,
      );
      expect(find.byType(ToolFailureView), findsOneWidget);

      packs.put(RegionCode.kr, crisisHistoryPack, history);
      await tap(tester, text('kit.retry'));
      expect(find.byType(ToolFailureView), findsNothing);
      expect(
        found == null ? text('crisis.history.map.note') : crisisKey(found),
        findsOneWidget,
      );
    });
  }

  testWidgets('the maps without a season load again once there is an index',
      (tester) async {
    final packs = contractPacks(RegionCode.kr, levels: null);
    await pump(
      tester,
      size: crisisSizes.first.$2,
      location: crisisHistorySeasonPath(crisisLooseSeasonId),
      packs: packs,
    );
    expect(find.byType(ToolFailureView), findsOneWidget);

    for (final MapEntry(key: shard, value: index)
        in crisisHistoryFixtureLevels(contractLevels).entries) {
      packs.put(RegionCode.kr, levelIndexPack, index, shard: shard);
    }
    await tap(tester, text('kit.retry'));
    expect(find.byType(ToolFailureView), findsNothing);
    expect(crisisKey('crisis-map-level_rune_01-01'), findsOneWidget);
  });

  testWidgets('without the level index the seasons are still there',
      (tester) async {
    await pump(
      tester,
      size: crisisSizes.first.$2,
      packs: contractPacks(RegionCode.kr, levels: null),
    );
    expect(crisisKey('crisis-season-$_risk'), findsOneWidget);
    expect(
      find.byType(ToolFailureView, skipOffstage: false),
      findsOneWidget,
    );
  });

  testWidgets('a map of the other seasons can be opened from its address',
      (tester) async {
    await pump(
      tester,
      size: crisisSizes.first.$2,
      location: crisisHistoryMapPath(crisisLooseSeasonId, 'level_rune_01-01'),
    );
    expect(text('crisis.history.map.note'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
      toolTopLocation(tester),
      crisisHistorySeasonPath(crisisLooseSeasonId),
    );
    expect(crisisKey('crisis-map-level_rune_01-01'), findsOneWidget);
  });

  testWidgets('a season opened from its address goes back to the list',
      (tester) async {
    await pump(
      tester,
      size: crisisSizes.first.$2,
      location: crisisHistorySeasonPath(_risk),
    );
    await tester.tap(find.byTooltip(kr.t('kit.back')));
    await tester.pumpAndSettle();
    expect(toolTopLocation(tester), crisisHistoryPath);
    expect(crisisKey('crisis-season-$_risk'), findsOneWidget);
  });

  testWidgets('addresses the region has nothing for lead back', (tester) async {
    for (final (location, title, back) in [
      (
        crisisHistorySeasonPath('nope'),
        'crisis.history.missing.title',
        crisisHistoryPath,
      ),
      (
        crisisHistoryMapPath(_risk, 'level_rune_14-01'),
        'crisis.history.map.missing.title',
        crisisHistorySeasonPath(_risk),
      ),
      (
        crisisHistoryMapPath(crisisLooseSeasonId, 'level_rune_03-01'),
        'crisis.history.map.missing.title',
        crisisHistorySeasonPath(crisisLooseSeasonId),
      ),
    ]) {
      await pump(tester, size: crisisSizes.first.$2, location: location);
      expect(text(title), findsOneWidget, reason: location);
      await tap(
        tester,
        find.descendant(
          of: find.byType(ToolMissingView),
          matching: find.byType(RdButton),
        ),
      );
      expect(toolTopLocation(tester), back);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a season that runs or is to come has a countdown',
      (tester) async {
    final season = history.season('crisis_v2_season_5_1')!;
    for (final (now, prefix) in [
      (season.start - 86400, 'events.status.startsIn'),
      (season.end - 86400, 'events.status.endsIn'),
      (season.end + 1, null),
    ]) {
      await pump(
        tester,
        size: crisisSizes.first.$2,
        location: crisisHistorySeasonPath(season.id),
        overrides: [
          eventsClockProvider.overrideWithValue(
            () => DateTime.fromMillisecondsSinceEpoch(now * 1000),
          ),
        ],
      );
      final chip = find.byType(RdCountdownChip);
      if (prefix == null) {
        expect(chip, findsNothing);
      } else {
        expect(tester.widget<RdCountdownChip>(chip).prefix, kr.t(prefix));
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the seasons are those of the selected region', (tester) async {
    final packs = contractPacks(RegionCode.kr)
      ..put(
        RegionCode.cn,
        crisisHistoryPack,
        crisisHistoryFixtureData(RegionCode.cn),
      );
    await pump(tester, size: crisisSizes.last.$2, packs: packs);
    expect(crisisKey('crisis-season-rune_season_12_1'), findsOneWidget);
    ProviderScope.containerOf(tester.element(find.byType(RdToolPage)))
        .read(regionProvider.notifier)
        .state = RegionCode.cn;
    await tester.pumpAndSettle();
    expect(crisisKey('crisis-season-rune_season_12_1'), findsNothing);
    final cn = crisisHistoryFixtureData(RegionCode.cn);
    expect(find.text(cn.season(_risk)!.name), findsOneWidget);
  });

  test('a map without a name takes the season\'s', () {
    final season = history.season(_scored)!;
    final map = season.map('level_crisis_v2_01-05_b')!;
    final ref = contractLevelRef(map, season: season);
    expect((ref.code, ref.title), ('01-05', season.name));
    expect(contractLevelRef(map).title, isNull);
    expect(map.kind, ContractSeriesKind.scored);
    expect(
      const ContractMap(id: 'level_rune_01-01').kind,
      ContractSeriesKind.risk,
    );
  });
}
