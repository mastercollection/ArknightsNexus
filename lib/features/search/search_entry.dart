import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'search_palette.dart';

/// Whether the search palette exists.
final searchEnabledProvider = Provider<bool>((ref) => true);

typedef SearchOpener = Future<void> Function(
  BuildContext context, {
  String query,
});

/// What [openSearch] runs. Tests replace it with a recorder.
final searchOpenerProvider = Provider<SearchOpener>((ref) {
  var open = false;
  return (context, {query = ''}) async {
    // Ctrl+K again, or a second tap while the palette comes up.
    if (open) {
      return;
    }
    open = true;
    try {
      await showSearchPalette(context, query: query);
    } finally {
      open = false;
    }
  };
});

/// Opens the search palette over the current page, with [query] typed in.
Future<void> openSearch(BuildContext context, {String query = ''}) =>
    ProviderScope.containerOf(context, listen: false)
        .read(searchOpenerProvider)(context, query: query);
