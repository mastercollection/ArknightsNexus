import 'dart:async';
import 'dart:io';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/gacha.dart';
import 'package:arknight_nexus/features/enemies/enemies_tool.dart';
import 'package:arknight_nexus/features/enemies/enemy_widgets.dart';
import 'package:arknight_nexus/features/events/events_providers.dart';
import 'package:arknight_nexus/features/shared/operator_obtain.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/features/stages/stage_providers.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/normalizers/packs/events_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/gacha_pack.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/fixtures/packs/events/events_fixture.dart';
import '../../support/tool_test_support.dart';
import '../enemies/enemy_test_support.dart';
import '../events/events_test_support.dart';

/// What the pages show when the region changes while they are open: never
/// the data of the region before, whether the new one loads or fails.
void main() {
  Future<void> select(WidgetTester tester, RegionCode region) async {
    ProviderScope.containerOf(tester.element(find.byType(Navigator).first))
        .read(regionProvider.notifier)
        .state = region;
    await pumpToolFrames(tester);
  }

  testWidgets('an event page says that the new region has no pack',
      (tester) async {
    final name = eventsFixtureData().event('act46side')!.name;
    await pumpEvents(tester, location: '/tools/events/act46side');
    expect(find.text(name), findsWidgets);

    await select(tester, RegionCode.en);
    expect(find.text(name), findsNothing);
    expect(find.byType(ToolFailureView), findsOneWidget);

    await select(tester, RegionCode.kr);
    expect(find.text(name), findsWidgets);
    expect(find.byType(ToolFailureView), findsNothing);
  });

  testWidgets('the enemy list loads instead of listing the last region',
      (tester) async {
    final fixture = EnemyFixture.load();
    final gate = Completer<void>();
    await pumpTool(
      tester,
      tool: enemiesTool,
      overrides: [
        ...enemyOverrides(fixture),
        regionSnapshotOfProvider.overrideWith((ref, region) async {
          if (region != RegionCode.kr) {
            await gate.future;
          }
          return fixture.snapshot();
        }),
      ],
    );
    expect(find.byType(EnemyCard), findsWidgets);

    await select(tester, RegionCode.cn);
    expect(find.byType(EnemyCard), findsNothing);
    expect(find.byType(RdToolLoading), findsWidgets);

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byType(EnemyCard), findsWidgets);
  });

  testWidgets('a retry shows that it runs', (tester) async {
    final fixture = EnemyFixture.load();
    var reads = 0;
    final gate = Completer<void>();
    await pumpTool(
      tester,
      tool: enemiesTool,
      overrides: [
        ...enemyOverrides(fixture),
        regionSnapshotOfProvider.overrideWith((ref, _) async {
          if (++reads == 1) {
            return null;
          }
          await gate.future;
          return fixture.snapshot();
        }),
      ],
    );
    final retry = find.byKey(const Key('enemy-no-data-retry'));
    await tester.tap(retry);
    await pumpToolFrames(tester);
    expect(retry, findsNothing);
    expect(find.byType(RdToolLoading), findsWidgets);

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byType(EnemyCard), findsWidgets);
  });

  test('names and flags of the last region go with it', () async {
    final packs = FakePackService()
      ..put(RegionCode.kr, eventsPack, eventsFixtureData())
      ..put(
        RegionCode.kr,
        gachaPack,
        GachaData(
            recruitOnlyIds: const {'char_a'}, festivalIds: const {'char_b'}),
      );
    final container = ProviderContainer(
      overrides: [packServiceProvider.overrideWithValue(packs)],
    );
    addTearDown(container.dispose);
    container
      ..listen(stageZoneNamesProvider, (_, __) {})
      ..listen(operatorObtainFlagsProvider, (_, __) {});
    await pumpEventQueue();
    expect(container.read(stageZoneNamesProvider).events, isNotNull);
    expect(container.read(operatorObtainFlagsProvider).limited, {'char_b'});

    container.read(regionProvider.notifier).state = RegionCode.en;
    await pumpEventQueue();
    expect(container.read(eventsDataProvider).hasError, isTrue);
    expect(container.read(stageZoneNamesProvider).events, isNull);
    expect(container.read(operatorObtainFlagsProvider).limited, isEmpty);
    expect(container.read(operatorObtainFlagsProvider).recruitOnly, isEmpty);
  });

  test('a region that failed is asked again when it is selected again',
      () async {
    final packs = FakePackService()
      ..put(RegionCode.kr, eventsPack, eventsFixtureData());
    final container = ProviderContainer(
      overrides: [packServiceProvider.overrideWithValue(packs)],
    );
    addTearDown(container.dispose);
    container.listen(eventsDataProvider, (_, __) {});
    Future<void> select(RegionCode region) {
      container.read(regionProvider.notifier).state = region;
      return pumpEventQueue();
    }

    await select(RegionCode.en);
    expect(container.read(eventsDataProvider).hasError, isTrue);

    await select(RegionCode.kr);
    packs.put(RegionCode.en, eventsPack, eventsFixtureData());
    await select(RegionCode.en);
    expect(container.read(eventsDataProvider).valueOrNull, isNotNull);
    // What loaded is not loaded again.
    final loads = packs.loads.length;
    await select(RegionCode.kr);
    expect(packs.loads, hasLength(loads));
  });

  test('no retry invalidates the view of the selected region', () {
    // `ref.invalidate(eventsDataProvider)` compiles and does nothing.
    final sources = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File && file.path.endsWith('.dart'))
          (file.path, file.readAsStringSync()),
    ];
    final views = {
      for (final (_, text) in sources)
        for (final match in RegExp(
          r'final (\w+)\s*=\s*ofSelectedRegion',
        ).allMatches(text))
          match.group(1)!,
    };
    expect(views, contains('eventsDataProvider'));
    for (final (path, text) in sources) {
      for (final match
          in RegExp(r'(?:invalidate|refresh)\(\s*(\w+)').allMatches(text)) {
        expect(views, isNot(contains(match.group(1))), reason: path);
      }
    }
  });
}
