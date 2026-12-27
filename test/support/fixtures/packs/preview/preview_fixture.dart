import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/packs/preview.dart';
import 'package:arknight_nexus/services/normalizers/packs/preview_pack.dart';

const _root = 'test/support/fixtures/packs/preview';

/// The tables of [region] (`tw`, `en` or `cn`) as the game has them, trimmed
/// to a few rows and fields; the recruitment text to operators that are here.
Map<String, Map<String, Object?>> previewFixtureTables(RegionCode region) => {
      for (final MapEntry(:key, :value)
          in (jsonDecode(File('$_root/${region.value}.json').readAsStringSync())
                  as Map<String, Object?>)
              .entries)
        key: value! as Map<String, Object?>,
    };

DataVersion _version(RegionCode region) => DataVersion(
      versionControl: switch (region) {
        RegionCode.cn => '80.4.0',
        RegionCode.tw => '52.12.0',
        _ => '53.2.0',
      },
    );

/// What the generator hands the pack for [region], TW by default: the last
/// of the regions, so EN and CN both have something it lacks. [change] may
/// alter the tables, which are the caller's own.
PackInput previewFixtureInput({
  RegionCode region = RegionCode.tw,
  void Function(
    Map<RegionCode, Map<String, Map<String, Object?>>> tables,
  )? change,
}) {
  final sources = previewPack.sourceRegions(region);
  final tables = {
    for (final each in {region, ...sources}) each: previewFixtureTables(each),
  };
  change?.call(tables);
  return PackInput(
    region: region,
    version: _version(region),
    tables: tables[region]!,
    sources: {
      for (final source in sources)
        source: PackSource(version: _version(source), tables: tables[source]!),
    },
  );
}

/// One shard of the fixture's pack, through its own encoding as the app gets
/// it.
PreviewData previewFixtureShard(String shard, {PackInput? input}) {
  final data = previewPack.normalize(input ?? previewFixtureInput())[shard]!;
  return previewPack.decode(
    jsonDecode(jsonEncode(previewPack.encode(data))) as Map<String, Object?>,
  );
}
