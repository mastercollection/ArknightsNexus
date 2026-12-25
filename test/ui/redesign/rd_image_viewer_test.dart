import 'dart:async';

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

/// A 1x1 transparent PNG.
final _png = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

/// Resolves every image to [_png], at once or when [gate] completes.
class _ReadyImageCacheService implements ImageCacheService {
  _ReadyImageCacheService({this.gate});

  final Completer<void>? gate;
  final requests = <ImageRequest>[];

  @override
  Future<ResolvedImage> resolve(ImageRequest request) async {
    requests.add(request);
    await gate?.future;
    return ResolvedImage.bytes(_png);
  }

  @override
  Future<void> prefetch(List<ImageRequest> requests) async {}
}

/// A page with one button that opens the viewer.
class _Opener extends StatelessWidget {
  const _Opener({this.title = 'Amiya'});

  final String? title;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: TextButton(
        onPressed: () => showRdImageViewer(
          context,
          kind: CachedImageKind.portraitCard,
          id: 'char_002_amiya_1',
          title: title,
          closeLabel: 'Close',
        ),
        child: const Text('open'),
      ),
    );
  }
}

Future<void> _open(
  WidgetTester tester,
  ImageCacheService service, {
  Widget opener = const _Opener(),
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [imageCacheServiceProvider.overrideWithValue(service)],
      child: MaterialApp(home: Scaffold(body: opener)),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Matrix4 _transform(WidgetTester tester) => tester
    .widget<InteractiveViewer>(find.byType(InteractiveViewer))
    .transformationController!
    .value;

double _scale(WidgetTester tester) => _transform(tester).getMaxScaleOnAxis();

Offset _translation(WidgetTester tester) {
  final translation = _transform(tester).getTranslation();
  return Offset(translation.x, translation.y);
}

Future<void> _doubleTapAt(WidgetTester tester, Offset at) async {
  await tester.tapAt(at);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tapAt(at);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('opens over the whole window with the title and the image',
      (tester) async {
    final service = _ReadyImageCacheService();
    await _open(tester, service);

    expect(service.requests.single.kind, CachedImageKind.portraitCard);
    expect(service.requests.single.id, 'char_002_amiya_1');
    expect(find.text('Amiya'), findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);
    final viewer = tester.widget<InteractiveViewer>(
      find.byType(InteractiveViewer),
    );
    expect(viewer.minScale, 1);
    expect(viewer.maxScale, 5);
    expect(
      tester.getSize(find.byType(InteractiveViewer)),
      tester.getSize(find.byType(MaterialApp)),
    );
  });

  testWidgets('decodes the image at 2048 px at most', (tester) async {
    await _open(tester, _ReadyImageCacheService());

    final image = tester.widget<Image>(find.byType(Image));
    expect(image.fit, BoxFit.contain);
    final resized = image.image as ResizeImage;
    expect(resized.width, 2048);
    expect(resized.height, 2048);
    expect(resized.policy, ResizeImagePolicy.fit);
    expect(resized.allowUpscaling, isFalse);
  });

  testWidgets('closes with the button', (tester) async {
    await _open(tester, _ReadyImageCacheService());

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    expect(find.byType(InteractiveViewer), findsNothing);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('closes with the system back', (tester) async {
    await _open(tester, _ReadyImageCacheService());

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.byType(InteractiveViewer), findsNothing);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('closes with Esc', (tester) async {
    await _open(tester, _ReadyImageCacheService());

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.byType(InteractiveViewer), findsNothing);
  });

  testWidgets('a tap beside the controls does not close it', (tester) async {
    await _open(tester, _ReadyImageCacheService());

    await tester.tapAt(const Offset(20, 500));
    await tester.pumpAndSettle();

    expect(find.byType(InteractiveViewer), findsOneWidget);
  });

  testWidgets('a tap beside the spinner does not close it', (tester) async {
    final gate = Completer<void>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          imageCacheServiceProvider
              .overrideWithValue(_ReadyImageCacheService(gate: gate)),
        ],
        child: const MaterialApp(home: Scaffold(body: _Opener())),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.tapAt(const Offset(20, 500));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);

    // The image still arrives in the viewer that stayed open.
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
  });

  testWidgets('a tap beside the missing glyph does not close it',
      (tester) async {
    await _open(tester, FakeImageCacheService());

    await tester.tapAt(const Offset(20, 500));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('rd-image-viewer-missing')),
      findsOneWidget,
    );
    expect(find.byTooltip('Close'), findsOneWidget);
  });

  testWidgets('shows the missing state and still closes', (tester) async {
    await _open(tester, FakeImageCacheService());

    expect(
      find.byKey(const ValueKey('rd-image-viewer-missing')),
      findsOneWidget,
    );
    expect(find.byType(Image), findsNothing);
    expect(find.byType(InteractiveViewer), findsNothing);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Close'), findsNothing);
  });

  testWidgets('shows a spinner until the image is resolved', (tester) async {
    final gate = Completer<void>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          imageCacheServiceProvider
              .overrideWithValue(_ReadyImageCacheService(gate: gate)),
        ],
        child: const MaterialApp(home: Scaffold(body: _Opener())),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(Image), findsNothing);

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('a double tap zooms to 2.5x and back', (tester) async {
    await _open(tester, _ReadyImageCacheService());
    expect(_scale(tester), 1);
    const at = Offset(300, 400);

    await _doubleTapAt(tester, at);
    expect(_scale(tester), closeTo(2.5, 1e-9));
    // The tapped point stays under the finger.
    final matrix = _transform(tester);
    expect(MatrixUtils.transformPoint(matrix, at).dx, closeTo(at.dx, 1e-6));
    expect(MatrixUtils.transformPoint(matrix, at).dy, closeTo(at.dy, 1e-6));

    await _doubleTapAt(tester, at);
    expect(_scale(tester), closeTo(1, 1e-9));
  });

  testWidgets('a drag moves the zoomed image', (tester) async {
    await _open(tester, _ReadyImageCacheService());
    await _doubleTapAt(tester, const Offset(300, 400));
    final before = _translation(tester);

    await tester.dragFrom(const Offset(400, 300), const Offset(60, 80));
    await tester.pumpAndSettle();

    final moved = _translation(tester) - before;
    expect(moved.dx, greaterThan(20));
    expect(moved.dy, greaterThan(20));
    expect(_scale(tester), closeTo(2.5, 1e-9));
  });

  testWidgets('the title does not take gestures from the image',
      (tester) async {
    await _open(tester, _ReadyImageCacheService());
    final onTitle = tester.getCenter(find.text('Amiya'));

    await _doubleTapAt(tester, onTitle);
    expect(_scale(tester), closeTo(2.5, 1e-9));

    final before = _translation(tester);
    await tester.dragFrom(onTitle, const Offset(-60, -80));
    await tester.pumpAndSettle();
    final moved = _translation(tester) - before;
    expect(moved.dx, lessThan(-20));
    expect(moved.dy, lessThan(-20));

    // The close button beside it still works.
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsNothing);
  });

  testWidgets('the mouse wheel zooms between 1x and 5x', (tester) async {
    await _open(tester, _ReadyImageCacheService());
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    const at = Offset(400, 300);
    await tester.sendEventToBinding(pointer.hover(at));

    await tester.sendEventToBinding(pointer.scroll(const Offset(0, -100)));
    await tester.pump();
    final zoomed = _scale(tester);
    expect(zoomed, greaterThan(1.2));
    expect(zoomed, lessThan(5));

    for (var i = 0; i < 10; i++) {
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, -100)));
    }
    await tester.pump();
    expect(_scale(tester), closeTo(5, 1e-9));

    for (var i = 0; i < 20; i++) {
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 100)));
    }
    await tester.pump();
    expect(_scale(tester), closeTo(1, 1e-9));
  });

  testWidgets('a pinch zooms in', (tester) async {
    await _open(tester, _ReadyImageCacheService());
    const center = Offset(400, 300);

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

    expect(_scale(tester), greaterThan(1.5));
    expect(_scale(tester), lessThanOrEqualTo(5));
    expect(find.byType(InteractiveViewer), findsOneWidget);
  });

  testWidgets('works without a title', (tester) async {
    await _open(
      tester,
      _ReadyImageCacheService(),
      opener: const _Opener(title: null),
    );

    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);
  });

  testWidgets('resolves through the provider scope of the caller',
      (tester) async {
    final inner = _ReadyImageCacheService();
    final outer = FakeImageCacheService();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [imageCacheServiceProvider.overrideWithValue(outer)],
        child: MaterialApp(
          home: Scaffold(
            // The dialog opens on the root navigator, above this scope.
            body: ProviderScope(
              overrides: [imageCacheServiceProvider.overrideWithValue(inner)],
              child: const _Opener(),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(inner.requests, hasLength(1));
    expect(outer.requestedIds, isEmpty);
    expect(find.byType(Image), findsOneWidget);
  });
}
