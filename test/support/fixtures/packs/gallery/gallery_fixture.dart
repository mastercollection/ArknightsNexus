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
) {
  return {
    for (final name in galleryPack.tables)
      name: jsonDecode(
        File('$_root/${region.value}/$name').readAsStringSync(),
      ) as Map<String, Object?>,
  };
}

PackInput galleryInput(
  Map<String, Map<String, Object?>> tables, {
  RegionCode region = RegionCode.kr,
}) {
  return PackInput(
    region: region,
    version: DataVersion.parse('VersionControl:53.2.0\n'),
    tables: tables,
  );
}

/// The pack of the fixture, through its own encoding as the app gets it.
GalleryData galleryFixtureData([RegionCode region = RegionCode.kr]) {
  final data = galleryPack.normalize(
    galleryInput(galleryFixtureTables(region), region: region),
  )['']!;
  return galleryPack.decode(
    jsonDecode(jsonEncode(galleryPack.encode(data))) as Map<String, Object?>,
  );
}
