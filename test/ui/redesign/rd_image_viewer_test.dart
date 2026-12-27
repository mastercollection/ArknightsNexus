import 'dart:async';
import 'dart:ui' as ui;

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/image_source.dart';
import 'package:arknight_nexus/services/image_cache_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_image_cache_service.dart';

const _phone = Size(390, 844);
const _desktop = Size(1440, 900);

const _close = ValueKey('rd-image-viewer-close');
const _previous = ValueKey('rd-image-viewer-previous');
const _next = ValueKey('rd-image-viewer-next');
const _position = ValueKey('rd-image-viewer-position');
const _zoom = ValueKey('rd-image-viewer-zoom');
const _missing = ValueKey('rd-image-viewer-missing');
const _area = ValueKey('rd-image-viewer-area');

/// Resolves every image to [png], at once or when [gate] completes; ids in
/// [missing] do not exist.
class _ReadyImageCacheService implements ImageCacheService {
  _ReadyImageCacheService(this.png, {this.gate, this.missing = const {}});

  final Uint8List png;
  final Completer<void>? gate;
  final Set<String> missing;
  final requests = <ImageRequest>[];

  List<String> get ids => [for (final request in requests) request.id];

  @override
  Future<ResolvedImage> resolve(ImageRequest request) async {
    requests.add(request);
    // A preview does not wait.
    if (request.kind == CachedImageKind.fullArt) {
      await gate?.future;
    }
    return missing.contains(request.id)
        ? const ResolvedImage.missing()
        : ResolvedImage.bytes(png);
  }

  @override
  Future<void> prefetch(List<ImageRequest> requests) async =>
      throw StateError('the viewer loads no image ahead');
}

/// A page with one button that opens the viewer on [count] images.
class _Opener extends StatelessWidget {
  const _Opener({
    this.count = 1,
    this.initialIndex = 0,
    this.title = 'Amiya',
    this.preview = false,
    this.fallback = false,
  });

  final int count;
  final int initialIndex;
  final String? title;
  final bool preview;
  final bool fallback;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: TextButton(
        onPressed: () => count == 1 && !preview
            ? showRdImageViewer(
                context,
                kind: CachedImageKind.fullArt,
                id: 'art_1',
                title: title,
                closeLabel: 'Close',
              )
            : showRdImageGallery(
                context,
                images: [
                  for (var i = 1; i <= count; i++)
                    RdViewerImage(
                      kind: CachedImageKind.fullArt,
                      id: 'art_$i',
                      title: 'Art $i',
                      previewKind: preview ? CachedImageKind.portrait : null,
                      previewId: preview ? 'small_$i' : null,
                      fallbackPreviewKind:
                          fallback ? CachedImageKind.itemIcon : null,
                      fallbackPreviewId: fallback ? 'tiny_$i' : null,
                    ),
                ],
                initialIndex: initialIndex,
                closeLabel: 'Close',
                previousLabel: 'Previous',
                nextLabel: 'Next',
              ),
        child: const Text('open'),
      ),
    );
  }
}

/// A blank PNG of [width] by [height] pixels.
Future<Uint8List> _png(WidgetTester tester, int width, int height) async {
  return (await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawPaint(Paint()..color = const Color(0xFF336699));
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    return data!.buffer.asUint8List();
  }))!;
}

Future<void> _tapOpen(
  WidgetTester tester,
  ImageCacheService service, {
  Widget opener = const _Opener(),
  Size size = _desktop,
  double pixelRatio = 1,
}) async {
  tester.view.devicePixelRatio = pixelRatio;
  tester.view.physicalSize = size * pixelRatio;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [imageCacheServiceProvider.overrideWithValue(service)],
      child: MaterialApp(home: Scaffold(body: opener)),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
}

