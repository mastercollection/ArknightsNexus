import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data_sources/image_source.dart';
import '../../domain/packs/skins.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../../widgets/cached_image.dart';
import '../shared/region_async.dart';
import 'outfit_sheet.dart';
import 'outfit_widgets.dart';
import 'skins_filter.dart';
import 'skins_filter_panel.dart';
import 'skins_providers.dart';

/// `/tools/skins`: every outfit of the region, by series or by release.
class SkinsScreen extends ConsumerWidget {
  const SkinsScreen({super.key});

  static const routeName = 'skins';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final sidebar = context.rdLayout == RdLayout.expanded;
    return RdToolPage(
      title: i18n.t('skins.tool.title'),
      subtitle: i18n.t('skins.tool.summary'),
      backTooltip: i18n.t('kit.back'),
      scrollable: false,
      actions: [if (!sidebar) const SkinsFilterButton()],
      headerBottom: const _Toolbar(),
      child: sidebar
          ? const Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: RdFilterPanel.sideWidth + SkinsFilterColumn.gutter,
                  child: SkinsFilterColumn(),
                ),
                SizedBox(width: 6),
                Expanded(child: _Gallery()),
              ],
            )
          : const _Gallery(),
    );
  }
}

/// Search, the number of results and the order.
class _Toolbar extends ConsumerStatefulWidget {
  const _Toolbar();

  @override
  ConsumerState<_Toolbar> createState() => _ToolbarState();
}

class _ToolbarState extends ConsumerState<_Toolbar> {
  late final TextEditingController _search =
      TextEditingController(text: ref.read(skinsFilterProvider).query);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _setQuery(String query) => ref.read(skinsFilterProvider.notifier).update(
        (filter) => filter.copyWith(query: query),
      );

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final filter = ref.watch(skinsFilterProvider);
    final grouping = ref.watch(skinsGroupingProvider);
    final catalog = ref.watch(skinsCatalogProvider).valueOrNull;
    // The reset of an empty result and a change of region clear it too.
    ref.listen(skinsFilterProvider.select((filter) => filter.query),
        (_, query) {
      if (_search.text != query) {
        _search.text = query;
      }
    });
    final search = RdSearchField(
      controller: _search,
      hintText: i18n.t('skins.search.hint'),
      onChanged: _setQuery,
      onCleared: () => _setQuery(''),
    );
    final total = catalog?.outfits.length ?? 0;
    final filtered = filter.activeCount > 0 || filter.query.trim().isNotEmpty;
    final count = Text(
      catalog == null
          ? ''
          : filtered
              ? i18n.t('skins.countOf', {
                  'count': catalog.search(filter).length,
                  'total': total,
                })
              : i18n.t('skins.count', {'count': total}),
      key: const Key('skins-count'),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 13, color: RdColors.text2),
    );
    // The segments share out the width they are given.
    final order = SizedBox(
      width: 212,
      child: RdSegmented<SkinsGrouping>(
        semanticLabel: i18n.t('skins.order'),
        selected: grouping,
        onChanged: (value) =>
            ref.read(skinsGroupingProvider.notifier).state = value,
        segments: [
          for (final value in SkinsGrouping.values)
            RdSegment(value, i18n.t('skins.order.${value.name}')),
        ],
      ),
    );
    if (context.rdLayout != RdLayout.compact) {
      return Row(
        children: [
          Expanded(child: search),
          const SizedBox(width: 14),
          count,
          const SizedBox(width: 14),
          order,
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
          children: [
            Expanded(child: count),
            const SizedBox(width: 8),
            order,
          ],
        ),
      ],
    );
  }
}

/// The outfits in their sections, building only the cards in view, or the
/// state that stands in for them.
class _Gallery extends ConsumerStatefulWidget {
  const _Gallery();

