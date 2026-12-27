import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/medals.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/region_async.dart';
import 'medal_sheet.dart';
import 'medals_catalog.dart';
import 'medals_filter_panel.dart';
import 'medals_format.dart';
import 'medals_providers.dart';
import 'medals_settings.dart';
import 'medals_tool.dart';
import 'medals_widgets.dart';

/// `/tools/medals`: every medal of the region with its condition, page by
/// page and set by set. [openMedalId] (`?medal=`) opens that one over it.
class MedalsScreen extends ConsumerWidget {
  const MedalsScreen({this.openMedalId, super.key});

  static const routeName = 'medals';

  final String? openMedalId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final sidebar = context.rdLayout == RdLayout.expanded;
    return RdToolPage(
      title: i18n.t('medals.tool.title'),
      subtitle: i18n.t('medals.tool.summary'),
      backTooltip: i18n.t('kit.back'),
      scrollable: false,
      actions: [if (!sidebar) const MedalsFilterButton()],
      headerBottom: _Toolbar(showsTypes: !sidebar),
      child: sidebar
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(
                  width: RdFilterPanel.sideWidth + MedalsFilterColumn.gutter,
                  child: MedalsFilterColumn(),
                ),
                const SizedBox(width: 6),
                Expanded(child: _Codex(openMedalId: openMedalId)),
              ],
            )
          : _Codex(openMedalId: openMedalId),
    );
  }
}

/// Search, the number of results and, without the side column, the pages of
/// the book.
class _Toolbar extends ConsumerStatefulWidget {
  const _Toolbar({required this.showsTypes});

  final bool showsTypes;

  @override
  ConsumerState<_Toolbar> createState() => _ToolbarState();
}

class _ToolbarState extends ConsumerState<_Toolbar> {
  late final TextEditingController _search =
      TextEditingController(text: ref.read(medalsFilterProvider).query);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _setQuery(String query) =>
      ref.read(medalsFilterProvider.notifier).update(
            (filter) => filter.copyWith(query: query),
          );

  /// The medals of the region, or how many of them are found, then those it
  /// does not have yet: they are never part of its count.
  String _count(NexusI18n i18n, MedalsCatalog catalog, MedalsFilter filter) {
    var own = catalog.ownCount;
    var ahead = catalog.unreleasedCount;
    if (!filter.isEmpty) {
      final found = catalog.search(
        filter,
        now: medalsNow(ref.watch(medalsClockProvider)),
        isCovered: ref.watch(medalsSettingsProvider).isCovered,
      );
      own = found.where((medal) => !medal.isUnreleased).length;
      ahead = found.length - own;
    }
    return [
      filter.isEmpty
          ? i18n.t('medals.count', {'count': own})
          : i18n.t(
              'medals.countOf',
              {'count': own, 'total': catalog.ownCount},
            ),
      if (ahead > 0) i18n.t('medals.countAhead', {'count': ahead}),
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final filter = ref.watch(medalsFilterProvider);
    final catalog = ref.watch(medalsCatalogProvider).valueOrNull;
    // The reset of an empty result and a change of region clear it too.
    ref.listen(medalsFilterProvider.select((filter) => filter.query),
        (_, query) {
      if (_search.text != query) {
        _search.text = query;
      }
    });
    final search = RdSearchField(
      controller: _search,
      hintText: i18n.t('medals.search.hint'),
      onChanged: _setQuery,
      onCleared: () => _setQuery(''),
    );
    final count = Text(
      catalog == null ? '' : _count(i18n, catalog, filter),
      key: const Key('medals-count'),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 13, color: RdColors.text2),
    );
    final compact = context.rdLayout == RdLayout.compact;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (compact)
          search
        else
          Row(
            children: [
              Expanded(child: search),
              const SizedBox(width: 14),
              count,
            ],
          ),
        if (widget.showsTypes) ...[
          const SizedBox(height: 8),
          _TypeStrip(catalog: catalog),
        ],
        if (compact) ...[const SizedBox(height: 6), count],
      ],
    );
  }
}

