import 'dart:async';
import 'dart:convert';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/image_source.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/features/gallery/gallery_tool.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/stories/stories_tool.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/image_cache_service.dart';
import 'package:arknight_nexus/services/normalizers/packs/gallery_pack.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/fake_pack_service.dart';
import '../../support/fixtures/packs/gallery/gallery_fixture.dart';
import '../../support/tool_test_support.dart';

const galleryI18n = NexusI18n(RegionCode.kr);

const galleryPhone = Size(390, 844);
const galleryDesktop = Size(1440, 900);

/// Seven illustrations with eight pictures: the second has two.
const prologue = 'setId_mainline_0_1';

/// The story reader as far as a link needs it: pages at its addresses,
/// which are all a test reads.
final readerTool = NexusTool(
  id: storiesTool.id,
  slug: storiesTool.slug,
  group: storiesTool.group,
  icon: storiesTool.icon,
  available: true,
  routes: (page) => [
    for (final path in const ['', '/:setId', '/:setId/:episodeId'])
      GoRoute(
        path: '${storiesTool.path}$path',
        pageBuilder: (context, state) => page(state, const Placeholder()),
      ),
  ],
);

final _pixel = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

/// Story images that are there unless they are [missing], and that arrive
/// at once, or with [hold] when the test calls [release].
class GalleryTestImages implements ImageCacheService {
  GalleryTestImages({Set<String> missing = const {}, this.hold = false})
      : missing = {...missing};

  final Set<String> missing;
  final bool hold;

  /// Runs after every answer.
  VoidCallback? onAsked;

  /// The ids asked for so far, in order.
  final asked = <String>[];

  /// Those of them asked for past what the service has.
  final refreshed = <String>[];
  final _held = <String, List<Completer<ResolvedImage>>>{};

  int get heldCount => _held.length;

  @override
  Future<ResolvedImage> resolve(ImageRequest request) async {
    expect(request.kind, CachedImageKind.storyImage);
    asked.add(request.id);
    if (request.forceRefresh) {
      refreshed.add(request.id);
    }
    if (hold) {
      final completer = Completer<ResolvedImage>();
      (_held[request.id] ??= []).add(completer);
      return completer.future;
    }
    final answer = _answer(request.id);
    onAsked?.call();
    return answer;
  }

  void release(String id) {
    for (final completer in _held.remove(id)!) {
      completer.complete(_answer(id));
    }
  }

  ResolvedImage _answer(String id) => missing.contains(id)
      ? const ResolvedImage.missing()
      : ResolvedImage.bytes(_pixel);

  @override
  Future<void> prefetch(List<ImageRequest> requests) async {}
}

/// Opens the gallery at [location] with the KR pack of the fixture.
Future<void> pumpGallery(
  WidgetTester tester, {
  String? location,
  Size size = galleryDesktop,
  FakePackService? packs,
  GalleryTestImages? images,
  UserDataService? userData,
  bool reader = true,
  bool includeUnreleased = true,
}) async {
  // A second gallery in one test is a new start of the app.
  await tester.pumpWidget(const SizedBox.shrink());
  await pumpTool(
    tester,
    tool: galleryTool,
    location: location,
    size: size,
    otherTools: [if (reader) readerTool],
    overrides: [
      packServiceProvider.overrideWithValue(
        packs ??
            (FakePackService()
              ..put(RegionCode.kr, galleryPack, galleryFixtureData())),
      ),
      imageCacheServiceProvider
          .overrideWithValue(images ?? GalleryTestImages()),
      includeUnreleasedProvider.overrideWithValue(includeUnreleased),
      if (userData != null) userDataServiceProvider.overrideWithValue(userData),
    ],
  );
}
