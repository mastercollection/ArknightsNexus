import 'package:arknight_nexus/app/app.dart';
import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/app/router.dart';
import 'package:arknight_nexus/core/storage/key_value_store.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/packs/preview.dart';
import 'package:arknight_nexus/domain/sync_status.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/search/search_entry.dart';
import 'package:arknight_nexus/features/shared/operator_search.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/repositories/key_value_user_data_repository.dart';
import 'package:arknight_nexus/repositories/memory_region_cache_repository.dart';
import 'package:arknight_nexus/services/normalizers/packs/operator_forms_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/preview_pack.dart';
import 'package:arknight_nexus/services/operator_service.dart';
import 'package:arknight_nexus/services/pack_service.dart';
import 'package:arknight_nexus/services/region_readiness.dart';
import 'package:arknight_nexus/services/region_sync_service.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_image_cache_service.dart';
import '../../support/fake_pack_service.dart';
import '../../support/noop_app_logger.dart';
import 'operator_forms_fixture.dart';
import 'operators_list_fixture_test.dart';

const phoneSize = Size(390, 844);
const pcSize = Size(1440, 900);

/// The list fixture's operators; the ones of the forms fixture have their
/// whole detail, the others an empty one.
class FixtureOperatorService implements OperatorService {
  @override
  Future<List<OperatorSummary>> listOperators(OperatorQuery query) async =>
      fixtureOperators();

  @override
  Future<OperatorDetail?> getOperatorDetail(
    RegionCode region,
    String operatorId,
  ) async {
    if (formsFixtureOperators[operatorId] case final detail?) {
      return detail;
    }
    for (final operator in fixtureOperators()) {
      if (operator.id == operatorId) {
        return emptyDetailOf(operator);
      }
    }
    return null;
  }
}

/// A detail with what [operator] has and nothing more.
OperatorDetail emptyDetailOf(OperatorSummary operator) => OperatorDetail(
      id: operator.id,
      name: operator.name,
      codename: operator.codename,
      rarity: operator.rarity,
      profession: operator.profession,
      branch: operator.branch,
      thumbnailHue: operator.thumbnailHue,
      unreleasedSource: operator.unreleasedSource,
      quote: '',
      archetypeDescription: '',
    );

class FixtureSyncService implements RegionSyncService {
  @override
  Future<SyncResult> ensureRegionFresh(RegionCode region) async =>
      const SyncResult(
        region: RegionCode.kr,
        sourceRevision: 'main',
        sourceVersion: 'test',
        updatedAt: '2026-05-17T00:00:00Z',
        operatorCount: 16,
        status: 'success',
      );

  @override
  Future<RegionSyncStatus?> getRegionSyncStatus(RegionCode region) async =>
      null;

  @override
  Future<Map<String, String>> getRegionStageCodes(RegionCode region) async =>
      const {
        'main_08-16': 'JT8-2',
        'main_14-20': '14-22',
        'act44side_02': 'AT-2',
      };

  @override
  Future<Map<String, String>> getRegionTerms(RegionCode region) async =>
      const {};

  @override
  Stream<SyncStatus> syncRegion(RegionCode region) async* {}
}

/// The packs of the forms fixture.
FakePackService formsFixturePacks() => FakePackService()
  ..put(RegionCode.kr, operatorFormsPack, formsFixtureData)
  ..put(
    RegionCode.kr,
    previewPack,
    formsFixtureAhead,
    shard: PreviewShard.modules,
  );

/// The app at [location] with the fixtures' operators and packs. Without
/// [settle] the test pumps itself: a loading state never settles.
Future<ProviderContainer> pumpOperatorsApp(
  WidgetTester tester, {
  required Size size,
  String location = '/operators',
  UserData data = const UserData(),
  PackService? packs,
  List<Override> overrides = const [],
  bool settle = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.defaultRouteNameTestValue = location;
  addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);

  final repository = KeyValueUserDataRepository(MemoryKeyValueStore());
  await repository.write(data);
  final sync = FixtureSyncService();
  final container = ProviderContainer(
    overrides: [
      appLoggerProvider.overrideWithValue(NoopAppLogger()),
      regionReadinessProvider
          .overrideWithValue(RegionReadiness(sync, NoopAppLogger())),
      regionSyncServiceProvider.overrideWithValue(sync),
      regionCacheRepositoryProvider
          .overrideWithValue(MemoryRegionCacheRepository()),
      operatorServiceProvider.overrideWithValue(FixtureOperatorService()),
      userDataServiceProvider.overrideWithValue(UserDataService(repository)),
      imageCacheServiceProvider.overrideWithValue(FakeImageCacheService()),
      regionReferenceOfProvider
          .overrideWith((ref, _) async => fixtureReference()),
      operatorSearchNamesOfProvider
          .overrideWith((ref, _) async => fixtureSearchNames()),
      packServiceProvider.overrideWithValue(packs ?? formsFixturePacks()),
      searchEnabledProvider.overrideWithValue(false),
      ...overrides,
    ],
  );
  addTearDown(container.dispose);
  // A second app of the same test starts from nothing.
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const ArknightNexusApp(),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(seconds: 1));
  }
  return container;
}

/// The page on top, pushed ones included.
String topLocation(ProviderContainer container) => container
    .read(routerProvider)
    .routerDelegate
    .currentConfiguration
    .last
    .matchedLocation;

/// The address the browser shows.
Uri shownAddress(ProviderContainer container) =>
    container.read(routerProvider).routerDelegate.currentConfiguration.uri;

Finder operatorTile(String id) => find.byKey(ValueKey('operator-tile-$id'));
