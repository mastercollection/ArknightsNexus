import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/errors/app_failure.dart';
import '../../services/sim/sim_drawing.dart';
import '../../services/sim/sim_saved_layouts.dart';

/// The tool state document of the saved layouts, next to the simulator's
/// own (`sim`): each may hold 32 KiB.
const simLayoutsToolId = 'sim_layouts';

/// Fixed in tests.
final simClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

@immutable
class SimLayoutsState {
  const SimLayoutsState({this.loaded = false, this.layouts = const []});

  final bool loaded;

  /// The last saved first.
  final List<SimSavedLayout> layouts;

  bool has(String name) => layouts.any((layout) => layout.name == name);
}

/// How a change of the saved layouts ended.
enum SimLayoutsResult {
  done,

  /// There are [simMaxLayouts] already.
  full,

  /// The stored document would be too large.
  tooLarge,

  /// Another layout has the name.
  nameTaken,

  /// It could not be stored.
  failed,
}

final simLayoutsProvider =
    NotifierProvider<SimLayouts, SimLayoutsState>(SimLayouts.new);

/// The layouts saved under a name. A change is stored at once and shown only
/// when that worked, so the user learns of a refusal where it happens; the
/// kit's persister saves later and in silence.
class SimLayouts extends Notifier<SimLayoutsState> {
  int _loadToken = 0;

  /// The change under way: the next one starts from its result.
  Future<void> _last = Future.value();

  @override
  SimLayoutsState build() {
    // An import of user data replaces what is stored, and the app in another
    // browser tab writes to it too.
    ref.listen(userDataRevisionProvider, (_, __) => unawaited(_load()));
    final elsewhere = ref
        .read(userDataServiceProvider)
        .writtenElsewhere
        .listen((_) => unawaited(_load()));
    ref.onDispose(elsewhere.cancel);
    unawaited(_load());
    return const SimLayoutsState();
  }

  Future<void> _load() async {
    final token = ++_loadToken;
    final layouts = await _read();
    if (layouts != null && token == _loadToken) {
      state = SimLayoutsState(loaded: true, layouts: layouts);
    }
  }

  /// The stored layouts; null when they cannot be read.
  Future<List<SimSavedLayout>?> _read() async {
    try {
      return simLayoutsFromJson(
        await ref.read(userDataServiceProvider).readToolState(simLayoutsToolId),
      );
    } catch (error, stackTrace) {
      _warn('load', error, stackTrace);
      return null;
    }
  }

  /// Keeps [code] under [name], in place of the layout that has the name.
  Future<SimLayoutsResult> save(String name, String code) => _change((layouts) {
        final line = simOneLine(name, simMaxLayoutName);
        final others = [
          for (final layout in layouts)
            if (layout.name != line) layout,
        ];
        if (others.length >= simMaxLayouts) {
          return (null, SimLayoutsResult.full);
        }
        final now = ref.read(simClockProvider)();
        return (
          [
            SimSavedLayout(
              name: line,
              savedAt: now.millisecondsSinceEpoch ~/ 1000,
              code: code,
            ),
            ...others,
          ],
          SimLayoutsResult.done,
        );
      });

  Future<SimLayoutsResult> rename(String name, String to) => _change((layouts) {
        final line = simOneLine(to, simMaxLayoutName);
        if (line != name && layouts.any((layout) => layout.name == line)) {
          return (null, SimLayoutsResult.nameTaken);
        }
        return (
          [
            for (final layout in layouts)
              layout.name == name
                  ? SimSavedLayout(
                      name: line,
                      savedAt: layout.savedAt,
                      code: layout.code,
                    )
                  : layout,
          ],
          SimLayoutsResult.done,
        );
      });

  Future<SimLayoutsResult> delete(String name) => _change(
        (layouts) => (
          [
            for (final layout in layouts)
              if (layout.name != name) layout,
          ],
          SimLayoutsResult.done,
        ),
      );

  /// Stores what [change] makes of the layouts; null changes nothing.
  Future<SimLayoutsResult> _change(
    (List<SimSavedLayout>?, SimLayoutsResult) Function(
      List<SimSavedLayout> layouts,
    ) change,
  ) {
    final result = _last.then((_) async {
      // Read again each time: the whole list is written, and another browser
      // tab may have saved a layout that this one does not show.
      final stored = await _read();
      if (stored == null) {
        // Writing now would replace layouts that could not be read.
        return SimLayoutsResult.failed;
      }
      final (layouts, result) = change(stored);
      if (layouts == null) {
        _loadToken++;
        state = SimLayoutsState(loaded: true, layouts: stored);
        return result;
      }
      try {
        await ref.read(userDataServiceProvider).writeToolState(
              simLayoutsToolId,
              layouts.isEmpty ? null : simLayoutsToJson(layouts),
            );
      } on InvalidInputFailure {
        return SimLayoutsResult.tooLarge;
      } catch (error, stackTrace) {
        _warn('save', error, stackTrace);
        return SimLayoutsResult.failed;
      }
      // What a load began before this has read is older.
      _loadToken++;
      state = SimLayoutsState(loaded: true, layouts: layouts);
      return result;
    });
    _last = result.then((_) {});
    return result;
  }

  void _warn(String what, Object error, StackTrace stackTrace) => ref
      .read(appLoggerProvider)
      .warning('simulator layouts $what failed', error, stackTrace);
}
