import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data_sources/image_source.dart';
import '../../domain/packs/gallery.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../../widgets/cached_image.dart';
import '../stories/stories_tool.dart';
import '../stories/story_source.dart';
import 'gallery_format.dart';
import 'gallery_pictures.dart';
import 'gallery_providers.dart';
import 'gallery_settings.dart';
import 'gallery_tool.dart';

/// Switches the covers over captions and pictures on and off.
class GallerySpoilerChip extends ConsumerWidget {
  const GallerySpoilerChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final settings = ref.watch(gallerySettingsProvider);
    final hide = settings.hideSpoilers;
    return RdChip(
      key: const Key('gallery-spoilers'),
      label: i18n.t('gallery.spoilers.hide'),
      height: 40,
      selected: hide,
      leading: Icon(
        hide ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        size: 16,
        color: hide ? RdColors.accentText : RdColors.text2,
      ),
      onPressed: settings.isLoaded
          ? () {
              // Hiding covers also what was uncovered one by one.
              if (!hide) {
                ref.read(galleryPicturesProvider).coverAll();
              }
              settings.hideSpoilers = !hide;
            }
          : null,
    );
  }
}

/// A story of the gallery: opens its illustrations.
class GalleryGroupTile extends ConsumerWidget {
  const GalleryGroupTile({required this.group, super.key});

  final GalleryGroup group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final chapter = galleryChapterLabel(i18n, group);
    final radius = BorderRadius.circular(RdRadii.tile);
    return Semantics(
      button: true,
      child: Material(
        color: RdColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: const BorderSide(color: RdColors.line2),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: () => context.push(galleryGroupPath(group.id)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (chapter != null) ...[
                  Text(chapter, style: RdText.small),
                  const SizedBox(height: 2),
                ],
                if (group.unreleasedSource case final source?) ...[
                  StorySourceBadge(source: source, i18n: i18n, small: true),
                  const SizedBox(height: 4),
                ],
                Text(group.name, style: RdText.sectionTitle),
                const SizedBox(height: 4),
                Text(
                  i18n.t('gallery.count', {
                    'count': group.illustrations.length,
                  }),
                  style: RdText.small,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// From this width a card puts the picture beside the text.
const _sideBySide = 600.0;
const _frameWidth = 304.0;
const _frameHeight = _frameWidth * 9 / 16;

/// An illustration with its title, episode and caption. The picture is
/// downloaded after a tap only, and caption and picture are covered while
/// the user hides spoilers.
class GalleryIllustrationCard extends ConsumerWidget {
  const GalleryIllustrationCard({
    required this.group,
    required this.illustration,
    this.showGroup = false,
    super.key,
  });

  final GalleryGroup group;
  final GalleryIllustration illustration;

  /// Names the story and links to it: for a list of several stories.
  final bool showGroup;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final pictures = ref.watch(galleryPicturesProvider);
    final covered = !pictures.isRevealed(illustration) &&
        ref.watch(
          gallerySettingsProvider.select((settings) => settings.hideSpoilers),
        );
    final episode = illustration.episode;

    final head = [
      if (showGroup)
        _LinkLine(
          key: ValueKey('gallery-story-${illustration.id}'),
          icon: Icons.photo_library_outlined,
          label: [
            if (galleryChapterLabel(i18n, group) case final chapter?) chapter,
            group.name,
          ].join(' · '),
          onTap: () => context.push(galleryGroupPath(group.id)),
        ),
      if (showGroup)
        if (group.unreleasedSource case final source?)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: StorySourceBadge(source: source, i18n: i18n, small: true),
          ),
      Semantics(
        header: true,
        child: Text(
          illustration.title,
          style: RdText.sectionTitle.copyWith(fontSize: 16),
        ),
      ),
      if (episode != null) _EpisodeLine(setId: group.setId, episode: episode),
    ];
    final caption = Text(
      illustration.caption,
      style: const TextStyle(fontSize: 14, height: 1.6, color: RdColors.text2),
    );
    return RdCard.tile(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= _sideBySide;
          final cover = _Cover(
            i18n: i18n,
            wide: wide,
            onTap: () => pictures.reveal(illustration),
          );
          final text = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              ...head,
              const SizedBox(height: 6),
              if (!covered) caption else if (!wide) cover,
            ],
          );
          final picture = _PictureArea(
            title: illustration.title,
            illustration: illustration,
            wide: wide,
          );
          if (wide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: _frameWidth,
                  child: covered ? cover : picture,
                ),
                const SizedBox(width: 18),
                Expanded(child: text),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              text,
              if (!covered) ...[const SizedBox(height: 12), picture],
            ],
          );
        },
      ),
    );
  }
}

