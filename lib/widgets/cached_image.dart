import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../data_sources/image_source.dart';
import '../services/image_cache_service.dart';
import 'resolved_image_provider.dart';

/// Displays a cached remote image for a [CachedImageKind]/id pair.
///
/// While the image is loading or unavailable it shows [placeholder], so callers
/// can keep their existing fallback visuals. Successfully resolved images are
/// clipped to the requested [shape].
///
/// The box is [size] squared, or [width] by [height] (each wins over [size]).
/// The large kinds ([CachedImageKind.portraitCard],
/// [CachedImageKind.mapPreview]) are decoded to fit that box at the screen's
/// pixel ratio, never at full size, so give them a box of the image's own
/// proportions (1:2 and 512:286).
class CachedImage extends ConsumerStatefulWidget {
  const CachedImage({
    required this.kind,
    required this.id,
    this.size,
    this.width,
    this.height,
    required this.placeholder,
    this.loading,
    this.shape = BoxShape.circle,
    this.borderRadius,
    this.fit = BoxFit.cover,
    super.key,
  }) : assert(size != null || (width != null && height != null));

  final CachedImageKind kind;
  final String id;

  /// Square shorthand for [width] and [height].
  final double? size;
  final double? width;
  final double? height;
  final Widget placeholder;

  /// Shown while the image is being resolved; defaults to [placeholder].
  final Widget? loading;
  final BoxShape shape;
  final BorderRadius? borderRadius;
  final BoxFit fit;

  @override
  ConsumerState<CachedImage> createState() => _CachedImageState();
}

/// Images already resolved this session, per [ImageCacheService]: a page
/// that is opened again shows them in its first frame instead of a frame of
/// placeholders while the (already settled) lookup completes. Missing images
/// are not kept, so they are asked for again like before.
final _readyImages = Expando<Map<String, ResolvedImage>>('readyImages');

/// Detail-page images of 130 KB and more: decoded at the size they are shown
/// and left out of [_readyImages], which would pin their bytes for the
/// session on the web.
bool _isLargeKind(CachedImageKind kind) =>
    kind == CachedImageKind.portraitCard || kind == CachedImageKind.mapPreview;

class _CachedImageState extends ConsumerState<CachedImage> {
  /// The resolved image when it was known before the first build.
  ResolvedImage? _ready;
  Future<ResolvedImage>? _future;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(CachedImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.kind != widget.kind || oldWidget.id != widget.id) {
      _resolve();
    }
  }

  void _resolve() {
    final service = ref.read(imageCacheServiceProvider);
    final request = ImageRequest(kind: widget.kind, id: widget.id);
    if (_isLargeKind(widget.kind)) {
      _ready = null;
      _future = service.resolve(request);
      return;
    }
    final ready = _readyImages[service] ??= {};
    _ready = ready[request.cacheKey];
    if (_ready != null) {
      _future = null;
      return;
    }
    _future = service.resolve(request).then((image) {
      if (image.isReady) {
        ready[request.cacheKey] = image;
      }
      return image;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ready = _ready;
    return SizedBox(
      width: _width,
      height: _height,
      child: ready != null
          ? _image(context, ready)
          : FutureBuilder<ResolvedImage>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done &&
                    widget.loading != null) {
                  return widget.loading!;
                }
                return _image(context, snapshot.data);
              },
            ),
    );
  }

  double get _width => widget.width ?? widget.size!;
  double get _height => widget.height ?? widget.size!;

  Widget _image(BuildContext context, ResolvedImage? resolved) {
    var provider = resolved == null ? null : resolvedImageProvider(resolved);
    if (provider == null) {
      return widget.placeholder;
    }
    if (_isLargeKind(widget.kind)) {
      final ratio = MediaQuery.devicePixelRatioOf(context);
      // A side the caller left unbounded gives no limit of its own.
      int? pixels(double side) =>
          side.isFinite && side > 0 ? (side * ratio).ceil() : null;
      final width = pixels(_width);
      final height = pixels(_height);
      if (width != null || height != null) {
        provider = ResizeImage(
          provider,
          width: width,
          height: height,
          policy: ResizeImagePolicy.fit,
        );
      }
    }

    final image = Image(
      image: provider,
      width: _width,
      height: _height,
      fit: widget.fit,
      errorBuilder: (context, error, stackTrace) => widget.placeholder,
    );

    if (widget.shape == BoxShape.rectangle &&
        widget.borderRadius == BorderRadius.zero) {
      return image;
    }
    if (widget.shape == BoxShape.circle) {
      return ClipOval(child: image);
    }

    return ClipRRect(
      borderRadius: widget.borderRadius ?? BorderRadius.circular(8),
      child: image,
    );
  }
}
