import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/image_source.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/image_cache_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../../widgets/resolved_image_provider.dart';

/// The game's picture of a stage's map, as wide as its parent; a tap shows
/// it in the image viewer. Takes no room for a map without a picture.
class StageMapPreview extends ConsumerStatefulWidget {
  const StageMapPreview({
    required this.i18n,
    required this.previewId,
    required this.code,
    this.margin = EdgeInsets.zero,
    super.key,
  });

  final NexusI18n i18n;

  /// `mapPreviewId` of the stage.
  final String previewId;
  final String code;

  /// Room around the picture; none is kept for a missing one.
  final EdgeInsets margin;

  @override
  ConsumerState<StageMapPreview> createState() => _StageMapPreviewState();
}

class _StageMapPreviewState extends ConsumerState<StageMapPreview> {
  /// The size every preview has.
  static const _aspectRatio = 512 / 286;

  late Future<ResolvedImage> _image;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(StageMapPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.previewId != widget.previewId) {
      _resolve();
    }
  }

  void _resolve() {
    _image = ref.read(imageCacheServiceProvider).resolve(
          ImageRequest(kind: CachedImageKind.mapPreview, id: widget.previewId),
        );
  }

  void _open() {
    showRdImageViewer(
      context,
      kind: CachedImageKind.mapPreview,
      id: widget.previewId,
      title: widget.i18n.t('stages.preview.title', {'code': widget.code}),
      closeLabel: widget.i18n.t('kit.viewer.close'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(RdRadii.control);
    return FutureBuilder<ResolvedImage>(
      future: _image,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return Padding(
            padding: widget.margin,
            child: const AspectRatio(
              aspectRatio: _aspectRatio,
              child: RdSkeleton(
                height: double.infinity,
                radius: RdRadii.control,
                color: RdColors.surface3,
              ),
            ),
          );
        }
        final resolved = snapshot.data;
        final provider =
            resolved == null ? null : resolvedImageProvider(resolved);
        if (provider == null) {
          return const SizedBox.shrink();
        }
        final label =
            widget.i18n.t('stages.preview.open', {'code': widget.code});
        return Padding(
          padding: widget.margin,
          child: Semantics(
            button: true,
            label: label,
            excludeSemantics: true,
            onTap: _open,
            child: AspectRatio(
              aspectRatio: _aspectRatio,
              child: Material(
                color: RdColors.surface3,
                borderRadius: radius,
                clipBehavior: Clip.antiAlias,
                child: Ink.image(
                  image: provider,
                  fit: BoxFit.cover,
                  onImageError: (_, __) {},
                  child: InkWell(
                    onTap: _open,
                    child: const Align(
                      alignment: Alignment.bottomRight,
                      child: Padding(
                        padding: EdgeInsets.all(6),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Color(0xB30F1217),
                            borderRadius:
                                BorderRadius.all(Radius.circular(RdRadii.chip)),
                          ),
                          child: Padding(
                            padding: EdgeInsets.all(4),
                            child: Icon(
                              Icons.zoom_in,
                              size: 18,
                              color: RdColors.text,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
