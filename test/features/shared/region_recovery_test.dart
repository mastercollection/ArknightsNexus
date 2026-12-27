import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/recruit_data.dart';
import 'package:arknight_nexus/domain/region_reference.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/sync_status.dart';
import 'package:arknight_nexus/features/shared/region_operator_counts.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/features/shared/region_sync.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/repositories/memory_region_cache_repository.dart';
import 'package:arknight_nexus/repositories/region_cache_repository.dart';
import 'package:arknight_nexus/services/operator_service.dart';
import 'package:arknight_nexus/services/region_sync_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/noop_app_logger.dart';

/// The providers that read the region's data against the app's own
/// readiness check (`regionReadinessProvider` is not overridden), which is
/// what tells them that a later check brought data.
void main() {
  late MemoryRegionCacheRepository cache;
  late _DownloadingSync sync;
  late ProviderContainer container;
  late List<int> revisions;

  setUp(() {
    cache = MemoryRegionCacheRepository();
    sync = _DownloadingSync(cache);
    container = ProviderContainer(
      overrides: [
        appLoggerProvider.overrideWithValue(NoopAppLogger()),
        regionCacheRepositoryProvider.overrideWithValue(cache),
        regionSyncServiceProvider.overrideWithValue(sync),
      ],
    );
    addTearDown(container.dispose);
    revisions = [];
    container.listen(
      dataRevisionProvider,
      (_, next) => revisions.add(next),
    );
  });

  /// The shell, the home page and a tool screen keep these alive from the
  /// start, which runs the session's first check.
  ///
  /// The listeners matter: the revision is bumped while the provider that
  /// asked for the check is still loading, and Riverpod reloads such a
  /// provider by itself only when something listens to it. A screen always
  /// does; a bare `container.read(provider.future)` would wait for ever.
  void start() {
    void ignore(Object error, StackTrace stackTrace) {}
    container.listen(regionSnapshotProvider, (_, __) {});
    container.listen(regionEnsureProvider, (_, __) {}, onError: ignore);
    container.listen(regionSyncStatusProvider, (_, __) {}, onError: ignore);
    container.listen(
      regionOperatorCountsProvider,
      (_, __) {},
      onError: ignore,
    );
  }

  Future<void> expectNoData() async {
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
    expect(await container.read(regionSyncStatusProvider.future), isNull);
    // The operator service checks again by itself and passes the failure on.
    await expectLater(
      container.read(
          regionOperatorCountsOfProvider(container.read(regionProvider))
              .future),
      throwsStateError,
    );
  }

  Future<void> expectData() async {
    expect(
      (await container.read(
              regionSnapshotOfProvider(container.read(regionProvider)).future))!
          .region,
      RegionCode.kr,
    );
    expect(
      (await container.read(
              recruitDataOfProvider(container.read(regionProvider)).future))
          .tags
          .single
          .name,
      'Tag',
    );
    expect(
      (await container.read(
              regionReferenceOfProvider(container.read(regionProvider)).future))
          .rooms,
      {'CONTROL': 'Room'},
    );
    expect(
      (await container.read(regionSyncStatusProvider.future))!.isReady,
      isTrue,
    );
    expect(
      await container.read(
          regionOperatorCountsOfProvider(container.read(regionProvider))
              .future),
      const RegionOperatorCounts(native: 1, unreleased: 0),
    );
  }

  test('a later check that brings the data reloads what an offline start left',
      () async {
    sync.fail = true;
    start();
    await expectNoData();
    final failedChecks = sync.ensured.length;
    expect(revisions, isEmpty);

    // Back online, another screen asks for the region's data: its check
    // downloads the region.
    sync.fail = false;
    final operators = await container
        .read(operatorServiceProvider)
        .listOperators(const OperatorQuery(region: RegionCode.kr));
    expect(operators, hasLength(1));

    await expectData();
    // One bump, and no check or download beyond the one that succeeded.
    expect(revisions, [1]);
    expect(sync.ensured, hasLength(failedChecks + 1));
    expect(sync.downloads, 1);

    // Nothing keeps reloading afterwards.
    await pumpEventQueue();
    await expectData();
    expect(revisions, [1]);
    expect(sync.ensured, hasLength(failedChecks + 1));
  });

  test('the retry of an empty state reloads the other providers too', () async {
    sync.fail = true;
    start();
    await expectNoData();
    final failedChecks = sync.ensured.length;

    sync.fail = false;
    container.invalidate(regionSnapshotOfProvider);

    await expectData();
    expect(revisions, [1]);
    expect(sync.ensured, hasLength(failedChecks + 1));
    expect(sync.downloads, 1);
  });

  test('the retry reaches a screen that watches only a block', () async {
    // A recruitment screen: nothing but it listens, and to the block only.
    sync.fail = true;
    final blocks = <RecruitData>[];
    container.listen(recruitDataProvider, (_, next) {
      final value = next.valueOrNull;
      if (!next.isLoading && value != null) {
        blocks.add(value);
      }
    });
    await pumpEventQueue();
    expect(blocks.single.isUsable, isFalse);

    sync.fail = false;
    container.invalidate(regionSnapshotOfProvider);
    await pumpEventQueue();

    expect(blocks.last.tags.single.name, 'Tag');
    expect(revisions, [1]);
    expect(sync.ensured, [RegionCode.kr, RegionCode.kr]);
    expect(sync.downloads, 1);
  });

  test('a first check that succeeds bumps nothing', () async {
    start();
    await expectData();

    expect(revisions, isEmpty);
    expect(sync.ensured, [RegionCode.kr]);
  });

  test('a failed check that serves the cache bumps nothing', () async {
    await sync.install(RegionCode.kr);
    sync.fail = true;
    start();

    await expectData();
    await container
        .read(operatorServiceProvider)
        .listOperators(const OperatorQuery(region: RegionCode.kr));

    expect(revisions, isEmpty);
    expect(sync.ensured, [RegionCode.kr]);
  });

  test('a check that keeps failing bumps nothing', () async {
    sync.fail = true;
    start();
    await expectNoData();

    await expectLater(
      container
          .read(operatorServiceProvider)
          .listOperators(const OperatorQuery(region: RegionCode.kr)),
      throwsStateError,
    );

    await expectNoData();
    expect(revisions, isEmpty);
    expect(sync.downloads, 0);
  });

  test('a manual sync after a failed check ends with the data', () async {
    sync.fail = true;
    start();
    await expectNoData();
    final failedChecks = sync.ensured.length;

    sync.fail = false;
    expect(
      await container.read(regionSyncControllerProvider.notifier).sync(),
      isNull,
    );

    await expectData();
    await pumpEventQueue();
    // The sync's own bump, then the one of the check that follows it; the
    // check finds the data current and downloads nothing.
    expect(revisions, [1, 2]);
    expect(sync.ensured, hasLength(failedChecks + 1));
    expect(sync.downloads, 1);
  });

  test('another region recovers on its own', () async {
    sync.fail = true;
    start();
    await expectNoData();

    sync.fail = false;
    container.read(regionProvider.notifier).state = RegionCode.en;
    expect(
      (await container.read(
              regionSnapshotOfProvider(container.read(regionProvider)).future))!
          .region,
      RegionCode.en,
    );
    // Its first check succeeded, so nothing was stale.
    expect(revisions, isEmpty);

    container.read(regionProvider.notifier).state = RegionCode.kr;
    await expectData();
    expect(sync.downloads, 2);
  });
}

