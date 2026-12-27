import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/operator_forms.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/services/normalizers/packs/operator_forms_pack.dart';

/// What the generator hands the pack for CN, trimmed: Amiya and her two
/// forms, three reserve operators, a summon and a device, with two levels of
/// each skill.
PackInput operatorFormsFixtureInput() {
  final tables = jsonDecode(
    File('test/support/fixtures/packs/operator_forms/cn.json')
        .readAsStringSync(),
  ) as Map<String, Object?>;
  return PackInput(
    region: RegionCode.cn,
    version: const DataVersion(versionControl: '80.4.0'),
    tables: {
      for (final MapEntry(:key, :value) in tables.entries)
        key: value! as Map<String, Object?>,
    },
  );
}

/// The pack of the fixture, through its own encoding as the app gets it.
OperatorFormsData operatorFormsFixtureData() {
  final data = operatorFormsPack.normalize(operatorFormsFixtureInput())['']!;
  return operatorFormsPack.decode(
    jsonDecode(jsonEncode(operatorFormsPack.encode(data)))
        as Map<String, Object?>,
  );
}
