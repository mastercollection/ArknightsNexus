import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../../services/autochess_deck_code.dart';
import '../autochess_page.dart';
import 'deck_page.dart';

/// Whether the deck builder can be shown.
const autochessDeckAvailable = true;

const autochessDeckPages = <AutochessPage>[
  AutochessPage(
    id: 'deck',
    titleKey: 'autochess.page.deck',
    available: autochessDeckAvailable,
    builder: _deck,
  ),
];

Widget _deck(String seasonId, GoRouterState state) => AutochessDeckPage(
      seasonId: seasonId,
      code: state.uri.queryParameters[autochessDeckParameter],
    );
