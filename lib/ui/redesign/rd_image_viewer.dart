import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/image_source.dart';
import '../../services/image_cache_service.dart';
import '../../widgets/resolved_image_provider.dart';
import 'rd_widgets.dart';

/// Longer side, in pixels, an image is decoded at for the viewer.
const _maxDecodedSide = 2048;

const _minScale = 1.0;
const _maxScale = 5.0;

/// Scale a double tap zooms to (and back from).
const _doubleTapScale = 2.5;

/// Full-window viewer with pinch, wheel and double-tap zoom. Opens only from
/// an explicit tap (decisions.md Q7).
///
/// The close button, Esc and the system back gesture close it. [title] is
/// shown beside the close button and names the route for screen readers.
Future<void> showRdImageViewer(
  BuildContext context, {
  required CachedImageKind kind,
  required String id,
  String? title,
  required String closeLabel,
}) {
  // Resolved here: the dialog lives on the root navigator, above a provider
  // scope the caller may be in.
  final image = ProviderScope.containerOf(context, listen: false)
      .read(imageCacheServiceProvider)
      .resolve(ImageRequest(kind: kind, id: id));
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
        _RdImageViewer(image: image, title: title, closeLabel: closeLabel),
  );
}

class _RdImageViewer extends StatelessWidget {
  const _RdImageViewer({
    required this.image,
    required this.title,
    required this.closeLabel,
  });

  final Future<ResolvedImage> image;
  final String? title;
  final String closeLabel;

  @override
  Widget build(BuildContext context) {
    final title = this.title;
    return Material(
      type: MaterialType.transparency,
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: title ?? closeLabel,
        child: Stack(
          children: [
            Positioned.fill(
              // Opaque in every state: beside the spinner or the missing
              // glyph a tap would otherwise reach the barrier and close the
              // viewer, which a tap beside the image does not.
              child: Listener(
                behavior: HitTestBehavior.opaque,
                child: FutureBuilder<ResolvedImage>(
                  future: image,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const _ViewerLoading();
                    }
                    final resolved = snapshot.data;
                    final provider = resolved == null
                        ? null
                        : resolvedImageProvider(resolved);
                    if (provider == null) {
                      return const _ViewerMissing();
                    }
                    return _ZoomableImage(
                      image: ResizeImage(
                        provider,
                        width: _maxDecodedSide,
                        height: _maxDecodedSide,
                        policy: ResizeImagePolicy.fit,
                      ),
                      label: title,
                    );
                  },
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 12, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: title == null
                            ? const SizedBox.shrink()
                            // The title lies over the image: a drag, double
                            // tap or wheel turn that starts on it belongs
                            // to the image.
                            : IgnorePointer(
                                child: Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: RdText.sectionTitle,
                                ),
                              ),
                      ),
                      const SizedBox(width: 12),
                      RdIconButton(
                        key: const ValueKey('rd-image-viewer-close'),
                        icon: Icons.close,
                        tooltip: closeLabel,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ViewerLoading extends StatelessWidget {
  const _ViewerLoading();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(
          strokeWidth: 2.4,
          color: RdColors.accent,
          backgroundColor: RdColors.accentSoft,
        ),
      ),
    );
  }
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

class _ZoomableImage extends StatefulWidget {
  const _ZoomableImage({required this.image, required this.label});

  final ImageProvider image;
  final String? label;

  @override
  State<_ZoomableImage> createState() => _ZoomableImageState();
}

class _ZoomableImageState extends State<_ZoomableImage>
    with SingleTickerProviderStateMixin {
  final _transform = TransformationController();
  late final AnimationController _zoom = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  )..addListener(_applyZoom);
  Animation<Matrix4>? _zoomTween;
  Offset _doubleTapAt = Offset.zero;

  @override
  void dispose() {
    _zoom.dispose();
    _transform.dispose();
    super.dispose();
  }

  void _applyZoom() {
    final tween = _zoomTween;
    if (tween != null) {
      _transform.value = tween.value;
    }
  }

  /// 1x and 2.5x in turn; zooming in keeps the tapped point where it is.
  void _toggleZoom() {
    final zoomed = _transform.value.getMaxScaleOnAxis() > _minScale + 0.01;
    final at = _doubleTapAt;
    final target = zoomed
        ? Matrix4.identity()
        : (Matrix4.diagonal3Values(_doubleTapScale, _doubleTapScale, 1)
          ..setTranslationRaw(
            -at.dx * (_doubleTapScale - 1),
            -at.dy * (_doubleTapScale - 1),
            0,
          ));
    _zoomTween = Matrix4Tween(begin: _transform.value, end: target).animate(
      CurvedAnimation(parent: _zoom, curve: Curves.easeOut),
    );
    _zoom.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTapDown: (details) => _doubleTapAt = details.localPosition,
      onDoubleTap: _toggleZoom,
      child: InteractiveViewer(
        transformationController: _transform,
        minScale: _minScale,
        maxScale: _maxScale,
        child: SizedBox.expand(
          child: Image(
            image: widget.image,
            fit: BoxFit.contain,
            semanticLabel: widget.label,
            excludeFromSemantics: widget.label == null,
            errorBuilder: (context, error, stackTrace) =>
                const _ViewerMissing(),
          ),
        ),
      ),
    );
  }
}
