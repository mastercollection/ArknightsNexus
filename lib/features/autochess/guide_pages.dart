import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import 'autochess_page.dart';

/// Whether the guide can be shown.
const autochessGuideAvailable = false;

/// What a season has: rules, bonds, operators, items and strategies.
const autochessGuidePages = <AutochessPage>[
  AutochessPage(
    id: 'info',
    titleKey: 'autochess.page.info',
    available: autochessGuideAvailable,
    builder: _placeholder,
  ),
  AutochessPage(
    id: 'bonds',
    titleKey: 'autochess.page.bonds',
    available: autochessGuideAvailable,
    builder: _placeholder,
  ),
  AutochessPage(
    id: 'operators',
    titleKey: 'autochess.page.operators',
    available: autochessGuideAvailable,
    builder: _placeholder,
  ),
  AutochessPage(
    id: 'items',
    titleKey: 'autochess.page.items',
    available: autochessGuideAvailable,
    builder: _placeholder,
  ),
  AutochessPage(
    id: 'strategies',
    titleKey: 'autochess.page.strategies',
    available: autochessGuideAvailable,
    builder: _placeholder,
  ),
];

Widget _placeholder(String seasonId, GoRouterState state) =>
    const SizedBox.shrink();
