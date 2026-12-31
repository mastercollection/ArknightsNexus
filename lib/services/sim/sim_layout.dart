import 'dart:convert';

import '../../domain/operator.dart';
import '../../domain/stage.dart';
import '../share_code.dart';
import 'sim_board.dart';
import 'sim_drawing.dart';
import 'sim_loadout.dart';
import 'sim_range.dart';
import 'sim_squad.dart';

/// The query parameter of a layout link: `/tools/sim?layout=<code>`.
const simLayoutParameter = 'layout';

const _kind = 's';

/// Version 1 has no summons. A layout without any is still written as one,
/// so that apps before version 2 open it.
const _version = 1;
const _versionWithSummons = 2;

const _maxIdLength = 64;
const _maxTile = 255;
const _maxSkill = 9;
const _maxSummons = 100;

/// A whole board: the stage, the squad with its training, who stands where,
/// and the drawings. The stage id also says the variant (a challenge stage
/// has an id of its own).
class SimLayout {
  const SimLayout({
    required this.stageId,
    this.squad = const SimSquad(),
    this.placements = const [],
    this.drawings = const [],
  });

  /// The board as [units] show it: every member gets the training it has
  /// now written down, because one without follows the account of whoever
  /// opens the layout.
  factory SimLayout.of({
    required String stageId,
    required SimSquad squad,
    required Map<String, SimUnit> units,
    required List<SimPlacement> placements,
    required List<SimDrawing> drawings,
  }) =>
      SimLayout(
        stageId: stageId,
        squad: squad.mapped(
          (member) => SimMember(
            member.operatorId,
            loadout: units[member.operatorId]?.loadout ?? member.loadout,
          ),
        ),
        placements: placements,
        drawings: drawings,
      );

  final String stageId;
  final SimSquad squad;

  /// Of members of [squad] and their summons only.
  final List<SimPlacement> placements;
  final List<SimDrawing> drawings;

  /// The layout as a share code. Version 1 holds a JSON object:
  ///
  /// - `s`: stage id
  /// - `m`: the members, each `[id, elite, skill, skill level]` with module
  ///   id and stage behind it when it has one, or the id alone
  /// - `u`: the support unit, like a member
  /// - `p`: the placements, `[index in m, row, column, quarter turns]`; the
  ///   support unit's index comes after the last member's
  /// - `d`: the drawings ([SimDrawing.toJson])
  ///
  /// Version 2 adds the summons:
  ///
  /// - `t`: the summons on the map, `[index in m, summon id, row, column,
  ///   quarter turns]`
  ///
  /// `u`, `p`, `d` and `t` are left out when empty.
  String encode() => encodeShareCode(
        kind: _kind,
        version: placements.any((placement) => placement.tokenId != null)
            ? _versionWithSummons
            : _version,
        payload: utf8.encode(jsonEncode(_toJson())),
      );

  /// Throws [ShareCodeException] and nothing else, whatever [code] is.
  factory SimLayout.decode(String code) {
    final share =
        decodeShareCode(code, kind: _kind, maxVersion: _versionWithSummons);
    try {
      return SimLayout._fromJson(jsonDecode(utf8.decode(share.payload)));
    } on FormatException {
      throw const ShareCodeException(ShareCodeError.malformed);
    }
  }

  Map<String, Object> _toJson() {
    final ids = [for (final member in squad.all) member.operatorId];
    final operators = placements.where((p) => p.tokenId == null);
    final summons = placements.where((p) => p.tokenId != null);
    return {
      's': stageId,
      'm': [for (final member in squad.members) _memberJson(member)],
      if (squad.support case final support?) 'u': _memberJson(support),
      if (operators.isNotEmpty)
        'p': [
          for (final placement in operators)
            if (ids.indexOf(placement.operatorId) case final index
                when index >= 0)
              [
                index,
                placement.tile.row,
                placement.tile.col,
                placement.facing.turns,
              ],
        ],
      if (drawings.isNotEmpty)
        'd': [for (final drawing in drawings) drawing.toJson()],
      if (summons.isNotEmpty)
        't': [
          for (final placement in summons)
            if (ids.indexOf(placement.operatorId) case final index
                when index >= 0)
              [
                index,
                placement.tokenId!,
                placement.tile.row,
                placement.tile.col,
                placement.facing.turns,
              ],
        ],
    };
  }

  factory SimLayout._fromJson(Object? json) {
    if (json is! Map) {
      throw const FormatException('layout');
    }
    final squad = SimSquad(
      members: [
        for (final entry in _list(json['m'], SimSquad.size)) _member(entry),
      ],
      support: json['u'] == null ? null : _member(json['u']),
    );
    final ids = [for (final member in squad.all) member.operatorId];
    if (ids.toSet().length != ids.length) {
      throw const FormatException('squad');
    }
    final placements = <String, SimPlacement>{};
    void place(List<Object?> entry, {required bool summon}) {
      if (entry.length != (summon ? 5 : 4) || ids.isEmpty) {
        throw const FormatException('placement');
      }
      final at = summon ? 2 : 1;
      final placement = SimPlacement(
        operatorId: ids[_number(entry[0], 0, ids.length - 1)],
        tokenId: summon ? _id(entry[1]) : null,
        tile: GridPosition(
          row: _number(entry[at], 0, _maxTile),
          col: _number(entry[at + 1], 0, _maxTile),
        ),
        facing: SimFacing.values[_number(entry[at + 2], 0, 3)],
      );
      if (placements.putIfAbsent(placement.id, () => placement) != placement) {
        throw const FormatException('placement');
      }
    }

    for (final (key, max) in [('p', ids.length), ('t', _maxSummons)]) {
      for (final entry in _list(json[key], max)) {
        if (entry is! List) {
          throw const FormatException('placement');
        }
        place(entry, summon: key == 't');
      }
    }
    return SimLayout(
      stageId: _id(json['s']),
      squad: squad,
      placements: placements.values.toList(),
      drawings: [
        for (final entry in _list(json['d'], simMaxDrawings))
          SimDrawing.tryParse(entry) ?? (throw const FormatException('d')),
      ],
    );
  }

