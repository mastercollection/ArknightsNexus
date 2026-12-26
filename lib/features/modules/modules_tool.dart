import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';
import 'modules_screen.dart';

const modulesTool = NexusTool(
  id: 'modules',
  slug: 'modules',
  group: NexusToolGroup.planners,
  icon: Icons.extension_outlined,
  routes: modulesRoutes,
  available: true,
  order: 10,
);

/// Routes under `/tools/modules`, written with absolute paths like the routes
/// in `router.dart`.
List<RouteBase> modulesRoutes(NexusPageBuilder page) => [
      GoRoute(
        path: '/tools/modules',
        name: ModulesScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          ModulesScreen(
            stageId: state.uri.queryParameters['stage'],
            operatorId: state.uri.queryParameters['operator'],
            readyOnly: state.uri.queryParameters['ready'] == '1',
          ),
        ),
      ),
    ];

/// The missions one stage can complete. [readyOnly] starts with those of
/// modules the imported account can unlock now.
String modulesStagePath(String stageId, {bool readyOnly = false}) =>
    '/tools/modules?stage=${Uri.encodeComponent(stageId)}'
    '${readyOnly ? '&ready=1' : ''}';

/// The missions of one operator.
String modulesOperatorPath(String operatorId) =>
    '/tools/modules?operator=${Uri.encodeComponent(operatorId)}';
