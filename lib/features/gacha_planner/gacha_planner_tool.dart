import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';
import 'gacha_planner_screen.dart';

const gachaPlannerTool = NexusTool(
  id: 'gacha_planner',
  slug: 'gacha-planner',
  group: NexusToolGroup.planners,
  icon: Icons.savings_outlined,
  routes: gachaPlannerRoutes,
  available: true,
  order: 30,
);

/// Routes under `/tools/gacha-planner`, written with absolute paths like the
/// routes in `router.dart`. `?pool=<id>` opens it on that banner.
List<RouteBase> gachaPlannerRoutes(NexusPageBuilder page) => [
      GoRoute(
        path: '/tools/gacha-planner',
        name: GachaPlannerScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          GachaPlannerScreen(poolId: state.uri.queryParameters['pool']),
        ),
      ),
    ];

/// The planner opened on one banner.
String gachaPlannerPoolPath(String poolId) =>
    '/tools/gacha-planner?pool=${Uri.encodeComponent(poolId)}';
