import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/packs/ra_anchor.dart';
import 'package:arknight_nexus/services/normalizers/packs/ra_anchor_pack.dart';

import '../../../fake_pack_service.dart';

const raAnchorTable = 'sandbox_perm_table.json';

/// The `sandbox_perm_table.json` of [region] of 2026-12, trimmed: six stages,
/// a few rows of every other table, 67 items, and only the fields the pack
/// reads. As upstream, the KR and EN ones have the items but not the
/// season's block; the TW one is a single stage.
Map<String, Object?> raAnchorFixtureTable(RegionCode region) => jsonDecode(
      File(
        'test/support/fixtures/packs/ra_anchor/${region.value}/$raAnchorTable',
      ).readAsStringSync(),
    ) as Map<String, Object?>;

/// The season's block of a table; change it to test odd data.
Map<String, Object?> raAnchorBlockOf(Map<String, Object?> table) =>
    (((table['detail']! as Map)['SANDBOX_V3']! as Map)['sandbox_2']! as Map)
        .cast();

final _version = DataVersion.parse('VersionControl:68.2.0\n');

/// What the generator hands the pack for [region]. [table] and [source]
/// replace the region's and CN's fixture.
PackInput raAnchorFixtureInput(
  RegionCode region, {
  Map<String, Object?>? table,
  Map<String, Object?>? source,
}) =>
    PackInput(
      region: region,
      version: _version,
      tables: {raAnchorTable: table ?? raAnchorFixtureTable(region)},
      sources: {
        for (final from in raAnchorPack.sourceRegions(region))
          from: PackSource(
            version: _version,
            tables: {raAnchorTable: source ?? raAnchorFixtureTable(from)},
          ),
      },
    );

/// The guide of [region], through its own encoding as the app gets it.
RaAnchorGuide raAnchorFixtureGuide(RegionCode region) =>
    _guides[region] ??= raAnchorThroughJson(
      raAnchorPack.normalize(raAnchorFixtureInput(region))['']!,
    );

final _guides = <RegionCode, RaAnchorGuide>{};

RaAnchorGuide raAnchorThroughJson(RaAnchorGuide guide) => raAnchorPack.decode(
      jsonDecode(jsonEncode(raAnchorPack.encode(guide)))
          as Map<String, Object?>,
    );

/// A pack service that has the fixture published for [region].
FakePackService raAnchorFixturePacks({RegionCode region = RegionCode.kr}) =>
    FakePackService()..put(region, raAnchorPack, raAnchorFixtureGuide(region));
