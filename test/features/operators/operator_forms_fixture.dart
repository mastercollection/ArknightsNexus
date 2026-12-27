import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/packs/operator_forms.dart';
import 'package:arknight_nexus/domain/packs/preview.dart';

/// Operators of the KR snapshot, its `operator_forms` pack and the modules
/// CN has ahead of it, trimmed by hand from the published data (skills at
/// levels 1, 7 and 10 only, no upgrade costs):
///
/// - operators: Amiya with the six modules the game lists under her,
///   Matsukiri without one of her own (CN has two, one of them the empty
///   standard module), Shu with two of her own and one more in CN;
/// - Amiya's Guard and Medic forms;
/// - three operators nobody can obtain: `char_512_aprot`, who has the name
///   of a real operator, and two reserve operators;
/// - two groups of versions: Texas and SilverAsh.
final _json = jsonDecode(
  File('test/features/operators/fixtures/operator_forms_kr.json')
      .readAsStringSync(),
) as Map<String, Object?>;

/// The details of the region's operators, by id.
final formsFixtureOperators = <String, OperatorDetail>{
  for (final json in _json['operators']! as List)
    if (OperatorDetail.fromJson((json as Map).cast<String, Object?>())
        case final operator)
      operator.id: operator,
};

final formsFixtureData = OperatorFormsData.fromJson(
  (_json['forms']! as Map).cast<String, Object?>(),
);

/// The shard `modules` of the preview pack.
final formsFixtureAhead = PreviewData.fromJson(
  (_json['ahead']! as Map).cast<String, Object?>(),
);
