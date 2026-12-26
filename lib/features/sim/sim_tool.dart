import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';

const simTool = NexusTool(
  id: 'sim',
  slug: 'sim',
  group: NexusToolGroup.planners,
  icon: Icons.grid_on_outlined,
  routes: simRoutes,
  order: 20,
);

/// Routes under `/tools/sim`, written with absolute paths like the routes
/// in `router.dart`. The stub has none.
List<RouteBase> simRoutes(NexusPageBuilder page) => const [];

/// The simulator on the map of one stage.
String simPath(String stageId) => '/tools/sim/${Uri.encodeComponent(stageId)}';
