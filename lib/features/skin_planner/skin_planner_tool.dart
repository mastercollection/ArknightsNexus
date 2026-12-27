import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';
import 'skin_planner_screen.dart';

const skinPlannerTool = NexusTool(
  id: 'skin_planner',
  slug: 'skin-planner',
  group: NexusToolGroup.planners,
  icon: Icons.shopping_bag_outlined,
  routes: skinPlannerRoutes,
  order: 40,
);

/// Routes under `/tools/skin-planner`, written with absolute paths like the routes
/// in `router.dart`.
List<RouteBase> skinPlannerRoutes(NexusPageBuilder page) => [
      GoRoute(
        path: '/tools/skin-planner',
        name: SkinPlannerScreen.routeName,
        pageBuilder: (context, state) => page(state, const SkinPlannerScreen()),
      ),
    ];
