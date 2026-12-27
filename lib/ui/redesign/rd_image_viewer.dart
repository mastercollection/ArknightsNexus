import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui show Image;
import 'dart:ui' show lerpDouble;

import 'package:collection/collection.dart' show ListExtensions;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/image_source.dart';
import '../../services/image_cache_service.dart';
import '../../widgets/cached_image.dart';
import '../../widgets/resolved_image_provider.dart';
import 'rd_widgets.dart';

/// Longer side, in pixels, an image is decoded at for the viewer. The
/// largest originals upstream are some 2,500 px, so in practice the zoom is
/// measured in the image's own pixels.
const _maxDecodedSide = 3072;

const _minZoom = 0.1;
const _maxZoom = 4.0;

/// Times the fitted size a double tap zooms to (and back from).
const _doubleTapScale = 2.5;

/// Holds four digits and the sign, also with somewhat larger text.
const _pillWidth = 80.0;

/// Wheel distance that zooms by a factor of e, as `InteractiveViewer` has it.
const _wheelToZoom = 200.0;

/// One picture of [showRdImageGallery]: an image, or several joined to one.
final class RdViewerImage {
  const RdViewerImage({
    required this.kind,
    required this.id,
    this.title,
    this.previewKind,
    this.previewId,
    this.fallbackPreviewKind,
    this.fallbackPreviewId,
    this.furtherParts = const [],
    this.partsAxis = Axis.vertical,
    this.partsAcross = 1,
  }) : assert(partsAcross > 0);

  final CachedImageKind kind;
  final String id;

  /// More images of [kind] that go on where this one ends, below it or to
  /// the right of it by [partsAxis]. The viewer shows them joined, as one
  /// picture; when one of them is not there, the others one by one.
  final List<String> furtherParts;
  final Axis partsAxis;

  /// How many parts a line across [partsAxis] has before the next one
  /// begins: with 2 and a vertical axis, two columns read line by line.
  final int partsAcross;

  List<String> get _ids => [id, ...furtherParts];

  RdViewerImage _alone(String id) =>
      RdViewerImage(kind: kind, id: id, title: title);

  /// Shown beside the close button; names the image for screen readers.
  final String? title;

  /// A small image shown under the spinner while the large one loads.
  final CachedImageKind? previewKind;
  final String? previewId;

  /// Shown instead once that one turned out to be missing.
  final CachedImageKind? fallbackPreviewKind;
  final String? fallbackPreviewId;
}

/// Full-window viewer of one image: a [showRdImageGallery] of one.
Future<void> showRdImageViewer(
  BuildContext context, {
  required CachedImageKind kind,
  required String id,
  String? title,
  required String closeLabel,
}) {
  return showRdImageGallery(
    context,
    images: [RdViewerImage(kind: kind, id: id, title: title)],
    closeLabel: closeLabel,
    // One image has no such buttons.
    previousLabel: '',
    nextLabel: '',
  );
}

/// Full-window viewer. Opens only from an explicit tap (decisions.md Q7),
/// and downloads only the image it shows.
///
/// The image opens fitted to the window. Pinch, wheel and double tap zoom
/// it between 10% and 400% of its own pixels (one image pixel on one pixel
/// of the screen is 100%); a tap on the percentage fits it again. The
/// buttons, the arrow keys and, while the image is no larger than its fit, a
/// swipe go to the previous and the next one. The close button, Esc and the
/// system back gesture close the viewer.
Future<void> showRdImageGallery(
  BuildContext context, {
  required List<RdViewerImage> images,
  int initialIndex = 0,
  required String closeLabel,
  required String previousLabel,
  required String nextLabel,
}) {
  assert(images.isNotEmpty);
  // The dialog lives on the root navigator, above a provider scope the
  // caller may be in.
  final container = ProviderScope.containerOf(context, listen: false);
  return showGeneralDialog<void>(
    context: context,
    useRootNavigator: true,
    // Lets Esc dismiss the route. A tap does not: the page takes every
    // pointer event before the barrier under it.
    barrierDismissible: true,
    barrierLabel: closeLabel,
    barrierColor: RdColors.bg.withValues(alpha: 0.94),
    transitionDuration: const Duration(milliseconds: 160),
    transitionBuilder: (context, animation, secondaryAnimation, child) =>
        FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
      child: child,
    ),
    pageBuilder: (dialogContext, animation, secondaryAnimation) =>
        UncontrolledProviderScope(
      container: container,
      child: _RdImageGallery(
        images: images,
        initialIndex: initialIndex.clamp(0, images.length - 1),
        closeLabel: closeLabel,
        previousLabel: previousLabel,
        nextLabel: nextLabel,
      ),
    ),
  );
}

