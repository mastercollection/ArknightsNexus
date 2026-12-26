import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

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

  group('a large kind is decoded to cover its box', () {
    // A map preview is 512x286 upstream; the test image has its shape.
    Future<Size> decodedSize(
      WidgetTester tester, {
      required double width,
      required double height,
      double pixelRatio = 1,
      BoxFit fit = BoxFit.cover,
    }) async {
      tester.view.devicePixelRatio = pixelRatio;
      addTearDown(tester.view.resetDevicePixelRatio);
      final png = (await tester.runAsync(() => _png(512, 286)))!;
      await _pumpImage(
        tester,
        _BytesImageCacheService(png),
        CachedImage(
          kind: CachedImageKind.mapPreview,
          id: 'main_01-07',
          width: width,
          height: height,
          fit: fit,
          shape: BoxShape.rectangle,
          placeholder: const Text('fallback'),
        ),
        settle: false,
      );
      await tester.pump();
      expect(tester.getSize(find.byType(CachedImage)), Size(width, height));
      final provider = tester.widget<Image>(find.byType(Image)).image;
      return (await tester.runAsync(() => _decodedSize(provider)))!;
    }

    testWidgets('at the box when the proportions match', (tester) async {
      expect(
        await decodedSize(tester, width: 256, height: 143),
        const Size(256, 143),
      );
    });

    testWidgets('times the device pixel ratio', (tester) async {
      expect(
        await decodedSize(tester, width: 128, height: 71.5, pixelRatio: 2),
        const Size(256, 143),
      );
    });

    testWidgets('large enough for a box of other proportions', (tester) async {
      // A 100 px square shows the middle of the picture: 100 px high, so
      // 180 wide. Fitting inside the box would decode 100x56 and stretch it.
      expect(
        await decodedSize(tester, width: 100, height: 100),
        const Size(180, 100),
      );
    });

    testWidgets('never above its own size', (tester) async {
      expect(
        await decodedSize(tester, width: 600, height: 335, pixelRatio: 3),
        const Size(512, 286),
      );
    });

    testWidgets('by the bounded side when the other is not', (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      final png = (await tester.runAsync(() => _png(512, 286)))!;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            imageCacheServiceProvider
                .overrideWithValue(_BytesImageCacheService(png)),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: CachedImage(
                kind: CachedImageKind.mapPreview,
                id: 'main_01-07',
                width: double.infinity,
                height: 143,
                shape: BoxShape.rectangle,
                placeholder: Text('fallback'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final provider = tester.widget<Image>(find.byType(Image)).image;
      expect(
        await tester.runAsync(() => _decodedSize(provider)),
        const Size(256, 143),
      );
    });

    testWidgets('also when it is a cached file', (tester) async {
      // Windows and Android show the cached file, not bytes in memory.
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      final file = (await tester.runAsync(() async {
        final directory =
            await Directory.systemTemp.createTemp('cached_image_test');
        final file = File('${directory.path}/main_01-07.png');
        await file.writeAsBytes(await _png(512, 286));
        return file;
      }))!;
      addTearDown(() => file.parent.deleteSync(recursive: true));
      await _pumpImage(
        tester,
        _FileImageCacheService(file.path),
        const CachedImage(
          kind: CachedImageKind.mapPreview,
          id: 'main_01-07',
          width: 100,
          height: 100,
          shape: BoxShape.rectangle,
          placeholder: Text('fallback'),
        ),
        settle: false,
      );
      await tester.pump();

      // The file is read in real time, which stands still in a widget test:
      // each step of the read gets a moment of it and a frame to go on.
      // The read has to end here, or the open file could not be deleted.
      ui.Image? shown;
      for (var turn = 0; shown == null && turn < 200; turn++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump();
        shown = tester.widget<RawImage>(find.byType(RawImage)).image;
      }

      expect(shown, isNotNull);
      expect(shown!.width, 180);
      expect(shown.height, 100);
    });

    testWidgets('at full size for BoxFit.none', (tester) async {
      expect(
        await decodedSize(tester, width: 100, height: 100, fit: BoxFit.none),
        const Size(512, 286),
      );
    });

    testWidgets('a small kind is decoded as it is', (tester) async {
      final png = (await tester.runAsync(() => _png(512, 286)))!;
      await _pumpImage(
        tester,
        _BytesImageCacheService(png),
        const CachedImage(
          kind: CachedImageKind.itemIcon,
          id: '30012',
          size: 40,
          placeholder: Text('fallback'),
        ),
        settle: false,
      );
      await tester.pump();

      expect(
        tester.widget<Image>(find.byType(Image)).image,
        isA<MemoryImage>(),
      );
    });
  });

  testWidgets('the illustrations are large kinds, the icons are not',
      (tester) async {
    for (final (kind, large) in [
      (CachedImageKind.fullArt, true),
      (CachedImageKind.storyImage, true),
      (CachedImageKind.brandLogo, false),
      (CachedImageKind.medalIcon, false),
      (CachedImageKind.rogueItemIcon, false),
    ]) {
      final service = _ReadyImageCacheService();
      final image = CachedImage(
        kind: kind,
        id: 'x',
        size: 90,
        placeholder: const Text('fallback'),
      );
      await _pumpImage(tester, service, image);
      expect(
        tester.widget<Image>(find.byType(Image)).image,
        large ? isNot(isA<MemoryImage>()) : isA<MemoryImage>(),
        reason: kind.name,
      );
      await tester.pumpWidget(const SizedBox());
      await _pumpImage(tester, service, image);
      expect(service.requests, hasLength(large ? 2 : 1), reason: kind.name);
      await tester.pumpWidget(const SizedBox());
    }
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

/// Resolves every image to [bytes].
class _BytesImageCacheService implements ImageCacheService {
  _BytesImageCacheService(this.bytes);

  final Uint8List bytes;

  @override
  Future<ResolvedImage> resolve(ImageRequest request) async =>
      ResolvedImage.bytes(bytes);

  @override
  Future<void> prefetch(List<ImageRequest> requests) async {}
}

/// Resolves every image to the file at [path], as the native builds do.
class _FileImageCacheService implements ImageCacheService {
  _FileImageCacheService(this.path);

  final String path;

  @override
  Future<ResolvedImage> resolve(ImageRequest request) async =>
      ResolvedImage.file(path);

  @override
  Future<void> prefetch(List<ImageRequest> requests) async {}
}

/// A blank PNG of [width] by [height] pixels.
Future<Uint8List> _png(int width, int height) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawPaint(Paint()..color = const Color(0xFF336699));
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}

/// The pixel size [provider] decodes its image at.
Future<Size> _decodedSize(ImageProvider provider) {
  final size = Completer<Size>();
  final stream = provider.resolve(ImageConfiguration.empty);
  late final ImageStreamListener listener;
  listener = ImageStreamListener(
    (info, _) {
      size.complete(
        Size(info.image.width.toDouble(), info.image.height.toDouble()),
      );
      info.dispose();
      stream.removeListener(listener);
    },
    onError: (error, stackTrace) {
      size.completeError(error, stackTrace);
      stream.removeListener(listener);
    },
  );
  stream.addListener(listener);
  return size.future;
}
