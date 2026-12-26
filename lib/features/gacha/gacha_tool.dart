import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';

const gachaTool = NexusTool(
  id: 'gacha',
  slug: 'gacha',
  group: NexusToolGroup.calculators,
  icon: Icons.casino_outlined,
  routes: gachaRoutes,
  order: 40,
);

/// Routes under `/tools/gacha`, written with absolute paths like the routes
/// in `router.dart`. The stub has none.
List<RouteBase> gachaRoutes(NexusPageBuilder page) => const [];

/// The simulator with one banner chosen.
String gachaPoolPath(String poolId) =>
    '/tools/gacha?pool=${Uri.encodeComponent(poolId)}';
