import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'browser_history.dart';

/// The history of the browser tab, whose entries Flutter's engine numbers in
/// their state (`serialCount`).
class WebBrowserHistory implements BrowserHistory {
  const WebBrowserHistory();

  @override
  int? get position {
    final state = web.window.history.state.dartify();
    final count = state is Map ? state['serialCount'] : null;
    return count is num ? count.toInt() : null;
  }

  @override
  void go(int delta) => web.window.history.go(delta);
}