/// Waits for the shown image: it is decoded in real time, which stands still
/// in a widget test.
Future<void> _decoded(WidgetTester tester) async {
  for (var turn = 0; turn < 200; turn++) {
    if (find.byKey(_zoom).evaluate().isNotEmpty) {
      break;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump();
  }
  expect(find.byKey(_zoom), findsOneWidget, reason: 'the image never came');
  await tester.pumpAndSettle();
}

/// Opens the viewer on images of [width] by [height] pixels.
Future<_ReadyImageCacheService> _open(
  WidgetTester tester, {
  int width = 1024,
  int height = 1024,
  Widget opener = const _Opener(),
  Size size = _desktop,
  double pixelRatio = 1,
}) async {
  final service = _ReadyImageCacheService(await _png(tester, width, height));
  await _tapOpen(
    tester,
    service,
    opener: opener,
    size: size,
    pixelRatio: pixelRatio,
  );
  await _decoded(tester);
  return service;
}

Rect _rect(WidgetTester tester) => tester.getRect(find.byType(Image));

String _percent(WidgetTester tester) => tester
    .widget<Text>(
      find.descendant(of: find.byKey(_zoom), matching: find.byType(Text)),
    )
    .data!;

Future<void> _doubleTapAt(WidgetTester tester, Offset at) async {
  await tester.tapAt(at);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tapAt(at);
  await tester.pumpAndSettle();
}

Future<void> _wheel(
  WidgetTester tester,
  double delta, {
  Offset at = const Offset(720, 450),
  int turns = 1,
}) async {
  final pointer = TestPointer(1, PointerDeviceKind.mouse);
  await tester.sendEventToBinding(pointer.hover(at));
  for (var i = 0; i < turns; i++) {
    await tester.sendEventToBinding(pointer.scroll(Offset(0, delta)));
  }
  await tester.pump();
}

void main() {
  group('one image', () {
    testWidgets('opens fitted to the whole window', (tester) async {
      final service = await _open(tester);

      expect(service.requests.single.kind, CachedImageKind.fullArt);
      expect(service.ids, ['art_1']);
      expect(find.text('Amiya'), findsOneWidget);
      expect(find.byTooltip('Close'), findsOneWidget);
      expect(_rect(tester), const Rect.fromLTWH(270, 0, 900, 900));
      expect(_percent(tester), '88%');
      // Nothing to go to.
      expect(find.byKey(_previous), findsNothing);
      expect(find.byKey(_next), findsNothing);
      expect(find.byKey(_position), findsNothing);
    });

    testWidgets('counts the pixels of the screen, not of the layout',
        (tester) async {
      await _open(tester, size: _phone, pixelRatio: 3);
      expect(_rect(tester).width, closeTo(390, 0.01));
      // 1,170 screen pixels show 1,024 of the image.
      expect(_percent(tester), '114%');
    });

    testWidgets('stays fitted when the window changes', (tester) async {
      await _open(tester);
      tester.view.physicalSize = const Size(800, 600);
      await tester.pump();
      expect(_rect(tester), const Rect.fromLTWH(100, 0, 600, 600));
      expect(_percent(tester), '59%');
    });

    testWidgets('decodes no larger than the largest originals', (tester) async {
      await _open(tester);
      final provider = tester.widget<Image>(find.byType(Image)).image;
      final resized = provider as ResizeImage;
      expect((resized.width, resized.height), (3072, 3072));
      expect(resized.policy, ResizeImagePolicy.fit);
      expect(resized.allowUpscaling, isFalse);
    });

    testWidgets('closes with the button', (tester) async {
      await _open(tester);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byKey(_area), findsNothing);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('closes with the system back', (tester) async {
      await _open(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(_area), findsNothing);
    });

    testWidgets('closes with Esc', (tester) async {
      await _open(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(_area), findsNothing);
    });

    testWidgets('a tap beside the image does not close it', (tester) async {
      await _open(tester);
      await tester.tapAt(const Offset(20, 500));
      await tester.pumpAndSettle();
      expect(find.byKey(_area), findsOneWidget);
    });

    testWidgets('works without a title', (tester) async {
      await _open(tester, opener: const _Opener(title: null));
      expect(find.byTooltip('Close'), findsOneWidget);
    });
  });

  group('loading', () {
    testWidgets('shows a spinner until the image is there', (tester) async {
      final gate = Completer<void>();
      final png = await _png(tester, 64, 64);
      await _tapOpen(tester, _ReadyImageCacheService(png, gate: gate));

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(find.byKey(_zoom), findsNothing);

      // A tap, a wheel turn and a double tap are harmless meanwhile.
      await tester.tapAt(const Offset(20, 500));
      await tester.tapAt(const Offset(20, 500));
      await _wheel(tester, -100);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      gate.complete();
      await tester.pump();
      await _decoded(tester);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('comes to rest once the file is there', (tester) async {
      await _tapOpen(
        tester,
        _ReadyImageCacheService(await _png(tester, 64, 48)),
        opener: const _Opener(count: 2, preview: true),
      );
      // Not decoded yet: pages that open the viewer in their tests settle.
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        find.byKey(const ValueKey('rd-image-viewer-preview')),
        findsOneWidget,
      );
      expect(find.byKey(_missing), findsNothing);
    });

    testWidgets('shows the preview under the spinner', (tester) async {
      final gate = Completer<void>();
      final png = await _png(tester, 64, 64);
      final service = _ReadyImageCacheService(png, gate: gate);
      await _tapOpen(
        tester,
        service,
        opener: const _Opener(count: 3, preview: true),
      );
      await tester.pump();

      // Of the image on show only.
      expect(service.ids, unorderedEquals(['art_1', 'small_1']));
      expect(
        find.byKey(const ValueKey('rd-image-viewer-preview')),
        findsOneWidget,
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      gate.complete();
      await tester.pump();
      await _decoded(tester);
      expect(
        find.byKey(const ValueKey('rd-image-viewer-preview')),
        findsNothing,
      );
    });

    testWidgets('shows the second preview once the first is missing',
        (tester) async {
      const preview = ValueKey('rd-image-viewer-preview');
      const fallback = ValueKey('rd-image-viewer-fallback-preview');
      for (final missing in [
        const <String>{},
        {'small_1'},
      ]) {
        final gate = Completer<void>();
        final service = _ReadyImageCacheService(
          await _png(tester, 64, 64),
          gate: gate,
          missing: missing,
        );
        await _tapOpen(
          tester,
          service,
          opener: const _Opener(count: 2, preview: true, fallback: true),
        );
        await tester.pump();

        expect(find.byKey(preview), findsOneWidget);
        // Not even asked for while the first is there.
        expect(
          service.ids,
          unorderedEquals([
            'art_1',
            'small_1',
            if (missing.isNotEmpty) 'tiny_1',
          ]),
        );
        expect(
          find.descendant(
            of: find.byKey(fallback),
            matching: find.byType(Image),
          ),
          missing.isEmpty ? findsNothing : findsOneWidget,
        );

        gate.complete();
        await tester.pump();
        await _decoded(tester);
        expect(find.byKey(fallback), findsNothing);
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
      }
    });

    testWidgets('shows the missing state and still closes', (tester) async {
      await _tapOpen(tester, FakeImageCacheService());
      await tester.pumpAndSettle();

      expect(find.byKey(_missing), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(find.byKey(_zoom), findsNothing);
      await tester.tapAt(const Offset(20, 500));
      await tester.pumpAndSettle();
      expect(find.byKey(_missing), findsOneWidget);

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byKey(_missing), findsNothing);
    });

    testWidgets('bytes that are no image count as missing', (tester) async {
      final service = _ReadyImageCacheService(Uint8List.fromList([1, 2, 3]));
      await _tapOpen(tester, service);
      for (var turn = 0; turn < 200; turn++) {
        if (find.byKey(_missing).evaluate().isNotEmpty) {
          break;
        }
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump();
      }
      expect(find.byKey(_missing), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('resolves through the provider scope of the caller',
        (tester) async {
      final inner = _ReadyImageCacheService(await _png(tester, 8, 8));
      final outer = FakeImageCacheService();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [imageCacheServiceProvider.overrideWithValue(outer)],
          child: MaterialApp(
            home: Scaffold(
              // The dialog opens on the root navigator, above this scope.
              body: ProviderScope(
                overrides: [imageCacheServiceProvider.overrideWithValue(inner)],
                child: const _Opener(count: 2, preview: true),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      await _decoded(tester);

      expect(inner.ids, unorderedEquals(['art_1', 'small_1']));
      expect(outer.requestedIds, isEmpty);
    });
  });

  group('zoom', () {
    testWidgets('a double tap goes to 2.5 times the fit and back',
        (tester) async {
      await _open(tester);
      const at = Offset(620, 400);
      final before = _rect(tester);

      await _doubleTapAt(tester, at);
      final zoomed = _rect(tester);
      expect(zoomed.width, closeTo(2250, 1e-6));
      expect(_percent(tester), '220%');
      // The tapped point stays under the finger.
      expect(
        (at.dx - zoomed.left) / zoomed.width,
        closeTo((at.dx - before.left) / before.width, 1e-6),
      );
      expect(
        (at.dy - zoomed.top) / zoomed.height,
        closeTo((at.dy - before.top) / before.height, 1e-6),
      );

      await _doubleTapAt(tester, at);
      expect(_rect(tester), before);
    });

    testWidgets('the wheel runs from 10% to 400%', (tester) async {
      await _open(tester);
      const at = Offset(720, 300);
      await _wheel(tester, -100, at: at);
      expect(_percent(tester), '145%');

      await _wheel(tester, -100, at: at, turns: 10);
      expect(_percent(tester), '400%');
      expect(_rect(tester).width, closeTo(4096, 1e-6));

      await _wheel(tester, 100, at: at, turns: 30);
      expect(_percent(tester), '10%');
      // Smaller than the window it stands in the middle.
      expect(_rect(tester).center, const Offset(720, 450));
      expect(_rect(tester).width, closeTo(102.4, 1e-6));
    });

    testWidgets('a tap on the percentage fits the image again', (tester) async {
      await _open(tester);
      final fitted = _rect(tester);
      await _wheel(tester, -300, at: const Offset(300, 100));
      expect(_rect(tester), isNot(fitted));

      await tester.tap(find.byKey(_zoom));
      await tester.pumpAndSettle();
      expect(_rect(tester), fitted);
      expect(_percent(tester), '88%');
    });

    testWidgets('a small image can still be doubled', (tester) async {
      // A portrait card of 180 by 360 on a phone: its fit is beyond 400%.
      await _open(
        tester,
        width: 180,
        height: 360,
        size: _phone,
        pixelRatio: 3,
      );
      expect(_percent(tester), '650%');
      await _doubleTapAt(tester, const Offset(195, 400));
      expect(_percent(tester), '1625%');
      await _doubleTapAt(tester, const Offset(195, 400));
      expect(_percent(tester), '650%');
    });

    testWidgets('a pinch zooms around the fingers', (tester) async {
      await _open(tester);
      const center = Offset(720, 300);
      final first = await tester.startGesture(
        center - const Offset(40, 0),
        pointer: 1,
      );
      final second = await tester.startGesture(
        center + const Offset(40, 0),
        pointer: 2,
      );
      await tester.pump();
      // The fingers go from 80 px apart to 240.
      for (var i = 0; i < 8; i++) {
        await first.moveBy(const Offset(-10, 0));
        await second.moveBy(const Offset(10, 0));
        await tester.pump();
      }
      await first.up();
      await second.up();
      await tester.pumpAndSettle();

      final rect = _rect(tester);
      expect(rect.width, greaterThan(1500));
      expect(rect.width, lessThan(2800));
      // 300 of 900 px down the fitted image.
      expect((center.dy - rect.top) / rect.height, closeTo(1 / 3, 0.02));
    });

    testWidgets('a drag moves the image up to its edge', (tester) async {
      await _open(tester);
      await _doubleTapAt(tester, const Offset(720, 450));
      final before = _rect(tester);

      await tester.dragFrom(const Offset(700, 300), const Offset(60, 80));
      await tester.pumpAndSettle();
      final moved = _rect(tester).topLeft - before.topLeft;
      expect(moved.dx, greaterThan(20));
      expect(moved.dy, greaterThan(20));

      for (var i = 0; i < 4; i++) {
        await tester.dragFrom(const Offset(300, 200), const Offset(800, 600));
        await tester.pumpAndSettle();
      }
      expect(_rect(tester).topLeft, Offset.zero);
      expect(_percent(tester), '220%');
    });

    testWidgets('a flick goes on for a moment', (tester) async {
      await _open(tester);
      await _doubleTapAt(tester, const Offset(720, 450));
      await tester.flingFrom(
        const Offset(720, 450),
        const Offset(0, -100),
        1500,
      );
      final released = _rect(tester).top;
      await tester.pumpAndSettle();
      expect(_rect(tester).top, lessThan(released - 50));
    });

    testWidgets('the title does not take gestures from the image',
        (tester) async {
      await _open(tester);
      final onTitle = tester.getCenter(find.text('Amiya'));
      await _doubleTapAt(tester, onTitle);
      expect(_percent(tester), '220%');
      final before = _rect(tester);
      await tester.dragFrom(onTitle, const Offset(-60, -80));
      await tester.pumpAndSettle();
      expect(_rect(tester).top, lessThan(before.top));

      // The close button beside it still works.
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byKey(_area), findsNothing);
    });
  });

  for (final (name, size) in [('phone', _phone), ('PC', _desktop)]) {
    group('gallery on a $name', () {
      testWidgets('the buttons go through it and load one at a time',
          (tester) async {
        final service = await _open(
          tester,
          size: size,
          opener: const _Opener(count: 3, initialIndex: 1),
        );
        expect(service.ids, ['art_2']);
        expect(find.text('Art 2'), findsOneWidget);
        expect(find.text('2 / 3'), findsOneWidget);
        for (final key in [_close, _previous, _next, _position, _zoom]) {
          final rect = tester.getRect(find.byKey(key));
          expect(rect.width, greaterThanOrEqualTo(44), reason: '$key');
          expect(rect.height, greaterThanOrEqualTo(44), reason: '$key');
          expect((Offset.zero & size).contains(rect.topLeft), isTrue);
          expect((Offset.zero & size).contains(rect.bottomRight), isTrue);
        }

        await tester.tap(find.byKey(_next));
        await tester.pump();
        await _decoded(tester);
        expect(service.ids, ['art_2', 'art_3']);
        expect(find.text('Art 3'), findsOneWidget);

        // The last one.
        await tester.tap(find.byKey(_next));
        await tester.pumpAndSettle();
        expect(find.text('3 / 3'), findsOneWidget);
        expect(service.ids, hasLength(2));

        // The keys still work with the button disabled.
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pump();
        await _decoded(tester);
        expect(find.text('2 / 3'), findsOneWidget);
        await tester.tap(find.byKey(_previous));
        await tester.pump();
        await _decoded(tester);
        expect(find.text('1 / 3'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();
        expect(find.text('1 / 3'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump();
        await _decoded(tester);
        expect(find.text('2 / 3'), findsOneWidget);
      });

      testWidgets('a swipe goes on, a short one springs back', (tester) async {
        await _open(tester, size: size, opener: const _Opener(count: 2));
        final fitted = _rect(tester);
        final middle = size.center(Offset.zero);

        final gesture = await tester.startGesture(middle);
        await gesture.moveBy(const Offset(-30, 0));
        await gesture.moveBy(const Offset(-20, 0));
        await tester.pump();
        // The image follows the finger.
        expect(_rect(tester).left, lessThan(fitted.left));
        await tester.pump(const Duration(seconds: 1));
        await gesture.up();
        await tester.pumpAndSettle();
        expect(find.text('1 / 2'), findsOneWidget);
        expect(_rect(tester), fitted);

        await tester.dragFrom(middle, Offset(-size.width * 0.4, 0));
        await tester.pump();
        await _decoded(tester);
        expect(find.text('2 / 2'), findsOneWidget);
        expect(_rect(tester), fitted);

        // No third image to go to.
        await tester.dragFrom(middle, Offset(-size.width * 0.4, 0));
        await tester.pumpAndSettle();
        expect(find.text('2 / 2'), findsOneWidget);
        expect(_rect(tester), fitted);
      });

      testWidgets('a drag on a zoomed image moves it and goes nowhere',
          (tester) async {
        await _open(tester, size: size, opener: const _Opener(count: 2));
        await _doubleTapAt(tester, size.center(Offset.zero));
        final before = _rect(tester);
        await tester.dragFrom(
          size.center(Offset.zero),
          Offset(-size.width * 0.4, 0),
        );
        await tester.pumpAndSettle();
        expect(find.text('1 / 2'), findsOneWidget);
        expect(_rect(tester).left, lessThan(before.left));
        expect(_rect(tester).width, before.width);
      });
    });
  }

  testWidgets('the buttons stay where they are while an image loads',
      (tester) async {
    final gate = Completer<void>();
    final service =
        _ReadyImageCacheService(await _png(tester, 64, 64), gate: gate);
    await _tapOpen(
      tester,
      service,
      opener: const _Opener(count: 2),
      size: _phone,
    );
    final before = tester.getRect(find.byKey(_next));
    gate.complete();
    await tester.pump();
    await _decoded(tester);
    expect(tester.getRect(find.byKey(_next)), before);
  });

  testWidgets('the next image opens fitted again', (tester) async {
    await _open(tester, opener: const _Opener(count: 2));
    final fitted = _rect(tester);
    await _wheel(tester, -200);
    expect(_rect(tester), isNot(fitted));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await _decoded(tester);
    expect(_rect(tester), fitted);
  });

  for (final (name, size, pixelRatio) in [
    ('phone', _phone, 3.0),
    ('PC', _desktop, 1.0),
  ]) {
    group('an image that arrives on a $name', () {
      Future<Completer<void>> openWaiting(
        WidgetTester tester, {
        required int count,
      }) async {
        final gate = Completer<void>();
        await _tapOpen(
          tester,
          _ReadyImageCacheService(await _png(tester, 1024, 1024), gate: gate),
          opener: _Opener(count: count),
          size: size,
          pixelRatio: pixelRatio,
        );
        return gate;
      }

      /// Lets the image in without passing any time.
      Future<void> arrive(WidgetTester tester, Completer<void> gate) async {
        gate.complete();
        for (var turn = 0; turn < 200; turn++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
          await tester.pump();
          if (find.byKey(_zoom).evaluate().isNotEmpty) {
            return;
          }
        }
        fail('the image never came');
      }

      final side = size.shortestSide;
      final fitted = Rect.fromCenter(
        center: size.center(Offset.zero),
        width: side,
        height: side,
      );

      void expectFitted(WidgetTester tester) {
        expect(_rect(tester), rectMoreOrLessEquals(fitted, epsilon: 0.01));
        expect(_percent(tester), size == _phone ? '114%' : '88%');
      }

      testWidgets('during a drag stays fitted', (tester) async {
        final gate = await openWaiting(tester, count: 1);
        final gesture = await tester.startGesture(size.center(Offset.zero));
        await gesture.moveBy(const Offset(0, 40));
        await gesture.moveBy(const Offset(0, 20));
        await tester.pump();
        await arrive(tester, gate);
        expectFitted(tester);

        await gesture.moveBy(const Offset(0, 3));
        await tester.pump();
        expectFitted(tester);
        await gesture.up();
        await tester.pumpAndSettle();
        expectFitted(tester);
      });

      testWidgets('during a pinch zooms from its fit', (tester) async {
        final gate = await openWaiting(tester, count: 1);
        final middle = size.center(Offset.zero);
        final first = await tester.startGesture(
          middle - const Offset(40, 0),
          pointer: 1,
        );
        final second = await tester.startGesture(
          middle + const Offset(40, 0),
          pointer: 2,
        );
        // From 80 px apart to 160 while nothing is there to zoom.
        for (var i = 0; i < 4; i++) {
          await first.moveBy(const Offset(-10, 0));
          await second.moveBy(const Offset(10, 0));
        }
        await tester.pump();
        await arrive(tester, gate);
        expectFitted(tester);

        // The first move only starts from where the fingers are.
        await first.moveBy(const Offset(-1, 0));
        await tester.pump();
        expectFitted(tester);
        for (var i = 0; i < 4; i++) {
          await first.moveBy(const Offset(-10, 0));
          await second.moveBy(const Offset(10, 0));
        }
        await tester.pump();
        // 240 px by now: half as large again.
        expect(_rect(tester).width / side, closeTo(1.5, 0.02));
        await first.up();
        await second.up();
        await tester.pumpAndSettle();
      });

      testWidgets('during a swipe stays fitted', (tester) async {
        final gate = await openWaiting(tester, count: 3);
        final gesture = await tester.startGesture(size.center(Offset.zero));
        await gesture.moveBy(const Offset(-30, 0));
        await gesture.moveBy(const Offset(-10, 0));
        await tester.pump();
        await arrive(tester, gate);
        await gesture.moveBy(const Offset(-3, 0));
        await tester.pump();
        // It follows the finger, at its own size.
        expect(_rect(tester).width, closeTo(side, 0.01));
        expect(_rect(tester).left, lessThan(fitted.left));
        await tester.pump(const Duration(seconds: 1));
        await gesture.up();
        await tester.pumpAndSettle();
        expect(find.text('1 / 3'), findsOneWidget);
        expectFitted(tester);
      });

      testWidgets('while a swipe springs back stays fitted', (tester) async {
        final gate = await openWaiting(tester, count: 3);
        final gesture = await tester.startGesture(size.center(Offset.zero));
        await gesture.moveBy(const Offset(-30, 0));
        await gesture.moveBy(const Offset(-10, 0));
        await tester.pump(const Duration(seconds: 1));
        await gesture.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 40));
        await arrive(tester, gate);
        // Still on its way.
        expect(_rect(tester).left, lessThan(fitted.left - 1));
        await tester.pump(const Duration(milliseconds: 40));
        expect(_rect(tester).width, closeTo(side, 0.01));
        await tester.pumpAndSettle();
        expect(find.text('1 / 3'), findsOneWidget);
        expectFitted(tester);
      });
    });
  }

  testWidgets('a key that is held down goes one image on', (tester) async {
    final service = await _open(tester, opener: const _Opener(count: 9));

    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
    for (var i = 0; i < 5; i++) {
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump(const Duration(milliseconds: 30));
    }
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
    await _decoded(tester);
    expect(find.text('2 / 9'), findsOneWidget);
    expect(service.ids, ['art_1', 'art_2']);

    // The same on the button, which the Tab key reaches: the close button
    // comes first, then the previous and the next one.
    final next = find.descendant(
      of: find.byKey(_next),
      matching: find.byType(Icon),
    );
    for (var i = 0; i < 5; i++) {
      if (Focus.of(tester.element(next)).hasPrimaryFocus) {
        break;
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(Focus.of(tester.element(next)).hasPrimaryFocus, isTrue);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    for (var i = 0; i < 5; i++) {
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 30));
    }
    await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
    await _decoded(tester);
    expect(find.text('3 / 9'), findsOneWidget);
    expect(service.ids, ['art_1', 'art_2', 'art_3']);
  });

  testWidgets('a missing image does not stop the gallery', (tester) async {
    final service = _ReadyImageCacheService(
      await _png(tester, 64, 64),
      missing: {'art_1'},
    );
    await _tapOpen(tester, service, opener: const _Opener(count: 2));
    await tester.pumpAndSettle();
    expect(find.byKey(_missing), findsOneWidget);

    await tester.dragFrom(const Offset(720, 450), const Offset(-600, 0));
    await tester.pump();
    await _decoded(tester);
    expect(find.text('2 / 2'), findsOneWidget);
    expect(find.byKey(_missing), findsNothing);
  });
}
