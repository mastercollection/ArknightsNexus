import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';

const dpsTool = NexusTool(
  id: 'dps',
  slug: 'dps',
  group: NexusToolGroup.calculators,
  icon: Icons.speed_outlined,
  routes: dpsRoutes,
  order: 30,
);

/// Routes under `/tools/dps`, written with absolute paths like the routes
/// in `router.dart`. The stub has none.
List<RouteBase> dpsRoutes(NexusPageBuilder page) => const [];

/// The calculator with one operator chosen.
String dpsOperatorPath(String operatorId) =>
    '/tools/dps?operator=${Uri.encodeComponent(operatorId)}';
