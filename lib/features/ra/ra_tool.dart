import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';
import 'anchor/ra_anchor_season.dart';
import 'ra_screen.dart';
import 'ra_season.dart';
import 'sand/ra_sand_season.dart';

/// The seasons of Reclamation Algorithm, the newest first.
const raSeasons = [raAnchorSeason, raSandSeason];

/// The registered seasons. Tests override this; nothing reads `raSeasons`
/// directly except this provider and the routes.
final raSeasonsProvider = Provider<List<RaSeason>>((ref) => raSeasons);

/// The seasons whose pages can be shown.
final raAvailableSeasonsProvider = Provider<List<RaSeason>>(
  (ref) => [
    for (final season in ref.watch(raSeasonsProvider))
      if (season.available) season,
  ],
);

/// The one of [seasons] the event banner [bannerId] opens: the game counts
/// its seasons (`dis_perm_sandbox_2`). Null for one that is not there.
RaSeason? raSeasonOfBanner(String bannerId, List<RaSeason> seasons) {
  final id = switch (_bannerNumber.firstMatch(bannerId)?.group(1)) {
    '1' => raSandSeason.id,
    '2' => raAnchorSeason.id,
    _ => null,
  };
  return seasons.where((season) => season.id == id).firstOrNull;
}

final _bannerNumber = RegExp(r'^dis_perm_sandbox_(\d+)');

/// Appears with the first season that is ready.
const raTool = NexusTool(
  id: 'ra',
  slug: 'ra',
  group: NexusToolGroup.modes,
  icon: Icons.landscape_outlined,
  routes: raRoutes,
  available: raSandAvailable || raAnchorAvailable,
  order: 40,
);

/// `/tools/ra` and the routes of the seasons that can be shown.
List<RouteBase> raRoutes(NexusPageBuilder page) => raRoutesOf(raSeasons, page);

/// [raRoutes] for [seasons]. Like a tool, a season that is not available has
/// no address: its page is a placeholder that never finishes loading.
List<RouteBase> raRoutesOf(
  Iterable<RaSeason> seasons,
  NexusPageBuilder page,
) =>
    [
      GoRoute(
        path: '/tools/ra',
        name: RaScreen.routeName,
        pageBuilder: (context, state) => page(state, const RaScreen()),
      ),
      for (final season in seasons)
        if (season.available) ...season.routes(page),
    ];

/// The first page of a season.
String raSeasonPath(String seasonId) =>
    '/tools/ra/${Uri.encodeComponent(seasonId)}';
