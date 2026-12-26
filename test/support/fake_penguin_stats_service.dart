import 'dart:async';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/domain/penguin_matrix.dart';
import 'package:arknight_nexus/services/farming_service.dart';
import 'package:arknight_nexus/services/penguin_stats_service.dart';

/// Configurable [PenguinStatsService] fake for widget tests. Returns the
/// registered entries for an item id without touching the network.
class FakePenguinStatsService implements PenguinStatsService {
  FakePenguinStatsService([Map<String, List<PenguinMatrixEntry>>? byItemId])
      : _byItemId = byItemId ?? const {};

  final Map<String, List<PenguinMatrixEntry>> _byItemId;
  final requestedServers = <PenguinServer>[];

  @override
  Future<List<PenguinMatrixEntry>> getItemMatrix(
    String itemId, {
    PenguinServer server = PenguinServer.cn,
  }) async {
    requestedServers.add(server);
    return _byItemId[itemId.trim()] ?? const [];
  }
}

/// [FarmingService] fake: returns the registered matrix of a server, or
/// throws [error] / a [NetworkFailure] when it has none.
class FakeFarmingService implements FarmingService {
  FakeFarmingService([Map<PenguinServer, PenguinMatrix>? matrices])
      : matrices = {...?matrices};

  final Map<PenguinServer, PenguinMatrix> matrices;

  /// Thrown instead of an answer while set.
  AppFailure? error;

  /// Holds every answer back until it completes, while set.
  Completer<void>? gate;

  /// One entry per call: the server and whether it asked for a download.
  final requests = <(PenguinServer, bool)>[];

  @override
  Future<PenguinMatrix> matrix(
    PenguinServer server, {
    bool refresh = false,
  }) async {
    requests.add((server, refresh));
    await gate?.future;
    final failure = error;
    if (failure != null) {
      throw failure;
    }
    final matrix = matrices[server];
    if (matrix == null) {
      throw NetworkFailure('No fake matrix registered for ${server.value}');
    }
    return matrix;
  }
}
