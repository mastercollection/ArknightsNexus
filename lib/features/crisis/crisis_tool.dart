import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';
import 'crisis_map_screen.dart';
import 'crisis_screen.dart';
import 'crisis_stage_screen.dart';

const crisisTool = NexusTool(
  id: 'crisis',
  slug: 'crisis',
  group: NexusToolGroup.modes,
  icon: Icons.view_in_ar_outlined,
  routes: crisisRoutes,
  available: true,
  order: 30,
);

/// Routes under `/tools/crisis`, written with absolute paths like the routes
/// in `router.dart`.
List<RouteBase> crisisRoutes(NexusPageBuilder page) => [
      GoRoute(
        path: '/tools/crisis',
        name: CrisisScreen.routeName,
        pageBuilder: (context, state) => page(state, const CrisisScreen()),
      ),
      GoRoute(
        path: '/tools/crisis/:stageId',
        name: CrisisStageScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          CrisisStageScreen(stageId: state.pathParameters['stageId']!),
        ),
      ),
      GoRoute(
        path: '/tools/crisis/:stageId/map',
        name: CrisisMapScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          CrisisMapScreen(stageId: state.pathParameters['stageId']!),
        ),
      ),
    ];

/// A stage of a season with its contracts.
String crisisStagePath(String stageId) =>
    '/tools/crisis/${Uri.encodeComponent(stageId)}';

/// The map of a stage.
String crisisMapPath(String stageId) => '${crisisStagePath(stageId)}/map';
