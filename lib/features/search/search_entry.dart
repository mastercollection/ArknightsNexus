import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the search palette exists.
final searchEnabledProvider = Provider<bool>((ref) => false);

typedef SearchOpener = Future<void> Function(
  BuildContext context, {
  String query,
});

/// What [openSearch] runs. Tests replace it with a recorder.
final searchOpenerProvider = Provider<SearchOpener>(
  (ref) => (context, {query = ''}) async {},
);

/// Opens the search palette over the current page, with [query] typed in.
Future<void> openSearch(BuildContext context, {String query = ''}) =>
    ProviderScope.containerOf(context, listen: false)
        .read(searchOpenerProvider)(context, query: query);
