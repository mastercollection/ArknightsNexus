import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/features/sss/sss_providers.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/normalizers/packs/tower_pack.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/fixtures/packs/tower/tower_fixture.dart';
import '../../support/tool_test_support.dart';
import 'sss_test_support.dart';

/// The pages while the pack loads, when it cannot be loaded, and after the
/// region changes.
void main() {
  // Each page with a text only its content shows.
  for (final (location, content) in [
    ('/tools/sss', '추억 보안 파견'),
    ('/tools/sss/tower_n_09', '알스테리 보안 배지'),
  ]) {
    group(location, () {
      testWidgets('shows that the pack is loading', (tester) async {
        final packs = GatedPackService(RegionCode.kr)
          ..put(RegionCode.kr, towerPack, towerFixtureData());
        await pumpSss(tester, location: location, packs: packs, settle: false);
        await pumpToolFrames(tester);

        expect(find.byType(RdToolLoading), findsOneWidget);
        expect(find.text(content), findsNothing);

        packs.gate.complete();
        await tester.pumpAndSettle();
        expect(find.byType(RdToolLoading), findsNothing);
        expect(find.text(content), findsOneWidget);
      });

      testWidgets('loads a pack that failed again on request', (tester) async {
        final packs = FakePackService();
        await pumpSss(tester, location: location, packs: packs);
        expect(find.byType(ToolFailureView), findsOneWidget);

        packs.put(RegionCode.kr, towerPack, towerFixtureData());
        await tester.tap(find.text(sssTestI18n.t('kit.retry')));
        await tester.pumpAndSettle();

        expect(find.byType(ToolFailureView), findsNothing);
        expect(find.text(content), findsOneWidget);
      });

      testWidgets('shows the failure of the region switched to',
          (tester) async {
        final packs = FakePackService()
          ..put(RegionCode.kr, towerPack, towerFixtureData())
          ..fail(RegionCode.en, 'tower', PackUnavailableReason.notPublished);
        await pumpSss(tester, location: location, packs: packs);
        expect(find.text(content), findsOneWidget);

        final region = sssContainer(tester).read(regionProvider.notifier);
        region.state = RegionCode.en;
        await tester.pumpAndSettle();
        expect(find.byType(ToolFailureView), findsOneWidget);
        expect(
          find.text(const NexusI18n(RegionCode.en).t('kit.retry')),
          findsOneWidget,
        );
        expect(find.text(content), findsNothing);

        region.state = RegionCode.kr;
        await tester.pumpAndSettle();
        expect(find.byType(ToolFailureView), findsNothing);
        expect(find.text(content), findsOneWidget);
      });

      testWidgets('waits for the region switched to', (tester) async {
        final packs = GatedPackService(RegionCode.en)
          ..put(RegionCode.kr, towerPack, towerFixtureData())
          ..put(RegionCode.en, towerPack, towerFixtureData());
        await pumpSss(tester, location: location, packs: packs);
        expect(find.text(content), findsOneWidget);

        sssContainer(tester).read(regionProvider.notifier).state =
            RegionCode.en;
        await pumpToolFrames(tester);
        expect(find.byType(RdToolLoading), findsOneWidget);
        expect(find.text(content), findsNothing);

        packs.gate.complete();
        await tester.pumpAndSettle();
        expect(find.byType(RdToolLoading), findsNothing);
        expect(find.text(content), findsOneWidget);
      });

      testWidgets('keeps the data when a reload after a sync fails',
          (tester) async {
        final packs = FakePackService()
          ..put(RegionCode.kr, towerPack, towerFixtureData());
        await pumpSss(tester, location: location, packs: packs);

        packs.fail(RegionCode.kr, 'tower', PackUnavailableReason.network);
        sssContainer(tester).read(dataRevisionProvider.notifier).state++;
        await tester.pumpAndSettle();

        expect(packs.loads, hasLength(2));
        expect(find.byType(ToolFailureView), findsNothing);
        expect(find.text(content), findsOneWidget);
      });
    });
  }

  test('looks nothing up in the region before', () async {
    final snapshots = {
      for (final region in [RegionCode.kr, RegionCode.en])
        region: RegionSnapshot(
          schemaVersionValue: RegionSnapshot.schemaVersion,
          region: region,
          sourceRevision: '',
          sourceVersion: const DataVersion(versionControl: '1'),
          fetchedAt: DateTime.utc(2026),
          items: [
            ItemEntry(
              itemId: '30054',
              name: region.value,
              description: '',
              rarity: 'TIER_3',
              iconId: '30054',
              sortId: 0,
              usage: '',
              obtainApproach: '',
              classifyType: 'MATERIAL',
              itemType: 'MATERIAL',
            ),
          ],
        ),
    };
    final container = ProviderContainer(
      overrides: [
        regionSnapshotProvider
            .overrideWith((ref) async => snapshots[ref.watch(regionProvider)]),
      ],
    );
    addTearDown(container.dispose);
    final names = <String?>[];
    container.listen(
      sssLookupProvider,
      (_, lookup) => names.add(lookup.items['30054']?.name),
      fireImmediately: true,
    );
    await container.pump();
    await pumpEventQueue();
    expect(names, [null, 'kr']);

    container.read(regionProvider.notifier).state = RegionCode.en;
    expect(container.read(sssLookupProvider).items, isEmpty);
    await pumpEventQueue();
    expect(names.last, 'en');
  });
}
