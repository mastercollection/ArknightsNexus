import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';
import 'gacha_screen.dart';

const gachaTool = NexusTool(
  id: 'gacha',
  slug: 'gacha',
  group: NexusToolGroup.calculators,
  icon: Icons.casino_outlined,
  routes: gachaRoutes,
  available: true,
  order: 40,
);

/// Routes under `/tools/gacha`, written with absolute paths like the routes
/// in `router.dart`. `?pool=<id>` opens it on that banner.
List<RouteBase> gachaRoutes(NexusPageBuilder page) => [
      GoRoute(
        path: '/tools/gacha',
        name: GachaScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          GachaScreen(poolId: state.uri.queryParameters['pool']),
        ),
      ),
    ];

/// The simulator with one banner chosen.
String gachaPoolPath(String poolId) =>
    '/tools/gacha?pool=${Uri.encodeComponent(poolId)}';
