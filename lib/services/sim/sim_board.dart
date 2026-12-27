import '../../domain/operator.dart';
import '../../domain/stage.dart';
import 'sim_loadout.dart';
import 'sim_range.dart';
import 'sim_summons.dart';

/// A squad member, or a summon of one, with its data in the selected region.
class SimUnit {
  SimUnit({required this.operator, required this.loadout})
      : standsOn = simStandsOn(operator, loadout),
        counts = simCountsTowardsLimit(operator, loadout),
        ranges = simRanges(operator, loadout),
        summon = null;

  /// What [token] of [operator] is with the operator's [loadout]: a summon
  /// has its operator's elite phase. It takes no deployment slot here; in
  /// the game some do, and the tables have no field that says which.
  SimUnit.summon({
    required this.operator,
    required this.loadout,
    required OperatorToken token,
  })  : standsOn = simSummonStandsOn(token.detail),
        counts = false,
        ranges = simSummonRanges(token.detail, loadout.elite),
        summon = token.detail;

  /// The member; for a summon the one that brings it.
  final OperatorDetail operator;
  final SimLoadout loadout;
  final ({bool melee, bool ranged}) standsOn;

  /// Whether it takes a deployment slot.
  final bool counts;
  final SimRanges ranges;

  /// Null for a member.
  final OperatorDetail? summon;

  /// The key of this unit in a map of units and [SimPlacement.id] on the
  /// map: the operator's id, or [simSummonId].
  String get id =>
      summon == null ? operator.id : simSummonId(operator.id, summon!.id);

  String get name => (summon ?? operator).name;

  /// The character whose portrait shows it.
  String get portraitId => (summon ?? operator).id;
}

/// [member] and the summons it can place, by [SimUnit.id].
Map<String, SimUnit> simUnitsOf(SimUnit member) {
  final skill = member.loadout.skill;
  return {
    member.id: member,
    for (final token in simSummonsWith(
      member.operator,
      skill == null ? null : member.operator.skills[skill].id,
    ))
      simSummonId(member.id, token.detail.id): SimUnit.summon(
        operator: member.operator,
        loadout: member.loadout,
        token: token,
      ),
  };
}

/// A squad member, or a summon of one, standing on the map.
class SimPlacement {
  const SimPlacement({
    required this.operatorId,
    required this.tile,
    this.facing = SimFacing.right,
    this.tokenId,
  });

  /// The unit of id [unitId] on a tile.
  factory SimPlacement.of(
    String unitId, {
    required GridPosition tile,
    SimFacing facing = SimFacing.right,
  }) {
    final parts = simUnitIdParts(unitId);
    return SimPlacement(
      operatorId: parts.operatorId,
      tokenId: parts.tokenId,
      tile: tile,
      facing: facing,
    );
  }

  final String operatorId;

  /// The summon of [operatorId] that stands here; null for the operator.
  final String? tokenId;
  final GridPosition tile;
  final SimFacing facing;

  /// The [SimUnit.id] of what stands here.
  String get id => switch (tokenId) {
        final tokenId? => simSummonId(operatorId, tokenId),
        null => operatorId,
      };

  /// `[operator id, row, column, quarter turns]`, and the summon's id behind
  /// it for a summon.
  List<Object> toJson() => [
        operatorId,
        tile.row,
        tile.col,
        facing.turns,
        if (tokenId case final tokenId?) tokenId,
      ];

  /// Null for anything that is no placement.
  static SimPlacement? tryParse(Object? json) => switch (json) {
        [
          final String id,
          final int row,
          final int col,
          final int turns,
          ...final List<Object?> rest,
        ]
            when turns >= 0 &&
                turns < SimFacing.values.length &&
                (rest.isEmpty || (rest.length == 1 && rest.single is String)) =>
          SimPlacement(
            operatorId: id,
            tokenId: rest.firstOrNull as String?,
            tile: GridPosition(row: row, col: col),
            facing: SimFacing.values[turns],
          ),
        _ => null,
      };

