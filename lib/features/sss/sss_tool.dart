import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';
import 'sss_screen.dart';
import 'sss_tower_screen.dart';

const sssTool = NexusTool(
  id: 'sss',
  slug: 'sss',
  group: NexusToolGroup.modes,
  icon: Icons.shield_outlined,
  routes: sssRoutes,
  available: true,
  order: 20,
);

/// Routes under `/tools/sss`, written with absolute paths like the routes
/// in `router.dart`.
List<RouteBase> sssRoutes(NexusPageBuilder page) => [
      GoRoute(
        path: '/tools/sss',
        name: SssScreen.routeName,
        pageBuilder: (context, state) => page(state, const SssScreen()),
      ),
      GoRoute(
        path: '/tools/sss/:towerId',
        name: SssTowerScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          SssTowerScreen(towerId: state.pathParameters['towerId']!),
        ),
      ),
    ];

/// Guide of one area.
String sssTowerPath(String towerId) =>
    '/tools/sss/${Uri.encodeComponent(towerId)}';
