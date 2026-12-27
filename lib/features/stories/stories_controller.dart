import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../shared/tool_state_persister.dart';
import 'stories_state.dart';
import 'stories_tool.dart';

/// The [StoriesState] of the story pages. Lives as long as one of them is
/// open; what is not saved by then is saved at the end.
class StoriesController extends ChangeNotifier {
  StoriesController(this._ref) {
    _persister = ToolStatePersister(
      service: _ref.read(userDataServiceProvider),
      toolId: storiesTool.id,
      snapshot: () => _state.toJson(),
      onReplaced: () => unawaited(load()),
      onError: (error, stackTrace) => _ref
          .read(appLoggerProvider)
          .warning('stories: saving the place failed', error, stackTrace),
    );
    _ref.listen(userDataRevisionProvider, (_, __) => unawaited(load()));
    unawaited(load());
  }

  final Ref _ref;
  late final ToolStatePersister _persister;
  bool _disposed = false;

  StoriesState _state = const StoriesState();
  StoriesState get state => _state;

  /// Whether [state] is the saved one: a page opened before would start an
  /// episode at its beginning.
  bool _loaded = false;
  bool get loaded => _loaded;

  /// Reads the saved state, at first and after a user data import.
  Future<void> load() async {
    var state = const StoriesState();
    try {
      state = StoriesState.fromJson(await _persister.load());
    } catch (error, stackTrace) {
      if (_disposed) {
        return;
      }
      _ref
          .read(appLoggerProvider)
          .warning('stories: reading the place failed', error, stackTrace);
    }
    if (_disposed) {
      return;
    }
    _state = state;
    _loaded = true;
    notifyListeners();
  }

  void setFontSize(int size) => _change(
        _state.copyWith(
          fontSize:
              size.clamp(StoriesState.minFontSize, StoriesState.maxFontSize),
        ),
      );

  void setDoctorName(String name) =>
      _change(_state.copyWith(doctorName: cleanDoctorName(name)));

  void setScenePictures(bool value) =>
      _change(_state.copyWith(scenePictures: value));

  /// Notes where the set [setId] was left.
  void setPlace(String setId, StoryPlace place) {
    if (_state.places[setId] != place || _state.places.keys.last != setId) {
      _change(_state.withPlace(setId, place));
    }
  }

  void _change(StoriesState state) {
    if (_disposed) {
      return;
    }
    _state = state;
    notifyListeners();
    _persister.notifyChanged();
  }

  @override
  void dispose() {
    _disposed = true;
    _persister.dispose();
    super.dispose();
  }
}

final storiesControllerProvider =
    ChangeNotifierProvider.autoDispose<StoriesController>(
  StoriesController.new,
);
