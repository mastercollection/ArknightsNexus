import 'dart:convert';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/app/theme.dart';
import 'package:arknight_nexus/data_sources/image_source.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/features/stages/stage_map_preview.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/image_cache_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _i18n = NexusI18n(RegionCode.kr);

void main() {
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    final label = '${size.width.toInt()}x${size.height.toInt()}';

    testWidgets('a tap opens the picture in the viewer, $label',
        (tester) async {
      final images = _Images({'main_01-07'});
      await _pump(tester, size, images, 'main_01-07');

      expect(images.requests.single.kind, CachedImageKind.mapPreview);
      await tester.tap(find.byIcon(Icons.zoom_in));
      await tester.pumpAndSettle();
      expect(
        find.text(_i18n.t('stages.preview.title', {'code': '1-7'})),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('a map without a picture takes no room, $label',
        (tester) async {
      final images = _Images({'main_01-07'});
      await _pump(tester, size, images, 'guide_01');
      expect(
        tester
            .getSize(find.byType(StageMapPreview, skipOffstage: false))
            .height,
        0,
      );

      // The next stage of the page has one.
      await _pump(tester, size, images, 'main_01-07');
      expect(find.byIcon(Icons.zoom_in), findsOneWidget);
    });
  }
}

Future<void> _pump(
  WidgetTester tester,
  Size size,
  ImageCacheService images,
  String previewId,
) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [imageCacheServiceProvider.overrideWithValue(images)],
      child: MaterialApp(
        theme: NexusTheme.dark(),
        home: Scaffold(
          backgroundColor: RdColors.bg,
          body: ListView(
            children: [
              StageMapPreview(
                i18n: _i18n,
                previewId: previewId,
                code: '1-7',
                margin: const EdgeInsets.only(top: 12),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _Images implements ImageCacheService {
  _Images(this.ids);

  final Set<String> ids;
  final requests = <ImageRequest>[];

  /// One transparent pixel.
  static final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
    '60e6kgAAAABJRU5ErkJggg==',
  );

  @override
  Future<ResolvedImage> resolve(ImageRequest request) async {
    requests.add(request);
    return ids.contains(request.id)
        ? ResolvedImage.bytes(_png)
        : const ResolvedImage.missing();
  }

  @override
  Future<void> prefetch(List<ImageRequest> requests) async {}
}
