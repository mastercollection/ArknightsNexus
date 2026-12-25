import 'dart:typed_data';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/image_source.dart';
import 'package:arknight_nexus/services/image_cache_service.dart';
import 'package:arknight_nexus/widgets/cached_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _RecordingImageCacheService implements ImageCacheService {
  final requests = <ImageRequest>[];

  @override
  Future<ResolvedImage> resolve(ImageRequest request) async {
    requests.add(request);
    return const ResolvedImage.missing();
  }

  @override
  Future<void> prefetch(List<ImageRequest> requests) async {}
}

/// Resolves every image to a 1x1 transparent PNG.
class _ReadyImageCacheService implements ImageCacheService {
  final requests = <ImageRequest>[];

  static final _png = Uint8List.fromList(const [
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
    0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
    0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
    0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
    0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
    0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
  ]);

  @override
  Future<ResolvedImage> resolve(ImageRequest request) async {
    requests.add(request);
    return ResolvedImage.bytes(_png);
  }

  @override
  Future<void> prefetch(List<ImageRequest> requests) async {}
}

Future<void> _pump(WidgetTester tester, ImageCacheService service) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [imageCacheServiceProvider.overrideWithValue(service)],
      child: const MaterialApp(
        home: Scaffold(
          body: CachedImage(
            kind: CachedImageKind.skillIcon,
            id: 'amiya_1',
            size: 40,
            placeholder: Text('fallback'),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows placeholder when the image is missing', (tester) async {
    await _pump(tester, _RecordingImageCacheService());

    expect(find.text('fallback'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('requests the configured kind and id from the service',
      (tester) async {
    final service = _RecordingImageCacheService();

    await _pump(tester, service);

    expect(service.requests, hasLength(1));
    expect(service.requests.single.kind, CachedImageKind.skillIcon);
    expect(service.requests.single.id, 'amiya_1');
  });

  testWidgets('shows an image resolved earlier in its first frame',
      (tester) async {
    final service = _ReadyImageCacheService();
    await _pump(tester, service);
    expect(find.byType(Image), findsOneWidget);

    // Leave and come back: no placeholder frame, no second lookup.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [imageCacheServiceProvider.overrideWithValue(service)],
        child: const MaterialApp(
          home: Scaffold(
            body: CachedImage(
              kind: CachedImageKind.skillIcon,
              id: 'amiya_1',
              size: 40,
              placeholder: Text('fallback'),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('fallback'), findsNothing);
    expect(service.requests, hasLength(1));
  });

  testWidgets('a square image is laid out and decoded as before',
      (tester) async {
    await _pump(tester, _ReadyImageCacheService());

    expect(tester.getSize(find.byType(CachedImage)), const Size(40, 40));
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.width, 40);
    expect(image.height, 40);
    expect(image.fit, BoxFit.cover);
    expect(image.image, isA<MemoryImage>());
    expect(find.byType(ClipOval), findsOneWidget);
  });

  testWidgets('width and height give a box that is not square', (tester) async {
    await _pumpImage(
      tester,
      _ReadyImageCacheService(),
      const CachedImage(
        kind: CachedImageKind.itemIcon,
        id: '30012',
        width: 64,
        height: 32,
        shape: BoxShape.rectangle,
        placeholder: Text('fallback'),
      ),
    );

    expect(tester.getSize(find.byType(CachedImage)), const Size(64, 32));
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.width, 64);
    expect(image.height, 32);
    // A small kind is still decoded as it is.
    expect(image.image, isA<MemoryImage>());
  });

  testWidgets('width or height wins over size', (tester) async {
    await _pumpImage(
      tester,
      _RecordingImageCacheService(),
      const CachedImage(
        kind: CachedImageKind.itemIcon,
        id: '30012',
        size: 40,
        width: 80,
        placeholder: Text('fallback'),
      ),
    );

    expect(tester.getSize(find.byType(CachedImage)), const Size(80, 40));
  });

  test('needs a size, or both a width and a height', () {
    const placeholder = SizedBox();
    CachedImage build({double? size, double? width, double? height}) =>
        CachedImage(
          kind: CachedImageKind.itemIcon,
          id: '30012',
          size: size,
          width: width,
          height: height,
          placeholder: placeholder,
        );

    expect(build, throwsAssertionError);
    expect(() => build(width: 40), throwsAssertionError);
    expect(() => build(height: 40), throwsAssertionError);
    expect(build(size: 40).size, 40);
    expect(build(width: 40, height: 20).size, isNull);
  });

  testWidgets('a large kind is decoded at the size it is shown',
      (tester) async {
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetDevicePixelRatio);

    await _pumpImage(
      tester,
      _ReadyImageCacheService(),
      const CachedImage(
        kind: CachedImageKind.mapPreview,
        id: 'main_01-07',
        width: 256,
        height: 143,
        shape: BoxShape.rectangle,
        placeholder: Text('fallback'),
      ),
    );

    expect(tester.getSize(find.byType(CachedImage)), const Size(256, 143));
    final provider = tester.widget<Image>(find.byType(Image)).image;
    expect(provider, isA<ResizeImage>());
    final resized = provider as ResizeImage;
    expect(resized.width, 512);
    expect(resized.height, 286);
    expect(resized.policy, ResizeImagePolicy.fit);
    expect(resized.imageProvider, isA<MemoryImage>());
  });

  testWidgets('a large kind is not kept for the first frame', (tester) async {
    final service = _ReadyImageCacheService();
    const image = CachedImage(
      kind: CachedImageKind.portraitCard,
      id: 'char_002_amiya_1',
      width: 90,
      height: 180,
      shape: BoxShape.rectangle,
      placeholder: Text('fallback'),
    );
    await _pumpImage(tester, service, image);
    expect(find.byType(Image), findsOneWidget);

    // Leave and come back: the image is asked for again, not held here.
    await tester.pumpWidget(const SizedBox());
    await _pumpImage(tester, service, image, settle: false);
    expect(find.byType(Image), findsNothing);
    expect(find.text('fallback'), findsOneWidget);
    await tester.pumpAndSettle();

    expect(find.byType(Image), findsOneWidget);
    expect(service.requests, hasLength(2));
  });
}

Future<void> _pumpImage(
  WidgetTester tester,
  ImageCacheService service,
  CachedImage image, {
  bool settle = true,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [imageCacheServiceProvider.overrideWithValue(service)],
      child: MaterialApp(
        home: Scaffold(body: Center(child: image)),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  }
}