  @override
  bool operator ==(Object other) =>
      other is SimPlacement &&
      other.operatorId == operatorId &&
      other.tokenId == tokenId &&
      other.tile == tile &&
      other.facing == facing;

  @override
  int get hashCode => Object.hash(operatorId, tokenId, tile, facing);
}

/// Why a unit cannot be put on a tile.
enum SimRefusal {
  /// The tile takes no unit, or the other position only.
  tile,

  /// A device of the stage stands there.
  device,

  /// Another unit stands there.
  unit,

  /// The operator that brings the summon is not on the map.
  summoner,

  /// The deployment limit is reached.
  limit,
}

/// How much of the enemies' routes a set of tiles holds.
typedef SimCoverage = ({Set<GridPosition> ground, Set<GridPosition> air});

/// Where units may stand on a stage's map, and where its enemies pass.
class SimBoard {
  SimBoard(StageDetail detail)
      : map = detail.map,
        limit = detail.options.characterLimit > 0
            ? detail.options.characterLimit
            : null,
        devices = {
          // One the level places later is not in the way at the start.
          for (final device in detail.devices)
            if (!device.hidden && _inside(detail.map, device.position))
              device.position,
        } {
    for (final path in detail.paths) {
      final tiles = _pathTiles(path, detail.map);
      (path.motionMode == 'FLY' ? airRoute : groundRoute).addAll(tiles);
      (_laneTiles[path.laneIndex] ??= {}).addAll(tiles);
    }
  }

  final StageMap map;

  /// Units on the map at once; null when the level does not say.
  final int? limit;

  /// Tiles a device of the stage stands on when the battle starts.
  final Set<GridPosition> devices;

  /// Tiles walking and flying enemies pass.
  final Set<GridPosition> groundRoute = {};
  final Set<GridPosition> airRoute = {};
  final Map<int, Set<GridPosition>> _laneTiles = {};

  /// Whether [tile] is on the map.
  bool holds(GridPosition tile) => _inside(map, tile);

  /// Whether the tile itself takes [unit], whatever stands on it. The
  /// tile's `buildableType` decides alone: ranged tiles are not always
  /// high ground, nor melee tiles always low.
  bool takes(SimUnit unit, GridPosition tile) =>
      _inside(map, tile) &&
      switch (map.tileAt(tile).buildableType) {
        'ALL' => unit.standsOn.melee || unit.standsOn.ranged,
        'MELEE' => unit.standsOn.melee,
        'RANGED' => unit.standsOn.ranged,
        _ => false,
      };

  /// Why [unit] cannot go to [tile] next to [placed] (where it may stand
  /// itself, when it moves); null when it can.
  SimRefusal? refusal(
    SimUnit unit,
    GridPosition tile, {
    required List<SimPlacement> placed,
    required Map<String, SimUnit> units,
  }) {
    if (unit.summon != null && !placed.any((p) => p.id == unit.operator.id)) {
      return SimRefusal.summoner;
    }
    if (!takes(unit, tile)) {
      return SimRefusal.tile;
    }
    if (devices.contains(tile)) {
      return SimRefusal.device;
    }
    if (placed.any((p) => p.tile == tile && p.id != unit.id)) {
      return SimRefusal.unit;
    }
    final onMap = placed.any((p) => p.id == unit.id);
    if (!onMap && !hasRoom(unit, placed: placed, units: units)) {
      return SimRefusal.limit;
    }
    return null;
  }

  /// Whether the deployment limit lets [unit] join [placed].
  bool hasRoom(
    SimUnit unit, {
    required List<SimPlacement> placed,
    required Map<String, SimUnit> units,
  }) {
    final limit = this.limit;
    return limit == null || !unit.counts || deployed(placed, units) < limit;
  }

  /// How many of [placed] take a deployment slot.
  int deployed(List<SimPlacement> placed, Map<String, SimUnit> units) =>
      placed.where((p) => units[p.id]?.counts ?? false).length;

