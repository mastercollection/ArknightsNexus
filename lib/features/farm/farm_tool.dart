import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';

const farmTool = NexusTool(
  id: 'farm',
  slug: 'farm',
  group: NexusToolGroup.calculators,
  icon: Icons.agriculture_outlined,
  routes: farmRoutes,
  order: 20,
);

/// Routes under `/tools/farm`, written with absolute paths like the routes
/// in `router.dart`. The stub has none.
List<RouteBase> farmRoutes(NexusPageBuilder page) => const [];

/// The farming page, opened on one material.
String farmItemPath(String itemId) =>
    '/tools/farm?item=${Uri.encodeComponent(itemId)}';
