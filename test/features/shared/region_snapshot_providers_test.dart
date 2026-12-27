import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/recruit_data.dart';
import 'package:arknight_nexus/domain/region_reference.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/sync_status.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/repositories/memory_region_cache_repository.dart';
import 'package:arknight_nexus/services/region_readiness.dart';
import 'package:arknight_nexus/services/region_sync_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/noop_app_logger.dart';

void main() {
  late MemoryRegionCacheRepository cache;
  late _FakeSync sync;
  late ProviderContainer container;

  setUp(() {
    cache = MemoryRegionCacheRepository();
    sync = _FakeSync();
    container = ProviderContainer(
      overrides: [
        regionCacheRepositoryProvider.overrideWithValue(cache),
        regionReadinessProvider.overrideWithValue(
          RegionReadiness(sync, NoopAppLogger(), cache: cache),
        ),
      ],
    );
    addTearDown(container.dispose);
  });

  test('gives the selected region\'s snapshot after the readiness check',
      () async {
    await cache.writeSnapshot(_snapshot(RegionCode.kr, version: '1'));

    final snapshot = await container
        .read(regionSnapshotOfProvider(container.read(regionProvider)).future);

    expect(snapshot!.region, RegionCode.kr);
    expect(sync.ensured, [RegionCode.kr]);
    expect(
      (await container.read(
              regionReferenceOfProvider(container.read(regionProvider)).future))
          .rooms,
      {'CONTROL': 'Room 1'},
    );
    expect(
      (await container.read(
              recruitDataOfProvider(container.read(regionProvider)).future))
          .tags
          .single
          .name,
      'Tag 1',
    );
  });

  test('reloads when the region changes', () async {
    await cache.writeSnapshot(_snapshot(RegionCode.kr, version: '1'));
    await cache.writeSnapshot(_snapshot(RegionCode.en, version: '2'));
    expect(
      (await container.read(
              regionSnapshotOfProvider(container.read(regionProvider)).future))!
          .region,
      RegionCode.kr,
    );

    container.read(regionProvider.notifier).state = RegionCode.en;

    expect(
      (await container.read(
              regionSnapshotOfProvider(container.read(regionProvider)).future))!
          .region,
      RegionCode.en,
    );
    expect(
      (await container.read(
              regionReferenceOfProvider(container.read(regionProvider)).future))
          .rooms,
      {'CONTROL': 'Room 2'},
    );
    expect(
      (await container.read(
              recruitDataOfProvider(container.read(regionProvider)).future))
          .tags
          .single
          .name,
      'Tag 2',
    );
    // Each region is checked once.
    expect(sync.ensured, [RegionCode.kr, RegionCode.en]);
  });

  test('reloads when the data revision changes', () async {
    await cache.writeSnapshot(_snapshot(RegionCode.kr, version: '1'));
    expect(
      (await container.read(
              recruitDataOfProvider(container.read(regionProvider)).future))
          .tags
          .single
          .name,
      'Tag 1',
    );

    // A manual sync replaced the snapshot.
    await cache.writeSnapshot(_snapshot(RegionCode.kr, version: '2'));
    expect(
      (await container.read(
              recruitDataOfProvider(container.read(regionProvider)).future))
          .tags
          .single
          .name,
      'Tag 1',
    );
    container.read(dataRevisionProvider.notifier).state++;

    expect(
      (await container.read(
              regionSnapshotOfProvider(container.read(regionProvider)).future))!
          .sourceVersion
          .versionControl,
      '2',
    );
    expect(
      (await container.read(
              recruitDataOfProvider(container.read(regionProvider)).future))
          .tags
          .single
          .name,
      'Tag 2',
    );
    expect(
      (await container.read(
              regionReferenceOfProvider(container.read(regionProvider)).future))
          .rooms,
      {'CONTROL': 'Room 2'},
    );
  });

  test('gives null and empty blocks for a region without data', () async {
    expect(
        await container.read(
            regionSnapshotOfProvider(container.read(regionProvider)).future),
        isNull);
    expect(
      (await container.read(
              regionReferenceOfProvider(container.read(regionProvider)).future))
          .toJson(),
      isEmpty,
    );
    final recruit = await container
        .read(recruitDataOfProvider(container.read(regionProvider)).future);
    expect(recruit.toJson(), isEmpty);
    expect(recruit.isUsable, isFalse);
  });

  test('gives null, not an error, when the check fails without a cache',
      () async {
    sync.fail = true;

    expect(
        await container.read(
            regionSnapshotOfProvider(container.read(regionProvider)).future),
        isNull);
    expect(
      (await container.read(
              recruitDataOfProvider(container.read(regionProvider)).future))
          .isUsable,
      isFalse,
    );
  });

  test('keeps that null until it is invalidated, then checks again', () async {
    sync.fail = true;
    expect(
        await container.read(
            regionSnapshotOfProvider(container.read(regionProvider)).future),
        isNull);
    expect(sync.ensured, [RegionCode.kr]);

    // Back online, nothing checks again by itself. (This readiness has no
    // `onRecovered`; region_recovery_test.dart covers the app's own, which
    // reloads the providers after another screen's check.)
    sync.fail = false;
    await cache.writeSnapshot(_snapshot(RegionCode.kr, version: '1'));
    expect(
        await container.read(
            regionSnapshotOfProvider(container.read(regionProvider)).future),
        isNull);
    expect(
      (await container.read(
              recruitDataOfProvider(container.read(regionProvider)).future))
          .isUsable,
      isFalse,
    );
    expect(sync.ensured, [RegionCode.kr]);

    // The retry of an empty state.
    container.invalidate(regionSnapshotOfProvider);

    expect(
      (await container.read(
              regionSnapshotOfProvider(container.read(regionProvider)).future))!
          .region,
      RegionCode.kr,
    );
    expect(sync.ensured, [RegionCode.kr, RegionCode.kr]);
    expect(
      (await container.read(
              recruitDataOfProvider(container.read(regionProvider)).future))
          .tags
          .single
          .name,
      'Tag 1',
    );
    expect(
      (await container.read(
              regionReferenceOfProvider(container.read(regionProvider)).future))
          .rooms,
      {'CONTROL': 'Room 1'},
    );
  });

  test('serves the cache when the check fails', () async {
    sync.fail = true;
    await cache.writeSnapshot(_snapshot(RegionCode.kr, version: '1'));

    expect(
      (await container.read(
              regionSnapshotOfProvider(container.read(regionProvider)).future))!
          .region,
      RegionCode.kr,
    );
  });
}

RegionSnapshot _snapshot(RegionCode region, {required String version}) {
  return RegionSnapshot(
    schemaVersionValue: RegionSnapshot.schemaVersion,
    region: region,
    sourceRevision: 'etag',
    sourceVersion: DataVersion(versionControl: version),
    fetchedAt: DateTime.utc(2026, 5, 17),
    recruit: RecruitData(
      tags: [RecruitTag(id: 1, name: 'Tag $version')],
      pool: const [RecruitPoolEntry(operatorId: 'char_1', rarity: 3)],
    ),
    reference: RegionReference(rooms: {'CONTROL': 'Room $version'}),
  );
}

/// Only [ensureRegionFresh] matters to the readiness check.
class _FakeSync implements RegionSyncService {
  final ensured = <RegionCode>[];
  bool fail = false;

  @override
  Future<SyncResult> ensureRegionFresh(RegionCode region) async {
    ensured.add(region);
    if (fail) {
      throw StateError('offline');
    }
    return SyncResult(
      region: region,
      sourceRevision: 'etag',
      sourceVersion: '1',
      updatedAt: '2026-05-17T00:00:00.000Z',
      operatorCount: 0,
      status: 'success',
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
