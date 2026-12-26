import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';

const sssTool = NexusTool(
  id: 'sss',
  slug: 'sss',
  group: NexusToolGroup.modes,
  icon: Icons.shield_outlined,
  routes: sssRoutes,
  order: 20,
);

/// Routes under `/tools/sss`, written with absolute paths like the routes
/// in `router.dart`. The stub has none.
List<RouteBase> sssRoutes(NexusPageBuilder page) => const [];

/// Guide of one area.
String sssTowerPath(String towerId) =>
    '/tools/sss/${Uri.encodeComponent(towerId)}';
