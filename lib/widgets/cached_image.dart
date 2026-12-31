import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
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
/// [CachedImageKind.mapPreview], [CachedImageKind.fullArt],
/// [CachedImageKind.storyImage]) are decoded just large enough to cover that
/// box at the screen's pixel ratio, never at full size.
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

/// Images of 130 KB and more: decoded at the size they are shown
/// and left out of [_readyImages], which would pin their bytes for the
/// session on the web.
bool _isLargeKind(CachedImageKind kind) => switch (kind) {
      CachedImageKind.portraitCard ||
      CachedImageKind.mapPreview ||
      CachedImageKind.fullArt ||
      CachedImageKind.storyImage =>
        true,
      _ => false,
    };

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
    // `BoxFit.none` shows the image's own pixels, so those are decoded.
    if (_isLargeKind(widget.kind) && widget.fit != BoxFit.none) {
      final ratio = MediaQuery.devicePixelRatioOf(context);
      // A side the caller left unbounded gives no limit of its own.
      int? pixels(double side) =>
          side.isFinite && side > 0 ? (side * ratio).ceil() : null;
      final width = pixels(_width);
      final height = pixels(_height);
      if (width != null || height != null) {
        provider = _CoverSizedImage(provider, width: width, height: height);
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

/// [image] decoded just large enough to cover a box of [width] by [height]
/// pixels, and never above its own size.
///
/// [ResizeImage] has no such policy: its `fit` decodes to the inside of the
/// box, which a `BoxFit.cover` image of other proportions than the box
/// would then be stretched from.
@immutable
class _CoverSizedImage extends ImageProvider<_CoverSizedImageKey> {
  const _CoverSizedImage(this.image, {this.width, this.height})
      : assert(width != null || height != null);

  final ImageProvider image;

  /// Sides of the box in physical pixels; a null side sets no limit.
  final int? width;
  final int? height;

  @override
  Future<_CoverSizedImageKey> obtainKey(ImageConfiguration configuration) {
    // A file or memory image answers synchronously, and so does this: the
    // image cache can then hand a decoded image to the first frame.
    Completer<_CoverSizedImageKey>? completer;
    SynchronousFuture<_CoverSizedImageKey>? result;
    image.obtainKey(configuration).then((Object key) {
      final sized = _CoverSizedImageKey(key, width, height);
      if (completer == null) {
        result = SynchronousFuture<_CoverSizedImageKey>(sized);
      } else {
        completer.complete(sized);
      }
    });
    if (result != null) {
      return result!;
    }
    completer = Completer<_CoverSizedImageKey>();
    return completer.future;
  }

  @override
  ImageStreamCompleter loadImage(
    _CoverSizedImageKey key,
    ImageDecoderCallback decode,
  ) {
    final completer = image.loadImage(
      key.imageKey,
      (buffer, {getTargetSize}) => decode(
        buffer,
        getTargetSize: (intrinsicWidth, intrinsicHeight) {
          final scale = math.max(
            width == null ? 0.0 : width! / intrinsicWidth,
            height == null ? 0.0 : height! / intrinsicHeight,
          );
          if (scale >= 1) {
            return const ui.TargetImageSize();
          }
          return ui.TargetImageSize(
            width: math.max(1, (intrinsicWidth * scale).ceil()),
            height: math.max(1, (intrinsicHeight * scale).ceil()),
          );
        },
      ),
    );
    // As ResizeImage does: a failed load must not stay in the image cache
    // under this key.
    completer.addEphemeralErrorListener((exception, stackTrace) {
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(key));
    });
    return completer;
  }
}

@immutable
class _CoverSizedImageKey {
  const _CoverSizedImageKey(this.imageKey, this.width, this.height);

  final Object imageKey;
  final int? width;
  final int? height;

  @override
  bool operator ==(Object other) =>
      other is _CoverSizedImageKey &&
      other.imageKey == imageKey &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(imageKey, width, height);
}
