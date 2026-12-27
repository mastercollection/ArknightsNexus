import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';

const medalsTool = NexusTool(
  id: 'medals',
  slug: 'medals',
  group: NexusToolGroup.reference,
  icon: Icons.military_tech_outlined,
  routes: medalsRoutes,
  order: 60,
);

/// Routes under `/tools/medals`, written with absolute paths like the routes
/// in `router.dart`. `?medal=<id>` opens a medal, `?set=<id>` a set.
List<RouteBase> medalsRoutes(NexusPageBuilder page) => [
      GoRoute(
        path: '/tools/medals',
        name: 'medals',
        pageBuilder: (context, state) => page(state, const SizedBox.shrink()),
      ),
    ];

/// The medals with one of them open.
String medalPath(String medalId) =>
    '/tools/medals?medal=${Uri.encodeQueryComponent(medalId)}';

/// The medals of one set (`medalGroupId`).
String medalGroupPath(String groupId) =>
    '/tools/medals?set=${Uri.encodeQueryComponent(groupId)}';
