import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/page_transitions.dart';
import '../tools/nexus_tool.dart';
import 'enemies_screen.dart';
import 'enemy_detail_screen.dart';

const enemiesTool = NexusTool(
  id: 'enemies',
  slug: 'enemies',
  group: NexusToolGroup.reference,
  icon: Icons.pest_control_outlined,
  routes: enemiesRoutes,
  available: true,
  order: 10,
);

/// Routes under `/tools/enemies`, written with absolute paths like the routes
/// in `router.dart`.
///
/// On a wide window both render the same master-detail workspace, so they
/// cross-fade nothing: picking an enemy only swaps the pane.
List<RouteBase> enemiesRoutes(NexusPageBuilder page) => [
      GoRoute(
        path: '/tools/enemies',
        name: EnemiesScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          EnemiesScreen(initialQuery: state.uri.queryParameters['q']),
          transition:
              enemiesMasterDetail(context) ? NexusPageTransition.none : null,
        ),
      ),
      GoRoute(
        path: '/tools/enemies/:enemyId',
        name: EnemyDetailScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          EnemyDetailScreen(enemyId: state.pathParameters['enemyId']!),
          transition:
              enemiesMasterDetail(context) ? NexusPageTransition.none : null,
        ),
      ),
    ];

/// Detail page of one enemy.
String enemyPath(String enemyId) =>
    '/tools/enemies/${Uri.encodeComponent(enemyId)}';
