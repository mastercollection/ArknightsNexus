import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';

const skinsTool = NexusTool(
  id: 'skins',
  slug: 'skins',
  group: NexusToolGroup.reference,
  icon: Icons.checkroom_outlined,
  routes: skinsRoutes,
  order: 30,
);

/// Routes under `/tools/skins`, written with absolute paths like the routes
/// in `router.dart`. The stub has none.
List<RouteBase> skinsRoutes(NexusPageBuilder page) => const [];

/// The gallery with the outfits of one operator.
String skinsOperatorPath(String operatorId) =>
    '/tools/skins?operator=${Uri.encodeComponent(operatorId)}';
