import 'dart:async';

import 'package:flutter/widgets.dart';

import 'browser_history.dart';

/// Keeps dialogs and sheets together with the page they were opened on when
/// the browser moves.
///
/// They lie on the root navigator, above the shell, so a page that changes
/// below them leaves them open over the wrong one. While one is open,
/// - back and forward close it, as Android's back does, and the page stays:
///   the browser returns to the page's entry;
/// - an address the user entered (or a link into the app) closes all of them
///   and opens.
///
/// An observer of the root navigator. It has to be registered with the
/// binding before the router, which otherwise takes the change first.
class BrowserHistoryGuard extends NavigatorObserver
    with WidgetsBindingObserver {
  BrowserHistoryGuard(this._history);

  final BrowserHistory _history;

  /// The entry of the page the open dialogs lie on.
  int? _pageEntry;

  /// The entry the browser was sent back to and has not reached yet.
  int? _returningTo;

  static bool _isPage(Route<dynamic> route) => route.settings is Page;

  bool get _overlayOpen {
    var open = false;
    navigator?.popUntil((route) {
      open = !_isPage(route);
      return true;
    });
    return open;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (!_isPage(route) && (previousRoute == null || _isPage(previousRoute))) {
      _pageEntry = _history.position;
    }
  }

  @override
  Future<bool> didPushRouteInformation(
    RouteInformation routeInformation,
  ) async {
    final entry = _history.position;
    final returning = _returningTo;
    _returningTo = null;
    if (returning != null && returning == entry) {
      // The router never left this page.
      return true;
    }
    final navigator = this.navigator;
    if (navigator == null || !_overlayOpen) {
      return false;
    }
    final page = _pageEntry;
    // Only entries of the app's own carry a state.
    if (routeInformation.state != null &&
        entry != null &&
        page != null &&
        entry != page) {
      _returningTo = page;
      _history.go(page - entry);
      unawaited(navigator.maybePop());
      return true;
    }
    navigator.popUntil(_isPage);
    return false;
  }
}