/// What hides a caption and its picture until it is tapped.
class _Cover extends StatelessWidget {
  const _Cover({required this.i18n, required this.onTap, required this.wide});

  final NexusI18n i18n;
  final bool wide;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Plate(
        icon: Icons.visibility_off_outlined,
        label: i18n.t('gallery.spoilers.cover'),
        hint: i18n.t('gallery.spoilers.reveal'),
        onTap: onTap,
        minHeight: wide ? _frameHeight : 52,
      );
}

/// A box in a picture's place that says what a tap does.
class _Plate extends StatelessWidget {
  const _Plate({
    required this.icon,
    required this.label,
    required this.hint,
    required this.onTap,
    this.minHeight = 52,
  });

  final IconData icon;
  final String label;
  final String hint;
  final VoidCallback onTap;

  /// Not a fixed height: large text needs more.
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(RdRadii.inner);
    return Semantics(
      button: true,
      child: Material(
        color: RdColors.surface3,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 18, color: RdColors.text3),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: RdColors.text,
                          ),
                        ),
                        Text(hint, style: RdText.small),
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
}

/// The picture of an illustration, or what stands for it: a button before
/// the first tap, a spinner while it loads, one line when there is none.
class _PictureArea extends ConsumerWidget {
  const _PictureArea({
    required this.title,
    required this.illustration,
    required this.wide,
  });

  final String title;
  final GalleryIllustration illustration;
  final bool wide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final pictures = ref.watch(galleryPicturesProvider);
    final lead = pictures.leadOf(illustration);
    final count = illustration.pages.length;
    void show() => unawaited(pictures.show(illustration));

    if (lead == null) {
      // No frame around nothing.
      return _Plate(
        icon: Icons.image_not_supported_outlined,
        label: i18n.t('gallery.picture.missing'),
        hint: i18n.t('kit.retry'),
        onTap: show,
      );
    }
    final GalleryPage(:parts) = lead;
    final size = gallerySizeText(parts.length);
    switch (pictures.pageStateOf(lead)) {
      case null:
        return _Plate(
          icon: Icons.image_outlined,
          label: count == 1
              ? i18n.t('gallery.picture.show')
              : i18n.t('gallery.picture.showFirst', {'count': count}),
          hint: lead.isJoined
              ? i18n.t(
                  count == 1
                      ? 'gallery.picture.sizeJoined'
                      : 'gallery.picture.sizeJoinedFirst',
                  {'count': parts.length, 'size': size},
                )
              : count == 1
                  ? i18n.t('gallery.picture.size', {'size': size})
                  : i18n.t('gallery.picture.sizeEach', {'size': size}),
          onTap: show,
          minHeight: wide ? _frameHeight : 52,
        );
      case GalleryPictureState.loading:
        return _Frame(
          builder: (_, __, ___) => Semantics(
            label: i18n.t('kit.loading'),
            child: const _Spinner(),
          ),
        );
      case GalleryPictureState.ready:
        return _Frame(
          semanticLabel: i18n.t('gallery.picture.open', {'title': title}),
          onTap: () => _open(context, i18n, pictures),
          badge: count == 1
              ? null
              : i18n.t('gallery.picture.count', {'count': count}),
          builder: (_, width, height) => lead.isJoined
              ? RdJoinedImage(
                  key: ValueKey('gallery-picture-${parts.join('+')}'),
                  kind: CachedImageKind.storyImage,
                  ids: parts,
                  axis: _axisOf(lead),
                  loading: const _Spinner(),
                  onLost: pictures.markLost,
                )
              : CachedImage(
                  key: ValueKey('gallery-picture-${parts.single}'),
                  kind: CachedImageKind.storyImage,
                  id: parts.single,
                  width: width,
                  height: height,
                  fit: BoxFit.contain,
                  shape: BoxShape.rectangle,
                  borderRadius: BorderRadius.zero,
                  loading: const _Spinner(),
                  placeholder: _Lost(
                    onLost: () => pictures.markLost(parts.single),
                  ),
                ),
        );
      // [leadOf] passes over them.
      case GalleryPictureState.missing:
        return const SizedBox.shrink();
    }
  }

  void _open(
    BuildContext context,
    NexusI18n i18n,
    GalleryPictures pictures,
  ) {
    unawaited(
      showRdImageGallery(
        context,
        images: [
          for (final page in pictures.pagesOf(illustration))
            RdViewerImage(
              kind: CachedImageKind.storyImage,
              id: page.parts.first,
              furtherParts: page.parts.sublist(1),
              partsAxis: _axisOf(page),
              title: title,
            ),
        ],
        closeLabel: i18n.t('kit.viewer.close'),
        previousLabel: i18n.t('kit.viewer.previous'),
        nextLabel: i18n.t('kit.viewer.next'),
      ),
    );
  }
}

