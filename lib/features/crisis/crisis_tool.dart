import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';
import 'crisis_history_map_screen.dart';
import 'crisis_history_screen.dart';
import 'crisis_history_season_screen.dart';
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
/// in `router.dart`. Those of the past seasons come first: `history` is no
/// stage.
List<RouteBase> crisisRoutes(NexusPageBuilder page) => [
      GoRoute(
        path: '/tools/crisis',
        name: CrisisScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          CrisisScreen(seasonId: state.uri.queryParameters['season']),
        ),
      ),
      GoRoute(
        path: '/tools/crisis/history',
        name: CrisisHistoryScreen.routeName,
        pageBuilder: (context, state) =>
            page(state, const CrisisHistoryScreen()),
      ),
      GoRoute(
        path: '/tools/crisis/history/:seasonId',
        name: CrisisHistorySeasonScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          CrisisHistorySeasonScreen(
            seasonId: state.pathParameters['seasonId']!,
          ),
        ),
      ),
      GoRoute(
        path: '/tools/crisis/history/:seasonId/:mapId',
        name: CrisisHistoryMapScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          CrisisHistoryMapScreen(
            seasonId: state.pathParameters['seasonId']!,
            mapId: state.pathParameters['mapId']!,
          ),
        ),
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

/// The list of the Holographic Combat Matrix, scrolled to a season
/// (`recalRune_season_1`).
String crisisSeasonPath(String seasonId) =>
    '/tools/crisis?season=${Uri.encodeQueryComponent(seasonId)}';

/// A stage of a season with its contracts.
String crisisStagePath(String stageId) =>
    '/tools/crisis/${Uri.encodeComponent(stageId)}';

/// The map of a stage.
String crisisMapPath(String stageId) => '${crisisStagePath(stageId)}/map';

/// The seasons of the Contingency Contract.
const crisisHistoryPath = '/tools/crisis/history';

/// Stands in the place of a season for the maps that belong to none.
const crisisLooseSeasonId = 'other';

/// A season of the Contingency Contract (`rune_season_1_1`), or
/// [crisisLooseSeasonId].
String crisisHistorySeasonPath(String seasonId) =>
    '$crisisHistoryPath/${Uri.encodeComponent(seasonId)}';

/// A map as the season has it (`level_crisis_v2_01-05_b`).
String crisisHistoryMapPath(String seasonId, String mapId) =>
    '${crisisHistorySeasonPath(seasonId)}/${Uri.encodeComponent(mapId)}';
