import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';

const rogueTool = NexusTool(
  id: 'rogue',
  slug: 'rogue',
  group: NexusToolGroup.modes,
  icon: Icons.explore_outlined,
  routes: rogueRoutes,
  order: 10,
);

/// Routes under `/tools/rogue`, written with absolute paths like the routes
/// in `router.dart`. The stub has none.
List<RouteBase> rogueRoutes(NexusPageBuilder page) => const [];

/// Guide of one theme.
String roguePath(String topicId) =>
    '/tools/rogue/${Uri.encodeComponent(topicId)}';
