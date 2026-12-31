import 'dart:convert';

import '../data_sources/region_code.dart';
import '../domain/account_profile.dart';
import 'share_code.dart';

/// Share codes of a roster: which operators an account owns and how far they
/// are trained. No UID, nickname or e-mail is in it.
///
/// The payload is text of seven lines. The first names the region; every
/// other one holds one field of all operators, in the order of their ids:
/// deflate shortens a column of one kind better than whole records, and no
/// table of ids is needed that would have to grow with the game.
///
/// ```
/// kr                       region
/// 002_amiya,103_angel      ids without `char_`
/// 22                       elite, one digit each
/// 8090                     level, two digits each
/// 05                       potential (0 to 5), one digit each
/// 777,aa7                  level of each skill, `a` for 10
/// 23,21+33                 modules: number and stage
/// ```
///
/// A module is written as the number of its id and its stage
/// (`uniequip_002_angel` of `char_103_angel` at stage 3 is `23`); one whose id
/// does not end like the operator's is written whole, `uniequip_002_x=3`.

/// Kind letter and query parameter of the codes (`/account?roster=r1.…`).
const rosterCodeKind = 'r';
const rosterCodeVersion = 1;
const rosterCodeParameter = 'roster';

/// More operators than the game has by a wide margin.
const _maxOperators = 2000;

/// What a code holds.
final class SharedRoster {
  const SharedRoster({required this.region, required this.operators});

  final RegionCode region;

  /// Sorted by id.
  final List<AccountOperator> operators;
}

/// Leaves out what no code can hold (an entry without a proper id). Throws
/// [ShareCodeException] when the roster is too large for a code.
String encodeRosterCode(SharedRoster roster) {
  final byId = {
    for (final operator in roster.operators)
      if (_idPattern.hasMatch(operator.operatorId))
        operator.operatorId: operator,
  };
  final operators = [
    for (final id in byId.keys.toList()..sort()) byId[id]!,
  ];
  String column(String Function(AccountOperator) value, [String gap = '']) =>
      operators.map(value).join(gap);
  final payload = [
    roster.region.value,
    column((o) => o.operatorId.substring(_idPrefix.length), ','),
    column((o) => '${o.elite.clamp(0, 2)}'),
    column((o) => '${o.level.clamp(1, 99)}'.padLeft(2, '0')),
    column((o) => '${o.potential.clamp(0, 5)}'),
    column(
      (o) => [
        for (final level in o.skillLevels)
          level.clamp(1, 10).toRadixString(_skillRadix),
      ].join(),
      ',',
    ),
    column(_modulesText, ','),
  ].join('\n');
  return encodeShareCode(
    kind: rosterCodeKind,
    version: rosterCodeVersion,
    payload: utf8.encode(payload),
  );
}

/// Throws [ShareCodeException] and nothing else, whatever [text] is.
SharedRoster decodeRosterCode(String text) {
  final code = decodeShareCode(
    text,
    kind: rosterCodeKind,
    maxVersion: rosterCodeVersion,
  );
  try {
    return _parse(utf8.decode(code.payload));
  } on FormatException {
    // A share code has no checksum: damage shows here at the latest.
    throw const ShareCodeException(ShareCodeError.malformed);
  }
}

SharedRoster _parse(String payload) {
  final lines = payload.split('\n');
  if (lines.length != 7) {
    throw const FormatException('fields');
  }
  final region = RegionCode.parse(lines[0]);
  final ids = lines[1].isEmpty ? const <String>[] : lines[1].split(',');
  final count = ids.length;
  if (count > _maxOperators || ids.toSet().length != count) {
    throw const FormatException('ids');
  }
  final elites = _digits(lines[2], count, 1);
  final levels = _digits(lines[3], count, 2);
  final potentials = _digits(lines[4], count, 1);
  final skills = _column(lines[5], count);
  final modules = _column(lines[6], count);
  return SharedRoster(
    region: region,
    operators: [
      for (var i = 0; i < count; i++)
        _operator(
          '$_idPrefix${ids[i]}',
          elite: elites[i],
          level: levels[i],
          potential: potentials[i],
          skills: skills[i],
          modules: modules[i],
        ),
    ],
  );
}

AccountOperator _operator(
  String id, {
  required int elite,
  required int level,
  required int potential,
  required String skills,
  required String modules,
}) {
  if (!_idPattern.hasMatch(id) || elite > 2 || level < 1 || potential > 5) {
    throw const FormatException('operator');
  }
  // Amiya's forms have two or three skills each.
  if (!RegExp(r'^[1-9a]{0,9}$').hasMatch(skills)) {
    throw const FormatException('skills');
  }
  return AccountOperator(
    operatorId: id,
    elite: elite,
    level: level,
    potential: potential,
    skillLevels: [
      for (final digit in skills.split(''))
        if (digit.isNotEmpty) int.parse(digit, radix: _skillRadix),
    ],
    modules: {
      if (modules.isNotEmpty)
        for (final module in modules.split('+'))
          ...switch (_module(module, _tailOf(id))) {
            (final moduleId, final stage) => {moduleId: stage},
          },
    },
  );
}

String _modulesText(AccountOperator operator) {
  final tail = _tailOf(operator.operatorId);
  final entries = <String>[];
  for (final id in operator.modules.keys.toList()..sort()) {
    final stage = operator.modules[id]!.clamp(1, 9);
    final match = _modulePattern.firstMatch(id);
    if (match == null) {
      continue;
    }
    final number = int.parse(match[1]!);
    entries.add(
      match[2] == tail && number > 0 ? '$number$stage' : '$id=$stage',
    );
  }
  return entries.join('+');
}

(String, int) _module(String text, String tail) {
  final whole = _wholeModulePattern.firstMatch(text);
  if (whole != null) {
    return (whole[1]!, int.parse(whole[2]!));
  }
  if (!RegExp(r'^[1-9][0-9]{0,2}[1-9]$').hasMatch(text)) {
    throw const FormatException('module');
  }
  final number = text.substring(0, text.length - 1).padLeft(3, '0');
  return ('uniequip_${number}_$tail', int.parse(text[text.length - 1]));
}

/// `amiya` of `char_002_amiya`.
String _tailOf(String operatorId) =>
    operatorId.substring(operatorId.indexOf('_', _idPrefix.length) + 1);

List<int> _digits(String text, int count, int width) {
  if (text.length != count * width || !RegExp(r'^[0-9]*$').hasMatch(text)) {
    throw const FormatException('digits');
  }
  return [
    for (var i = 0; i < count; i++)
      int.parse(text.substring(i * width, (i + 1) * width)),
  ];
}

List<String> _column(String text, int count) {
  final values = count == 0 && text.isEmpty ? <String>[] : text.split(',');
  if (values.length != count) {
    throw const FormatException('column');
  }
  return values;
}

const _idPrefix = 'char_';
const _skillRadix = 11;
final _idPattern = RegExp(r'^char_[0-9]{1,6}_[a-z0-9_]{1,40}$');
final _modulePattern = RegExp(r'^uniequip_([0-9]{3})_([a-z0-9_]{1,40})$');
final _wholeModulePattern =
    RegExp(r'^(uniequip_[0-9]{3}_[a-z0-9_]{1,40})=([1-9])$');
