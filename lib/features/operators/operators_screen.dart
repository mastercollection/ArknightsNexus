import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/region_operator_counts.dart';
import 'operators_filters.dart';
import 'operators_list_controller.dart';
import 'operators_list_view.dart';
import 'operators_workspace.dart';

/// Whether the address of the page follows the filters of the list, so that
/// it can be copied and reloaded. Only the web shows an address.
final operatorsAddressFollowsProvider = Provider<bool>((ref) => kIsWeb);

/// `/operators` (port of `src/pages/operators.vue`, redesigned).
///
/// From [operatorsMasterDetailWidth]: the master-detail [OperatorsWorkspace]
/// with nothing selected. Narrower: the list page with a condensing header,
/// filter chips and filter sheets; tapping an operator pushes its detail
/// page.
///
/// The address can name a search, filters and an order
/// (`/operators?class=Guard&rarity=6&sort=maxAtk`, see [OperatorsListLink]),
/// so other pages can link to a filtered list. On the web the address follows
/// the list in turn ([operatorsAddressFollowsProvider]).
class OperatorsScreen extends ConsumerStatefulWidget {
  const OperatorsScreen({this.initialQuery, super.key});

  static const routeName = 'operators';

  /// `?q=` from the home search. The router passes only this parameter; the
  /// others are read from the route here.
  final String? initialQuery;

  @override
  ConsumerState<OperatorsScreen> createState() => _OperatorsScreenState();
}

class _OperatorsScreenState extends ConsumerState<OperatorsScreen> {
  /// The address whose parameters were applied last.
  Uri? _appliedUri;

  /// The address this page wrote last: it says what the list already has.
  String? _written;
  Timer? _writing;

  @override
  void initState() {
    super.initState();
    ref.read(operatorsListControllerProvider).ensureLoaded();
  }

  @override
  void dispose() {
    _writing?.cancel();
    super.dispose();
  }

  /// Writes the address once the list has stood still for a moment, so that
  /// typing does not write each letter.
  void _scheduleAddress() {
    if (!ref.read(operatorsAddressFollowsProvider)) {
      return;
    }
    _writing?.cancel();
    _writing = Timer(const Duration(milliseconds: 400), _writeAddress);
  }

  /// Puts the search, the filters and the order of the list in the address.
  ///
  /// The write is a `go` to this page. Under another page (an operator, a
  /// sheet) it would close that, so it waits until this one shows again.
  void _writeAddress() {
    if (!mounted || !(ModalRoute.isCurrentOf(context) ?? true)) {
      return;
    }
    final list = ref.read(operatorsListControllerProvider);
    if (list.isLoading || list.errorMessage.isNotEmpty) {
      // What a link asked for is only checked against the loaded list.
      return;
    }
    final shown =
        GoRouter.maybeOf(context)?.routerDelegate.currentConfiguration.uri;
    final location = list.link.location;
    if (shown == null ||
        shown.path != '/operators' ||
        OperatorsListLink.parse(shown.queryParametersAll).location ==
            location) {
      return;
    }
    _written = location;
    // In place of the shown one, without a history entry per filter.
    Router.neglect(context, () => context.go(location));
  }

