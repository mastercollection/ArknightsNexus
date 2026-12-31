import 'package:go_router/go_router.dart';

import '../../tools/nexus_tool.dart';
import '../ra_season.dart';
import 'ra_anchor_item_screen.dart';
import 'ra_anchor_map_screen.dart';
import 'ra_anchor_paths.dart';
import 'ra_anchor_screen.dart';
import 'ra_anchor_shop_screen.dart';
import 'ra_anchor_stage_screen.dart';

/// Whether the pages of this season can be shown.
const raAnchorAvailable = true;

/// Relaunch Anchor.
const raAnchorSeason = RaSeason(
  id: 'anchor',
  titleKey: 'ra.season.anchor',
  available: raAnchorAvailable,
  routes: raAnchorRoutes,
);

/// Routes under `/tools/ra/anchor`, written with absolute paths.
List<RouteBase> raAnchorRoutes(NexusPageBuilder page) => [
      GoRoute(
        path: raAnchorPath,
        name: RaAnchorScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          RaAnchorScreen(
            tab: RaAnchorTab.parse(state.uri.queryParameters['tab']),
            query: state.uri.queryParameters[raAnchorQueryParameter],
          ),
        ),
      ),
      GoRoute(
        path: '$raAnchorPath/item/:itemId',
        name: RaAnchorItemScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          RaAnchorItemScreen(itemId: state.pathParameters['itemId']!),
        ),
      ),
      GoRoute(
        path: '$raAnchorPath/stage/:stageId',
        name: RaAnchorStageScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          RaAnchorStageScreen(stageId: state.pathParameters['stageId']!),
        ),
      ),
      GoRoute(
        path: '$raAnchorPath/shop/:shopId',
        name: RaAnchorShopScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          RaAnchorShopScreen(shopId: state.pathParameters['shopId']!),
        ),
      ),
      GoRoute(
        path: '$raAnchorPath/map/:mapId',
        name: RaAnchorMapScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          RaAnchorMapScreen(
            mapId: state.pathParameters['mapId']!,
            stageId: state.uri.queryParameters['stage'],
          ),
        ),
      ),
    ];
