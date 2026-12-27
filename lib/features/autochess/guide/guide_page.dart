import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/packs/autochess.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../shared/region_async.dart';
import '../autochess_providers.dart';
import 'guide_filter.dart';
import 'guide_widgets.dart';

/// Loads the season and shows [builder] with it; the entry the address names
/// ([linkedId]) opens over it once.
class GuideSeason extends ConsumerStatefulWidget {
  const GuideSeason({
    required this.seasonId,
    required this.builder,
    this.linkedId,
    this.open,
    super.key,
  });

  final String seasonId;

  /// `isLinkUnknown`: the season has no entry with the id of the address.
  final Widget Function(AutochessSeason season, {required bool isLinkUnknown})
      builder;
  final String? linkedId;

  /// What opens the entry with an id; null when the season has none.
  final VoidCallback? Function(
    BuildContext context,
    AutochessSeason season,
    String id,
  )? open;

  @override
  ConsumerState<GuideSeason> createState() => _GuideSeasonState();
}

class _GuideSeasonState extends ConsumerState<GuideSeason> {
  /// The link that has been opened: it does not open again when the data
  /// loads anew.
  String? _opened;

  VoidCallback? _actionOf(AutochessSeason season, String id) =>
      widget.open?.call(context, season, id);

  bool _isUnknown(AutochessSeason season) {
    final id = widget.linkedId;
    return id != null && _actionOf(season, id) == null;
  }

  void _openLinked(AutochessSeason season) {
    final id = widget.linkedId;
    if (id == null || id == _opened) {
      return;
    }
    final action = _actionOf(season, id);
    if (action == null) {
      return;
    }
    _opened = id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        action();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    Widget top(Widget child) =>
        Align(alignment: Alignment.topCenter, child: child);
    return ref.watch(autochessSeasonProvider(widget.seasonId)).orLoading.when(
          skipLoadingOnReload: true,
          loading: () => top(RdToolLoading(i18n: i18n)),
          error: (error, _) => top(
            ToolFailureView(
              i18n: i18n,
              error: error,
              onRetry: () => ref.invalidate(autochessSeasonOfProvider),
            ),
          ),
          data: (season) {
            if (season == null) {
              return top(
                RdStatePanel(
                  kind: RdStateKind.empty,
                  title: i18n.t('kit.pack.notPublished'),
                ),
              );
            }
            _openLinked(season);
            return widget.builder(season, isLinkUnknown: _isUnknown(season));
          },
        );
  }
}

/// The filters of the lists while they are open, by season and page.
final guideFilterProvider =
    StateProvider.autoDispose.family<GuideFilter, String>(
  (ref, listId) => const GuideFilter(),
);

/// A list of a season with a search and facets: tiles of one height, built
/// as they come into view.
class GuideList<T> extends ConsumerStatefulWidget {
  const GuideList({
    required this.listId,
    required this.entries,
    required this.facets,
    required this.textOf,
    required this.searchHint,
    required this.tileHeight,
    required this.tileBuilder,
    required this.isLinkUnknown,
    this.maxTileWidth = 420,
    this.header,
    super.key,
  });

  /// `act2autochess/bonds`.
  final String listId;
  final List<T> entries;

  /// A facet with fewer than two options is left out.
  final List<GuideFacet<T>> facets;

  /// What the search looks in; markup is taken out.
  final String Function(T entry) textOf;
  final String searchHint;
  final double Function(BuildContext context) tileHeight;
  final Widget Function(BuildContext context, T entry) tileBuilder;
  final bool isLinkUnknown;
  final double maxTileWidth;

  /// Above the entries, whatever is looked for.
  final Widget? header;

  @override
  ConsumerState<GuideList<T>> createState() => _GuideListState<T>();
}

class _GuideListState<T> extends ConsumerState<GuideList<T>> {
  late final _search = TextEditingController(
    text: ref.read(guideFilterProvider(widget.listId)).query,
  );

  List<GuideFacet<T>> get _facets => [
        for (final facet in widget.facets)
          if (facet.options.length > 1) facet,
      ];

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Widget _panel() => _GuideFilterPanel<T>(
        listId: widget.listId,
        entries: widget.entries,
        facets: _facets,
        textOf: widget.textOf,
      );

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final filter = ref.watch(guideFilterProvider(widget.listId));
    final view = applyGuideFilter(
      widget.entries,
      _facets,
      filter,
      textOf: widget.textOf,
    );
    // The same list opened again over this one can change what is looked for.
    if (_search.text != filter.query) {
      _search.value = TextEditingValue(text: filter.query);
    }
    final hasFacets = _facets.isNotEmpty;
    final isSideBySide = hasFacets && context.rdLayout == RdLayout.expanded;

