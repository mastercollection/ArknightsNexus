import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import 'autochess_page.dart';
import 'guide/bonds_page.dart';
import 'guide/info_page.dart';
import 'guide/items_page.dart';
import 'guide/operators_page.dart';
import 'guide/strategies_page.dart';

/// Whether the guide can be shown.
const autochessGuideAvailable = true;

/// What a season has: rules, bonds, operators, items and strategies.
const autochessGuidePages = <AutochessPage>[
  AutochessPage(
    id: 'info',
    titleKey: 'autochess.page.info',
    available: autochessGuideAvailable,
    builder: _info,
  ),
  AutochessPage(
    id: 'bonds',
    titleKey: 'autochess.page.bonds',
    available: autochessGuideAvailable,
    builder: _bonds,
  ),
  AutochessPage(
    id: 'operators',
    titleKey: 'autochess.page.operators',
    available: autochessGuideAvailable,
    builder: _operators,
  ),
  AutochessPage(
    id: 'items',
    titleKey: 'autochess.page.items',
    available: autochessGuideAvailable,
    builder: _items,
  ),
  AutochessPage(
    id: 'strategies',
    titleKey: 'autochess.page.strategies',
    available: autochessGuideAvailable,
    builder: _strategies,
  ),
];

Widget _info(String seasonId, GoRouterState state) =>
    AutochessInfoPage(seasonId: seasonId);

Widget _bonds(String seasonId, GoRouterState state) => AutochessBondsPage(
      seasonId: seasonId,
      bondId: state.uri.queryParameters['bond'],
    );

Widget _operators(String seasonId, GoRouterState state) =>
    AutochessOperatorsPage(
      seasonId: seasonId,
      pieceId: state.uri.queryParameters['piece'],
    );

Widget _items(String seasonId, GoRouterState state) => AutochessItemsPage(
      seasonId: seasonId,
      itemId: state.uri.queryParameters['item'],
    );

Widget _strategies(String seasonId, GoRouterState state) =>
    AutochessStrategiesPage(
      seasonId: seasonId,
      bandId: state.uri.queryParameters['strategy'],
    );
