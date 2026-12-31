import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../shared/tool_state_persister.dart';
import 'gallery_tool.dart';

/// The settings of the gallery, saved in `toolState['gallery']`.
class GallerySettings extends ChangeNotifier {
  GallerySettings(this._ref) {
    _persister = ToolStatePersister(
      service: _ref.read(userDataServiceProvider),
      toolId: galleryTool.id,
      snapshot: () => {'hideSpoilers': _hideSpoilers},
      onReplaced: () => unawaited(_load()),
      onError: (error, stackTrace) => _ref
          .read(appLoggerProvider)
          .warning('gallery: saving the settings failed', error, stackTrace),
    );
    _ref.listen(userDataRevisionProvider, (_, __) => unawaited(_load()));
    unawaited(_load());
  }

  final Ref _ref;
  late final ToolStatePersister _persister;
  bool _disposed = false;
  bool _loaded = false;
  bool _hideSpoilers = true;

  /// False until the saved settings were read; a change waits for them.
  bool get isLoaded => _loaded;

  /// Whether captions and pictures stay covered until tapped. True unless
  /// the user switched it off, also while the settings are being read.
  bool get hideSpoilers => _hideSpoilers;

  set hideSpoilers(bool value) {
    if (!_loaded || value == _hideSpoilers) {
      return;
    }
    _hideSpoilers = value;
    notifyListeners();
    _persister.notifyChanged();
    // One tap is one change: nothing to wait for.
    unawaited(_persister.flush());
  }

  Future<void> _load() async {
    Map<String, Object?>? state;
    try {
      state = await _persister.load();
    } catch (error, stackTrace) {
      if (_disposed) {
        return;
      }
      _ref
          .read(appLoggerProvider)
          .warning('gallery: reading the settings failed', error, stackTrace);
    }
    if (_disposed) {
      return;
    }
    _hideSpoilers = switch (state?['hideSpoilers']) {
      final bool value => value,
      _ => true,
    };
    _loaded = true;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _persister.dispose();
    super.dispose();
  }
}

final gallerySettingsProvider =
    ChangeNotifierProvider.autoDispose<GallerySettings>(GallerySettings.new);
