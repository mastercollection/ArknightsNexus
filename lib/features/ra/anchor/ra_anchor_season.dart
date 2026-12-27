import 'package:go_router/go_router.dart';

import '../../tools/nexus_tool.dart';
import '../ra_season.dart';
import 'ra_anchor_screen.dart';

/// Whether the pages of this season can be shown; W3-RA-ANCHOR turns it on.
const raAnchorAvailable = false;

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
        path: '/tools/ra/anchor',
        name: RaAnchorScreen.routeName,
        pageBuilder: (context, state) => page(state, const RaAnchorScreen()),
      ),
    ];
