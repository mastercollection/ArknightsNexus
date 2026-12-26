import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';
import 'dps_screen.dart';

const dpsTool = NexusTool(
  id: 'dps',
  slug: 'dps',
  group: NexusToolGroup.calculators,
  icon: Icons.speed_outlined,
  routes: dpsRoutes,
  available: true,
  order: 30,
);

/// Routes under `/tools/dps`, written with absolute paths like the routes
/// in `router.dart`.
List<RouteBase> dpsRoutes(NexusPageBuilder page) => [
      GoRoute(
        path: '/tools/dps',
        name: DpsScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          DpsScreen(operatorId: state.uri.queryParameters['operator']),
        ),
      ),
    ];

/// The calculator with one operator chosen.
String dpsOperatorPath(String operatorId) =>
    '/tools/dps?operator=${Uri.encodeComponent(operatorId)}';
