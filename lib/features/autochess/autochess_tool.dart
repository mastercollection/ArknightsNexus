import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';
import 'autochess_shell.dart';
import 'battle/battle_pages.dart';
import 'deck/deck_pages.dart';
import 'guide_pages.dart';

/// Stronghold Protocol. Appears with the first of its pages that is ready.
const autochessTool = NexusTool(
  id: 'autochess',
  slug: 'autochess',
  group: NexusToolGroup.modes,
  icon: Icons.grid_view_outlined,
  routes: autochessRoutes,
  available: autochessGuideAvailable ||
      autochessBattleAvailable ||
      autochessDeckAvailable,
  order: 50,
);

/// Routes under `/tools/autochess`, written with absolute paths like the
/// routes in `router.dart`. All of them are one page, the shell, which finds
/// out what to show without a season or a page.
List<RouteBase> autochessRoutes(NexusPageBuilder page) => [
      for (final (path, name) in const [
        ('/tools/autochess', AutochessShell.routeName),
        ('/tools/autochess/:seasonId', 'autochess-season'),
        ('/tools/autochess/:seasonId/:page', 'autochess-page'),
      ])
        GoRoute(
          path: path,
          name: name,
          pageBuilder: (context, state) =>
              page(state, AutochessShell(state: state)),
        ),
    ];

/// A season, on its first page or on [page] (`AutochessPage.id`).
String autochessSeasonPath(String seasonId, {String? page}) {
  final path = '/tools/autochess/${Uri.encodeComponent(seasonId)}';
  return page == null ? path : '$path/${Uri.encodeComponent(page)}';
}

/// The operators of a season with one piece open, by its normal id
/// (`AutochessPiece.id`).
String autochessPiecePath(String seasonId, String chessId) =>
    '${autochessSeasonPath(seasonId, page: 'operators')}'
    '?piece=${Uri.encodeQueryComponent(chessId)}';

/// The maps of a season with one shown, by its stage id
/// (`AutochessStage.id`).
String autochessMapPath(String seasonId, String stageId) =>
    '${autochessSeasonPath(seasonId, page: 'maps')}'
    '?map=${Uri.encodeQueryComponent(stageId)}';

/// The deck builder of a season, with the deck of a share code in it.
String autochessDeckPath(String seasonId, {String? code}) {
  final path = autochessSeasonPath(seasonId, page: 'deck');
  return code == null ? path : '$path?code=${Uri.encodeQueryComponent(code)}';
}
