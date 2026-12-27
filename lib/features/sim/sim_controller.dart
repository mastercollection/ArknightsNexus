import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/errors/app_failure.dart';
import '../../data_sources/region_code.dart';
import '../../domain/packs/level_index.dart';
import '../../domain/stage.dart';
import '../../services/level_index_service.dart';
import '../../services/sim/sim_board.dart';
import '../../services/sim/sim_loadout.dart';
import '../../services/sim/sim_squad.dart';
import '../shared/region_async.dart';
import '../shared/region_snapshot_providers.dart';
import '../shared/tool_state_persister.dart';
import 'sim_tool.dart';

/// What the simulator keeps between its pages.
@immutable
class SimState {
  const SimState({
    this.loaded = false,
    this.squad = const SimSquad(),
    this.lastStageId,
    this.boards = const {},
  });

  /// False until the stored squad has been read.
  final bool loaded;

  /// Stored in the user data, with [lastStageId].
  final SimSquad squad;
  final String? lastStageId;

  /// Who stands where, by [simBoardKey]; for this session only.
  final Map<String, List<SimPlacement>> boards;

  SimState copyWith({
    SimSquad? squad,
    String? lastStageId,
    Map<String, List<SimPlacement>>? boards,
  }) =>
      SimState(
        loaded: loaded,
        squad: squad ?? this.squad,
        lastStageId: lastStageId ?? this.lastStageId,
        boards: boards ?? this.boards,
      );
}

/// A stage id means another map in another region.
String simBoardKey(String region, String stageId) => '$region|$stageId';

final simControllerProvider =
    NotifierProvider<SimController, SimState>(SimController.new);

class SimController extends Notifier<SimState> {
  late ToolStatePersister _persister;
  int _loadToken = 0;

  @override
  SimState build() {
    final persister = _persister = ToolStatePersister(
      service: ref.read(userDataServiceProvider),
      toolId: simTool.id,
      snapshot: () => {
        'squad': state.squad.toJson(),
        if (state.lastStageId != null) 'stage': state.lastStageId,
      },
      onError: (error, stackTrace) => ref
          .read(appLoggerProvider)
          .warning('simulator state save failed', error, stackTrace),
    );
    ref.onDispose(persister.dispose);
    // An import of user data replaces what is stored.
    ref.listen(dataRevisionProvider, (_, __) => unawaited(_load()));
    unawaited(_load());
    return const SimState();
  }

  Future<void> _load() async {
    final token = ++_loadToken;
    Map<String, Object?>? stored;
    try {
      stored = await _persister.load();
    } catch (error, stackTrace) {
      ref
          .read(appLoggerProvider)
          .warning('simulator state load failed', error, stackTrace);
    }
    if (token != _loadToken) {
      return;
    }
    final stage = stored?['stage'];
    state = SimState(
      loaded: true,
      squad: SimSquad.fromJson(stored?['squad']),
      lastStageId: stage is String && stage.isNotEmpty ? stage : null,
      boards: state.boards,
    );
  }

  /// Saves a waiting change at once; called when a page closes.
  void flush() => unawaited(_persister.flush());

  void _changeSquad(SimSquad squad) {
    state = state.copyWith(squad: squad);
    _persister.notifyChanged();
  }

  void setMembers(List<String> operatorIds) =>
      _changeSquad(state.squad.withMembers(operatorIds));

  void setSupport(String operatorId) =>
      _changeSquad(state.squad.withSupport(operatorId));

  void dismiss(String operatorId) =>
      _changeSquad(state.squad.without(operatorId));

  /// Null [loadout] goes back to the account's training or the maximum.
  void setLoadout(String operatorId, SimLoadout? loadout) =>
      _changeSquad(state.squad.withLoadout(operatorId, loadout));

  void openedStage(String stageId) {
    if (state.lastStageId != stageId) {
      state = state.copyWith(lastStageId: stageId);
      _persister.notifyChanged();
    }
  }

  void setBoard(String key, List<SimPlacement> placements) {
    state = state.copyWith(boards: {...state.boards, key: placements});
  }
}

/// Where a member's training comes from.
enum SimTraining { account, max, support, own }

/// The squad's operators with the selected region's data, by id. A member
/// the region does not have is missing.
final simUnitsProvider = Provider<Map<String, SimUnit>>((ref) {
  final squad = ref.watch(simControllerProvider.select((s) => s.squad));
  final snapshot = ref.watch(regionSnapshotProvider).valueOrNull;
  final account = ref.watch(accountProfileProvider).valueOrNull;
  if (snapshot == null || squad.all.isEmpty) {
    return const {};
  }
  final byId = {
    for (final operator in snapshot.operators)
      if (squad.contains(operator.id)) operator.id: operator,
  };
  final units = <String, SimUnit>{};
  for (final member in squad.all) {
    final operator = byId[member.operatorId];
    if (operator == null) {
      continue;
    }
    final own = member.loadout;
    // A support unit is a friend's: the account says nothing of it.
    final trained = identical(member, squad.support)
        ? null
        : account?.operator(operator.id);
    units[operator.id] = SimUnit(
      operator: operator,
      loadout: own != null
          ? own.fitted(operator)
          : trained != null
              ? SimLoadout.owned(operator, trained)
              : SimLoadout.max(operator),
    );
  }
  return units;
});

final simTrainingProvider =
    Provider.family<SimTraining, String>((ref, operatorId) {
  final squad = ref.watch(simControllerProvider.select((s) => s.squad));
  final account = ref.watch(accountProfileProvider).valueOrNull;
  final support = squad.support?.operatorId == operatorId;
  final member = squad.all.where((m) => m.operatorId == operatorId).firstOrNull;
  return member?.loadout != null
      ? SimTraining.own
      : support
          ? SimTraining.support
          : account?.operator(operatorId) != null
              ? SimTraining.account
              : SimTraining.max;
});

final simStagesOfProvider = FutureProvider.autoDispose
    .family<List<StageSummary>, RegionCode>((ref, region) {
  ref.watch(dataRevisionProvider);
  return ref.watch(stageServiceProvider).listStages(region);
});

/// [simStagesOfProvider] of the selected region.
final simStagesProvider = ofSelectedRegionAutoDispose(simStagesOfProvider);

/// The stages' map files upstream has; null while it is not known, and then
/// no stage is called unavailable.
final simLevelIndexOfProvider = FutureProvider.autoDispose
    .family<LevelIndex?, RegionCode>((ref, region) async {
  ref.watch(dataRevisionProvider);
  try {
    return await ref.watch(levelIndexServiceProvider).index(region);
  } on PackUnavailableFailure {
    return null;
  }
});

/// [simLevelIndexOfProvider] of the selected region.
final simLevelIndexProvider =
    ofSelectedRegionAutoDispose(simLevelIndexOfProvider);

/// A stage's battle, and where units may stand in it.
typedef SimStage = ({StageDetail detail, SimBoard board});

final simStageOfProvider = FutureProvider.autoDispose
    .family<SimStage, (RegionCode, String)>((ref, key) async {
  final (region, stageId) = key;
  ref.watch(dataRevisionProvider);
  final detail =
      await ref.watch(stageServiceProvider).stageDetail(region, stageId);
  return (detail: detail, board: SimBoard(detail));
});

/// [simStageOfProvider] of the selected region.
final simStageProvider = ofSelectedRegionFamilyAutoDispose(simStageOfProvider);