Axis _axisOf(GalleryPage page) =>
    page.vertical ? Axis.vertical : Axis.horizontal;

/// Stands where a picture that was ready cannot be shown, and reports it once
/// the frame is done: the row then has a line with a retry in its place.
class _Lost extends StatefulWidget {
  const _Lost({required this.onLost});

  final VoidCallback onLost;

  @override
  State<_Lost> createState() => _LostState();
}

class _LostState extends State<_Lost> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.onLost());
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) => const Center(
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

/// The box of a picture: 16 by 9, which nearly all of them have; the others
/// stand whole in the middle of it.
class _Frame extends StatelessWidget {
  const _Frame({
    required this.builder,
    this.semanticLabel,
    this.onTap,
    this.badge,
  });

  final Widget Function(BuildContext context, double width, double height)
      builder;
  final String? semanticLabel;
  final VoidCallback? onTap;

  /// In the corner of the picture.
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(RdRadii.inner);
    final badge = this.badge;
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: LayoutBuilder(
        builder: (context, constraints) => ClipRRect(
          borderRadius: radius,
          child: Material(
            color: RdColors.surface3,
            child: Stack(
              fit: StackFit.expand,
              children: [
                builder(context, constraints.maxWidth, constraints.maxHeight),
                if (badge != null)
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: RdPill(
                      label: badge,
                      color: RdColors.bg.withValues(alpha: 0.78),
                      textColor: RdColors.text,
                    ),
                  ),
                if (onTap != null)
                  Semantics(
                    container: true,
                    button: true,
                    label: semanticLabel,
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(onTap: onTap),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The episode an illustration belongs to; a link into the reader where
/// there is one.
class _EpisodeLine extends ConsumerWidget {
  const _EpisodeLine({required this.setId, required this.episode});

  final String? setId;
  final GalleryEpisode episode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final label = galleryEpisodeLabel(episode);
    final setId = this.setId;
    if (setId == null || !ref.watch(galleryStoryLinksProvider)) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text(label, style: RdText.muted),
      );
    }
    return _LinkLine(
      key: ValueKey('gallery-episode-${episode.id}'),
      icon: Icons.menu_book_outlined,
      label: label,
      onTap: () => context.push(storyEpisodePath(setId, episode.id)),
    );
  }
}

/// A line of text that opens another page.
class _LinkLine extends StatelessWidget {
  const _LinkLine({
    required this.icon,
    required this.label,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      link: true,
      child: RdTapTarget(
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(RdRadii.chip),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 36),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 15, color: RdColors.accentHover),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 13,
                        color: RdColors.accentHover,
                      ),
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
}
