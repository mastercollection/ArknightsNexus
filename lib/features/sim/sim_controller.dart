import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/errors/app_failure.dart';
import '../../data_sources/region_code.dart';
import '../../domain/account_profile.dart';
import '../../domain/operator.dart';
import '../../domain/packs/level_index.dart';
import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/level_index_service.dart';
import '../../services/sim/sim_board.dart';
import '../../services/sim/sim_drawing.dart';
import '../../services/sim/sim_layout.dart';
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
    this.lastBoard,
    this.boards = const {},
    this.drawings = const {},
  });

  /// False until the stored squad has been read.
  final bool loaded;

  /// Stored in the user data, with [lastStageId] and what is on
  /// [lastBoard].
  final SimSquad squad;
  final String? lastStageId;

  /// The [simBoardKey] of the board that was opened last.
  final String? lastBoard;

  /// Who stands where and what is drawn, by [simBoardKey]. All but
  /// [lastBoard] are for this session only.
  final Map<String, List<SimPlacement>> boards;
  final Map<String, List<SimDrawing>> drawings;

  SimState copyWith({
    SimSquad? squad,
    String? lastStageId,
    String? lastBoard,
    Map<String, List<SimPlacement>>? boards,
    Map<String, List<SimDrawing>>? drawings,
  }) =>
      SimState(
        loaded: loaded,
        squad: squad ?? this.squad,
        lastStageId: lastStageId ?? this.lastStageId,
        lastBoard: lastBoard ?? this.lastBoard,
        boards: boards ?? this.boards,
        drawings: drawings ?? this.drawings,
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
        if (_boardJson() case final board?) 'board': board,
      },
      onReplaced: () => unawaited(_load()),
      onError: (error, stackTrace) => ref
          .read(appLoggerProvider)
          .warning('simulator state save failed', error, stackTrace),
    );
    ref.onDispose(persister.dispose);
    // An import of user data replaces what is stored.
    ref.listen(
      userDataRevisionProvider,
      (_, __) => unawaited(_load(imported: true)),
    );
    unawaited(_load());
    return const SimState();
  }

  /// What is on the last board; null when it is empty.
  Map<String, Object?>? _boardJson() {
    final key = state.lastBoard;
    final placements = state.boards[key] ?? const [];
    final drawings = state.drawings[key] ?? const [];
    return placements.isEmpty && drawings.isEmpty
        ? null
        : {
            'key': key,
            'units': [for (final placement in placements) placement.toJson()],
            'drawings': [for (final drawing in drawings) drawing.toJson()],
          };
  }

  /// [imported]: the stored state comes from another user file, and the
  /// boards of this session go with the one before.
  Future<void> _load({bool imported = false}) async {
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
    var boards = imported ? const <String, List<SimPlacement>>{} : state.boards;
    var drawings =
        imported ? const <String, List<SimDrawing>>{} : state.drawings;
    String? lastBoard;
    if (stored?['board'] case {'key': final String key} && final Map board) {
      List<T> read<T extends Object>(Object? list, T? Function(Object?) parse) {
        return list is List
            ? list.map(parse).whereType<T>().toList()
            : const [];
      }

      lastBoard = key;
      boards = {...boards, key: read(board['units'], SimPlacement.tryParse)};
      drawings = {
        ...drawings,
        key: read(board['drawings'], SimDrawing.tryParse)
            .take(simMaxDrawings)
            .toList(),
      };
    }
    state = SimState(
      loaded: true,
      squad: SimSquad.fromJson(stored?['squad']),
      lastStageId: stage is String && stage.isNotEmpty ? stage : null,
      // A page may be open already.
      lastBoard: imported ? lastBoard : state.lastBoard ?? lastBoard,
      boards: boards,
      drawings: drawings,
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
    final board = simBoardKey(ref.read(regionProvider).value, stageId);
    if (state.lastStageId != stageId || state.lastBoard != board) {
      state = state.copyWith(lastStageId: stageId, lastBoard: board);
      _persister.notifyChanged();
    }
  }

  /// The state with [key] as the last board, which is the one that is saved:
  /// after an import it is another one than the open page's.
  SimState _opened(String key) => key == state.lastBoard
      ? state
      : state.copyWith(
          lastStageId: key.substring(key.indexOf('|') + 1),
          lastBoard: key,
        );

  void setBoard(String key, List<SimPlacement> placements) {
    state = _opened(key).copyWith(boards: {...state.boards, key: placements});
    _persister.notifyChanged();
  }

  void setDrawings(String key, List<SimDrawing> drawings) {
    state = _opened(key).copyWith(drawings: {...state.drawings, key: drawings});
    _persister.notifyChanged();
  }

  /// Puts a layout in place of the squad and of its stage's board. A member
  /// trained the way it would start here anyway goes on following the
  /// account.
  void openLayout(SimLayoutFit fit) {
    final layout = fit.layout;
    final account = ref.read(accountProfileProvider).valueOrNull;
    final support = layout.squad.support?.operatorId;
    final key = simBoardKey(ref.read(regionProvider).value, layout.stageId);
    state = state.copyWith(
      squad: layout.squad.mapped((member) {
        final id = member.operatorId;
        final start = simStartLoadout(
          fit.units[id]!.operator,
          account,
          support: id == support,
        );
        return member.loadout == start ? SimMember(id) : member;
      }),
      lastStageId: layout.stageId,
      lastBoard: key,
      boards: {...state.boards, key: layout.placements},
      drawings: {...state.drawings, key: layout.drawings},
    );
    _persister.notifyChanged();
  }
}

/// The training a member without one of its own has: the account's, else the
/// maximum. A [support] unit is a friend's: the account says nothing of it.
SimLoadout simStartLoadout(
  OperatorDetail operator,
  AccountProfile? account, {
  required bool support,
}) {
  final owned = support ? null : account?.operator(operator.id);
  return owned == null
      ? SimLoadout.max(operator)
      : SimLoadout.owned(operator, owned);
}

/// Where a member's training comes from.
enum SimTraining { account, max, support, own }

/// The squad's operators and the summons they bring, with the selected
/// region's data, by [SimUnit.id]. A member the region does not have is
/// missing.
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
    units.addAll(
      simUnitsOf(
        SimUnit(
          operator: operator,
          loadout: member.loadout?.fitted(operator) ??
              simStartLoadout(
                operator,
                account,
                support: identical(member, squad.support),
              ),
        ),
      ),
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
