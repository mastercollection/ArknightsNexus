import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/app/router.dart';
import 'package:arknight_nexus/app/theme.dart';
import 'package:arknight_nexus/features/search/search_entry.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/features/tools/tool_registry.dart';
import 'package:arknight_nexus/repositories/memory_region_cache_repository.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../features/home/home_test_support.dart';
import 'fake_diagnostics_service.dart';
import 'fake_image_cache_service.dart';
import 'fake_pack_service.dart';
import 'noop_app_logger.dart';

/// Pumps the app shell with [tool] registered at [location] in a window of
/// [size]. [overrides] are added after the defaults (fake services, a
/// `nexusToolsProvider` override with [tool] and [otherTools]).
///
/// [location] is opened the way a deep link is, with no page below it, and
/// defaults to the tool's first page (the hub when the tool is unavailable).
/// [settle] false pumps one frame only, for pages that keep animating
/// (a loading state); [pumpToolFrames] then lets the page appear.
Future<void> pumpTool(
  WidgetTester tester, {
  required NexusTool tool,
  String? location,
  Size size = const Size(1440, 900),
  List<Override> overrides = const [],
  List<NexusTool> otherTools = const [],
  bool settle = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final tools = [tool, ...otherTools];
  // The router starts on the platform's route when it is not `/`.
  tester.platformDispatcher.defaultRouteNameTestValue =
      location ?? (tool.available ? tool.path : '/tools');
  addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
  final router = createRouter(tools: tools);
  addTearDown(router.dispose);
  final userData = HomeMemoryUserDataRepository();

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appLoggerProvider.overrideWithValue(NoopAppLogger()),
        // Nothing a page reads may reach the disk or the network: the real
        // services left in place (stages) work on these empty stores.
        regionCacheRepositoryProvider.overrideWithValue(
          MemoryRegionCacheRepository(),
        ),
        userDataRepositoryProvider.overrideWithValue(userData),
        regionSyncServiceProvider.overrideWithValue(
          HomeFakeRegionSyncService(),
        ),
        operatorServiceProvider.overrideWithValue(HomeFakeOperatorService()),
        itemServiceProvider.overrideWithValue(HomeFakeItemService()),
        userDataServiceProvider.overrideWithValue(UserDataService(userData)),
        imageCacheServiceProvider.overrideWithValue(FakeImageCacheService()),
        diagnosticsServiceProvider.overrideWithValue(FakeDiagnosticsService()),
        nexusToolsProvider.overrideWithValue(tools),
        packServiceProvider.overrideWithValue(FakePackService()),
        searchEnabledProvider.overrideWithValue(false),
        ...overrides,
      ],
      child: MaterialApp.router(
        theme: NexusTheme.dark(),
        routerConfig: router,
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

/// Pumps a second of frames: enough for a page to open or a navigation to
/// finish, without waiting for the page to come to rest. For pages that may
/// keep animating (a loading state), where `pumpAndSettle` would time out.
Future<void> pumpToolFrames(WidgetTester tester) async {
  for (var frame = 0; frame < 10; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The router of [pumpTool].
GoRouter toolRouter(WidgetTester tester) =>
    GoRouter.of(tester.element(find.byType(Navigator).first));

/// The location the router of [pumpTool] shows now.
String toolLocation(WidgetTester tester) =>
    toolRouter(tester).routerDelegate.currentConfiguration.uri.toString();

/// The page on top: unlike [toolLocation], this sees a page that was pushed
/// over the one the address names.
String toolTopLocation(WidgetTester tester) =>
    toolRouter(tester).routerDelegate.currentConfiguration.last.matchedLocation;

/// A tool with one page showing `tool:<id>` at `/tools/<id>`, for shell and
/// hub tests, plus an inner page showing `tool:<id>/child` at
/// `/tools/<id>/child`. Its title and summary keys have no strings, so the
/// hub shows the keys.
NexusTool fakeTool(
  String id, {
  bool available = true,
  NexusToolGroup group = NexusToolGroup.reference,
  int order = 0,
}) {
  return NexusTool(
    id: id,
    slug: id,
    group: group,
    icon: Icons.build_outlined,
    available: available,
    order: order,
    routes: (page) => [
      GoRoute(
        path: '/tools/$id',
        pageBuilder: (context, state) => page(state, _FakeToolPage('tool:$id')),
      ),
      GoRoute(
        path: '/tools/$id/child',
        pageBuilder: (context, state) =>
            page(state, _FakeToolPage('tool:$id/child')),
      ),
    ],
  );
}

class _FakeToolPage extends StatelessWidget {
  const _FakeToolPage(this.label);

  final String label;

  @override
  Widget build(BuildContext context) =>
      Material(child: Center(child: Text(label)));
}