/// The pages of the book, one at a time or all of them.
class _TypeStrip extends ConsumerWidget {
  const _TypeStrip({required this.catalog});

  final MedalsCatalog? catalog;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final types = ref.watch(
      medalsFilterProvider.select((filter) => filter.types),
    );
    void select(Set<String> types) => ref
        .read(medalsFilterProvider.notifier)
        .update((filter) => filter.copyWith(types: types));
    return RdScrollStrip(
      scrollKey: const Key('medals-types'),
      background:
          context.rdLayout == RdLayout.compact ? RdColors.header : RdColors.bg,
      child: Row(
        children: [
          RdChip(
            label: i18n.t('medals.type.all'),
            selected: types.isEmpty,
            onPressed: () => select(const {}),
          ),
          for (final type in catalog?.types ?? const [])
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: RdChip(
                key: ValueKey('medals-type-${type.id}'),
                label: type.name,
                selected: types.contains(type.id),
                onPressed: () => select({type.id}),
              ),
            ),
        ],
      ),
    );
  }
}

/// The medals in their sections, building only the tiles in view, or the
/// state that stands in for them.
class _Codex extends ConsumerStatefulWidget {
  const _Codex({required this.openMedalId});

  final String? openMedalId;

  @override
  ConsumerState<_Codex> createState() => _CodexState();
}

class _CodexState extends ConsumerState<_Codex> {
  final _scroll = ScrollController();

  /// The linked medal whose sheet was opened: once for each link.
  String? _openedId;

