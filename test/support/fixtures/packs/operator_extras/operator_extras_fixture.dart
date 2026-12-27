import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/operator_extras.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/services/normalizers/packs/operator_extras_pack.dart';

const _root = 'test/support/fixtures/packs/operator_extras';

/// `handbook_info_table.json` of 2026-12, trimmed to the records and the
/// simulations of six operators in KR and four in CN.
Map<String, Map<String, Object?>> operatorExtrasFixtureTables(String region) {
  const name = 'handbook_info_table.json';
  final body = File('$_root/$region/$name').readAsStringSync();
  return {name: jsonDecode(body) as Map<String, Object?>};
}

final _version = DataVersion.parse(
  'Stream://torappu-data/v068/rel68.0\n'
  'Change:100033 on 2026/12/09\n'
  'VersionControl:68.2.0\n',
);

/// What the generator hands the pack for KR, with CN as the region ahead.
PackInput operatorExtrasFixtureInput() {
  return PackInput(
    region: RegionCode.kr,
    version: _version,
    tables: operatorExtrasFixtureTables('kr'),
    sources: {
      RegionCode.cn: PackSource(
        version: _version,
        tables: operatorExtrasFixtureTables('cn'),
      ),
    },
  );
}

/// The KR shards by name.
Map<String, OperatorExtrasShard> operatorExtrasFixtureShards() =>
    operatorExtrasPack.normalize(operatorExtrasFixtureInput());