  /// Whether both hold the same, training included.
  bool sameAs(SimLayout other) =>
      jsonEncode(_toJson()) == jsonEncode(other._toJson());

  /// This layout as far as it holds on [board] with the region's
  /// [operators], by id. Nothing in a link is trusted: an operator the
  /// region does not have, a unit where it may not stand (or over the
  /// deployment limit), a summon its operator does not bring with that
  /// skill and a drawing outside the map are left out.
  SimLayoutFit fittedTo(
    SimBoard board,
    Map<String, OperatorDetail> operators,
  ) {
    final units = <String, SimUnit>{};
    var unknown = 0;
    var retrained = 0;
    for (final member in squad.all) {
      final operator = operators[member.operatorId];
      if (operator == null) {
        unknown++;
        continue;
      }
      final loadout =
          member.loadout?.fitted(operator) ?? SimLoadout.max(operator);
      if (member.loadout != null && loadout != member.loadout) {
        retrained++;
      }
      units.addAll(
        simUnitsOf(SimUnit(operator: operator, loadout: loadout)),
      );
    }
    final known = [
      for (final placement in placements)
        if (units.containsKey(placement.operatorId)) placement,
    ];
    final standing = board.standing(known, units);
    final shown = [
      for (final drawing in drawings)
        if (drawing.tiles.every(board.holds)) drawing,
    ];
    SimMember fitted(SimMember member) => SimMember(
          member.operatorId,
          loadout: units[member.operatorId]!.loadout,
        );
    final support = squad.support;
    return SimLayoutFit(
      layout: SimLayout(
        stageId: stageId,
        squad: SimSquad(
          members: [
            for (final member in squad.members)
              if (units.containsKey(member.operatorId)) fitted(member),
          ],
          support:
              units.containsKey(support?.operatorId) ? fitted(support!) : null,
        ),
        placements: standing,
        drawings: shown,
      ),
      units: units,
      leftOut: unknown +
          known.length -
          standing.length +
          drawings.length -
          shown.length,
      retrained: retrained,
    );
  }
}

/// A layout made to fit a region and a map.
class SimLayoutFit {
  const SimLayoutFit({
    required this.layout,
    required this.units,
    required this.leftOut,
    required this.retrained,
  });

  final SimLayout layout;

  /// The members of [layout] and their summons, by [SimUnit.id].
  final Map<String, SimUnit> units;

  /// Operators, placements and drawings that could not be kept. The unit of
  /// an unknown operator counts once.
  final int leftOut;

  /// Members whose training is not possible in this region (a module it
  /// does not have yet) and was changed to the closest that is.
  final int retrained;
}

/// The link that opens [code] in the web app.
Uri simLayoutLink(String code) =>
    shareCodeLink('/tools/sim', simLayoutParameter, code);

/// The layout code in what a user pasted: a link or the code alone.
String? findSimLayoutCode(String input) =>
    findShareCode(input, parameter: simLayoutParameter);

Object _memberJson(SimMember member) {
  final loadout = member.loadout;
  return loadout == null
      ? member.operatorId
      : [
          member.operatorId,
          loadout.elite,
          loadout.skill,
          loadout.skillLevel,
          if (loadout.moduleId != null) ...[
            loadout.moduleId,
            loadout.moduleStage,
          ],
        ];
}

SimMember _member(Object? json) {
  if (json is String) {
    return SimMember(_id(json));
  }
  if (json is! List || (json.length != 4 && json.length != 6)) {
    throw const FormatException('member');
  }
  return SimMember(
    _id(json[0]),
    loadout: SimLoadout(
      elite: _number(json[1], 0, 2),
      skill: json[2] == null ? null : _number(json[2], 0, _maxSkill),
      skillLevel: _number(json[3], 1, 10),
      moduleId: json.length == 6 ? _id(json[4]) : null,
      moduleStage: json.length == 6 ? _number(json[5], 1, 3) : 0,
    ),
  );
}

/// An empty list for a missing one.
List<Object?> _list(Object? value, int max) {
  if (value == null) {
    return const [];
  }
  if (value is! List || value.length > max) {
    throw const FormatException('list');
  }
  return value;
}

String _id(Object? value) {
  if (value is! String || value.isEmpty || value.length > _maxIdLength) {
    throw const FormatException('id');
  }
  return value;
}

int _number(Object? value, int min, int max) {
  if (value is! int || value < min || value > max) {
    throw const FormatException('number');
  }
  return value;
}
