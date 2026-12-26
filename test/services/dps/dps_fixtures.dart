import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/services/dps/dps_loadout.dart';

/// Real operators of the Korean tables, by id, trimmed by hand to what the
/// calculator reads: stats, trust, ATK potentials, the numbers of the trait
/// and the skills the tests use. A skill has its last level only (mastery 3,
/// or level 7 for Kroos), except Exusiai's, which has all ten.
final Map<String, OperatorDetail> dpsOperators = {
  for (final entry in jsonDecode(
    File('test/services/dps/fixtures/operators.json').readAsStringSync(),
  ) as List)
    (entry as Map)['id'] as String: _operator(entry),
};

OperatorDetail _operator(Map<Object?, Object?> json) =>
    OperatorDetail.fromJson({
      'codename': '',
      'thumbnailHue': 0,
      'quote': '',
      'archetypeDescription': '',
      ...json.cast<String, Object?>(),
      'stats': _each(json['stats'], (stats) {
        return {
          ...stats,
          'min': {..._noStats, ...stats['min']! as Map},
          'max': {..._noStats, ...stats['max']! as Map},
        };
      }),
      'traits': _each(json['traits'], (trait) => {..._noTrait, ...trait}),
      'potentials': _each(
        json['potentials'],
        (potential) => {'description': '', ...potential},
      ),
      'skills': _each(json['skills'], (skill) {
        return {
          'description': '',
          ...skill,
          'levels': _each(
            skill['levels'],
            (level) => {'description': '', ...level},
          ),
        };
      }),
      'modules': _each(json['modules'], (module) {
        return {
          'uniEquipIcon': '',
          'typeIcon': '',
          'charId': '',
          'isSpecialEquip': false,
          ...module,
          'battlePhases': _each(module['battlePhases'], (phase) {
            return {
              ...phase,
              'parts': _each(phase['parts'], (part) {
                return {
                  ...part,
                  'traitCandidates': _each(
                    part['traitCandidates'],
                    (trait) => {..._noTrait, ...trait},
                  ),
                };
              }),
            };
          }),
        };
      }),
    });

const _noStats = {
  'hp': 1,
  'resistance': 0,
  'redeployTime': 70,
  'dpCost': 10,
};
const _noTrait = {
  'groupKey': '',
  'description': '',
  'elite': 0,
  'level': 1,
  'requiredPotentialRank': 0,
};

List<Object?> _each(
  Object? list,
  Map<Object?, Object?> Function(Map<Object?, Object?> entry) convert,
) =>
    [
      for (final entry in list as List? ?? const [])
        convert(entry as Map<Object?, Object?>).cast<String, Object?>(),
    ];

/// The last promotion and level, full trust, no potential, no module, every
/// skill at its last level.
DpsLoadout dpsPlainLoadout(OperatorDetail detail) =>
    DpsLoadout.full(detail, id: 1).copyWith(clearModule: true);
