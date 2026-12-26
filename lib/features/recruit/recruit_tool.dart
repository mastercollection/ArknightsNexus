import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';
import 'recruit_screen.dart';

const recruitTool = NexusTool(
  id: 'recruit',
  slug: 'recruit',
  group: NexusToolGroup.calculators,
  icon: Icons.person_search_outlined,
  routes: recruitRoutes,
  available: true,
  order: 10,
);

/// Routes under `/tools/recruit`, written with absolute paths like the routes
/// in `router.dart`.
List<RouteBase> recruitRoutes(NexusPageBuilder page) => [
      GoRoute(
        path: '/tools/recruit',
        name: RecruitScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          RecruitScreen(operatorId: state.uri.queryParameters['operator']),
        ),
      ),
    ];

/// The calculator, opened on the tag combinations of one operator.
String recruitLookupPath(String operatorId) =>
    '/tools/recruit?operator=${Uri.encodeComponent(operatorId)}';