/// Where the image lies in the window.
///
/// Offsets run from the centre of the window to the centre of the image, in
/// logical pixels. A side of the image that fits the window stays centred;
/// a longer one can be moved until its edge meets the window's.
class _ImageView extends ChangeNotifier {
  Size? _image;
  Size _window = Size.zero;
  double _pixelRatio = 1;

  /// Null while fitted, so the image stays fitted when the window changes.
  double? _zoom;
  Offset _offset = Offset.zero;
  double _swipe = 0;

  /// Size of the image in its own pixels; null until it is decoded. Every
  /// image brings an object of its own.
  Size? get image => _image;

  set image(Size? value) {
    _image = value;
    _zoom = null;
    _offset = Offset.zero;
    notifyListeners();
  }

  /// Takes the window's measures. Called while building, before anything
  /// that shows the view is built, so it tells no listener.
  void layout(Size window, double pixelRatio) {
    _window = window;
    _pixelRatio = pixelRatio;
  }

  /// Screen pixels per image pixel that show the whole image.
  double get fit {
    final image = _image;
    if (image == null || _window.isEmpty) {
      return 1;
    }
    return math.min(
          _window.width / image.width,
          _window.height / image.height,
        ) *
        _pixelRatio;
  }

  /// A small image (a 180 px portrait card) already opens beyond 400% on
  /// some screens; it can still be doubled.
  double get _upperZoom => math.max(_maxZoom, fit * _doubleTapScale);
  double get _lowerZoom => math.min(_minZoom, fit);

  double get zoom => _zoom?.clamp(_lowerZoom, _upperZoom) ?? fit;
  Offset get offset => _within(_offset, zoom);
  bool get isFitted => _zoom == null;
  bool get isAtMostFit => zoom <= fit * 1.001;

  /// How far a swipe has pulled the image aside.
  double get swipe => _swipe;

  set swipe(double value) {
    _swipe = value;
    notifyListeners();
  }

  void moveTo({required double zoom, required Offset offset}) {
    final next = zoom.clamp(_lowerZoom, _upperZoom);
    _zoom = (next / fit - 1).abs() < 0.001 ? null : next;
    _offset = _within(offset, next);
    notifyListeners();
  }

  /// The offset that keeps the image's point under [from] under [to] when
  /// the zoom goes from [startZoom] at [startOffset] to [zoom].
  Offset offsetFor({
    required double zoom,
    required double startZoom,
    required Offset startOffset,
    required Offset from,
    required Offset to,
  }) {
    final next = zoom.clamp(_lowerZoom, _upperZoom);
    return to - (from - startOffset) * (next / startZoom);
  }

  Offset _within(Offset offset, double zoom) {
    final size = _sizeAt(zoom);
    final x = math.max(0.0, (size.width - _window.width) / 2);
    final y = math.max(0.0, (size.height - _window.height) / 2);
    return Offset(offset.dx.clamp(-x, x), offset.dy.clamp(-y, y));
  }

  Size _sizeAt(double zoom) => (_image ?? Size.zero) * (zoom / _pixelRatio);

  /// The image's place in the window.
  Rect get rect {
    final size = _sizeAt(zoom);
    return Rect.fromCenter(
      center: _window.center(offset) + Offset(_swipe, 0),
      width: size.width,
      height: size.height,
    );
  }
}

class _RdImageGallery extends ConsumerStatefulWidget {
  const _RdImageGallery({
    required this.images,
    required this.initialIndex,
    required this.closeLabel,
    required this.previousLabel,
    required this.nextLabel,
  });

  final List<RdViewerImage> images;
  final int initialIndex;
  final String closeLabel;
  final String previousLabel;
  final String nextLabel;

  @override
  ConsumerState<_RdImageGallery> createState() => _RdImageGalleryState();
}

