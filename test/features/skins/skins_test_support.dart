import 'dart:async';
import 'dart:convert';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/image_source.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/packs/skins.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/skins/skins_filter.dart';
import 'package:arknight_nexus/features/skins/skins_providers.dart';
import 'package:arknight_nexus/features/skins/skins_tool.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/image_cache_service.dart';
import 'package:arknight_nexus/services/normalizers/packs/skins_pack.dart';
import 'package:arknight_nexus/services/skin_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/fixtures/packs/skins/skins_fixture.dart';
import '../../support/tool_test_support.dart';

const skinsTestI18n = NexusI18n(RegionCode.kr);

const skinsPhone = Size(390, 844);
const skinsDesktop = Size(1440, 900);

/// 2026-12-26, inside the sale of Amiya's three outfits, which ends on
/// 2027-01-20.
const skinsTestNowSeconds = 1798250000;

/// The operators of the fixture a snapshot knows.
const skinsTestOperators = {
  'char_002_amiya': SkinOperator(name: '아미야', codename: 'Amiya'),
  'char_2015_dusk': SkinOperator(name: '시', codename: 'Dusk'),
  'char_1035_wisdel': SkinOperator(name: '위셔델', codename: "Wis'adel"),
  'char_212_ansel': SkinOperator(name: '안셀', codename: 'Ansel'),
};

/// Selects JP, which has the packs of [skinsFakePacks] only when a test puts
/// them there.
void selectOtherRegion(WidgetTester tester) => ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
      listen: false,
    ).read(regionProvider.notifier).state = RegionCode.jp;

/// Both packs of the fixture for KR.
FakePackService skinsFakePacks({SkinsData? data, SkinTextsData? texts}) {
  return FakePackService()
    ..put(RegionCode.kr, skinsPack, data ?? skinsFixtureData())
    ..put(RegionCode.kr, skinsTextPack, texts ?? skinTextsFixtureData());
}

final _pixel = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

/// [skinsFakePacks] whose packs of [slowRegion] never arrive.
class SlowRegionPacks extends FakePackService {
  SlowRegionPacks(this.slowRegion) {
    put(RegionCode.kr, skinsPack, skinsFixtureData());
    put(RegionCode.kr, skinsTextPack, skinTextsFixtureData());
  }

  final RegionCode slowRegion;

  @override
  Future<T> load<T>(
    RegionCode region,
    PackSpec<T> spec, {
    String shard = '',
  }) =>
      region == slowRegion
          ? Completer<T>().future
          : super.load(region, spec, shard: shard);
}

/// Images that are all missing, recording what was asked for.
class RecordingImages implements ImageCacheService {
  RecordingImages({this.ready = const {}, this.loading = const {}});

  /// Kinds that are there, as one transparent pixel.
  final Set<CachedImageKind> ready;

  /// Kinds that never arrive.
  final Set<CachedImageKind> loading;

  final requests = <ImageRequest>[];

  List<String> ids(CachedImageKind kind) => [
        for (final request in requests)
          if (request.kind == kind) request.id,
      ];

  @override
  Future<ResolvedImage> resolve(ImageRequest request) async {
    requests.add(request);
    if (loading.contains(request.kind)) {
      return Completer<ResolvedImage>().future;
    }
    return ready.contains(request.kind)
        ? ResolvedImage.bytes(_pixel)
        : const ResolvedImage.missing();
  }

  @override
  Future<void> prefetch(List<ImageRequest> requests) async {}
}

List<Override> skinsOverrides({
  FakePackService? packs,
  RecordingImages? images,
  bool includeUnreleased = true,
}) =>
    [
      packServiceProvider.overrideWithValue(packs ?? skinsFakePacks()),
      skinOperatorsProvider
          .overrideWithValue(const AsyncData(skinsTestOperators)),
      skinsClockProvider
          .overrideWithValue(() => skinTimeOf(skinsTestNowSeconds)),
      if (images != null) imageCacheServiceProvider.overrideWithValue(images),
      if (!includeUnreleased)
        includeUnreleasedProvider.overrideWithValue(false),
    ];

/// Opens the outfit tool at [location] (the gallery when null) with the
/// fixture packs and a pinned clock.
Future<void> pumpSkins(
  WidgetTester tester, {
  String? location,
  Size size = skinsDesktop,
  FakePackService? packs,
  RecordingImages? images,
  bool includeUnreleased = true,
  SkinsGrouping? grouping,
  bool settle = true,
}) {
  return pumpTool(
    tester,
    tool: skinsTool,
    location: location,
    size: size,
    settle: settle,
    overrides: [
      ...skinsOverrides(
        packs: packs,
        images: images,
        includeUnreleased: includeUnreleased,
      ),
      if (grouping != null)
        skinsGroupingProvider.overrideWith((ref) => grouping),
    ],
  );
}
