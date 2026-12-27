import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/region_snapshot_providers.dart';
import '../shared/region_sync.dart';
import 'search_match.dart';
import 'search_recents.dart';
import 'search_rows.dart';
import 'sources/search_source.dart';
import 'sources/search_sources.dart';

/// How long typing has to pause before the lists are searched.
const searchDebounce = Duration(milliseconds: 150);

/// How many hits a group shows before its "show more".
const searchGroupLimit = 8;

/// Shows the palette on the root navigator, over the rail and the tab bar,
/// and opens the hit the user picks. Esc, the mouse back button and Android's
/// back close it like any dialog, and so does a new location under it (the
/// browser's back button, an edited address).
Future<void> showSearchPalette(
  BuildContext context, {
  String query = '',
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final container = ProviderScope.containerOf(context, listen: false);
  final hit = await showDialog<SearchHit>(
    context: navigator.context,
    barrierColor: RdColors.barrier,
    useSafeArea: false,
    builder: (context) => SearchPalette(initialQuery: query),
  );
  if (hit == null || !navigator.mounted) {
    return;
  }
  unawaited(container.read(recentSearchesProvider.notifier).add(hit));
  // The page the palette was opened from may be gone, and the navigator's own
  // context is above the overlay that messages go into. What lies on top of
  // the root navigator now is the shell (nothing is popped here).
  BuildContext? shell;
  navigator.popUntil((route) {
    if (route is ModalRoute) {
      shell = route.subtreeContext;
    }
    return true;
  });
  for (final source in container.read(searchSourcesProvider)) {
    if (source.id == hit.sourceId) {
      source.open(shell ?? navigator.context, hit);
      return;
    }
  }
}

/// The palette: a field over the hits of every source, a group each. It pops
/// with the picked [SearchHit].
///
/// Full screen on phones, a panel near the top of wider windows. The arrow
/// keys move through the hits and Enter opens the marked one, which is the
/// best one until a key moves the mark.
class SearchPalette extends ConsumerStatefulWidget {
  const SearchPalette({this.initialQuery = '', super.key});

  final String initialQuery;

  @override
  ConsumerState<SearchPalette> createState() => _SearchPaletteState();
}

/// What the list shows, top to bottom.
sealed class _Row {
  const _Row();

  /// About how high the row is; larger text makes it higher.
  double get height => switch (this) {
        _HeaderRow() => SearchGroupHeader.minHeight,
        _HitRow() => SearchHitRow.minHeight,
        _MoreRow() => SearchMoreRow.minHeight,
      };
}

class _HeaderRow extends _Row {
  const _HeaderRow(this.title, {this.count, this.recents = false});

  final String title;
  final int? count;

  /// The heading of the recent hits, which can be cleared.
  final bool recents;
}

/// A row the arrow keys stop at.
sealed class _Choice extends _Row {
  const _Choice(this.key);

  /// Names the row across rebuilds: the mark stays on it when more hits
  /// arrive above.
  final String key;
}

class _HitRow extends _Choice {
  _HitRow(this.group, this.hit, this.source)
      : super('$group-${hit.sourceId}-${hit.id}');

  final String group;
  final SearchHit hit;
  final SearchSource source;
}

class _MoreRow extends _Choice {
  _MoreRow(this.sourceId, this.count) : super('more-$sourceId');

  final String sourceId;

  /// How many hits are still folded away.
  final int count;
}

class _SearchPaletteState extends ConsumerState<SearchPalette> {
  late final _controller = TextEditingController(text: widget.initialQuery);
  final _focus = FocusNode();
  final _scroll = ScrollController();

  /// On the sliver of the rows, which knows where the built ones lie.
  final _sliver = GlobalKey();
  Timer? _debounce;

  /// The folded text the lists are searched for.
  late String _needle = searchFold(widget.initialQuery);

  /// The groups shown in full.
  final _expanded = <String>{};

  /// The key of the marked row; null for the first one.
  String? _marked;

  /// Set by Enter while the hits of the typed text are still on their way.
  DateTime? _submitted;

  /// The last hits of each source. A group keeps them for the moment its
  /// next search takes, so it does not blink while the user types.
  final _shown = <String, List<SearchHit>>{};

  List<_Row> _listed = const [];
  List<_Choice> _choices = const [];
  bool _loading = false;

  GoRouterDelegate? _router;
  Uri? _location;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final router = GoRouter.maybeOf(context)?.routerDelegate;
    if (router != _router) {
      _router?.removeListener(_onRouter);
      _router = router?..addListener(_onRouter);
      _location = router?.currentConfiguration.uri;
    }
  }

  /// Leaves with the page the palette was opened over.
  void _onRouter() {
    if (_router?.currentConfiguration.uri != _location &&
        (ModalRoute.of(context)?.isCurrent ?? false)) {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _router?.removeListener(_onRouter);
    _debounce?.cancel();
    _controller.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _submitted = null;
    _debounce?.cancel();
    if (searchFold(text) == _needle) {
      return;
    }
    if (text.trim().isEmpty) {
      _search();
    } else {
      _debounce = Timer(searchDebounce, _search);
    }
  }

  /// Searches for what the field holds now.
  void _search() {
    _debounce?.cancel();
    final needle = searchFold(_controller.text);
    if (needle == _needle) {
      return;
    }
    setState(() {
      _needle = needle;
      _expanded.clear();
      _marked = null;
    });
    if (_scroll.hasClients) {
      _scroll.jumpTo(0);
    }
  }

  void _pick(SearchHit hit) => Navigator.of(context).pop(hit);

  void _choose(_Choice choice) {
    switch (choice) {
      case _HitRow(:final hit):
        _pick(hit);
      case _MoreRow(:final sourceId, :final key):
        final at = _choices.indexWhere((other) => other.key == key);
        setState(() {
          _expanded.add(sourceId);
          // On the first of the new rows, once they are there.
          if (_marked == key) {
            _marked = '$_afterMark$at';
            _reveal();
          }
        });
    }
  }

  /// Prefix of a mark that names a position: the row that takes the place of
  /// a "show more" is not known before the next build.
  static const _afterMark = '@';

  int _markedIndex(List<_Choice> choices) {
    final marked = _marked;
    if (marked == null) {
      return 0;
    }
    if (marked.startsWith(_afterMark)) {
      final at = int.parse(marked.substring(_afterMark.length));
      return at < choices.length ? at : 0;
    }
    final at = choices.indexWhere((choice) => choice.key == marked);
    return at < 0 ? 0 : at;
  }

  /// Whether a row is marked. The best hit of a search is, for Enter; with
  /// nothing typed, and on phones (no keys to press), only an arrow key puts
  /// a mark.
  bool get _showsMark =>
      _marked != null ||
      _needle.isNotEmpty && context.rdLayout != RdLayout.compact;

  void _move(int by) {
    _submitted = null;
    if (_choices.isEmpty) {
      return;
    }
    final at = _showsMark
        ? (_markedIndex(_choices) + by).clamp(0, _choices.length - 1)
        : 0;
    setState(() => _marked = _choices[at].key);
    _reveal();
  }

  /// The space above the first row.
  static const _listTop = 4.0;

  /// Scrolls the marked row into view after the next build. The list builds
  /// only the rows near the screen, and Page Down or a list scrolled by hand
  /// leaves the mark further away than that: then it jumps to about where the
  /// row should be and looks again, [jumps] times at most.
  void _reveal({int jumps = 10}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !_scroll.hasClients ||
          _choices.isEmpty ||
          _marked == null) {
        return;
      }
      final choice = _markedIndex(_choices);
      if (choice == 0) {
        // The heading above the first hit belongs to it.
        _scroll.jumpTo(0);
        return;
      }
      final sliver = _sliver.currentContext?.findRenderObject();
      if (sliver is! RenderSliverMultiBoxAdaptor) {
        return;
      }
      final (first, last) = (sliver.firstChild, sliver.lastChild);
      if (first == null || last == null) {
        return;
      }
      final row = _listed.indexOf(_choices[choice]);
      final (firstRow, lastRow) = (sliver.indexOf(first), sliver.indexOf(last));
      double topOf(RenderBox box) => sliver.childScrollOffset(box)! + _listTop;
      double heightOf(int from, int to) =>
          _listed.sublist(from, to).fold(0, (sum, row) => sum + row.height);

      final position = _scroll.position;
      final double top;
      final double bottom;
      final built = row >= firstRow && row <= lastRow;
      if (built) {
        var box = first;
        while (sliver.indexOf(box) < row) {
          box = sliver.childAfter(box)!;
        }
        top = topOf(box);
        bottom = top + box.size.height;
      } else {
        top = row < firstRow
            ? topOf(first) - heightOf(row, firstRow)
            : topOf(last) + last.size.height + heightOf(lastRow + 1, row);
        bottom = top + _listed[row].height;
      }
      final viewport = position.viewportDimension;
      if (top < position.pixels) {
        _scroll.jumpTo(top.clamp(0, position.maxScrollExtent));
      } else if (bottom > position.pixels + viewport) {
        _scroll.jumpTo(
          (bottom - viewport).clamp(0, position.maxScrollExtent),
        );
      }
      if (!built && jumps > 1) {
        _reveal(jumps: jumps - 1);
      }
    });
  }

  void _submit() {
    final typed = searchFold(_controller.text);
    if (context.rdLayout == RdLayout.compact && _marked == null) {
      // The search key of a phone keyboard: the keyboard goes and the list
      // is what the user reads next.
      _search();
      return;
    }
    // The field gives up the focus on Enter; the palette may stay open.
    _focus.requestFocus();
    if (typed != _needle || _loading) {
      _submitted = DateTime.now();
      _search();
      return;
    }
    if (_choices.isNotEmpty && _showsMark) {
      _choose(_choices[_markedIndex(_choices)]);
    }
  }

  /// Called by every build: opens the best hit once the hits Enter was
  /// pressed for are there. After a few seconds (a region that is still
  /// downloading) nobody expects a page to open any more.
  void _openSubmitted() {
    final submitted = _submitted;
    if (submitted == null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _submitted != submitted || _loading) {
        return;
      }
      _submitted = null;
      final waited = DateTime.now().difference(submitted);
      if (waited < const Duration(seconds: 3) &&
          _choices.isNotEmpty &&
          _showsMark) {
        _choose(_choices[_markedIndex(_choices)]);
      }
    });
  }

  /// The rows for the current needle; also fills [_listed], [_choices] and
  /// [_loading].
  ({List<_Row> rows, List<ProviderBase<Object?>> failed, bool retrying}) _rows(
    NexusI18n i18n,
  ) {
    final sources = ref.watch(availableSearchSourcesProvider);
    final rows = <_Row>[];
    final region = ref.watch(regionProvider);
    // What the user can have loaded again.
    final failed = <ProviderBase<Object?>>{};
    var retrying = false;
    _loading = false;
    if (_needle.isEmpty) {
      final byId = {for (final source in sources) source.id: source};
      final recents = [
        for (final hit in ref.watch(recentSearchHitsProvider).valueOrNull ??
            const <SearchHit>[])
          if (byId[hit.sourceId] case final source?)
            _HitRow('recent', hit, source),
      ];
      if (recents.isNotEmpty) {
        rows
          ..add(_HeaderRow(i18n.t('search.recent'), recents: true))
          ..addAll(recents);
      }
    }
    final groups = <(SearchSource, List<SearchHit>)>[];
    for (final source in sources) {
      final request =
          searchResultsProvider((sourceId: source.id, needle: _needle));
      final result = ref.watch(request);
      final List<SearchHit> hits;
      if (result.isLoading && !result.hasValue) {
        _loading = true;
        hits = _shown[source.id] ?? const [];
      } else {
        if (result.hasError) {
          failed.add(request);
        }
        hits = result.valueOrNull ?? const [];
      }
      if (_needle.isNotEmpty) {
        for (final load in source.loads(ref, region)) {
          if (!ref.exists(load)) {
            continue;
          }
          final state = ref.watch(load);
          if (state.hasError) {
            failed.add(load);
            retrying = retrying || state.isLoading;
          }
        }
      }
      _shown[source.id] = hits;
      if (hits.isNotEmpty) {
        groups.add((source, hits));
      }
    }
    // A whole name or code goes first, whatever it names: "1-7" is the stage
    // even when some item's name contains it.
    bool exact((SearchSource, List<SearchHit>) group) =>
        _needle.isNotEmpty && group.$2.first.rank == SearchRank.exact;
    for (final (source, hits) in [
      ...groups.where(exact),
      ...groups.where((group) => !exact(group)),
    ]) {
      final all = _needle.isEmpty ||
          _expanded.contains(source.id) ||
          hits.length <= searchGroupLimit;
      rows.add(
        _HeaderRow(
          i18n.t(source.titleKey),
          count: _needle.isEmpty ? null : hits.length,
        ),
      );
      for (final hit in all ? hits : hits.take(searchGroupLimit)) {
        rows.add(_HitRow('hit', hit, source));
      }
      if (!all) {
        rows.add(_MoreRow(source.id, hits.length - searchGroupLimit));
      }
    }
    _listed = rows;
    _choices = [
      for (final row in rows)
        if (row is _Choice) row,
    ];
    return (rows: rows, failed: failed.toList(), retrying: retrying);
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final compact = context.rdLayout == RdLayout.compact;
    final (:rows, :failed, :retrying) = _rows(i18n);
    // Typing needs the region's data; opening the palette does not.
    final snapshot = _needle.isEmpty ? null : ref.watch(regionSnapshotProvider);
    final noData = snapshot != null &&
        !snapshot.isLoading &&
        snapshot.hasValue &&
        snapshot.value == null;
    _openSubmitted();

    final field = RdSearchField(
      key: const Key('search-field'),
      controller: _controller,
      focusNode: _focus,
      autofocus: true,
      hintText: i18n.t('search.hint'),
      height: compact ? 44 : 48,
      onChanged: _onChanged,
      onSubmitted: (_) => _submit(),
    );
    final list = _list(
      i18n,
      rows,
      failed: failed,
      busy: retrying || (snapshot?.isLoading ?? false),
      noData: noData,
    );
    final size = MediaQuery.sizeOf(context);

    final Widget surface;
    if (compact) {
      surface = Material(
        color: RdColors.bg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(4, 8, 16, 8),
              decoration: const BoxDecoration(
                color: RdColors.surface1,
                border: Border(bottom: BorderSide(color: RdColors.hairline)),
              ),
              child: SafeArea(
                bottom: false,
                child: Row(
                  children: [
                    RdIconButton(
                      key: const Key('search-close'),
                      icon: Icons.chevron_left,
                      tooltip: i18n.t('search.close'),
                      filled: false,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 4),
                    Expanded(child: field),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.viewInsetsOf(context).bottom,
                ),
                child: list,
              ),
            ),
          ],
        ),
      );
    } else {
      surface = SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              24,
              size.height * 0.1,
              24,
              24 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 680,
                maxHeight: (size.height * 0.76).clamp(240.0, 680.0),
              ),
              child: Material(
                color: RdColors.sheet,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(RdRadii.sheet),
                  side: const BorderSide(color: RdColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                      child: field,
                    ),
                    const Divider(
                      height: 1,
                      thickness: 1,
                      color: RdColors.hairline,
                    ),
                    Expanded(child: list),
                    if (searchShortcutLabel() != null)
                      SearchKeyHints(i18n: i18n),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: i18n.t('search.title'),
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move(1),
          const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move(-1),
          const SingleActivator(LogicalKeyboardKey.pageDown): () =>
              _move(searchGroupLimit),
          const SingleActivator(LogicalKeyboardKey.pageUp): () =>
              _move(-searchGroupLimit),
        },
        // A scope of its own: when the field gives up the focus, the keys
        // still arrive here. A click on the rest of the palette is no reason
        // to give it up: after "show more" one types or moves on.
        child: FocusScope(
          autofocus: true,
          child: TextFieldTapRegion(child: surface),
        ),
      ),
    );
  }

  Widget _list(
    NexusI18n i18n,
    List<_Row> rows, {
    required List<ProviderBase<Object?>> failed,
    required bool busy,
    required bool noData,
  }) {
    final compact = context.rdLayout == RdLayout.compact;
    final marked = _choices.isEmpty || !_showsMark
        ? null
        : _choices[_markedIndex(_choices)];
    final notes = [
      // Only the download and the decoding of the region's data take long
      // enough to say so; a search itself is done in the next frame.
      if (busy)
        SearchNote(
          key: const Key('search-loading'),
          busy: true,
          title: i18n.t('search.loading'),
        )
      else if (noData)
        SearchNote(
          key: const Key('search-no-data'),
          title: i18n.t('search.noData'),
          message: i18n.t('search.noData.message'),
          action: RdButton(
            key: const Key('search-no-data-sync'),
            label: i18n.t('search.action.sync'),
            variant: RdButtonVariant.tonal,
            onPressed: ref.watch(regionSyncControllerProvider)
                ? null
                : () => runRegionSync(context, ref),
          ),
        )
      else if (failed.isNotEmpty)
        SearchNote(
          key: const Key('search-failed'),
          title: i18n.t('search.failed'),
          action: RdButton(
            key: const Key('search-retry'),
            label: i18n.t('kit.retry'),
            variant: RdButtonVariant.tonal,
            onPressed: () => failed.forEach(ref.invalidate),
          ),
        )
      else if (rows.isEmpty && _needle.isNotEmpty && !_loading)
        SearchNote(
          key: const Key('search-none'),
          title: i18n.t('search.none', {'query': _controller.text.trim()}),
          message: i18n.t('search.none.message'),
        ),
    ];
    return Scrollbar(
      controller: _scroll,
      child: CustomScrollView(
        key: const Key('search-list'),
        controller: _scroll,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        semanticChildCount: rows.length + notes.length,
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(8, _listTop, 8, compact ? 24 : 12),
            sliver: SliverList.builder(
              key: _sliver,
              itemCount: rows.length + notes.length,
              itemBuilder: (context, index) {
                if (index >= rows.length) {
                  return notes[index - rows.length];
                }
                return switch (rows[index]) {
                  _HeaderRow(:final title, :final count, :final recents) =>
                    SearchGroupHeader(
                      title: title,
                      count: count,
                      action: recents
                          ? RdButton(
                              key: const Key('search-clear-recent'),
                              label: i18n.t('search.recent.clear'),
                              variant: RdButtonVariant.ghost,
                              height: 32,
                              onPressed: () => ref
                                  .read(recentSearchesProvider.notifier)
                                  .clear(),
                            )
                          : null,
                    ),
                  final _HitRow row => SearchHitRow(
                      key: Key('search-${row.key}'),
                      i18n: i18n,
                      hit: row.hit,
                      sourceIcon: row.source.icon,
                      marked: identical(row, marked),
                      onTap: () => _choose(row),
                    ),
                  final _MoreRow row => SearchMoreRow(
                      key: Key('search-${row.key}'),
                      label: i18n.t('search.more', {'count': row.count}),
                      marked: identical(row, marked),
                      onTap: () => _choose(row),
                    ),
                };
              },
            ),
          ),
        ],
      ),
    );
  }
}
