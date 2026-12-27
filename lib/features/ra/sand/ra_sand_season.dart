import 'package:go_router/go_router.dart';

import '../../tools/nexus_tool.dart';
import '../ra_season.dart';
import 'ra_sand_screen.dart';

/// Whether the pages of this season can be shown; W3-RA-SAND turns it on.
const raSandAvailable = false;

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
        path: '/tools/ra/sand',
        name: RaSandScreen.routeName,
        pageBuilder: (context, state) => page(state, const RaSandScreen()),
      ),
    ];