  /// The address of this page; one made of [OperatorsScreen.initialQuery]
  /// when the page is not shown by the router.
  Uri _routeUri() {
    try {
      final uri = GoRouterState.of(context).uri;
      if (uri.path == '/operators') {
        return uri;
      }
    } catch (_) {
      // No route around the page (a test that pumps it alone).
    }
    final query = widget.initialQuery;
    return Uri(
      path: '/operators',
      queryParameters: query == null ? null : {'q': query},
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _applyRoute();
    // Shown again (an operator or a sheet closed): what changed meanwhile
    // is not in the address yet.
    if (ModalRoute.isCurrentOf(context) ?? true) {
      _scheduleAddress();
    }
  }

  @override
  void didUpdateWidget(OperatorsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _applyRoute();
  }

  /// Applies the address once, and again whenever it changes.
  void _applyRoute() {
    final uri = _routeUri();
    final previous = _appliedUri;
    if (uri == previous) {
      return;
    }
    _appliedUri = uri;
    final link = OperatorsListLink.parse(uri.queryParametersAll);
    final list = ref.read(operatorsListControllerProvider);
    if (previous != null && link.location == _written) {
      return;
    }
    _written = null;
    if (previous == null) {
      // A fresh address replaces what it names; returning without
      // parameters (PC deselect) keeps the current search and filters like
      // the Vue child route. This runs while the page builds, so it must not
      // notify listeners.
      list.applyLink(link, notify: false);
      return;
    }
    // `watch(() => route.query.q)`: the address changed under the page.
    final clearsQuery =
        link.query == null && previous.queryParameters.containsKey('q');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final list = ref.read(operatorsListControllerProvider);
      list.applyLink(link);
      if (clearsQuery && link.filters == null) {
        list.setQuery('');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // Keeps the shared list state alive while this page is mounted.
    ref.watch(operatorsListControllerProvider.select((_) => 0));
    ref.listen(
      operatorsListControllerProvider
          .select((list) => (list.revision, list.isLoading)),
      (_, __) => _scheduleAddress(),
    );
    if (operatorsMasterDetail(context)) {
      return const OperatorsWorkspace();
    }
    return const OperatorsListPage();
  }
}

/// Phone / tablet list page.
class OperatorsListPage extends ConsumerStatefulWidget {
  const OperatorsListPage({super.key});

  @override
  ConsumerState<OperatorsListPage> createState() => _OperatorsListPageState();
}

class _OperatorsListPageState extends ConsumerState<OperatorsListPage> {
  // Condensed header state (mirrors `handleScroll` in operators.vue).
  bool _isCondensed = false;
  double _lastScrollY = 0;
  double _upwardTravel = 0;
  double _downwardTravel = 0;
  int _lockUntil = 0;

  @override
  void initState() {
    super.initState();
    _lastScrollY = ref.read(operatorsListControllerProvider).scrollOffset;
  }

  /// Condenses after scrollY > 140 with 52px of downward travel, expands
  /// after 56px of upward travel or near the top; 220ms lock per toggle.
  void _handleScroll(double currentScrollY) {
    // Frame time rather than a wall clock: the lock follows the animation
    // clock, which tests drive.
    final now =
        SchedulerBinding.instance.currentSystemFrameTimeStamp.inMilliseconds;
    final delta = currentScrollY - _lastScrollY;
    if (delta > 0) {
      _downwardTravel += delta;
      _upwardTravel = 0;
    } else if (delta < 0) {
      _upwardTravel += delta.abs();
      _downwardTravel = 0;
    }

    var condensed = _isCondensed;
    if (currentScrollY < 48) {
      condensed = false;
      _upwardTravel = 0;
      _downwardTravel = 0;
    } else if (now < _lockUntil) {
      _lastScrollY = currentScrollY;
      return;
    } else if (!condensed && currentScrollY > 140 && _downwardTravel > 52) {
      condensed = true;
      _lockUntil = now + 220;
      _upwardTravel = 0;
      _downwardTravel = 0;
    } else if (condensed && (currentScrollY < 56 || _upwardTravel > 56)) {
      condensed = false;
      _lockUntil = now + 220;
      _upwardTravel = 0;
      _downwardTravel = 0;
    }
    _lastScrollY = currentScrollY;
    if (condensed != _isCondensed) {
      setState(() => _isCondensed = condensed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    // The grid, the search box and the chip row watch the list themselves.
    final (hasDimension, count) = ref.watch(
      operatorsListControllerProvider.select(
        (list) => (
          list.filters.hasDimension,
          list.isLoading || list.errorMessage.isNotEmpty
              ? ''
              : formatOperatorCounts(i18n, list.counts),
        ),
      ),
    );
    final compact = context.rdLayout == RdLayout.compact;
    final side = compact ? 12.0 : rdPagePadding(context).left;

    final header = Container(
      padding: EdgeInsets.fromLTRB(side, 10, side, 10),
      decoration: const BoxDecoration(
        color: RdColors.header,
        border: Border(bottom: BorderSide(color: RdColors.line)),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                // A section root: no back button (Esc, the mouse back button
                // and Android back climb through the shell).
                const SizedBox(width: 4),
                // The count sits at the end of the title's line, and under
                // the title where the two do not fit side by side (English
                // on a phone): the title is never the one cut short.
                Expanded(
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          i18n.t('operatorsList.topBar.title'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              compact ? RdText.mobileTitle : RdText.pageTitle,
                        ),
                      ),
                      if (count.isNotEmpty)
                        Text(
                          count,
                          key: const Key('operators-count'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: RdText.muted,
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                const OperatorsSortButton(filled: false),
                RdIconButton(
                  key: const Key('operators-filter-button'),
                  icon: Icons.filter_alt_outlined,
                  tooltip: i18n.t('operatorsList.filters.title'),
                  filled: false,
                  active: hasDimension,
                  onPressed: () => showOperatorFiltersSheet(context),
                ),
              ],
            ),
            ClipRect(
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                alignment: Alignment.topCenter,
                heightFactor: _isCondensed ? 0 : 1,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 200),
                  opacity: _isCondensed ? 0 : 1,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                    child: ExcludeFocus(
                      excluding: _isCondensed,
                      child: OperatorsSearchField(
                        onOpenOperator: (operator) =>
                            context.push('/operators/${operator.id}'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4),
              child: OperatorsFilterChipRow(),
            ),
          ],
        ),
      ),
    );

    return Material(
      color: RdColors.bg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          Expanded(
            child: OperatorsGridView(
              compact: true,
              padding: EdgeInsets.fromLTRB(
                compact ? 16 : side,
                14,
                compact ? 16 : side,
                24,
              ),
              onScroll: _handleScroll,
              onSelect: (operator) => context.push('/operators/${operator.id}'),
            ),
          ),
        ],
      ),
    );
  }
}
