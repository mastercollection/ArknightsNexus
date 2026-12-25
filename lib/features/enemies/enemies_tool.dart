import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';

const enemiesTool = NexusTool(
  id: 'enemies',
  slug: 'enemies',
  group: NexusToolGroup.reference,
  icon: Icons.pest_control_outlined,
  routes: enemiesRoutes,
  order: 10,
);

/// Routes under `/tools/enemies`, written with absolute paths like the routes
/// in `router.dart`. The stub has none.
List<RouteBase> enemiesRoutes(NexusPageBuilder page) => const [];

/// Detail page of one enemy.
String enemyPath(String enemyId) =>
    '/tools/enemies/${Uri.encodeComponent(enemyId)}';