  /// Every tile [unit] can be put on, without regard to the limit.
  Set<GridPosition> openTiles(SimUnit unit, List<SimPlacement> placed) => {
        for (final tile in _tiles)
          if (takes(unit, tile) &&
              !devices.contains(tile) &&
              !placed.any((p) => p.tile == tile && p.id != unit.id))
            tile,
      };

  /// Tiles that would take [unit] if no device stood there.
  Set<GridPosition> blockedTiles(SimUnit unit) => {
        for (final tile in devices)
          if (takes(unit, tile)) tile,
      };

  /// [placed] as far as it holds now: a member that left the squad, or that
  /// lost the module that let it stand there, is not on the map; nor is one
  /// over the limit (a member may have begun to count by a change of its
  /// skill). [changed], the member whose training was just changed, is the
  /// first to go then. A summon goes with its operator.
  List<SimPlacement> standing(
    List<SimPlacement> placed,
    Map<String, SimUnit> units, {
    String? changed,
  }) {
    final result = <SimPlacement>[];
    for (final placement in [
      for (final summons in [false, true])
        for (final last in [false, true])
          ...placed.where(
            (p) =>
                (p.tokenId != null) == summons &&
                (p.operatorId == changed) == last,
          ),
    ]) {
      final unit = units[placement.id];
      if (unit != null &&
          refusal(unit, placement.tile, placed: result, units: units) == null) {
        result.add(placement);
      }
    }
    return result;
  }

  /// The route tiles among [tiles].
  SimCoverage coverage(Set<GridPosition> tiles) => (
        ground: tiles.intersection(groundRoute),
        air: tiles.intersection(airRoute),
      );

  /// The lanes (indexes of `StageDetail.lanes`) that pass [tiles].
  Set<int> lanesThrough(Set<GridPosition> tiles) => {
        for (final MapEntry(key: lane, value: route) in _laneTiles.entries)
          if (route.any(tiles.contains)) lane,
      };

  Iterable<GridPosition> get _tiles sync* {
    for (var row = 0; row < map.height; row++) {
      for (var col = 0; col < map.width; col++) {
        yield GridPosition(row: row, col: col);
      }
    }
  }
}

bool _inside(StageMap map, GridPosition tile) =>
    tile.row >= 0 &&
    tile.row < map.height &&
    tile.col >= 0 &&
    tile.col < map.width;

/// The tiles of [path], with the ones between two steps that are apart (a
/// flying enemy goes from checkpoint to checkpoint).
Set<GridPosition> _pathTiles(StagePath path, StageMap map) {
  final tiles = <GridPosition>{};
  GridPosition? last;
  for (final step in path.steps) {
    final to = step.position;
    final from = last;
    if (from != null && !step.jump) {
      tiles.addAll(simTilesBetween(from, to));
    }
    tiles.add(to);
    last = to;
  }
  return tiles..removeWhere((tile) => !_inside(map, tile));
}

/// The tiles the straight line between two tiles' middles runs through. A
/// line that passes exactly through a corner takes the two tiles it leaves
/// and enters, not the two beside.
Iterable<GridPosition> simTilesBetween(
  GridPosition from,
  GridPosition to,
) sync* {
  final rows = to.row - from.row;
  final cols = to.col - from.col;
  // In sixteenths of a tile, so that corners are met exactly.
  final steps = 16 * (rows.abs() > cols.abs() ? rows.abs() : cols.abs());
  for (var i = 1; i < steps; i++) {
    final row = from.row + rows * i / steps;
    final col = from.col + cols * i / steps;
    // On an edge the line belongs to neither tile more than the other.
    if (_onEdge(row) || _onEdge(col)) {
      continue;
    }
    yield GridPosition(row: row.round(), col: col.round());
  }
}

bool _onEdge(double value) => ((value - value.floor()) - 0.5).abs() < 1e-9;
