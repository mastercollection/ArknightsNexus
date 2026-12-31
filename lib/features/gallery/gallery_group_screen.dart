import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/gallery.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/region_async.dart';
import '../stories/stories_tool.dart';
import '../stories/story_source.dart';
import 'gallery_format.dart';
import 'gallery_pictures.dart';
import 'gallery_providers.dart';
import 'gallery_tool.dart';
import 'gallery_widgets.dart';

/// `/tools/gallery/:groupId`: the illustrations of one story.
class GalleryGroupScreen extends ConsumerStatefulWidget {
  const GalleryGroupScreen({
    required this.groupId,
    super.key,
  });

  static const routeName = 'gallery-group';

  final String groupId;

  @override
  ConsumerState<GalleryGroupScreen> createState() => _GalleryGroupScreenState();
}

class _GalleryGroupScreenState extends ConsumerState<GalleryGroupScreen> {
  GalleryPictures? _pictures;

  @override
  void dispose() {
    // Nobody waits for the rest of "load all" any more. Not at once: a
    // notifier must not speak while the tree is taken down.
    final pictures = _pictures;
    if (pictures != null && pictures.isLoadingAll(widget.groupId)) {
      scheduleMicrotask(pictures.stopLoading);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    _pictures = ref.watch(galleryPicturesProvider);
    final async = ref.watch(galleryDataProvider).orLoading;
    final group = async.valueOrNull?.group(widget.groupId);

    final Widget body;
    if (group != null) {
      final line = async.requireValue.lines
          .firstWhere((line) => line.groups.contains(group));
      body = CustomScrollView(
        key: const Key('gallery-group-list'),
        slivers: [
          SliverToBoxAdapter(child: _GroupHead(line: line, group: group)),
          const SliverToBoxAdapter(child: SizedBox(height: 12)),
          SliverList.separated(
            itemCount: group.illustrations.length,
            itemBuilder: (context, index) {
              final illustration = group.illustrations[index];
              return GalleryIllustrationCard(
                key: ValueKey(illustration.id),
                group: group,
                illustration: illustration,
              );
            },
            separatorBuilder: (_, __) => const SizedBox(height: 12),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      );
    } else {
      body = SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 24),
        child: async.hasValue
            ? RdStatePanel(
                kind: RdStateKind.empty,
                title: i18n.t('gallery.group.missing'),
                message: i18n.t('gallery.group.missing.message'),
                action: RdButton(
                  label: i18n.t('gallery.group.missing.action'),
                  variant: RdButtonVariant.tonal,
                  onPressed: () => context.go(galleryTool.path),
                ),
              )
            : async.hasError
                ? ToolFailureView(
                    i18n: i18n,
                    error: async.error!,
                    onRetry: () => ref.invalidate(galleryDataOfProvider),
                  )
                : RdToolLoading(i18n: i18n),
      );
    }
    return RdToolPage(
      title: group?.name ?? i18n.t(galleryTool.titleKey),
      subtitle: group == null ? null : galleryChapterLabel(i18n, group),
      backTooltip: i18n.t('kit.back'),
      backFallback: galleryTool.path,
      scrollable: false,
      child: body,
    );
  }
}

/// What the story has, its settings and actions.
class _GroupHead extends ConsumerWidget {
  const _GroupHead({required this.line, required this.group});

  final GalleryLine line;
  final GalleryGroup group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final setId = group.setId;
    final compact = context.rdLayout == RdLayout.compact;
    // The header has the chapter only on wide windows.
    final chapter = compact ? galleryChapterLabel(i18n, group) : null;
    return RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (group.unreleasedSource case final source?) ...[
            StorySourceNote(source: source, i18n: i18n, pictures: true),
            const SizedBox(height: 10),
          ],
          Text(
            [
              if (line.name.isNotEmpty) line.name,
              if (chapter != null) chapter,
              i18n.t('gallery.count', {'count': group.illustrations.length}),
              i18n.t('gallery.pictures', {'count': group.pictureCount}),
            ].join(' · '),
            style: const TextStyle(
              fontSize: 13,
              height: 1.5,
              color: RdColors.text2,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const GallerySpoilerChip(),
              if (setId != null && ref.watch(galleryStoryLinksProvider))
                RdButton(
                  key: const Key('gallery-read-story'),
                  label: i18n.t('gallery.readStory'),
                  icon: Icons.menu_book_outlined,
                  height: 40,
                  onPressed: () => context.push(storySetPath(setId)),
                ),
              ..._loadAll(i18n, ref.watch(galleryPicturesProvider)),
            ],
          ),
        ],
      ),
    );
  }

  /// "Load all pictures" with the number and the weight of those still to
  /// load, its progress, and how it ended.
  List<Widget> _loadAll(NexusI18n i18n, GalleryPictures pictures) {
    final progress = pictures.progressOf(group);
    final (:waiting, :loading, :ready, :missing) = progress;
    void start() => unawaited(pictures.loadAll(group));
    if (pictures.isLoadingAll(group.id)) {
      return [
        RdButton(
          key: const Key('gallery-load-all'),
          label: i18n.t('gallery.loadAll.progress', {
            'done': ready + missing,
            'total': group.pictureCount,
          }),
          height: 40,
          busy: true,
          onPressed: null,
        ),
        RdButton(
          key: const Key('gallery-load-stop'),
          label: i18n.t('gallery.loadAll.stop'),
          variant: RdButtonVariant.ghost,
          height: 40,
          onPressed: pictures.stopLoading,
        ),
      ];
    }
    return [
      if (waiting > 0)
        RdButton(
          key: const Key('gallery-load-all'),
          label: i18n.t('gallery.loadAll', {
            'count': waiting,
            'size': gallerySizeText(waiting),
          }),
          icon: Icons.download_outlined,
          height: 40,
          maxLines: 2,
          onPressed: start,
        )
      else if (missing > 0) ...[
        Text(
          i18n.t('gallery.loadAll.failed', {'count': missing}),
          style: RdText.muted,
        ),
        RdButton(
          key: const Key('gallery-load-all'),
          label: i18n.t('kit.retry'),
          variant: RdButtonVariant.ghost,
          height: 40,
          onPressed: start,
        ),
      ],
    ];
  }
}
