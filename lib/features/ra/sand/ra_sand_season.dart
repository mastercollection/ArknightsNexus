import 'package:go_router/go_router.dart';

import '../../tools/nexus_tool.dart';
import '../ra_season.dart';
import 'ra_sand_encounter_screen.dart';
import 'ra_sand_enemy_screen.dart';
import 'ra_sand_item_screen.dart';
import 'ra_sand_routes.dart';
import 'ra_sand_screen.dart';
import 'ra_sand_site_screen.dart';

/// Whether the pages of this season can be shown.
const raSandAvailable = true;

/// Tales Within the Sand.
const raSandSeason = RaSeason(
  id: 'sand',
  titleKey: 'ra.season.sand',
  available: raSandAvailable,
  routes: raSandRoutes,
);

/// Routes under `/tools/ra/sand`, written with absolute paths.
List<RouteBase> raSandRoutes(NexusPageBuilder page) => [
      GoRoute(
        path: raSandRoot,
        name: RaSandScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          RaSandScreen(
            tab: RaSandTab.parse(state.uri.queryParameters['tab']),
          ),
        ),
      ),
      GoRoute(
        path: '$raSandRoot/items/:itemId',
        name: RaSandItemScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          RaSandItemScreen(itemId: state.pathParameters['itemId']!),
        ),
      ),
      GoRoute(
        path: '$raSandRoot/sites/:siteId',
        name: RaSandSiteScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          RaSandSiteScreen(siteId: state.pathParameters['siteId']!),
        ),
      ),
      GoRoute(
        path: '$raSandRoot/enemies/:enemyId',
        name: RaSandEnemyScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          RaSandEnemyScreen(enemyId: state.pathParameters['enemyId']!),
        ),
      ),
      GoRoute(
        path: '$raSandRoot/encounters/:encounterId',
        name: RaSandEncounterScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          RaSandEncounterScreen(
            encounterId: state.pathParameters['encounterId']!,
          ),
        ),
      ),
    ];
