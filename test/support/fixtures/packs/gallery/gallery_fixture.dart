import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/gallery.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/services/normalizers/packs/gallery_pack.dart';

const _root = 'test/support/fixtures/packs/gallery';

/// The tables under `test/support/fixtures/packs/gallery/<region>`: those of
/// 2026-12 trimmed to some illustrations with their episodes and storylines.
///
/// KR has eight stories of four storylines, among them pictures put together
/// from parts and one with two pictures; EN and CN have a caption with
/// `<i>` and one with `\r\n`.
Map<String, Map<String, Object?>> galleryFixtureTables(
  RegionCode region,
) =>
    _tables(region.value);

/// CN tables with a story KR has too and two it lacks: `act53side` on a
/// storyline of the KR tables, `act52side` on one that was left out of them.
Map<String, Map<String, Object?>> galleryAheadTables() => _tables('cn_ahead');

Map<String, Map<String, Object?>> _tables(String folder) => {
      for (final name in galleryPack.tables)
        name: jsonDecode(
          File('$_root/$folder/$name').readAsStringSync(),
        ) as Map<String, Object?>,
    };

final _version = DataVersion.parse('VersionControl:53.2.0\n');

PackInput galleryInput(
  Map<String, Map<String, Object?>> tables, {
  RegionCode region = RegionCode.kr,
  Map<RegionCode, Map<String, Map<String, Object?>>> ahead = const {},
}) {
  return PackInput(
    region: region,
    version: _version,
    tables: tables,
    sources: {
      for (final MapEntry(:key, :value) in ahead.entries)
        key: PackSource(version: _version, tables: value),
    },
  );
}

/// The pack of the fixture, through its own encoding as the app gets it.
GalleryData galleryFixtureData([RegionCode region = RegionCode.kr]) =>
    _pack(galleryInput(galleryFixtureTables(region), region: region));

/// [galleryFixtureData] of KR with what CN has ahead of it.
GalleryData galleryAheadFixtureData() => _pack(
      galleryInput(
        galleryFixtureTables(RegionCode.kr),
        ahead: {RegionCode.cn: galleryAheadTables()},
      ),
    );

GalleryData _pack(PackInput input) {
  final data = galleryPack.normalize(input)['']!;
  return galleryPack.decode(
    jsonDecode(jsonEncode(galleryPack.encode(data))) as Map<String, Object?>,
  );
}
