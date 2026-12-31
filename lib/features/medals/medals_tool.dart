import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';
import 'medal_set_screen.dart';
import 'medals_screen.dart';

const medalsTool = NexusTool(
  id: 'medals',
  slug: 'medals',
  group: NexusToolGroup.reference,
  icon: Icons.military_tech_outlined,
  routes: medalsRoutes,
  order: 60,
  available: true,
);

/// Routes under `/tools/medals`, written with absolute paths like the routes
/// in `router.dart`. `?medal=<id>` opens a medal, `?set=<id>` a set.
List<RouteBase> medalsRoutes(NexusPageBuilder page) => [
      GoRoute(
        path: '/tools/medals',
        name: MedalsScreen.routeName,
        pageBuilder: (context, state) {
          final query = state.uri.queryParameters;
          return page(
            state,
            switch (query['set']) {
              final setId? => MedalSetScreen(setId: setId),
              null => MedalsScreen(openMedalId: query['medal']),
            },
          );
        },
      ),
    ];

/// The medals with one of them open.
String medalPath(String medalId) =>
    '/tools/medals?medal=${Uri.encodeQueryComponent(medalId)}';

/// The medals of one set (`medalGroupId`).
String medalGroupPath(String groupId) =>
    '/tools/medals?set=${Uri.encodeQueryComponent(groupId)}';
