import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../autochess_page.dart';
import 'enemies_page.dart';
import 'maps_page.dart';

/// Whether the enemies and maps can be shown.
const autochessBattleAvailable = true;

/// What a season is fought against and where.
const autochessBattlePages = <AutochessPage>[
  AutochessPage(
    id: 'enemies',
    titleKey: 'autochess.page.enemies',
    available: autochessBattleAvailable,
    builder: _enemies,
  ),
  AutochessPage(
    id: 'maps',
    titleKey: 'autochess.page.maps',
    available: autochessBattleAvailable,
    builder: _maps,
  ),
];

Widget _enemies(String seasonId, GoRouterState state) =>
    AutochessEnemiesPage(seasonId: seasonId);

Widget _maps(String seasonId, GoRouterState state) => AutochessMapsPage(
      // Another map in the address starts the page anew.
      key: ValueKey(state.uri.queryParameters['map']),
      seasonId: seasonId,
      stageId: state.uri.queryParameters['map'],
    );
