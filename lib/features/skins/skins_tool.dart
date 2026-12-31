import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';
import 'skins_operator_screen.dart';
import 'skins_screen.dart';

const skinsTool = NexusTool(
  id: 'skins',
  slug: 'skins',
  group: NexusToolGroup.reference,
  icon: Icons.checkroom_outlined,
  routes: skinsRoutes,
  available: true,
  order: 30,
);

/// Routes under `/tools/skins`, written with absolute paths like the routes
/// in `router.dart`.
List<RouteBase> skinsRoutes(NexusPageBuilder page) => [
      GoRoute(
        path: '/tools/skins',
        name: SkinsScreen.routeName,
        pageBuilder: (context, state) {
          final operatorId = state.uri.queryParameters['operator'] ?? '';
          return page(
            state,
            operatorId.isEmpty
                ? const SkinsScreen()
                : SkinsOperatorScreen(operatorId: operatorId),
          );
        },
      ),
    ];

/// The gallery with the outfits of one operator.
String skinsOperatorPath(String operatorId) =>
    '/tools/skins?operator=${Uri.encodeComponent(operatorId)}';
