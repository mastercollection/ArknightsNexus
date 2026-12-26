import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';

const modulesTool = NexusTool(
  id: 'modules',
  slug: 'modules',
  group: NexusToolGroup.planners,
  icon: Icons.extension_outlined,
  routes: modulesRoutes,
  order: 10,
);

/// Routes under `/tools/modules`, written with absolute paths like the routes
/// in `router.dart`. The stub has none.
List<RouteBase> modulesRoutes(NexusPageBuilder page) => const [];

/// The missions one stage can complete.
String modulesStagePath(String stageId) =>
    '/tools/modules?stage=${Uri.encodeComponent(stageId)}';

/// The missions of one operator.
String modulesOperatorPath(String operatorId) =>
    '/tools/modules?operator=${Uri.encodeComponent(operatorId)}';
