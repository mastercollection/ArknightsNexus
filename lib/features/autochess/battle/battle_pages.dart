import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../autochess_page.dart';

/// Whether the enemies and maps can be shown.
const autochessBattleAvailable = false;

/// What a season is fought against and where.
const autochessBattlePages = <AutochessPage>[
  AutochessPage(
    id: 'enemies',
    titleKey: 'autochess.page.enemies',
    available: autochessBattleAvailable,
    builder: _placeholder,
  ),
  AutochessPage(
    id: 'maps',
    titleKey: 'autochess.page.maps',
    available: autochessBattleAvailable,
    builder: _placeholder,
  ),
];

Widget _placeholder(String seasonId, GoRouterState state) =>
    const SizedBox.shrink();