/// A sync whose check downloads a region that has no data, like the real
/// ones.
class _DownloadingSync implements RegionSyncService {
  _DownloadingSync(this._cache);

  final RegionCacheRepository _cache;
  final ensured = <RegionCode>[];
  int downloads = 0;
  bool fail = false;

  Future<void> install(RegionCode region) async {
    final fetchedAt = DateTime.utc(2026, 5, 17);
    const version = DataVersion(versionControl: '1');
    await _cache.writeSnapshot(
      RegionSnapshot(
        schemaVersionValue: RegionSnapshot.schemaVersion,
        region: region,
        sourceRevision: 'etag',
        sourceVersion: version,
        fetchedAt: fetchedAt,
        recruit: const RecruitData(
          tags: [RecruitTag(id: 1, name: 'Tag')],
          pool: [RecruitPoolEntry(operatorId: 'char_1', rarity: 3)],
        ),
        reference: const RegionReference(rooms: {'CONTROL': 'Room'}),
      ),
    );
    await _cache.writeSummary(
      RegionSummarySnapshot(
        schemaVersionValue: RegionSnapshot.schemaVersion,
        region: region,
        sourceRevision: 'etag',
        sourceVersion: version,
        fetchedAt: fetchedAt,
        operators: const [
          OperatorSummary(
            id: 'char_1',
            name: 'Operator',
            rarity: 6,
            profession: 'CASTER',
            branch: 'splashcaster',
            thumbnailHue: 0,
          ),
        ],
      ),
    );
    await _cache.writeStatus(
      RegionSyncStatus(region: region, operatorCount: 1, isReady: true),
    );
  }

  Future<SyncResult> _fresh(RegionCode region) async {
    if (fail) {
      throw StateError('offline');
    }
    if (await _cache.readSnapshot(region) == null) {
      downloads += 1;
      await install(region);
    }
    return SyncResult(
      region: region,
      sourceRevision: 'etag',
      sourceVersion: '1',
      updatedAt: '2026-05-17T00:00:00.000Z',
      operatorCount: 1,
      status: 'success',
    );
  }

  @override
  Future<SyncResult> ensureRegionFresh(RegionCode region) {
    ensured.add(region);
    return _fresh(region);
  }

  @override
  Stream<SyncStatus> syncRegion(RegionCode region) async* {
    yield SyncStatus(region: region, phase: SyncPhase.downloading);
    await _fresh(region);
    yield SyncStatus(region: region, phase: SyncPhase.complete);
  }

  @override
  Future<RegionSyncStatus?> getRegionSyncStatus(RegionCode region) =>
      _cache.readStatus(region);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