  @override
  ConsumerState<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends ConsumerState<_Gallery> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _toTop() {
    if (_scroll.hasClients) {
      _scroll.jumpTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final async = ref.watch(skinsCatalogProvider).orLoading;
    final filter = ref.watch(skinsFilterProvider);
    final grouping = ref.watch(skinsGroupingProvider);
    // Another result starts at the top.
    ref
      ..listen(skinsFilterProvider, (_, __) => _toTop())
      ..listen(skinsGroupingProvider, (_, __) => _toTop());
    if (!async.hasValue) {
      return _state(
        async.hasError
            ? ToolFailureView(
                i18n: i18n,
                error: async.error!,
                onRetry: () => retrySkinsData(ref),
              )
            : RdToolLoading(i18n: i18n),
      );
    }
    final catalog = async.requireValue;
    if (catalog.outfits.isEmpty) {
      return _state(
        RdStatePanel(
          kind: RdStateKind.empty,
          title: i18n.t('skins.noData'),
        ),
      );
    }
    final sections = catalog.sections(filter, grouping);
    if (sections.isEmpty) {
      return _state(
        RdStatePanel(
          kind: RdStateKind.empty,
          title: i18n.t('skins.empty'),
          message: i18n.t('skins.empty.hint'),
          action: RdButton(
            label: i18n.t('skins.empty.reset'),
            variant: RdButtonVariant.tonal,
            onPressed: () => ref.read(skinsFilterProvider.notifier).state =
                const SkinsFilter(),
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = context.rdLayout == RdLayout.compact;
        final gap = compact ? 8.0 : 12.0;
        final columns = rdAutoColumns(
          constraints.maxWidth,
          // Large text needs wider cards to say anything.
          (compact ? 104 : 138) *
              (MediaQuery.textScalerOf(context).scale(10) / 10).clamp(1, 1.5),
          gap: gap,
        );
        final tile = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return CustomScrollView(
          key: const Key('skins-gallery'),
          controller: _scroll,
          slivers: [
            for (final (index, section) in sections.indexed) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.only(top: index == 0 ? 0 : 22),
                  child: _SectionHeader(i18n: i18n, section: section),
                ),
              ),
              SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisSpacing: gap,
                  crossAxisSpacing: gap,
                  mainAxisExtent: OutfitCard.heightFor(context, tile),
                ),
                itemCount: section.outfits.length,
                itemBuilder: (context, index) {
                  final outfit = section.outfits[index];
                  return OutfitCard(
                    key: ValueKey(outfit.id),
                    i18n: i18n,
                    outfit: outfit,
                    operatorName: catalog.operatorName(outfit.operatorId),
                    width: tile,
                    now: catalog.now,
                    onTap: () => showOutfitSheet(context, outfit),
                  );
                },
              ),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 24)),
          ],
        );
      },
    );
  }

  /// A state panel where the grid would be, scrollable so it fits a short
  /// window.
  Widget _state(Widget panel) => SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 24),
        child: panel,
      );
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.i18n, required this.section});

  final NexusI18n i18n;
  final SkinsSection section;

  @override
  Widget build(BuildContext context) {
    final SkinBrand? brand = section.brand;
    final title = brand?.name ??
        (section.isUnreleased
            ? i18n.t('skins.section.unreleased')
            : i18n.t('skins.section.year', {'year': section.year}));
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          if (brand != null) ...[
            CachedImage(
              kind: CachedImageKind.brandLogo,
              id: brand.id,
              size: 32,
              shape: BoxShape.rectangle,
              borderRadius: BorderRadius.zero,
              fit: BoxFit.contain,
              loading: const SizedBox.square(dimension: 32),
              placeholder: const Icon(
                Icons.checkroom_outlined,
                size: 20,
                color: RdColors.text3,
              ),
            ),
            const SizedBox(width: 10),
          ],
          Flexible(child: RdHeading(title, fontSize: 16)),
          const SizedBox(width: 8),
          Text('${section.outfits.length}', style: RdText.muted),
        ],
      ),
    );
  }
}
