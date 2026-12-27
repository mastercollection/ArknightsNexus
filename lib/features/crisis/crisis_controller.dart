import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/packs/crisis.dart';
import '../../services/hologram_rules.dart';
import '../shared/tool_state_persister.dart';
import 'crisis_tool.dart';

/// Which contracts were picked, by stage. Kept for every region alike: the
/// stages and contracts have the same ids everywhere.
@immutable
class CrisisState {
  const CrisisState({this.loaded = false, this.chosen = const {}});

  /// False until the stored choice has been read.
  final bool loaded;

  /// Ids as they were stored; [activeContracts] sorts out what holds.
  final Map<String, List<String>> chosen;

  /// The contracts that are on in [stage].
  List<HologramContract> active(HologramStage stage) =>
      activeContracts(stage, chosen[stage.id] ?? const []);
}

final crisisControllerProvider =
    NotifierProvider<CrisisController, CrisisState>(CrisisController.new);

/// Holds the choice and saves it in the `crisis` object of `toolState`.
class CrisisController extends Notifier<CrisisState> {
  late ToolStatePersister _persister;
  var _loadToken = 0;

  @override
  CrisisState build() {
    final persister = _persister = ToolStatePersister(
      service: ref.read(userDataServiceProvider),
      toolId: crisisTool.id,
      snapshot: () => {'stages': state.chosen},
      onReplaced: () => unawaited(_load()),
      onError: (error, stackTrace) => ref
          .read(appLoggerProvider)
          .warning('matrix state save failed', error, stackTrace),
    );
    ref
      ..onDispose(persister.dispose)
      // An import of user data replaces what is stored.
      ..listen(userDataRevisionProvider, (_, __) => unawaited(_load()));
    unawaited(_load());
    return const CrisisState();
  }

  Future<void> _load() async {
    final token = ++_loadToken;
    Map<String, Object?>? stored;
    try {
      stored = await _persister.load();
    } catch (error, stackTrace) {
      ref
          .read(appLoggerProvider)
          .warning('matrix state load failed', error, stackTrace);
    }
    if (token != _loadToken) {
      return;
    }
    final stages = stored?['stages'];
    state = CrisisState(
      loaded: true,
      chosen: {
        if (stages is Map)
          for (final MapEntry(:key, :value) in stages.entries)
            if (key is String && value is List)
              key: [
                for (final id in value)
                  if (id is String) id,
              ],
      },
    );
  }

  /// Saves a waiting change at once; called when a page closes.
  void flush() => unawaited(_persister.flush());

  void toggle(HologramStage stage, String contractId) => _choose(
        stage.id,
        toggleContract(stage, state.active(stage), contractId),
      );

  /// Back to what is on from the start.
  void reset(HologramStage stage) => _choose(stage.id, null);

  void _choose(String stageId, List<String>? contracts) {
    // A tap before the stored choice is there would be overwritten by it.
    if (!state.loaded) {
      return;
    }
    state = CrisisState(
      loaded: true,
      chosen: {
        for (final MapEntry(:key, :value) in state.chosen.entries)
          if (key != stageId) key: value,
        if (contracts != null) stageId: contracts,
      },
    );
    _persister.notifyChanged();
  }
}
