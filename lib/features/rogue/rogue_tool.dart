import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';
import 'rogue_event_screen.dart';
import 'rogue_operation_screen.dart';
import 'rogue_screen.dart';
import 'rogue_topic_screen.dart';

const rogueTool = NexusTool(
  id: 'rogue',
  slug: 'rogue',
  group: NexusToolGroup.modes,
  icon: Icons.explore_outlined,
  routes: rogueRoutes,
  available: true,
  order: 10,
);

/// Routes under `/tools/rogue`, written with absolute paths like the routes
/// in `router.dart`.
List<RouteBase> rogueRoutes(NexusPageBuilder page) => [
      GoRoute(
        path: '/tools/rogue',
        name: RogueScreen.routeName,
        pageBuilder: (context, state) => page(state, const RogueScreen()),
      ),
      GoRoute(
        path: '/tools/rogue/:topicId',
        name: RogueTopicScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          RogueTopicScreen(
            topicId: state.pathParameters['topicId']!,
            tab: RogueTab.parse(state.uri.queryParameters['tab']),
            relicId: state.uri.queryParameters['relic'],
            enemyId: state.uri.queryParameters['enemy'],
          ),
        ),
      ),
      GoRoute(
        path: '/tools/rogue/:topicId/op/:stageId',
        name: RogueOperationScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          RogueOperationScreen(
            topicId: state.pathParameters['topicId']!,
            stageId: state.pathParameters['stageId']!,
          ),
        ),
      ),
      GoRoute(
        path: '/tools/rogue/:topicId/event/:eventId',
        name: RogueEventScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          RogueEventScreen(
            topicId: state.pathParameters['topicId']!,
            eventId: state.pathParameters['eventId']!,
          ),
        ),
      ),
    ];

/// The tabs of a theme's page, by their name in `?tab=`.
enum RogueTab {
  overview,
  operations,
  enemies,
  relics,
  events,
  mechanics,
  squads,
  difficulty,
  endings;

  /// [overview] for a name there is no tab for.
  static RogueTab parse(String? name) => values.firstWhere(
        (tab) => tab.name == name,
        orElse: () => overview,
      );
}

/// Guide of one theme.
String roguePath(String topicId, {RogueTab tab = RogueTab.overview}) {
  final path = '/tools/rogue/${Uri.encodeComponent(topicId)}';
  return tab == RogueTab.overview ? path : '$path?tab=${tab.name}';
}

/// The collectibles of a theme with one of them open.
String rogueRelicPath(String topicId, String relicId) =>
    '${roguePath(topicId, tab: RogueTab.relics)}'
    '&relic=${Uri.encodeQueryComponent(relicId)}';

/// The enemies of a theme with one of them open.
String rogueEnemyPath(String topicId, String enemyId) =>
    '${roguePath(topicId, tab: RogueTab.enemies)}'
    '&enemy=${Uri.encodeQueryComponent(enemyId)}';

/// An operation of a theme, by the id of its normal or emergency stage.
String rogueOperationPath(String topicId, String stageId) =>
    '${roguePath(topicId)}/op/${Uri.encodeComponent(stageId)}';

/// An encounter of a theme.
String rogueEventPath(String topicId, String eventId) =>
    '${roguePath(topicId)}/event/${Uri.encodeComponent(eventId)}';
