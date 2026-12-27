import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/autochess.dart';
import '../../services/event_service.dart';
import 'battle/battle_pages.dart';
import 'deck/deck_pages.dart';
import 'guide_pages.dart';

/// A page of a season of the Stronghold Protocol: one entry of the strip
/// under the tool's title.
final class AutochessPage {
  const AutochessPage({
    required this.id,
    required this.titleKey,
    required this.available,
    required this.builder,
  });

  /// The `:page` segment of the address.
  final String id;
  final String titleKey;

  /// False leaves it out of the strip; its address opens the first page.
  final bool available;

  /// What stands below the header. It gets all the height that is left and
  /// scrolls by itself; the address with its query is in the state. Built
  /// only for a season of the region's list.
  final Widget Function(String seasonId, GoRouterState state) builder;
}

/// Every page in the order of the strip, those that are not available
/// included.
const autochessPages = <AutochessPage>[
  ...autochessGuidePages,
  ...autochessBattlePages,
  ...autochessDeckPages,
];

/// A season with the month it starts in: `위수 협의: 맹약 · 2026.04`. Two
/// seasons can have the same name, so nothing shows the name alone.
String autochessSeasonLabel(AutochessSeasonInfo season) {
  final start = EventService.dateTimeOf(season.startTime);
  final month = start.month.toString().padLeft(2, '0');
  return '${season.name} · ${start.year}.$month';
}
