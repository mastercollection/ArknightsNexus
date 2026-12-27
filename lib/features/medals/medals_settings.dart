import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/packs/medals.dart';
import '../shared/tool_state_persister.dart';
import 'medals_tool.dart';

/// Whether the hidden medals of the game show what they are. The switch is
/// saved in `toolState['medals']`; a medal uncovered by a tap stays so for
/// the session.
class MedalsSettings extends ChangeNotifier {
  MedalsSettings(this._ref) {
    _persister = ToolStatePersister(
      service: _ref.read(userDataServiceProvider),
      toolId: medalsTool.id,
      snapshot: () => {'showHidden': _showHidden},
      onReplaced: () => unawaited(_load()),
      onError: (error, stackTrace) => _ref
          .read(appLoggerProvider)
          .warning('medals: saving the settings failed', error, stackTrace),
    );
    _ref.listen(userDataRevisionProvider, (_, __) => unawaited(_load()));
    unawaited(_load());
  }

  final Ref _ref;
  late final ToolStatePersister _persister;
  final _uncovered = <String>{};
  bool _disposed = false;
  bool _loaded = false;
  bool _showHidden = false;
  int _coverRevision = 0;

  /// False until the saved settings were read; a change waits for them.
  bool get isLoaded => _loaded;

  /// False unless the user switched it on, also while the settings are read.
  bool get showHidden => _showHidden;

  /// Goes up whenever [isCovered] may answer otherwise than before, for who
  /// needs to know nothing else of the settings.
  int get coverRevision => _coverRevision;

  /// Switching it off covers what was uncovered one by one as well.
  set showHidden(bool value) {
    if (!_loaded || value == _showHidden) {
      return;
    }
    _showHidden = value;
    if (!value) {
      _uncovered.clear();
    }
    _coverRevision++;
    notifyListeners();
    _persister.notifyChanged();
    // One tap is one change: nothing to wait for.
    unawaited(_persister.flush());
  }

  /// Whether the name, the picture and the texts of [medal] are held back.
  bool isCovered(Medal medal) => medal.isHidden && isHiddenCovered(medal.id);

  /// [isCovered] of the hidden medal [medalId].
  bool isHiddenCovered(String medalId) =>
      !_showHidden && !_uncovered.contains(medalId);

  void uncover(Medal medal) {
    if (_uncovered.add(medal.id)) {
      _coverRevision++;
      notifyListeners();
    }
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
          .warning('medals: reading the settings failed', error, stackTrace);
    }
    if (_disposed) {
      return;
    }
    final showHidden = state?['showHidden'] == true;
    if (showHidden != _showHidden) {
      _showHidden = showHidden;
      _coverRevision++;
    }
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

final medalsSettingsProvider =
    ChangeNotifierProvider<MedalsSettings>(MedalsSettings.new);