  @override
  void didUpdateWidget(_Codex oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.openMedalId != widget.openMedalId) {
      _openedId = null;
    }
  }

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

  void _openLinked(MedalsCatalog catalog) {
    final id = widget.openMedalId;
    final medal = catalog.medal(id);
    if (medal == null || _openedId == id) {
      return;
    }
    _openedId = id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        showMedalSheet(context, catalog: catalog, medal: medal);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final async = ref.watch(medalsCatalogProvider).orLoading;
    final filter = ref.watch(medalsFilterProvider);
    // Another result starts at the top; a medal uncovered in place does not.
    ref.listen(medalsFilterProvider, (_, __) => _toTop());
    if (!async.hasValue) {
      return _state(
        async.hasError
            ? ToolFailureView(
                i18n: i18n,
                error: async.error!,
                onRetry: () => ref.invalidate(medalsDataOfProvider),
              )
            : RdToolLoading(i18n: i18n),
      );
    }
    final catalog = async.requireValue;
    if (catalog.medals.isEmpty) {
      return _state(
        RdStatePanel(
          kind: RdStateKind.empty,
          title: i18n.t('medals.noData'),
        ),
      );
    }
    if (widget.openMedalId != null &&
        catalog.medal(widget.openMedalId) == null) {
      return _state(
        ToolMissingView(
          title: i18n.t('medals.missing.title'),
          message: i18n.t('medals.missing.message'),
          label: i18n.t('medals.missing.action'),
          path: medalsTool.path,
        ),
      );
    }
    _openLinked(catalog);
    final sections = catalog.sections(
      catalog.search(
        filter,
        now: medalsNow(ref.watch(medalsClockProvider)),
        isCovered: ref.watch(medalsSettingsProvider).isCovered,
      ),
    );
    if (sections.isEmpty) {
      return _state(
        RdStatePanel(
          kind: RdStateKind.empty,
          title: i18n.t('medals.empty'),
          message: i18n.t('medals.empty.hint'),
          action: RdButton(
            label: i18n.t('medals.empty.reset'),
            variant: RdButtonVariant.tonal,
            onPressed: () => ref.read(medalsFilterProvider.notifier).state =
                const MedalsFilter(),
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final gap = context.rdLayout == RdLayout.compact ? 8.0 : 12.0;
        final columns = rdAutoColumns(
          constraints.maxWidth,
          MedalTile.minWidth(context),
          gap: gap,
        );
        return CustomScrollView(
          key: const Key('medals-codex'),
          controller: _scroll,
          slivers: [
            for (final (index, section) in sections.indexed) ...[
              if (section.startsType)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.only(top: index == 0 ? 0 : 28),
                    child: _TypeHeader(i18n: i18n, section: section),
                  ),
                ),
              if (section.set != null || !section.startsType)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: section.startsType ? 0 : 18,
                    ),
                    child: _SetHeader(i18n: i18n, section: section),
                  ),
                ),
              _MedalsSliver(
                catalog: catalog,
                medals: section.medals,
                columns: columns,
                gap: gap,
                tileHeight: MedalTile.height(context),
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

/// The tiles of one section. A grid builds its first tile also far below the
/// window, and with it the picture is loaded: 80 sections are 8 MB of them.
/// So one that is not near the window is only as high as its grid.
class _MedalsSliver extends StatelessWidget {
  const _MedalsSliver({
    required this.catalog,
    required this.medals,
    required this.columns,
    required this.gap,
    required this.tileHeight,
  });

  final MedalsCatalog catalog;
  final List<Medal> medals;
  final int columns;
  final double gap;
  final double tileHeight;

  @override
  Widget build(BuildContext context) {
    final rows = (medals.length / columns).ceil();
    final extent = rows * tileHeight + (rows - 1) * gap;
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final near = constraints.remainingCacheExtent > 0 &&
            constraints.scrollOffset + constraints.cacheOrigin < extent;
        return near
            ? _grid()
            : SliverToBoxAdapter(child: SizedBox(height: extent));
      },
    );
  }

  Widget _grid() => SliverGrid.builder(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisSpacing: gap,
          crossAxisSpacing: gap,
          mainAxisExtent: tileHeight,
        ),
        itemCount: medals.length,
        itemBuilder: (context, index) {
          final medal = medals[index];
          return MedalTile(
            key: ValueKey(medal.id),
            medal: medal,
            onTap: () => showMedalSheet(
              context,
              catalog: catalog,
              medal: medal,
            ),
          );
        },
      );
}

class _TypeHeader extends StatelessWidget {
  const _TypeHeader({required this.i18n, required this.section});

  final NexusI18n i18n;
  final MedalsSection section;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          children: [
            Flexible(child: RdHeading(section.type.name)),
            const SizedBox(width: 8),
            Text(
              medalCountText(i18n, section.typeMedals),
              style: RdText.muted,
            ),
          ],
        ),
      );
}

/// The name of a set, leading to its page, or what the medals without one
/// stand under.
class _SetHeader extends StatelessWidget {
  const _SetHeader({required this.i18n, required this.section});

  final NexusI18n i18n;
  final MedalsSection section;

  static const _style = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: RdColors.text2,
  );

  @override
  Widget build(BuildContext context) {
    final set = section.set;
    final count = Text(
      medalCountText(
        i18n,
        section.medals,
        isAhead: set?.unreleasedSource != null,
      ),
      style: RdText.small,
    );
    if (set == null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          children: [
            Text(i18n.t('medals.section.noSet'), style: _style),
            const SizedBox(width: 8),
            count,
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Semantics(
          button: true,
          child: InkWell(
            key: ValueKey('medals-set-${set.id}'),
            borderRadius: BorderRadius.circular(RdRadii.chip),
            onTap: () => context.push(medalGroupPath(set.id)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(child: Text(set.name, style: _style)),
                  if (set.unreleasedSource case final source?) ...[
                    const SizedBox(width: 8),
                    MedalUnreleasedBadge(
                      source: source,
                      i18n: i18n,
                      noteKey: 'medals.unreleased.setNote',
                    ),
                  ],
                  const SizedBox(width: 8),
                  count,
                  const Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: RdColors.text3,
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