    final search = Row(
      children: [
        Expanded(
          child: RdSearchField(
            controller: _search,
            hintText: widget.searchHint,
            onChanged: (query) {
              final notifier =
                  ref.read(guideFilterProvider(widget.listId).notifier);
              notifier.state = notifier.state.withQuery(query);
            },
          ),
        ),
        if (hasFacets && !isSideBySide) ...[
          const SizedBox(width: 8),
          RdIconButton(
            icon: Icons.tune,
            tooltip: filter.activeCount == 0
                ? i18n.t('kit.filter.title')
                : i18n.t('kit.filter.active', {'count': filter.activeCount}),
            active: filter.activeCount > 0,
            onPressed: () => showRdFilterSheet(
              context,
              title: i18n.t('kit.filter.title'),
              builder: (_) => _panel(),
            ),
          ),
        ],
      ],
    );
    final list = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        search,
        const SizedBox(height: 8),
        Text(
          i18n.t('autochess.list.count', {
            'shown': view.entries.length,
            'total': widget.entries.length,
          }),
          style: RdText.small,
        ),
        const SizedBox(height: 8),
        Expanded(
          child: CustomScrollView(
            key: PageStorageKey(widget.listId),
            slivers: [
              if (widget.isLinkUnknown)
                SliverPadding(
                  padding: const EdgeInsets.only(bottom: 12),
                  sliver: SliverToBoxAdapter(
                    child: RdNotice(
                      text: i18n.t('autochess.list.unknownLink'),
                      tone: RdNoticeTone.warn,
                    ),
                  ),
                ),
              if (widget.header case final header?)
                SliverPadding(
                  padding: const EdgeInsets.only(bottom: 10),
                  sliver: SliverToBoxAdapter(child: header),
                ),
              if (view.entries.isEmpty)
                SliverToBoxAdapter(
                  child: RdStatePanel(
                    kind: RdStateKind.empty,
                    title: i18n.t('autochess.list.empty'),
                  ),
                )
              else
                SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: widget.maxTileWidth,
                    mainAxisExtent: widget.tileHeight(context),
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                  itemCount: view.entries.length,
                  itemBuilder: (context, index) =>
                      widget.tileBuilder(context, view.entries[index]),
                ),
              SliverToBoxAdapter(
                child: SizedBox(height: guideListEnd(context)),
              ),
            ],
          ),
        ),
      ],
    );
    if (!isSideBySide) {
      return list;
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: list),
        const SizedBox(width: 18),
        SizedBox(
          width: RdFilterPanel.sideWidth,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: RdCard(
              padding: const EdgeInsets.all(16),
              child: _panel(),
            ),
          ),
        ),
      ],
    );
  }
}

class _GuideFilterPanel<T> extends ConsumerWidget {
  const _GuideFilterPanel({
    required this.listId,
    required this.entries,
    required this.facets,
    required this.textOf,
    super.key,
  });

  final String listId;
  final List<T> entries;
  final List<GuideFacet<T>> facets;
  final String Function(T entry) textOf;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final provider = guideFilterProvider(listId);
    final filter = ref.watch(provider);
    final notifier = ref.read(provider.notifier);
    final view = applyGuideFilter(entries, facets, filter, textOf: textOf);
    return RdFilterPanel(
      resetLabel: i18n.t('kit.filter.reset'),
      activeCount: filter.activeCount,
      onReset: () => notifier.state = GuideFilter(query: filter.query),
      children: [
        for (final facet in facets)
          RdFacetChips<String>(
            facet: RdFacet(
              label: facet.label,
              selected: filter.of(facet.id),
              onChanged: (values) =>
                  notifier.state = filter.withChosen(facet.id, values),
              options: [
                for (final (value, label) in facet.options)
                  RdFacetOption(
                    value: value,
                    label: label,
                    count: view.counts[facet.id]?[value],
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The tiers [tiers] has, rising, as options of a facet.
List<(String, String)> guideTierOptions(NexusI18n i18n, Iterable<int> tiers) =>
    [
      for (final tier in tiers.toSet().toList()..sort())
        ('$tier', i18n.t('autochess.tier', {'tier': tier})),
    ];
