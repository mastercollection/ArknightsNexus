import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../autochess_page.dart';

/// Whether the deck builder can be shown.
const autochessDeckAvailable = false;

const autochessDeckPages = <AutochessPage>[
  AutochessPage(
    id: 'deck',
    titleKey: 'autochess.page.deck',
    available: autochessDeckAvailable,
    builder: _placeholder,
  ),
];

Widget _placeholder(String seasonId, GoRouterState state) =>
    const SizedBox.shrink();
