import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/http/package_http_client.dart';
import '../core/logging/app_logger.dart';
import '../domain/account_profile.dart';
import '../repositories/blob_store.dart';
import '../repositories/region_cache_repository.dart';
import '../repositories/user_data_repository.dart';
import '../services/account/account_proxy_client.dart';
import '../services/image_cache_service.dart';
import '../services/image_export_service.dart';
import '../services/diagnostics_service.dart';
import '../services/item_service.dart';
import '../services/operator_service.dart';
import '../services/pack_service.dart';
import '../services/penguin_stats_service.dart';
import '../services/plan_cost_service.dart';
import '../services/published_manifest_source.dart';
import '../services/published_snapshot_sync_service.dart';
import '../services/region_readiness.dart';
import '../services/region_sync_service.dart';
import '../services/stage_service.dart';
import '../services/user_data_file_service.dart';
import '../services/user_data_service.dart';
import 'browser_history.dart';
import 'platform_providers_web.dart'
    if (dart.library.io) 'platform_providers_io.dart' as platform;

final appLoggerProvider = Provider<AppLogger>(platform.createAppLogger);

final browserHistoryProvider = Provider<BrowserHistory>(
  (ref) => platform.createBrowserHistory(),
);

final regionCacheRepositoryProvider = Provider<RegionCacheRepository>(
  platform.createRegionCacheRepository,
);

final userDataRepositoryProvider = Provider<UserDataRepository>(
  platform.createUserDataRepository,
);

final regionReadinessProvider = Provider<RegionReadiness>((ref) {
  var disposed = false;
  ref.onDispose(() => disposed = true);
  return RegionReadiness(
    ref.watch(regionSyncServiceProvider),
    ref.watch(appLoggerProvider),
    cache: ref.watch(regionCacheRepositoryProvider),
    // A check failed without a cache (a first start offline) and a later
    // one went through: whatever kept "no data" from the failure reloads.
    // Those reloads find the region checked, so they start no other check.
    onRecovered: (_) {
      if (!disposed) {
        ref.read(dataRevisionProvider.notifier).state++;
      }
    },
  );
});

final operatorServiceProvider = Provider<OperatorService>((ref) {
  return EnsuringOperatorService(
    CachedOperatorService(ref.watch(regionCacheRepositoryProvider)),
    ref.watch(regionReadinessProvider),
  );
});

final itemServiceProvider = Provider<ItemService>((ref) {
  return EnsuringItemService(
    CachedItemService(
      ref.watch(regionCacheRepositoryProvider),
      userDataRepository: ref.watch(userDataRepositoryProvider),
    ),
    ref.watch(regionReadinessProvider),
  );
});

final stageServiceProvider = Provider<StageService>((ref) {
  final httpClient = PackageHttpClient();
  ref.onDispose(httpClient.close);
  return EnsuringStageService(
    CachedStageService(
      ref.watch(regionCacheRepositoryProvider),
      httpClient,
      packs: ref.watch(packServiceProvider),
    ),
    ref.watch(regionReadinessProvider),
  );
});

final regionSyncServiceProvider = Provider<RegionSyncService>((ref) {
  final httpClient = PackageHttpClient();
  ref.onDispose(httpClient.close);
  final cache = ref.watch(regionCacheRepositoryProvider);
  return PublishedSnapshotSyncService(
    httpClient: httpClient,
    cache: cache,
    logger: ref.watch(appLoggerProvider),
    baseUri: platform.publishedDataBaseUri(),
    fallback: platform.createRawRegionSync(httpClient, cache),
    manifestSource: ref.watch(publishedManifestSourceProvider),
  );
});

/// Disk on native builds, memory on the web: for data a feature can download
/// again (pack files, the Penguin Statistics matrix).
final blobStoreProvider = Provider<BlobStore>(platform.createBlobStore);

/// The published manifest, shared by the snapshot sync (which refreshes it
/// on every check) and the data packs (which read what the sync saw).
final publishedManifestSourceProvider = Provider<PublishedManifestSource>((
  ref,
) {
  final httpClient = PackageHttpClient();
  ref.onDispose(httpClient.close);
  return PublishedManifestSource(
    httpClient: httpClient,
    baseUri: platform.publishedDataBaseUri(),
  );
});

/// Makes no request until a feature loads a pack.
final packServiceProvider = Provider<PackService>((ref) {
  final httpClient = PackageHttpClient();
  ref.onDispose(httpClient.close);
  return CachedPackService(
    httpClient: httpClient,
    manifest: ref.watch(publishedManifestSourceProvider),
    store: ref.watch(blobStoreProvider),
    logger: ref.watch(appLoggerProvider),
  );
});

final planCostServiceProvider = Provider<PlanCostService>((ref) {
  return const DartPlanCostService();
});

final userDataServiceProvider = Provider<UserDataService>((ref) {
  return UserDataService(ref.watch(userDataRepositoryProvider));
});

final imageCacheServiceProvider = Provider<ImageCacheService>((ref) {
  final httpClient = PackageHttpClient();
  ref.onDispose(httpClient.close);
  return platform.createImageCacheService(
    ref,
    httpClient,
    ref.watch(appLoggerProvider),
  );
});

final penguinStatsServiceProvider = Provider<PenguinStatsService>((ref) {
  final httpClient = PackageHttpClient();
  ref.onDispose(httpClient.close);
  return DartPenguinStatsService(httpClient: httpClient);
});

final diagnosticsServiceProvider = Provider<DiagnosticsService>(
  platform.createDiagnosticsService,
);

/// Bumped so screens reload their cached data: after a manual region sync,
/// after an import, and when a region's readiness check goes through after
/// an earlier one had failed without a cache ([regionReadinessProvider]).
final dataRevisionProvider = StateProvider<int>((ref) => 0);

/// Bumped with [dataRevisionProvider] when a user data file is imported: what
/// the session holds of the file read before is then void. State that a sync
/// must not touch watches this one alone.
final userDataRevisionProvider = StateProvider<int>((ref) => 0);

final userDataFileServiceProvider = Provider<UserDataFileService>((ref) {
  return platform.createUserDataFileService();
});

/// Saves a picture made in the app (`capturePng`) where the user wants it.
final imageExportServiceProvider = Provider<ImageExportService>((ref) {
  return platform.createImageExportService();
});

/// The imported game account; reloads with [dataRevisionProvider], which an
/// import or a user data import bumps.
final accountProfileProvider = FutureProvider<AccountProfile?>((ref) {
  ref.watch(dataRevisionProvider);
  return ref.watch(userDataServiceProvider).getAccount();
});

/// Whether this build can sign in to game accounts. The game servers send
/// no CORS headers, so the web build signs in through the account proxy
/// (`NEXUS_ACCOUNT_PROXY_URL`) and has no import without one.
const accountImportSupported = !bool.fromEnvironment('dart.library.js_util') ||
    AccountProxyClient.configured;

/// [accountImportSupported], for tests to override.
final accountImportSupportedProvider =
    Provider<bool>((ref) => accountImportSupported);
