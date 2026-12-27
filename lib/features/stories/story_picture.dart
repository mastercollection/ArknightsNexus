import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/image_source.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/image_cache_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../../widgets/resolved_image_provider.dart';

/// The sizes the rows name, in MB: our own estimate, the medians of 307
/// illustrations and of 627 backgrounds upstream.
const _illustrationSize = 1.3;
const _backgroundSize = 0.5;

/// A picture of the script: a row until it is tapped, then the picture. One
/// that is not there leaves the row, with a word about it.
class StoryPictureView extends ConsumerStatefulWidget {
  const StoryPictureView({
    required this.ids,
    required this.opened,
    this.vertical = false,
    this.background = false,
    super.key,
  });

  /// The parts from left to right, or from top to bottom when [vertical].
  final List<String> ids;
  final bool vertical;
  final bool background;

  /// The pictures tapped so far on the page: one that was scrolled away
  /// comes back as it was.
  final Set<String> opened;

  @override
  ConsumerState<StoryPictureView> createState() => _StoryPictureViewState();
}

class _StoryPictureViewState extends ConsumerState<StoryPictureView> {
  Future<List<ResolvedImage>>? _images;

  String get _key => widget.ids.join('/');

  @override
  void initState() {
    super.initState();
    if (widget.opened.contains(_key)) {
      _images = _load();
    }
  }

  Future<List<ResolvedImage>> _load() {
    final service = ref.read(imageCacheServiceProvider);
    return Future.wait([
      for (final id in widget.ids)
        service.resolve(ImageRequest(kind: CachedImageKind.storyImage, id: id)),
    ]);
  }

  void _open() {
    widget.opened.add(_key);
    setState(() {
      _images = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    if (_images == null) {
      return _row(i18n, onTap: _open);
    }
    return FutureBuilder(
      future: _images,
      builder: (context, snapshot) {
        final images = snapshot.data;
        if (snapshot.connectionState != ConnectionState.done) {
          return _row(i18n, loading: true);
        }
        final parts = [
          for (final image in images ?? const <ResolvedImage>[])
            if (resolvedImageProvider(image) case final provider?) provider,
        ];
        return parts.isEmpty
            ? _row(i18n, onTap: _open, missing: true)
            : _picture(context, i18n, parts);
      },
    );
  }

  Widget _row(
    NexusI18n i18n, {
    VoidCallback? onTap,
    bool loading = false,
    bool missing = false,
  }) {
    final size = widget.ids.length *
        (widget.background ? _backgroundSize : _illustrationSize);
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: Material(
        color: RdColors.surface3,
        borderRadius: BorderRadius.circular(RdRadii.control),
        child: InkWell(
          key: ValueKey('story-picture-$_key'),
          borderRadius: BorderRadius.circular(RdRadii.control),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  if (loading)
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: RdColors.text3,
                      ),
                    )
                  else
                    Icon(
                      missing
                          ? Icons.image_not_supported_outlined
                          : (widget.background
                              ? Icons.landscape_outlined
                              : Icons.image_outlined),
                      size: 20,
                      color: RdColors.text3,
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          i18n.t(
                            widget.background
                                ? 'stories.picture.background'
                                : 'stories.picture.title',
                          ),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: RdColors.text2,
                          ),
                        ),
                        Text(
                          loading
                              ? i18n.t('kit.loading')
                              : missing
                                  ? i18n.t('stories.picture.missing')
                                  : i18n.t(
                                      'stories.picture.load',
                                      {'size': size.toStringAsFixed(1)},
                                    ),
                          style: RdText.small,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _picture(
    BuildContext context,
    NexusI18n i18n,
    List<ImageProvider> parts,
  ) {
    return Semantics(
      button: true,
      label: i18n.t('stories.picture.open'),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(RdRadii.control),
        child: GestureDetector(
          onTap: () => showRdImageGallery(
            context,
            images: [
              RdViewerImage(
                kind: CachedImageKind.storyImage,
                id: widget.ids.first,
                furtherParts: widget.ids.sublist(1),
                partsAxis: widget.vertical ? Axis.vertical : Axis.horizontal,
              ),
            ],
            closeLabel: i18n.t('kit.viewer.close'),
            previousLabel: i18n.t('kit.viewer.previous'),
            nextLabel: i18n.t('kit.viewer.next'),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width =
                  constraints.maxWidth / (widget.vertical ? 1 : parts.length);
              final pixels =
                  (width * MediaQuery.devicePixelRatioOf(context)).ceil();
              final images = [
                for (final part in parts)
                  Image(
                    image: ResizeImage(
                      part,
                      width: pixels,
                      policy: ResizeImagePolicy.fit,
                    ),
                    fit: BoxFit.fitWidth,
                    gaplessPlayback: true,
                    // It has no height before it is decoded.
                    frameBuilder: (_, child, frame, synchronous) =>
                        frame == null && !synchronous
                            ? _row(i18n, loading: true)
                            : child,
                    errorBuilder: (_, __, ___) =>
                        _row(i18n, onTap: _open, missing: true),
                  ),
              ];
              return widget.vertical
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: images,
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final image in images) Expanded(child: image),
                      ],
                    );
            },
          ),
        ),
      ),
    );
  }
}
