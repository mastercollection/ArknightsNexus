import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/packs/gallery.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/region_async.dart';
import 'gallery_filter.dart';
import 'gallery_providers.dart';
import 'gallery_settings.dart';
import 'gallery_tool.dart';
import 'gallery_widgets.dart';

/// `/tools/gallery`: the stories with illustrations under their storylines,
/// or what the text filter finds among stories and illustrations.
class GalleryScreen extends ConsumerWidget {
  const GalleryScreen({super.key});

  static const routeName = 'gallery';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    // Keeps what was loaded and uncovered while stories open and close over
    // this page.
    ref.listen(galleryPicturesProvider, (_, __) {});
    return RdToolPage(
      title: i18n.t(galleryTool.titleKey),
      subtitle: i18n.t(galleryTool.summaryKey),
      backTooltip: i18n.t('kit.back'),
      scrollable: false,
      headerBottom: const _Toolbar(),
      child: const _Body(),
    );
  }
}

/// Text filter, the number of illustrations or of results, and the spoiler
/// switch.
class _Toolbar extends ConsumerStatefulWidget {
  const _Toolbar();

  @override
  ConsumerState<_Toolbar> createState() => _ToolbarState();
}

class _ToolbarState extends ConsumerState<_Toolbar> {
  late final TextEditingController _search =
      TextEditingController(text: ref.read(galleryQueryProvider));

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    // The reset of an empty result and a change of region clear it too.
    ref.listen(galleryQueryProvider, (_, query) {
      if (_search.text != query) {
        _search.text = query;
      }
    });
    final data = ref.watch(galleryDataProvider).valueOrNull;
    final matches = ref.watch(galleryMatchesProvider);
    // What a region ahead has is no illustration of this one.
    final total = data?.lines
        .expand((line) => line.released)
        .fold(0, (sum, group) => sum + group.illustrations.length);
    final search = RdSearchField(
      controller: _search,
      hintText: i18n.t('gallery.search.hint'),
      onChanged: (query) =>
          ref.read(galleryQueryProvider.notifier).state = query,
    );
    final count = Text(
      matches != null
          ? i18n.t('gallery.search.count', {
              'count': matches.groups.length + matches.illustrations.length,
            })
          : total != null
              ? i18n.t('gallery.count', {'count': total})
              : '',
      key: const Key('gallery-count'),
      style: const TextStyle(fontSize: 13, color: RdColors.text2),
    );
    if (context.rdLayout != RdLayout.compact) {
      return Row(
        children: [
          Expanded(child: search),
          const SizedBox(width: 14),
          count,
          const SizedBox(width: 14),
          const GallerySpoilerChip(),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        search,
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(child: count),
            const SizedBox(width: 8),
            const Flexible(flex: 2, child: GallerySpoilerChip()),
          ],
        ),
      ],
    );
  }
}

class _Body extends ConsumerStatefulWidget {
  const _Body();

  @override
  ConsumerState<_Body> createState() => _BodyState();
}

class _BodyState extends ConsumerState<_Body> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final async = ref.watch(galleryDataProvider).orLoading;
    // Another result starts at the top.
    ref.listen(galleryQueryProvider, (_, __) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(0);
      }
    });
    if (!async.hasValue) {
      return _state(
        async.hasError
            ? ToolFailureView(
                i18n: i18n,
                error: async.error!,
                onRetry: () => ref.invalidate(galleryDataOfProvider),
              )
            : RdToolLoading(i18n: i18n),
      );
    }
    final lines = async.requireValue.lines;
    if (lines.isEmpty) {
      return _state(
        RdStatePanel(
          kind: RdStateKind.empty,
          title: i18n.t('gallery.noData'),
        ),
      );
    }
    final matches = ref.watch(galleryMatchesProvider);
    if (matches != null && matches.isEmpty) {
      final captionsSkipped = ref.watch(
        gallerySettingsProvider.select((settings) => settings.hideSpoilers),
      );
      return _state(
        RdStatePanel(
          kind: RdStateKind.empty,
          title: i18n.t('gallery.search.empty'),
          message:
              captionsSkipped ? i18n.t('gallery.search.empty.hidden') : null,
          action: RdButton(
            label: i18n.t('gallery.search.reset'),
            variant: RdButtonVariant.tonal,
            onPressed: () => ref.read(galleryQueryProvider.notifier).state = '',
          ),
        ),
      );
    }
    return CustomScrollView(
      key: const Key('gallery-list'),
      controller: _scroll,
      slivers: [
        if (matches == null)
          for (final (index, line) in lines.indexed)
            SliverToBoxAdapter(
              child: _GroupSection(
                title: line.name.isEmpty
                    ? i18n.t('gallery.line.other')
                    : line.name,
                groups: line.groups,
                count: line.released.length,
                first: index == 0,
              ),
            )
        else
          ..._results(i18n, matches),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }

  List<Widget> _results(NexusI18n i18n, GalleryMatches matches) => [
        if (matches.groups.isNotEmpty)
          SliverToBoxAdapter(
            child: _GroupSection(
              title: i18n.t('gallery.search.stories'),
              groups: matches.groups,
              count: matches.groups.length,
              first: true,
            ),
          ),
        if (matches.illustrations.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: _SectionTitle(
              title: i18n.t('gallery.search.illustrations'),
              count: matches.illustrations.length,
              first: matches.groups.isEmpty,
            ),
          ),
          SliverList.separated(
            itemCount: matches.illustrations.length,
            itemBuilder: (context, index) {
              final (:group, :illustration) = matches.illustrations[index];
              return GalleryIllustrationCard(
                key: ValueKey(illustration.id),
                group: group,
                illustration: illustration,
                showGroup: true,
              );
            },
            separatorBuilder: (_, __) => const SizedBox(height: 12),
          ),
        ],
      ];

  /// A state panel where the list would be, scrollable so it fits a short
  /// window.
  Widget _state(Widget panel) => SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 24),
        child: panel,
      );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({
    required this.title,
    required this.count,
    required this.first,
  });

  final String title;

  /// Not shown when it is 0.
  final int count;
  final bool first;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: first ? 0 : 24, bottom: 10),
      child: Row(
        children: [
          Flexible(child: RdHeading(title, fontSize: 16)),
          if (count > 0) ...[
            const SizedBox(width: 8),
            Text('$count', style: RdText.muted),
          ],
        ],
      ),
    );
  }
}

/// Stories as tiles under a heading.
class _GroupSection extends StatelessWidget {
  const _GroupSection({
    required this.title,
    required this.groups,
    required this.count,
    required this.first,
  });

  final String title;
  final List<GalleryGroup> groups;

  /// Those of [groups] that count: the ones the region has itself.
  final int count;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final compact = context.rdLayout == RdLayout.compact;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _SectionTitle(title: title, count: count, first: first),
        RdAutoGrid(
          minTileWidth: compact ? 150 : 220,
          gap: compact ? 8 : 12,
          equalHeight: true,
          children: [
            for (final group in groups)
              GalleryGroupTile(key: ValueKey(group.id), group: group),
          ],
        ),
      ],
    );
  }
}
