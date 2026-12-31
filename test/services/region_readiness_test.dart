import 'dart:async';

import 'package:arknight_nexus/core/logging/app_logger.dart';
import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/level_ref.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/domain/sync_status.dart';
import 'package:arknight_nexus/repositories/region_cache_repository.dart';
import 'package:arknight_nexus/services/region_readiness.dart';
import 'package:arknight_nexus/services/region_sync_service.dart';
import 'package:arknight_nexus/services/stage_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('checks each region once per session and shares concurrent checks',
      () async {
    final sync = _CountingSync();
    final readiness = RegionReadiness(sync, _SilentLogger());

    await Future.wait([
      readiness.ensure(RegionCode.kr),
      readiness.ensure(RegionCode.kr),
    ]);
    expect(sync.calls[RegionCode.kr], 1);

    // Later getters reuse the session's check; another region gets its own.
    await readiness.ensure(RegionCode.kr);
    await readiness.ensure(RegionCode.en);
    await readiness.ensure(RegionCode.kr);
    expect(sync.calls, {RegionCode.kr: 1, RegionCode.en: 1});
  });

  test('serves a usable cache when the version check fails', () async {
    final sync = _CountingSync()..fail = true;
    final cache = _SnapshotCache({RegionCode.kr});
    final logger = _RecordingLogger();
    final readiness = RegionReadiness(sync, logger, cache: cache);

    await readiness.ensure(RegionCode.kr);
    await readiness.ensure(RegionCode.kr);

    // Offline: logged once, not retried on every getter.
    expect(sync.calls[RegionCode.kr], 1);
    expect(logger.warnings, hasLength(1));
  });

  test('falls back to the cached sync status without a cache repository',
      () async {
    final sync = _CountingSync()
      ..fail = true
      ..readyRegions.add(RegionCode.kr);
    final readiness = RegionReadiness(sync, _SilentLogger());

    await readiness.ensure(RegionCode.kr);
    await expectLater(readiness.ensure(RegionCode.en), throwsStateError);
  });

  test('surfaces a failed check without a cache and recovers later', () async {
    final sync = _CountingSync()..fail = true;
    final readiness = RegionReadiness(
      sync,
      _SilentLogger(),
      cache: _SnapshotCache(const {}),
    );

    await expectLater(readiness.ensure(RegionCode.kr), throwsStateError);

    sync.fail = false;
    await readiness.ensure(RegionCode.kr);
    await readiness.ensure(RegionCode.kr);
    expect(sync.calls[RegionCode.kr], 2);
  });

  test('reports a check that goes through after a surfaced failure, once',
      () async {
    final sync = _CountingSync()..fail = true;
    final recovered = <RegionCode>[];
    final readiness = RegionReadiness(
      sync,
      _SilentLogger(),
      cache: _SnapshotCache(const {}),
      onRecovered: recovered.add,
    );

    await expectLater(readiness.ensure(RegionCode.kr), throwsStateError);
    await expectLater(readiness.ensure(RegionCode.kr), throwsStateError);
    expect(recovered, isEmpty);

    // Two callers share the check that goes through: one report, made
    // before either of them gets its answer.
    sync.fail = false;
    final seenByCallers = <int>[];
    await Future.wait([
      readiness.ensure(RegionCode.kr).then((_) {
        seenByCallers.add(recovered.length);
      }),
      readiness.ensure(RegionCode.kr).then((_) {
        seenByCallers.add(recovered.length);
      }),
    ]);
    expect(recovered, [RegionCode.kr]);
    expect(seenByCallers, [1, 1]);

    await readiness.ensure(RegionCode.kr);
    expect(recovered, [RegionCode.kr]);
    expect(sync.calls[RegionCode.kr], 3);
  });

  test('reports nothing for a first check that goes through', () async {
    final recovered = <RegionCode>[];
    final readiness = RegionReadiness(
      _CountingSync(),
      _SilentLogger(),
      onRecovered: recovered.add,
    );

    await readiness.ensure(RegionCode.kr);
    await readiness.ensure(RegionCode.kr);

    expect(recovered, isEmpty);
  });

  test('reports nothing when a failed check serves the cache', () async {
    final sync = _CountingSync()..fail = true;
    final recovered = <RegionCode>[];
    final readiness = RegionReadiness(
      sync,
      _SilentLogger(),
      cache: _SnapshotCache({RegionCode.kr}),
      onRecovered: recovered.add,
    );

    await readiness.ensure(RegionCode.kr);
    // The failure of another region is its own.
    await expectLater(readiness.ensure(RegionCode.en), throwsStateError);
    await readiness.ensure(RegionCode.kr);

    expect(recovered, isEmpty);
  });

  test('reports a failed check that finds the data cached after all', () async {
    final sync = _CountingSync()..fail = true;
    final cached = <RegionCode>{};
    final recovered = <RegionCode>[];
    final readiness = RegionReadiness(
      sync,
      _SilentLogger(),
      cache: _SnapshotCache(cached),
      onRecovered: recovered.add,
    );
    await expectLater(readiness.ensure(RegionCode.kr), throwsStateError);

    // Still offline, but the data arrived meanwhile (a check that stored
    // the snapshot and failed afterwards).
    cached.add(RegionCode.kr);
    await readiness.ensure(RegionCode.kr);

    expect(recovered, [RegionCode.kr]);
  });

  test('the stage service waits for the check before every getter', () async {
    const ref = LevelRef(levelId: 'Activities/act9d0/level_act9d0_01');
    final getters = <String, Future<Object?> Function(StageService)>{
      'listStages': (stages) => stages.listStages(RegionCode.kr),
      'stageDetail': (stages) => stages.stageDetail(RegionCode.kr, 'a'),
      'termNames': (stages) => stages.termNames(RegionCode.kr),
      'levelDetail': (stages) => stages.levelDetail(RegionCode.kr, ref),
    };

    for (final MapEntry(key: name, value: getter) in getters.entries) {
      final sync = _CountingSync()..gate = Completer<void>();
      final inner = _RecordingStageService();
      final service = EnsuringStageService(
        inner,
        RegionReadiness(sync, _SilentLogger()),
      );

      final result = getter(service);
      await pumpEventQueue();
      expect(sync.calls[RegionCode.kr], 1, reason: name);
      expect(inner.calls, isEmpty, reason: name);

      sync.gate!.complete();
      await result;
      expect(inner.calls, [name]);
    }
  });

  test('levelDetail passes the level on and surfaces a failed check', () async {
    const ref = LevelRef(levelId: 'Activities/act9d0/level_act9d0_01');
    final inner = _RecordingStageService();
    final sync = _CountingSync();
    final service = EnsuringStageService(
      inner,
      RegionReadiness(sync, _SilentLogger()),
    );

    final detail = await service.levelDetail(RegionCode.kr, ref);
    expect(detail.stageId, ref.levelId);
    expect(inner.levels, [ref]);

    // No cache to fall back to: the failure reaches the caller.
    sync.fail = true;
    await expectLater(
      service.levelDetail(RegionCode.en, ref),
      throwsStateError,
    );
    expect(inner.levels, [ref]);
  });
}

