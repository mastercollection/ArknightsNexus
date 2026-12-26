import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';
import 'farm_screen.dart';

const farmTool = NexusTool(
  id: 'farm',
  slug: 'farm',
  group: NexusToolGroup.calculators,
  icon: Icons.agriculture_outlined,
  routes: farmRoutes,
  available: true,
  order: 20,
);

/// Routes under `/tools/farm`, written with absolute paths like the routes
/// in `router.dart`.
List<RouteBase> farmRoutes(NexusPageBuilder page) => [
      GoRoute(
        path: '/tools/farm',
        name: FarmScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          FarmScreen(itemId: state.uri.queryParameters['item']),
        ),
      ),
    ];

/// The farming page, opened on one material.
String farmItemPath(String itemId) =>
    '/tools/farm?item=${Uri.encodeComponent(itemId)}';