class _RdImageGalleryState extends ConsumerState<_RdImageGallery>
    with SingleTickerProviderStateMixin {
  final _view = _ImageView();

  /// A joined picture gives its place to its parts when one is missing.
  late List<RdViewerImage> _images = widget.images;
  late final AnimationController _motion = AnimationController(vsync: this)
    ..addListener(_applyMotion);

  late int _index = widget.initialIndex;

  /// The image, or its parts in order.
  late Future<List<ResolvedImage>> _image;

  // The motion under way.
  Animation<double>? _progress;
  Size? _motionImage;
  double _fromZoom = 1;
  double _toZoom = 1;
  Offset _fromOffset = Offset.zero;
  Offset _toOffset = Offset.zero;
  double _fromSwipe = 0;

  // The gesture under way.
  Size? _gestureImage;
  double _startScale = 1;
  double _startZoom = 1;
  Offset _startOffset = Offset.zero;
  Offset _startFocal = Offset.zero;
  bool _swiping = false;
  Offset _doubleTapAt = Offset.zero;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _motion.dispose();
    _view.dispose();
    super.dispose();
  }

  void _load() {
    final image = _images[_index];
    final loading =
        _image = _resolveParts(ref, kind: image.kind, ids: image._ids);
    if (image.furtherParts.isEmpty) {
      return;
    }
    unawaited(
      loading.then((parts) {
        if (!mounted || !identical(loading, _image)) {
          return;
        }
        final missing = {
          for (final (index, part) in parts.indexed)
            if (!part.isReady) index,
        };
        // With none of them the picture is missing, like any other.
        if (missing.isNotEmpty && missing.length < parts.length) {
          _takeApart(missing);
        }
      }),
    );
  }

  /// Puts the parts of the picture shown in its place, without the [missing]
  /// ones.
  void _takeApart(Set<int> missing) {
    final image = _images[_index];
    _motion.stop();
    setState(() {
      _images = [
        ..._images.take(_index),
        for (final (index, id) in image._ids.indexed)
          if (!missing.contains(index)) image._alone(id),
        ..._images.skip(_index + 1),
      ];
      _view
        ..swipe = 0
        ..image = null;
      _load();
    });
  }

  bool _has(int step) => _index + step >= 0 && _index + step < _images.length;

  void _go(int step) {
    if (!_has(step)) {
      return;
    }
    _motion.stop();
    setState(() {
      _index += step;
      _view
        ..swipe = 0
        ..image = null;
      _load();
    });
  }

  // -------------------------------------------------------------------------
  // Motion
  // -------------------------------------------------------------------------

  void _moveTo({
    required double zoom,
    required Offset offset,
    Duration duration = const Duration(milliseconds: 180),
    Curve curve = Curves.easeOut,
  }) {
    _motionImage = _view.image;
    _fromZoom = _view.zoom;
    _toZoom = zoom;
    _fromOffset = _view.offset;
    _toOffset = offset;
    _fromSwipe = _view.swipe;
    _motion.duration = duration;
    _progress = _motion.drive(CurveTween(curve: curve));
    _motion.forward(from: 0);
  }

  void _applyMotion() {
    final t = _progress!.value;
    if (_fromSwipe != 0) {
      _view.swipe = _fromSwipe * (1 - t);
    }
    // An image that arrived since is at its fit, which the motion does not
    // know; only the swipe still springs back.
    final image = _view.image;
    if (image != null && identical(image, _motionImage)) {
      _view.moveTo(
        zoom: lerpDouble(_fromZoom, _toZoom, t)!,
        offset: Offset.lerp(_fromOffset, _toOffset, t)!,
      );
    }
  }

  void _fitAgain() => _moveTo(zoom: _view.fit, offset: Offset.zero);

  // -------------------------------------------------------------------------
  // Gestures
  // -------------------------------------------------------------------------

  /// [position] from the centre of the window.
  Offset _fromCentre(Offset position) =>
      position - _view._window.center(Offset.zero);

  /// The fit and 2.5 times the fit in turn; zooming in keeps the tapped
  /// point where it is.
  void _toggleZoom() {
    if (_view.image == null) {
      return;
    }
    if (!_view.isFitted) {
      _fitAgain();
      return;
    }
    final zoom = _view.fit * _doubleTapScale;
    final at = _fromCentre(_doubleTapAt);
    _moveTo(
      zoom: zoom,
      offset: _view.offsetFor(
        zoom: zoom,
        startZoom: _view.zoom,
        startOffset: _view.offset,
        from: at,
        to: at,
      ),
    );
  }

  void _zoomBy(double factor, Offset position) {
    if (_view.image == null) {
      return;
    }
    _motion.stop();
    final at = _fromCentre(position);
    final zoom = _view.zoom * factor;
    _view.moveTo(
      zoom: zoom,
      offset: _view.offsetFor(
        zoom: zoom,
        startZoom: _view.zoom,
        startOffset: _view.offset,
        from: at,
        to: at,
      ),
    );
  }

  void _onPointerSignal(PointerSignalEvent event) {
    final double factor;
    if (event is PointerScrollEvent) {
      if (event.scrollDelta.dy == 0) {
        return;
      }
      factor = math.exp(-event.scrollDelta.dy / _wheelToZoom);
    } else if (event is PointerScaleEvent) {
      factor = event.scale;
    } else {
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(
      event,
      (_) => _zoomBy(factor, event.localPosition),
    );
  }

  void _onScaleStart(ScaleStartDetails details) {
    _motion.stop();
    _measureFrom(_fromCentre(details.localFocalPoint), 1);
    _swiping = _images.length > 1 && _view.isAtMostFit;
  }

  /// Makes the image as it lies now the start of what the fingers do.
  void _measureFrom(Offset focal, double scale) {
    _gestureImage = _view.image;
    _startScale = scale;
    _startZoom = _view.zoom;
    _startOffset = _view.offset;
    _startFocal = focal;
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    final focal = _fromCentre(details.localFocalPoint);
    if (_swiping && (details.scale - 1).abs() < 0.05) {
      final distance = focal.dx - _startFocal.dx;
      // Heavier where there is no image to go to.
      _view.swipe = _has(distance < 0 ? 1 : -1) ? distance : distance * 0.25;
      return;
    }
    if (_swiping) {
      _swiping = false;
      _view.swipe = 0;
    }
    if (_view.image == null) {
      return;
    }
    if (!identical(_view.image, _gestureImage)) {
      // It arrived under the fingers.
      _measureFrom(focal, details.scale);
    }
    final zoom = _startZoom * details.scale / _startScale;
    _view.moveTo(
      zoom: zoom,
      offset: _view.offsetFor(
        zoom: zoom,
        startZoom: _startZoom,
        startOffset: _startOffset,
        from: _startFocal,
        to: focal,
      ),
    );
  }

  void _onScaleEnd(ScaleEndDetails details) {
    final velocity = details.velocity.pixelsPerSecond;
    if (_swiping) {
      _swiping = false;
      final distance = _view.swipe;
      final step = distance < 0 ? 1 : -1;
      final far = distance.abs() > _view._window.width * 0.2;
      final fast = velocity.dx.abs() > 600 &&
          velocity.dx.sign == distance.sign &&
          velocity.dx.abs() > velocity.dy.abs();
      // A second finger that joins ends this gesture and begins another.
      if (details.pointerCount == 0 && (far || fast) && _has(step)) {
        _go(step);
      } else if (distance != 0) {
        _moveTo(zoom: _view.zoom, offset: _view.offset);
      }
      return;
    }
    if (_view.image == null || velocity.distance < 50 || _view.isAtMostFit) {
      return;
    }
    _moveTo(
      zoom: _view.zoom,
      // Where the friction of `InteractiveViewer` would let it stop.
      offset: _view.offset + velocity * 0.09,
      duration: const Duration(milliseconds: 400),
      curve: Curves.decelerate,
    );
  }

  // -------------------------------------------------------------------------
  // Widgets
  // -------------------------------------------------------------------------

  Widget _picture(RdViewerImage image) {
    return FutureBuilder<List<ResolvedImage>>(
      key: ValueKey(_index),
      future: _image,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return _ViewerLoading(image: image);
        }
        final providers = _decodedProviders(snapshot.data ?? const []);
        if (providers.length < image._ids.length) {
          return const _ViewerMissing();
        }
        return providers.length == 1
            ? _ViewerPicture(
                provider: providers.single,
                image: image,
                view: _view,
              )
            : _ViewerJoined(
                providers: providers,
                image: image,
                view: _view,
                onLost: (index) => _takeApart({index}),
              );
      },
    );
  }

  Widget _stepButton(int step) => RdIconButton(
        key: ValueKey(
          step < 0 ? 'rd-image-viewer-previous' : 'rd-image-viewer-next',
        ),
        icon: step < 0 ? Icons.chevron_left : Icons.chevron_right,
        iconSize: 24,
        tooltip: step < 0 ? widget.previousLabel : widget.nextLabel,
        onPressed: _has(step) ? () => _go(step) : null,
      );

  /// The number of the image and the zoom; the previous and next buttons
  /// around them on a phone. On wider windows those stand at the sides, off
  /// the art, which is square or upright.
  Widget _bottomBar({required bool compact}) {
    final count = _images.length;
    final steps = compact && count > 1;
    return Align(
      alignment: steps ? Alignment.bottomCenter : Alignment.bottomRight,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            if (steps) _stepButton(-1),
            if (count > 1)
              _ViewerPill(
                key: const ValueKey('rd-image-viewer-position'),
                label: '${_index + 1} / $count',
              ),
            ListenableBuilder(
              listenable: _view,
              // The room stays free, so the buttons do not move when the
              // image arrives.
              builder: (context, _) => _view.image == null
                  ? const SizedBox(width: _pillWidth)
                  : _ViewerPill(
                      key: const ValueKey('rd-image-viewer-zoom'),
                      label: '${(_view.zoom * 100).round()}%',
                      onPressed: _fitAgain,
                    ),
            ),
            if (steps) _stepButton(1),
          ],
        ),
      ),
    );
  }

  Widget _topBar(String? title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 0),
      child: Row(
        children: [
          Expanded(
            child: title == null
                ? const SizedBox.shrink()
                // The title lies over the image: a drag, double tap or wheel
                // turn that starts on it belongs to the image.
                : IgnorePointer(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: RdText.sectionTitle.copyWith(
                        // Some art is white up here.
                        shadows: const [
                          Shadow(color: RdColors.bg, blurRadius: 6),
                        ],
                      ),
                    ),
                  ),
          ),
          const SizedBox(width: 12),
          RdIconButton(
            key: const ValueKey('rd-image-viewer-close'),
            icon: Icons.close,
            tooltip: widget.closeLabel,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final image = _images[_index];
    final compact = context.rdLayout == RdLayout.compact;
    return Material(
      type: MaterialType.transparency,
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: image.title ?? widget.closeLabel,
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _go(-1),
            const SingleActivator(LogicalKeyboardKey.arrowRight): () => _go(1),
          },
          // A scope of its own keeps the arrow keys here when the button
          // that has the focus is disabled at the last image.
          child: FocusScope(
            autofocus: true,
            // Every step starts a download, so a key that is held down, an
            // arrow or Enter on a button, counts once.
            onKeyEvent: (_, event) => event is KeyRepeatEvent
                ? KeyEventResult.handled
                : KeyEventResult.ignored,
            child: LayoutBuilder(
              builder: (context, constraints) {
                _view.layout(
                  constraints.biggest,
                  MediaQuery.devicePixelRatioOf(context),
                );
                return Stack(
                  children: [
                    Positioned.fill(
                      // Opaque in every state: beside the spinner or the
                      // missing glyph a tap would otherwise reach the
                      // barrier and close the viewer, which a tap beside
                      // the image does not.
                      child: Listener(
                        behavior: HitTestBehavior.opaque,
                        onPointerSignal: _onPointerSignal,
                        child: GestureDetector(
                          key: const ValueKey('rd-image-viewer-area'),
                          behavior: HitTestBehavior.opaque,
                          onDoubleTapDown: (details) =>
                              _doubleTapAt = details.localPosition,
                          onDoubleTap: _toggleZoom,
                          onScaleStart: _onScaleStart,
                          onScaleUpdate: _onScaleUpdate,
                          onScaleEnd: _onScaleEnd,
                          child: _picture(image),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: SafeArea(
                        bottom: false,
                        child: _topBar(image.title),
                      ),
                    ),
                    if (!compact && _images.length > 1)
                      for (final step in const [-1, 1])
                        Positioned(
                          top: 0,
                          bottom: 0,
                          left: step < 0 ? 12 : null,
                          right: step > 0 ? 12 : null,
                          child: SafeArea(
                            child: Center(child: _stepButton(step)),
                          ),
                        ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: SafeArea(
                        top: false,
                        child: _bottomBar(compact: compact),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Text on the viewer's button surface; a button with [onPressed].
class _ViewerPill extends StatelessWidget {
  const _ViewerPill({required this.label, this.onPressed, super.key});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(RdRadii.control);
    return Semantics(
      button: onPressed != null,
      child: Material(
        color: RdColors.surface3,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: const BorderSide(color: RdColors.border),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onPressed,
          child: Container(
            constraints: const BoxConstraints(
              minWidth: _pillWidth,
              minHeight: 44,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: RdColors.text2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ViewerLoading extends StatelessWidget {
  const _ViewerLoading({required this.image, this.spinner = true});

  final RdViewerImage image;
  final bool spinner;

  @override
  Widget build(BuildContext context) {
    final previewKind = image.previewKind;
    final previewId = image.previewId;
    final fallbackKind = image.fallbackPreviewKind;
    final fallbackId = image.fallbackPreviewId;
    return Stack(
      alignment: Alignment.center,
      children: [
        // Not over the whole window: a 180 px picture would be a blur.
        if (previewKind != null && previewId != null)
          Opacity(
            opacity: 0.45,
            child: _preview(
              key: const ValueKey('rd-image-viewer-preview'),
              kind: previewKind,
              id: previewId,
              missing: fallbackKind != null && fallbackId != null
                  ? _preview(
                      key: const ValueKey('rd-image-viewer-fallback-preview'),
                      kind: fallbackKind,
                      id: fallbackId,
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        if (spinner)
          const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: RdColors.accent,
              backgroundColor: RdColors.accentSoft,
            ),
          ),
      ],
    );
  }

  /// Nothing while it loads, so that [missing] is asked for only when this
  /// one is not there.
  static Widget _preview({
    required Key key,
    required CachedImageKind kind,
    required String id,
    Widget missing = const SizedBox.shrink(),
  }) =>
      CachedImage(
        key: key,
        kind: kind,
        id: id,
        width: 280,
        height: 360,
        fit: BoxFit.contain,
        shape: BoxShape.rectangle,
        borderRadius: BorderRadius.zero,
        loading: const SizedBox.shrink(),
        placeholder: missing,
      );
}

/// The image could not be downloaded or decoded. A glyph, not a sentence:
/// the viewer gets its only strings from the caller.
class _ViewerMissing extends StatelessWidget {
  const _ViewerMissing();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Icon(
        Icons.broken_image_outlined,
        key: ValueKey('rd-image-viewer-missing'),
        size: 48,
        color: RdColors.text3,
      ),
    );
  }
}

/// The image where [view] puts it, once its size is known.
class _ViewerPicture extends StatefulWidget {
  const _ViewerPicture({
    required this.provider,
    required this.image,
    required this.view,
  });

  final ImageProvider provider;
  final RdViewerImage image;
  final _ImageView view;

  @override
  State<_ViewerPicture> createState() => _ViewerPictureState();
}

class _ViewerPictureState extends State<_ViewerPicture> {
  late final ImageStreamListener _listener =
      ImageStreamListener(_onImage, onError: _onError);
  ImageStream? _stream;
  bool _failed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // One stream for the life of this widget: a new image is a new widget.
    // Listening keeps the decoded image for the [Image] below.
    _stream ??= widget.provider.resolve(createLocalImageConfiguration(context))
      ..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  void _onImage(ImageInfo info, bool synchronous) {
    final size = Size(
      info.image.width.toDouble(),
      info.image.height.toDouble(),
    );
    info.dispose();
    if (!synchronous) {
      widget.view.image = size;
      return;
    }
    // Decoded before: this runs while the viewer is being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.view.image = size;
      }
    });
  }

  void _onError(Object error, StackTrace? stackTrace) {
    if (mounted) {
      setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return const _ViewerMissing();
    }
    final title = widget.image.title;
    return ListenableBuilder(
      listenable: widget.view,
      builder: (context, _) {
        if (widget.view.image == null) {
          // Decoding takes a moment only. A spinner here would keep widget
          // tests, whose clock never lets it end, from settling.
          return _ViewerLoading(image: widget.image, spinner: false);
        }
        return Stack(
          children: [
            Positioned.fromRect(
              rect: widget.view.rect,
              child: Image(
                image: widget.provider,
                fit: BoxFit.contain,
                semanticLabel: title,
                excludeFromSemantics: title == null,
                errorBuilder: (context, error, stackTrace) =>
                    const _ViewerMissing(),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The joined parts of a picture where [view] puts them, once all of them
/// are decoded.
class _ViewerJoined extends StatefulWidget {
  const _ViewerJoined({
    required this.providers,
    required this.image,
    required this.view,
    required this.onLost,
  });

  final List<ImageProvider> providers;
  final RdViewerImage image;
  final _ImageView view;

  /// Called with the place of a part that does not decode.
  final ValueChanged<int> onLost;

  @override
  State<_ViewerJoined> createState() => _ViewerJoinedState();
}

class _ViewerJoinedState extends State<_ViewerJoined> {
  late final _DecodedParts _parts = _DecodedParts(
    widget.providers,
    onReady: () {
      if (mounted) {
        widget.view.image = _join(
          _parts.images,
          widget.image.partsAxis,
          widget.image.partsAcross,
        ).size;
      }
    },
    onLost: (index) {
      if (mounted) {
        widget.onLost(index);
      }
    },
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _parts.listen(createLocalImageConfiguration(context));
  }

  @override
  void dispose() {
    _parts.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.view,
        builder: (context, _) => widget.view.image == null
            ? _ViewerLoading(image: widget.image, spinner: false)
            : Stack(
                children: [
                  Positioned.fromRect(
                    rect: widget.view.rect,
                    child: _JoinedPicture(
                      images: _parts.images,
                      axis: widget.image.partsAxis,
                      across: widget.image.partsAcross,
                      semanticLabel: widget.image.title,
                    ),
                  ),
                ],
              ),
      );
}

/// Several images shown as the one picture they are the parts of: without a
/// gap, scaled to the same width (or height), as large as fits. Without a
/// limit to its height it is as wide as it may be.
///
/// Decodes the images as the viewer does, so opening it there decodes
/// nothing again.
class RdJoinedImage extends ConsumerStatefulWidget {
  const RdJoinedImage({
    required this.kind,
    required this.ids,
    required this.axis,
    required this.onLost,
    this.loading = const SizedBox.shrink(),
    super.key,
  });

  final CachedImageKind kind;

  /// From top to bottom, or from left to right.
  final List<String> ids;
  final Axis axis;

  /// Called with the id of a part that cannot be shown. The picture is not
  /// shown then: whoever uses this shows something else.
  final ValueChanged<String> onLost;

  /// Stands in its place until all parts are there.
  final Widget loading;

  @override
  ConsumerState<RdJoinedImage> createState() => _RdJoinedImageState();
}

class _RdJoinedImageState extends ConsumerState<RdJoinedImage> {
  _DecodedParts? _parts;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(RdJoinedImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.kind != widget.kind ||
        !listEquals(oldWidget.ids, widget.ids)) {
      _parts?.dispose();
      _parts = null;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _parts?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final ids = widget.ids;
    final resolved = await _resolveParts(ref, kind: widget.kind, ids: ids);
    if (!mounted || !listEquals(ids, widget.ids)) {
      return;
    }
    for (final (index, part) in resolved.indexed) {
      if (!part.isReady) {
        widget.onLost(ids[index]);
        return;
      }
    }
    setState(() {
      _parts = _DecodedParts(
        _decodedProviders(resolved),
        onReady: () {
          if (mounted) {
            setState(() {});
          }
        },
        onLost: (index) {
          if (mounted) {
            widget.onLost(ids[index]);
          }
        },
      )..listen(createLocalImageConfiguration(context));
    });
  }

  @override
  Widget build(BuildContext context) {
    final images = _parts?.images ?? const [];
    if (images.isEmpty) {
      return widget.loading;
    }
    final size = _join(images, widget.axis, 1).size;
    return Center(
      child: AspectRatio(
        aspectRatio: size.aspectRatio,
        child: _JoinedPicture(images: images, axis: widget.axis),
      ),
    );
  }
}

Future<List<ResolvedImage>> _resolveParts(
  WidgetRef ref, {
  required CachedImageKind kind,
  required List<String> ids,
}) {
  final service = ref.read(imageCacheServiceProvider);
  return Future.wait([
    for (final id in ids)
      service
          .resolve(ImageRequest(kind: kind, id: id))
          // One that fails must not hide the others.
          .onError((_, __) => const ResolvedImage.missing()),
  ]);
}

/// Of the images that are there.
List<ImageProvider> _decodedProviders(List<ResolvedImage> images) => [
      for (final image in images)
        if (resolvedImageProvider(image) case final provider?)
          ResizeImage(
            provider,
            width: _maxDecodedSide,
            height: _maxDecodedSide,
            policy: ResizeImagePolicy.fit,
          ),
    ];

/// Decodes [providers] and keeps their images until it is disposed of.
///
/// Neither callback comes while a widget is being built, and the last one
/// may come after [dispose].
class _DecodedParts {
  _DecodedParts(
    List<ImageProvider> providers, {
    required this.onReady,
    required this.onLost,
  })  : _providers = providers,
        _infos = List.filled(providers.length, null);

  /// All of them are decoded.
  final VoidCallback onReady;

  /// The one at this place does not decode. Called once, for the first.
  final ValueChanged<int> onLost;

  final List<ImageProvider> _providers;
  final List<ImageInfo?> _infos;
  final _streams = <(ImageStream, ImageStreamListener)>[];
  bool _failed = false;

  /// Empty until all of them are decoded.
  List<ui.Image> get images => _infos.contains(null)
      ? const []
      : [for (final info in _infos) info!.image];

  /// Starts decoding. Another call does nothing.
  void listen(ImageConfiguration configuration) {
    if (_streams.isNotEmpty) {
      return;
    }
    for (final (index, provider) in _providers.indexed) {
      final stream = provider.resolve(configuration);
      final listener = ImageStreamListener(
        (info, _) {
          _infos[index]?.dispose();
          _infos[index] = info;
          if (!_infos.contains(null)) {
            // One decoded before arrives while the widget is being built.
            scheduleMicrotask(onReady);
          }
        },
        onError: (_, __) {
          if (!_failed) {
            _failed = true;
            scheduleMicrotask(() => onLost(index));
          }
        },
      );
      _streams.add((stream, listener));
      stream.addListener(listener);
    }
  }

  void dispose() {
    for (final (stream, listener) in _streams) {
      stream.removeListener(listener);
    }
    for (final info in _infos) {
      info?.dispose();
    }
  }
}

/// A picture and where its parts lie in it, in pixels.
typedef _Joined = ({Size size, List<Rect> parts});

/// [images] one after another along [axis], or in lines of [across] that
/// follow one another along it.
_Joined _join(List<ui.Image> images, Axis axis, int across) {
  final single = [
    for (final image in images)
      _whole(Size(image.width.toDouble(), image.height.toDouble())),
  ];
  return _oneAfterAnother(
    [
      for (final line in single.slices(across))
        _oneAfterAnother(line, flipAxis(axis)),
    ],
    axis,
  );
}

_Joined _whole(Size size) => (size: size, parts: [Offset.zero & size]);

/// All of [pictures] as wide (or high) as the largest.
_Joined _oneAfterAnother(List<_Joined> pictures, Axis axis) {
  if (pictures.length == 1) {
    return pictures.single;
  }
  final upright = axis == Axis.vertical;
  double breadth(Size size) => upright ? size.width : size.height;
  final whole =
      pictures.map((picture) => breadth(picture.size)).reduce(math.max);
  final parts = <Rect>[];
  var start = 0.0;
  for (final (:size, parts: inner) in pictures) {
    // Multiplied first, so that an edge two parts share comes out the same
    // from both sides.
    double scaled(double length) => length * whole / breadth(size);
    final dx = upright ? 0.0 : start;
    final dy = upright ? start : 0.0;
    parts.addAll([
      for (final part in inner)
        Rect.fromLTRB(
          dx + scaled(part.left),
          dy + scaled(part.top),
          dx + scaled(part.right),
          dy + scaled(part.bottom),
        ),
    ]);
    start += scaled(upright ? size.height : size.width);
  }
  return (
    size: upright ? Size(whole, start) : Size(start, whole),
    parts: parts,
  );
}

/// Fills its box, which has the proportions of the size [_join] gives.
class _JoinedPicture extends StatelessWidget {
  const _JoinedPicture({
    required this.images,
    required this.axis,
    this.across = 1,
    this.semanticLabel,
  });

  final List<ui.Image> images;
  final Axis axis;
  final int across;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final picture = CustomPaint(
      key: const ValueKey('rd-joined-picture'),
      size: Size.infinite,
      painter: _JoinedPainter(images, axis, across),
    );
    return semanticLabel == null
        ? picture
        : Semantics(image: true, label: semanticLabel, child: picture);
  }
}

class _JoinedPainter extends CustomPainter {
  const _JoinedPainter(this.images, this.axis, this.across);

  final List<ui.Image> images;
  final Axis axis;
  final int across;

  @override
  void paint(Canvas canvas, Size size) {
    final (size: whole, :parts) = _join(images, axis, across);
    final paint = Paint()
      ..filterQuality = FilterQuality.medium
      // Two parts share an edge that lies between two pixels of the screen
      // more often than not. Smoothed, both would let what is behind them
      // shine through there.
      ..isAntiAlias = false;
    for (final (index, image) in images.indexed) {
      final part = parts[index];
      canvas.drawImageRect(
        image,
        Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
        Rect.fromLTRB(
          part.left * size.width / whole.width,
          part.top * size.height / whole.height,
          part.right * size.width / whole.width,
          part.bottom * size.height / whole.height,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_JoinedPainter oldDelegate) =>
      oldDelegate.axis != axis ||
      oldDelegate.across != across ||
      !listEquals(oldDelegate.images, images);
}
