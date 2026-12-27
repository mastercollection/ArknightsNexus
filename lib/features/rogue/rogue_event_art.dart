import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/image_source.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../../widgets/cached_image.dart';

/// What a picture of an encounter weighs, for the button that loads one. Our
/// own round number: the ones looked at are between 0.9 and 1.9 MB, and the
/// size of one is only known once it is asked for.
const rogueEventArtMegabytes = 1.3;

/// The picture behind an encounter: a button with its approximate size, and
/// after a tap the picture itself. Some themes have pictures the asset host
/// lacks; then the row goes.
class RogueEventArt extends ConsumerStatefulWidget {
  const RogueEventArt({
    required this.imageId,
    required this.title,
    required this.i18n,
    super.key,
  });

  final String imageId;
  final String title;
  final NexusI18n i18n;

  @override
  ConsumerState<RogueEventArt> createState() => _RogueEventArtState();
}

enum _ArtState { asked, loading, shown, missing }

class _RogueEventArtState extends ConsumerState<RogueEventArt> {
  var _state = _ArtState.asked;

  Future<void> _load() async {
    setState(() => _state = _ArtState.loading);
    var ready = false;
    try {
      final image = await ref.read(imageCacheServiceProvider).resolve(
            ImageRequest(kind: CachedImageKind.storyImage, id: widget.imageId),
          );
      ready = image.isReady;
    } catch (_) {
      // As good as missing: there is nothing to show.
    }
    if (mounted) {
      setState(() => _state = ready ? _ArtState.shown : _ArtState.missing);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final child = switch (_state) {
      _ArtState.missing => null,
      _ArtState.shown => _picture(context),
      _ => Align(
          alignment: Alignment.centerLeft,
          child: RdButton(
            key: const ValueKey('rogue-event-art'),
            label: i18n.t('rogue.event.art', {'size': rogueEventArtMegabytes}),
            icon: Icons.image_outlined,
            busy: _state == _ArtState.loading,
            onPressed: _load,
          ),
        ),
    };
    return child == null
        ? const SizedBox.shrink()
        : Padding(padding: const EdgeInsets.only(bottom: 14), child: child);
  }

  Widget _picture(BuildContext context) {
    final i18n = widget.i18n;
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Semantics(
          button: true,
          image: true,
          label: widget.title,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(RdRadii.tile),
            child: Material(
              color: RdColors.surface3,
              child: InkWell(
                key: const ValueKey('rogue-event-picture'),
                onTap: () => showRdImageViewer(
                  context,
                  kind: CachedImageKind.storyImage,
                  id: widget.imageId,
                  title: widget.title,
                  closeLabel: i18n.t('kit.viewer.close'),
                ),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: LayoutBuilder(
                    builder: (context, constraints) => CachedImage(
                      kind: CachedImageKind.storyImage,
                      id: widget.imageId,
                      width: constraints.maxWidth,
                      height: constraints.maxHeight,
                      shape: BoxShape.rectangle,
                      placeholder: const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