class _RecordingStageService implements StageService {
  final calls = <String>[];
  final levels = <LevelRef>[];

  static const _map = StageMap(width: 0, height: 0);
  static const _options = StageOptions(
    characterLimit: 0,
    maxLifePoint: 0,
    initialCost: 0,
    maxCost: 0,
    costIncreaseTime: 1,
  );

  @override
  Future<List<StageSummary>> listStages(RegionCode region) async {
    calls.add('listStages');
    return const [];
  }

  @override
  Future<StageDetail> stageDetail(RegionCode region, String stageId) async {
    calls.add('stageDetail');
    return StageDetail(stageId: stageId, options: _options, map: _map);
  }

  @override
  Future<Map<String, String>> termNames(RegionCode region) async {
    calls.add('termNames');
    return const {};
  }

  @override
  Future<StageDetail> levelDetail(RegionCode region, LevelRef ref) async {
    calls.add('levelDetail');
    levels.add(ref);
    return StageDetail(stageId: ref.levelId, options: _options, map: _map);
  }
}

class _RecordingLogger extends _SilentLogger {
  final warnings = <String>[];

  @override
  void warning(String message, [Object? error, StackTrace? stackTrace]) {
    warnings.add(message);
  }
}

/// Only [readSnapshot] matters to [RegionReadiness].
class _SnapshotCache implements RegionCacheRepository {
  _SnapshotCache(this.cachedRegions);

  final Set<RegionCode> cachedRegions;

  @override
  Future<RegionSnapshot?> readSnapshot(RegionCode region) async {
    if (!cachedRegions.contains(region)) {
      return null;
    }
    return RegionSnapshot(
      schemaVersionValue: RegionSnapshot.schemaVersion,
      region: region,
      sourceRevision: 'test',
      sourceVersion: const DataVersion(versionControl: '68.2.0'),
      fetchedAt: DateTime.utc(2026, 10, 14),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SilentLogger implements AppLogger {
  @override
  void info(String message) {}

  @override
  void warning(String message, [Object? error, StackTrace? stackTrace]) {}

  @override
  void severe(String message, [Object? error, StackTrace? stackTrace]) {}
}

class _CountingSync implements RegionSyncService {
  final calls = <RegionCode, int>{};
  final readyRegions = <RegionCode>{};
  bool fail = false;

  /// Holds the check open until completed.
  Completer<void>? gate;

  @override
  Future<SyncResult> ensureRegionFresh(RegionCode region) async {
    calls.update(region, (count) => count + 1, ifAbsent: () => 1);
    await gate?.future;
    if (fail) {
      throw StateError('offline');
    }
    return SyncResult(
      region: region,
      sourceRevision: 'test',
      sourceVersion: 'test',
      updatedAt: '2026-10-14T00:00:00Z',
      operatorCount: 0,
      status: 'ready',
    );
  }

  @override
  Future<RegionSyncStatus?> getRegionSyncStatus(RegionCode region) async =>
      readyRegions.contains(region)
          ? RegionSyncStatus(region: region, operatorCount: 1, isReady: true)
          : null;

  @override
  Future<Map<String, String>> getRegionStageCodes(RegionCode region) async =>
      const {};

  @override
  Future<Map<String, String>> getRegionTerms(RegionCode region) async =>
      const {};

  @override
  Stream<SyncStatus> syncRegion(RegionCode region) async* {}
}
