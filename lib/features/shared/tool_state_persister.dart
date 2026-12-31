import 'dart:async';
import 'dart:convert';

import '../../services/user_data_service.dart';

/// Saves a tool page's state to its `toolState` object a moment after the
/// last change.
///
/// The page calls [load] first and again whenever `userDataRevisionProvider`
/// changes (a user data import; not for a sync, which would drop a change
/// that waits to be saved), shows what it returns, calls
/// [notifyChanged] after each change and [dispose] at its end. States are
/// compared by their JSON text, so a change taken back is not saved.
///
/// A save replaces the whole object, so a page left open in one browser tab
/// would drop what the app in another tab has saved since. [onReplaced] is
/// called for that: the stored state is another one than this page's.
class ToolStatePersister {
  ToolStatePersister({
    required UserDataService service,
    required String toolId,
    required Map<String, Object?> Function() snapshot,
    required void Function() onReplaced,
    Duration delay = const Duration(milliseconds: 600),
    void Function(Object error, StackTrace stackTrace)? onError,
  })  : _service = service,
        _toolId = toolId,
        _snapshot = snapshot,
        _onReplaced = onReplaced,
        _delay = delay,
        _onError = onError {
    _elsewhere = service.writtenElsewhere.listen((_) => _checkStored());
  }

  final UserDataService _service;
  final String _toolId;
  final Map<String, Object?> Function() _snapshot;
  final Duration _delay;

  /// Told when another browser tab has saved the state and nothing of this
  /// page waits to be saved; the page then calls [load] and shows the result.
  final void Function() _onReplaced;
  late final StreamSubscription<void> _elsewhere;

  /// Told when a save fails (a full disk, a state over the size limit); the
  /// next change tries again. Not called after [dispose].
  final void Function(Object error, StackTrace stackTrace)? _onError;

  /// JSON text of the stored state, or of the save under way; null when
  /// there is none.
  String? _saved;
  Timer? _timer;

  /// The save under way.
  Future<void>? _saving;

  /// A change waits for [_saving], or for the loads, to finish.
  bool _changed = false;
  int _loads = 0;

  /// Counts the loads begun: a save begun before one says nothing about
  /// [_saved] any more.
  int _generation = 0;
  bool _disposed = false;

  /// The stored state, taken as saved; null when there is none.
  ///
  /// It replaces what the page shows, so a waiting save is dropped: after an
  /// import it would write the old state over the imported one. A change
  /// made while this runs is saved afterwards, unless the page has shown the
  /// loaded state by then.
  Future<Map<String, Object?>?> load() async {
    _cancelTimer();
    _changed = false;
    _loads++;
    final generation = ++_generation;
    try {
      final stored = await _service.readToolState(_toolId);
      if (generation == _generation) {
        _saved = stored == null ? null : jsonEncode(stored);
      }
      return stored;
    } finally {
      _loads--;
      if (_loads == 0 && _changed && !_disposed) {
        _changed = false;
        _schedule();
      }
    }
  }

  /// Saves the snapshot after the delay without another call, if it changed.
  void notifyChanged() {
    if (_disposed) {
      return;
    }
    if (_loads > 0) {
      _changed = true;
      return;
    }
    _schedule();
  }

  /// Saves a change at once and completes when nothing is left to save. A
  /// failure goes to `onError`, not to the caller.
  Future<void> flush() async {
    if (_disposed || _loads > 0) {
      return;
    }
    _cancelTimer();
    _save();
    while (_saving != null) {
      await _saving;
    }
  }

  bool get _idle =>
      !_disposed &&
      _loads == 0 &&
      _timer == null &&
      _saving == null &&
      !_changed;

  Future<void> _checkStored() async {
    // What the user has just changed here is the newest: it is saved over
    // the other tab's state, which that tab then takes over.
    if (!_idle) {
      return;
    }
    final Map<String, Object?>? stored;
    try {
      stored = await _service.readToolState(_toolId);
    } catch (_) {
      // Unreadable: the page keeps what it shows.
      return;
    }
    if (_idle && (stored == null ? null : jsonEncode(stored)) != _saved) {
      _onReplaced();
    }
  }

  /// Saves a waiting change at once.
  void dispose() {
    if (_disposed) {
      return;
    }
    unawaited(_elsewhere.cancel());
    final waiting = _timer != null || (_changed && _loads == 0);
    _cancelTimer();
    _disposed = true;
    if (waiting) {
      // Also next to a save under way: the service runs them in order.
      _write();
    }
  }

  void _schedule() {
    _cancelTimer();
    _timer = Timer(_delay, () {
      _timer = null;
      _save();
    });
  }

  void _cancelTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void _save() {
    if (_saving != null) {
      _changed = true;
      return;
    }
    final write = _write();
    if (write == null) {
      return;
    }
    late final Future<void> saving;
    saving = write.whenComplete(() {
      if (identical(_saving, saving)) {
        _saving = null;
      }
      if (_changed && _loads == 0 && !_disposed) {
        _changed = false;
        _save();
      }
    });
    _saving = saving;
  }

  /// Starts writing the snapshot; null when it is what is stored. The
  /// returned future never fails.
  Future<void>? _write() {
    final previous = _saved;
    final generation = _generation;
    void failed(Object error, StackTrace stackTrace) {
      if (generation == _generation) {
        _saved = previous;
      }
      if (!_disposed) {
        _onError?.call(error, stackTrace);
      }
    }

    try {
      final state = _snapshot();
      final text = jsonEncode(state);
      if (text == previous) {
        return null;
      }
      _saved = text;
      return _service
          .writeToolState(_toolId, state)
          .then<void>((_) {}, onError: failed);
    } catch (error, stackTrace) {
      failed(error, stackTrace);
      return null;
    }
  }
}
