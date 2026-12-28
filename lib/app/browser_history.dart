/// Where the browser stands in the history of this tab. Only the web build
/// has one.
abstract interface class BrowserHistory {
  /// The number Flutter gave the current entry; null outside a browser and
  /// on an entry Flutter has not marked.
  int? get position;

  /// Moves by [delta] entries. The browser reports the entry it reaches like
  /// one the user went to.
  void go(int delta);
}

/// The platforms without a browser.
class NoBrowserHistory implements BrowserHistory {
  const NoBrowserHistory();

  @override
  int? get position => null;

  @override
  void go(int delta) {}
}
