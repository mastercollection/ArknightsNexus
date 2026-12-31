import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../domain/item.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/nexus_ui.dart' show NexusMessageType, showNexusMessage;
import '../../ui/redesign/rd_widgets.dart';
import '../enemies/ahead_widgets.dart';
import '../plan/plan_shortage.dart';
import '../shared/app_prefs.dart';
import '../shared/region_snapshot_providers.dart';
import 'item_codex.dart';
import 'item_count_import_form.dart';
import 'item_format.dart';
import 'item_tile.dart';
import 'items_filter_panel.dart';
import 'items_providers.dart';
import 'owned_count_editor.dart';

/// Port of `src/pages/items.vue`, laid out after the redesign boards
/// (`PcItems` / `MItems`): a header bar with search and JSON import, and
/// compact tiles grouped into sections (by category, or by tier when one
/// category is chosen). The filters stand in a side column on wide windows;
/// elsewhere the categories are a row of chips and the rest a sheet.
///
/// The list opens on the depot, the items with an owned count, and switches
/// to every item of the game's item table. Tiles are revealed incrementally
/// because the list is long.
class ItemsScreen extends ConsumerStatefulWidget {
  const ItemsScreen({super.key});

  static const routeName = 'items';

  /// `useInfiniteSlice(filteredItems, { initialCount: 48, batchSize: 30 })`.
  static const initialCount = 48;
  static const batchSize = 30;

  @override
  ConsumerState<ItemsScreen> createState() => _ItemsScreenState();
}

/// One titled block of tiles. [title] is null for the single untitled
/// section of a kind without sub-sections.
class _ItemSection {
  const _ItemSection(this.title, this.groups, {this.ahead = false});

  final String? title;
  final List<ItemGroup> groups;

  /// The items of the regions ahead, at the end of the list.
  final bool ahead;
}

/// A row of the list sliver: a section header or up to `columns` tiles.
class _ListRow {
  const _ListRow.header(_ItemSection this.section)
      : groups = const [],
        first = false;
  const _ListRow.tiles(this.groups, {required this.first}) : section = null;

  final _ItemSection? section;
  final List<ItemGroup> groups;

  /// First tile row of its section (no top gap below the header).
  final bool first;
}

/// What an item the depot does not show is sorted by in the game's table.
const _unsortedId = -10000;

class _ItemsScreenState extends ConsumerState<ItemsScreen> {
  late final _searchController =
      TextEditingController(text: ref.read(itemFiltersProvider).query);
  final _scrollController = ScrollController();
  final _slice = InfiniteSlice(
    initialCount: ItemsScreen.initialCount,
    batchSize: ItemsScreen.batchSize,
  );
  final _savingItemIds = ValueNotifier<Set<String>>(const {});
  final _editorKey = GlobalKey<OwnedCountEditorState>();

  /// Counts changed here since the depot was read.
  final _counts = <String, int>{};
  bool _loadMoreScheduled = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual(itemFiltersProvider, (_, __) => _revealFromTop());
    ref.listenManual(regionProvider, (_, __) => _revealFromTop());
    // What was just read has the saved counts.
    ref.listenManual(itemDepotProvider, (_, next) {
      if (!next.isLoading && next.hasValue) {
        _counts.removeWhere((itemId, _) => !_isSaving(itemId));
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    _savingItemIds.dispose();
    super.dispose();
  }

  /// Another list: back to its first tiles.
  void _revealFromTop() {
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
    setState(() => _slice.visibleCount = _slice.initialCount);
  }

  void _update(ItemFilters Function(ItemFilters filters) change) {
    final notifier = ref.read(itemFiltersProvider.notifier);
    notifier.state = change(notifier.state);
  }

  void _setScope(ItemScope scope) {
    _update((filters) {
      if (scope == ItemScope.all) {
        return filters.copyWith(scope: scope);
      }
      // The depot has no chip for most categories: a choice without one
      // would empty the list and could not be taken back.
      final present = {
        for (final item
            in ref.read(itemDepotProvider).valueOrNull ?? const <ItemEntry>[])
          itemKindOf(item),
      };
      return filters.copyWith(
        scope: scope,
        aheadOnly: false,
        kinds: filters.kinds.intersection(present),
        sources: filters.sources.difference(const {ItemSource.event}),
      );
    });
  }

  void _resetFilters() => _update((filters) => filters.cleared());

  /// Reads the depot again: a detail page or an import changed it.
  Future<void> _reloadCounts() async {
    ref.invalidate(planShortageOfProvider);
    ref.invalidate(itemDepotOfProvider);
    try {
      await ref.read(itemDepotOfProvider(ref.read(regionProvider)).future);
    } catch (_) {
      // Logged by the provider, and shown by the list.
    }
  }

  ItemEntry _ownedOf(ItemEntry item) {
    final count = _counts[item.itemId];
    return count == null ? item : item.copyWith(ownedCount: count);
  }

  List<_ItemSection> _sectionsOf(NexusI18n i18n, ItemListResult result) => [
        ..._ownSections(i18n, result),
        if (result.ahead.isNotEmpty)
          _ItemSection(
            i18n.t('rd.items.ahead.title'),
            result.ahead,
            ahead: true,
          ),
      ];

  List<_ItemSection> _ownSections(NexusI18n i18n, ItemListResult result) {
    final filters = ref.read(itemFiltersProvider);
    final byKind = <ItemKind, List<ItemGroup>>{};
    for (final group in result.groups) {
      (byKind[group.kind] ??= []).add(group);
    }
    List<ItemGroup> ordered(ItemKind kind) {
      final groups = byKind[kind]!;
      if (kind == ItemKind.event) {
        return eventGroupsNewestFirst(
          groups,
          ref.read(itemEventIndexProvider),
        );
      }
      return [
        for (final group in groups)
          if (group.item.sortId > _unsortedId) group,
        for (final group in groups)
          if (group.item.sortId <= _unsortedId) group,
      ];
    }

    if (filters.kinds.length != 1) {
      return [
        for (final kind in ItemKind.values)
          if (byKind.containsKey(kind))
            _ItemSection(itemKindLabel(i18n, kind), ordered(kind)),
      ];
    }
    final kind = byKind.keys.firstOrNull;
    if (kind == null) {
      return const [];
    }
    final groups = ordered(kind);
    if (!itemKindHasTierSections(kind)) {
      return [_ItemSection(null, groups)];
    }
    final tiers = {for (final group in groups) group.tier}.toList()
      ..sort((a, b) => b.compareTo(a));
    return [
      for (final tier in tiers)
        _ItemSection(
          tier > 0 ? 'T$tier' : itemKindLabel(i18n, kind),
          [
            for (final group in groups)
              if (group.tier == tier) group,
          ],
        ),
    ];
  }

  void _loadMore(int total) {
    setState(() => _slice.loadMore(total));
  }

  /// The footer is built when it comes within the scroll cache extent, like
  /// the IntersectionObserver sentinel with its 240px root margin.
  void _scheduleLoadMore(int total) {
    if (_loadMoreScheduled) {
      return;
    }
    _loadMoreScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadMoreScheduled = false;
      if (!mounted) {
        return;
      }
      _loadMore(total);
    });
  }

  Future<void> _openDetail(String itemId) async {
    await context.push('/items/${Uri.encodeComponent(itemId)}');
    if (mounted) {
      await _reloadCounts();
    }
  }

  void _openFilters(NexusI18n i18n) {
    unawaited(
      showRdFilterSheet(
        context,
        title: i18n.t('kit.filter.title'),
        builder: (_) => const ItemsFilterPanel(),
      ),
    );
  }

  bool _isSaving(String itemId) => _savingItemIds.value.contains(itemId);

  void _setItemSaving(String itemId, bool saving) {
    final next = {..._savingItemIds.value};
    if (saving) {
      next.add(itemId);
    } else {
      next.remove(itemId);
    }
    _savingItemIds.value = next;
  }

  /// `updateOwnedCount`: optimistic write, per-item saving lock, rollback and
  /// error toast on failure.
  Future<void> _updateOwnedCount(ItemEntry item, int nextValue) async {
    final itemId = item.itemId;
    final normalized = nextValue < 0 ? 0 : nextValue;
    final previous = _ownedOf(item).ownedCount;
    if (normalized == previous || _isSaving(itemId)) {
      return;
    }

    setState(() => _counts[itemId] = normalized);
    _setItemSaving(itemId, true);
    try {
      final saved = await ref
          .read(userDataServiceProvider)
          .saveUserItemCount(itemId, normalized);
      if (mounted) {
        setState(() => _counts[itemId] = saved);
        ref.invalidate(itemDepotOfProvider);
        ref.invalidate(planShortageOfProvider);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _counts[itemId] = previous);
        showNexusMessage(context, '$error', type: NexusMessageType.error);
      }
    } finally {
      _setItemSaving(itemId, false);
    }
  }

  /// Owned-count dialog (bottom sheet on phones). Closing commits the draft
  /// first; a close requested while a save is running is queued and runs
  /// as soon as that save settles (Android back and Esc included).
  Future<void> _openOwnedCountEditor(ItemEntry item) async {
    final i18n = ref.read(i18nProvider);
    final locked = ValueNotifier<bool>(_isSaving(item.itemId));
    BuildContext? dialogContext;
    var closeQueued = false;

    void onSavingChanged() {
      final saving = _isSaving(item.itemId);
      locked.value = saving;
      if (!saving && closeQueued) {
        closeQueued = false;
        final target = dialogContext;
        if (target != null && target.mounted) {
          Navigator.of(target).pop();
        }
      }
    }

    _savingItemIds.addListener(onSavingChanged);
    try {
      await showRdSheet<void>(
        context: context,
        barrierLabel: i18n.t('common.close'),
        maxWidth: 420,
        enableDrag: false,
        builder: (sheetContext) => RdSheetFrame(
          title:
              item.name.isEmpty ? i18n.t('itemsPage.topBar.title') : item.name,
          closeLabel: i18n.t('common.close'),
          header: sheetContext.rdLayout == RdLayout.compact
              ? OwnedCountEditorHeader(
                  item: item,
                  currentCountLabel: i18n.t('itemsPage.editor.currentCount'),
                )
              : null,
          closeLocked: locked,
          onCloseRequest: () async {
            if (_isSaving(item.itemId)) {
              closeQueued = true;
              return false;
            }
            await _editorKey.currentState?.commit();
            if (_isSaving(item.itemId)) {
              closeQueued = true;
              return false;
            }
            return true;
          },
          sheetMaxHeightFactor: 0.92,
          child: Builder(
            builder: (context) {
              dialogContext = context;
              return OwnedCountEditor(
                key: _editorKey,
                item: item,
                currentCountLabel: i18n.t('itemsPage.editor.currentCount'),
                savingItemIds: _savingItemIds,
                showItemHeader: context.rdLayout != RdLayout.compact,
                onCommit: (value) => _updateOwnedCount(item, value),
              );
            },
          ),
        ),
      );
    } finally {
      _savingItemIds.removeListener(onSavingChanged);
      locked.dispose();
    }
  }

  Future<void> _openImportDialog() async {
    final i18n = ref.read(i18nProvider);
    final importing = ValueNotifier<bool>(false);
    await showRdSheet<void>(
      context: context,
      barrierLabel: i18n.t('common.close'),
      maxWidth: 560,
      enableDrag: false,
      builder: (_) => RdSheetFrame(
        title: i18n.t('itemsPage.importDialog.title'),
        closeLabel: i18n.t('common.close'),
        closeLocked: importing,
        onCloseRequest: () async => !importing.value,
        sheetMaxHeightFactor: 0.92,
        child: Builder(
          builder: (dialogContext) => ItemCountImportForm(
            importing: importing,
            onCancel: () {
              if (!importing.value) {
                Navigator.of(dialogContext).pop();
              }
            },
            onSubmit: (payload) async {
              if (importing.value) {
                return;
              }
              importing.value = true;
              try {
                final importedCount = await ref
                    .read(userDataServiceProvider)
                    .importUserItemCounts(payload);
                await _reloadCounts();
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop();
                }
                if (mounted) {
                  showNexusMessage(
                    context,
                    ref.read(i18nProvider).t(
                      'itemsPage.messages.importSuccess',
                      {'count': importedCount},
                    ),
                    type: NexusMessageType.success,
                  );
                }
              } catch (error) {
                if (mounted) {
                  showNexusMessage(
                    context,
                    '$error',
                    type: NexusMessageType.error,
                  );
                }
              } finally {
                importing.value = false;
              }
            },
          ),
        ),
      ),
    );
    importing.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final layout = context.rdLayout;
    final compact = layout == RdLayout.compact;
    final sideFilters = layout == RdLayout.expanded;
    final filters = ref.watch(itemFiltersProvider);
    final result = ref.watch(itemListProvider);
    // The list of the region stands without them.
    final ahead = ref.watch(itemsAheadProvider);
    final aheadFailed = filters.scope == ItemScope.all &&
        ahead.hasError &&
        !ahead.isLoading &&
        result.hasValue;

    final list = CustomScrollView(
      controller: _scrollController,
      slivers: [
        SliverPadding(
          padding: compact
              ? const EdgeInsets.fromLTRB(16, 14, 16, 24)
              : EdgeInsets.fromLTRB(sideFilters ? 0 : 32, 20, 32, 32),
          sliver: SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: _ListTop(
                  i18n: i18n,
                  compact: compact,
                  filters: filters,
                  result: result.valueOrNull,
                  onScope: _setScope,
                  // The side column has its own.
                  onReset: sideFilters ? null : _resetFilters,
                ),
              ),
              _buildContent(i18n, compact, result),
              if (aheadFailed && !_slice.hasMore(_shownOf(result.value!)))
                SliverPadding(
                  padding: const EdgeInsets.only(top: 20),
                  sliver: SliverToBoxAdapter(
                    child: AheadFailure(
                      i18n: i18n,
                      onRetry: () => retryItemsAhead(ref),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
    return Material(
      color: RdColors.bg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(
            i18n: i18n,
            compact: compact,
            search: RdSearchField(
              controller: _searchController,
              hintText: i18n.t('itemsPage.search.placeholder'),
              height: compact ? 44 : 40,
              onChanged: (value) =>
                  _update((filters) => filters.copyWith(query: value)),
            ),
            onImport: _openImportDialog,
            activeFilters: filters.activeCount,
            onFilters: sideFilters ? null : () => _openFilters(i18n),
            chips: sideFilters
                ? null
                : _KindChips(
                    i18n: i18n,
                    compact: compact,
                    counts: result.valueOrNull?.kindCounts ?? const {},
                    selected: filters.kinds,
                    onChanged: (kinds) =>
                        _update((filters) => filters.copyWith(kinds: kinds)),
                  ),
          ),
          Expanded(
            child: sideFilters
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Scrolls by itself in a low window.
                      const SingleChildScrollView(
                        primary: false,
                        padding: EdgeInsets.fromLTRB(32, 20, 18, 24),
                        child: SizedBox(
                          width: RdFilterPanel.sideWidth,
                          child: RdCard.tile(
                            child: ItemsFilterPanel(dense: true),
                          ),
                        ),
                      ),
                      Expanded(child: list),
                    ],
                  )
                : list,
          ),
        ],
      ),
    );
  }

  static int _shownOf(ItemListResult result) =>
      result.groups.length + result.ahead.length;

  Widget _buildContent(
    NexusI18n i18n,
    bool compact,
    AsyncValue<ItemListResult> list,
  ) {
    if (list.hasError && !list.isLoading) {
      return SliverToBoxAdapter(
        child: RdStatePanel(
          kind: RdStateKind.error,
          layout: RdStateLayout.left,
          title: i18n.t('itemsPage.states.error'),
          message: failureText(i18n, list.error!),
          action: RdButton(
            label: i18n.t('kit.retry'),
            variant: RdButtonVariant.tonal,
            onPressed: () {
              ref.invalidate(itemDepotOfProvider);
              ref.invalidate(regionSnapshotOfProvider);
            },
          ),
        ),
      );
    }
    final result = list.valueOrNull;
    if (result == null) {
      return SliverToBoxAdapter(
        child: Semantics(
          label: i18n.t('itemsPage.states.loading'),
          child: _LoadingGrid(compact: compact),
        ),
      );
    }
    if (_shownOf(result) == 0) {
      return SliverToBoxAdapter(
        child: result.aheadPending
            ? AheadLoading(key: const Key('items-ahead-loading'), i18n: i18n)
            : _buildEmpty(i18n),
      );
    }
    final sections = _sectionsOf(i18n, result);
    return SliverLayoutBuilder(
      builder: (context, constraints) => _buildItemRows(
        i18n,
        compact,
        sections,
        _shownOf(result),
        _columnsFor(constraints.crossAxisExtent, compact),
      ),
    );
  }

  /// Nothing passes: the way out is the other scope or no filters.
  Widget _buildEmpty(NexusI18n i18n) {
    final filters = ref.watch(itemFiltersProvider);
    var elsewhere = 0;
    if (filters.scope == ItemScope.depot && filters.query.trim().isNotEmpty) {
      final events = ref.watch(itemEventIndexProvider);
      final needle = filters.query.trim().toLowerCase();
      final codex = ref.watch(itemCodexProvider).valueOrNull;
      final includeUnreleased = ref.watch(includeUnreleasedProvider);
      elsewhere = [...?codex?.groups, ...?codex?.aheadGroups]
          .where(
            (group) =>
                (includeUnreleased || group.unreleasedSource == null) &&
                group.matches(needle, events),
          )
          .length;
    }
    final Widget? action;
    if (elsewhere > 0) {
      action = RdButton(
        label: i18n.t('rd.items.searchAll', {'count': elsewhere}),
        variant: RdButtonVariant.tonal,
        maxLines: 2,
        onPressed: () => _update(
          (filters) => ItemFilters(scope: ItemScope.all, query: filters.query),
        ),
      );
    } else if (filters.activeCount > 0) {
      action = RdButton(
        label: i18n.t('rd.items.resetFilters'),
        variant: RdButtonVariant.tonal,
        onPressed: _resetFilters,
      );
    } else {
      action = null;
    }
    return RdStatePanel(
      kind: RdStateKind.empty,
      layout: RdStateLayout.left,
      title: i18n.t('itemsPage.states.empty'),
      action: action,
    );
  }

  /// Section headers and tile rows of the revealed part of the list.
  List<_ListRow> _rowsFor(
    List<_ItemSection> sections,
    int columns,
    int visible,
  ) {
    final rows = <_ListRow>[];
    var budget = visible;
    for (final section in sections) {
      if (budget <= 0) {
        break;
      }
      if (section.title != null) {
        rows.add(_ListRow.header(section));
      }
      final shown =
          section.groups.length < budget ? section.groups.length : budget;
      budget -= shown;
      for (var start = 0; start < shown; start += columns) {
        final end = start + columns < shown ? start + columns : shown;
        rows.add(
          _ListRow.tiles(
            section.groups.sublist(start, end),
            first: start == 0,
          ),
        );
      }
    }
    return rows;
  }

  Widget _buildItemRows(
    NexusI18n i18n,
    bool compact,
    List<_ItemSection> sections,
    int total,
    int columns,
  ) {
    final depot = {
      for (final item
          in ref.watch(itemDepotProvider).valueOrNull ?? const <ItemEntry>[])
        item.itemId: item,
    };
    final shortage =
        ref.watch(planShortageProvider(PlanShortageMode.planned)).valueOrNull;
    final visible = _slice.visibleLength(total);
    final rows = _rowsFor(sections, columns, visible);
    final hasMore = _slice.hasMore(total);
    final gap = compact ? 8.0 : 10.0;
    final sectionGap = compact ? 20.0 : 24.0;
    return SliverList.builder(
      itemCount: rows.length + (hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == rows.length) {
          _scheduleLoadMore(total);
          return Padding(
            padding: EdgeInsets.only(top: sectionGap),
            child: _LoadMoreFooter(
              compact: compact,
              hint: i18n.t('rd.items.loadMoreHint'),
              progress: i18n.t(
                'rd.items.progress',
                {'shown': visible, 'total': total},
              ),
              buttonLabel: i18n.t('rd.items.loadMore'),
              onLoadMore: () => _loadMore(total),
            ),
          );
        }
        final row = rows[index];
        final section = row.section;
        if (section != null) {
          return Padding(
            padding: EdgeInsets.only(top: index == 0 ? 0 : sectionGap),
            child: section.ahead
                ? AheadHeading(
                    key: const Key('items-ahead'),
                    i18n: i18n,
                    title: section.title!,
                    count: section.groups.length,
                    sources: {
                      for (final group in section.groups)
                        if (group.unreleasedSource case final source?) source,
                    },
                  )
                : _SectionHeader(
                    title: section.title!,
                    count: section.groups.length,
                  ),
          );
        }
        final cells = <Widget>[];
        for (var i = 0; i < columns; i++) {
          if (i > 0) {
            cells.add(SizedBox(width: gap));
          }
          if (i >= row.groups.length) {
            cells.add(const Expanded(child: SizedBox.shrink()));
            continue;
          }
          final group = row.groups[i];
          final itemId = group.item.itemId;
          final stored = depot[itemId];
          final owned = stored == null ? null : _ownedOf(stored);
          cells.add(
            Expanded(
              child: ItemTile(
                key: ValueKey(itemId),
                i18n: i18n,
                group: group,
                compact: compact,
                owned: owned,
                short: shortage?.shortOf(itemId) ?? 0,
                onOpen: () => unawaited(_openDetail(itemId)),
                onEditCount: owned == null
                    ? null
                    : () => unawaited(_openOwnedCountEditor(owned)),
              ),
            ),
          );
        }
        final double top;
        if (index == 0) {
          top = 0;
        } else if (row.first) {
          // Below a section header, or the first row of an untitled section.
          top = rows[index - 1].section != null ? 10 : sectionGap;
        } else {
          top = gap;
        }
        return Padding(
          padding: EdgeInsets.only(top: top),
          child: Row(children: cells),
        );
      },
    );
  }
}

/// Six 72px-high tiles per row at 1440px (`minmax(180px, 1fr)` with a 10px
/// gap) without a side column on PC; four columns on phones.
int _columnsFor(double width, bool compact) {
  if (compact) {
    return 4;
  }
  return rdAutoColumns(width, 180, gap: 10);
}

/// The first rows under the header: which items the list is about, how many
/// it shows, and the way back from the filters.
class _ListTop extends StatelessWidget {
  const _ListTop({
    required this.i18n,
    required this.compact,
    required this.filters,
    required this.result,
    required this.onScope,
    required this.onReset,
  });

  final NexusI18n i18n;
  final bool compact;
  final ItemFilters filters;

  /// Null until the list is there.
  final ItemListResult? result;
  final ValueChanged<ItemScope> onScope;

  /// Null where the filters already stand next to the list.
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) {
    final result = this.result;
    final count = result?.groups.length ?? 0;
    final ahead = result?.ahead.length ?? 0;
    final scope = ItemScopeSwitch(
      i18n: i18n,
      scope: filters.scope,
      onChanged: onScope,
      height: compact ? 38 : 34,
    );
    final status = Row(
      children: [
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: Text(
              result == null
                  ? ''
                  : [
                      if (!filters.aheadOnly)
                        i18n.t(
                          count == 1
                              ? 'rd.items.resultCountOne'
                              : 'rd.items.resultCount',
                          {'count': formatOwnedCount(count)},
                        ),
                      // Apart from the region's own.
                      if (ahead > 0 ||
                          (filters.aheadOnly && !result.aheadPending))
                        i18n.t(
                          'rd.items.ahead.count',
                          {'count': formatOwnedCount(ahead)},
                        ),
                    ].join(' · '),
              key: const Key('items-count'),
              style: const TextStyle(fontSize: 13, color: RdColors.text3),
            ),
          ),
        ),
        if (filters.activeCount > 0 && onReset != null)
          RdButton(
            key: const Key('items-reset'),
            label: i18n.t('rd.items.resetFilters'),
            icon: Icons.restart_alt,
            variant: RdButtonVariant.ghost,
            height: 36,
            onPressed: onReset,
          )
        else
          const SizedBox(height: 36),
      ],
    );
    return Padding(
      padding: EdgeInsets.only(bottom: compact ? 8 : 12),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [scope, const SizedBox(height: 6), status],
            )
          : Row(
              children: [
                SizedBox(width: 300, child: scope),
                const SizedBox(width: 16),
                Expanded(child: status),
              ],
            ),
    );
  }
}

/// Title, search, import and, without a side column, the filter button and
/// the category chips.
class _Header extends StatelessWidget {
  const _Header({
    required this.i18n,
    required this.compact,
    required this.search,
    required this.onImport,
    required this.activeFilters,
    required this.onFilters,
    required this.chips,
  });

  final NexusI18n i18n;
  final bool compact;
  final Widget search;
  final VoidCallback onImport;
  final int activeFilters;

  /// Null where the filters have their own column.
  final VoidCallback? onFilters;
  final Widget? chips;

  @override
  Widget build(BuildContext context) {
    final title = Semantics(
      header: true,
      child: Text(
        i18n.t('rd.items.title'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: compact ? RdText.mobileTitle : RdText.pageTitle,
      ),
    );
    final importLabel = i18n.t('itemsPage.actions.importJson');
    final filterButton = onFilters == null
        ? null
        : RdIconButton(
            key: const Key('items-filters'),
            icon: Icons.tune,
            tooltip: activeFilters == 0
                ? i18n.t('kit.filter.title')
                : '${i18n.t('kit.filter.title')} · ${i18n.t(
                    'kit.filter.active',
                    {'count': activeFilters},
                  )}',
            size: compact ? 44 : 40,
            active: activeFilters > 0,
            onPressed: onFilters,
          );
    final chips = this.chips;
    return Container(
      decoration: const BoxDecoration(
        color: RdColors.surface1,
        border: Border(bottom: BorderSide(color: RdColors.hairline)),
      ),
      child: SafeArea(
        bottom: false,
        left: false,
        right: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (compact) ...[
              SizedBox(
                height: 56,
                child: Padding(
                  padding: const EdgeInsets.only(left: 16, right: 6),
                  child: Row(
                    children: [
                      Expanded(child: title),
                      RdIconButton(
                        icon: Icons.file_download_outlined,
                        tooltip: importLabel,
                        filled: false,
                        onPressed: onImport,
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                child: Row(
                  children: [
                    Expanded(child: search),
                    if (filterButton != null) ...[
                      const SizedBox(width: 8),
                      filterButton,
                    ],
                  ],
                ),
              ),
            ] else
              Padding(
                padding: EdgeInsets.fromLTRB(
                  32,
                  20,
                  32,
                  chips == null ? 20 : 10,
                ),
                child: LayoutBuilder(
                  // The search box is 360px next to the import button,
                  // narrower when the title would otherwise get squeezed
                  // out.
                  builder: (context, constraints) => Row(
                    children: [
                      Expanded(child: title),
                      const SizedBox(width: 16),
                      SizedBox(
                        width: (constraints.maxWidth - 400).clamp(160.0, 360.0),
                        child: search,
                      ),
                      if (filterButton != null) ...[
                        const SizedBox(width: 8),
                        filterButton,
                      ],
                      const SizedBox(width: 12),
                      RdButton(
                        label: importLabel,
                        icon: Icons.file_download_outlined,
                        height: 40,
                        onPressed: onImport,
                      ),
                    ],
                  ),
                ),
              ),
            if (chips != null) chips,
          ],
        ),
      ),
    );
  }
}

/// The categories as a scrolling row of chips; "all" clears the others.
class _KindChips extends StatelessWidget {
  const _KindChips({
    required this.i18n,
    required this.compact,
    required this.counts,
    required this.selected,
    required this.onChanged,
  });

  final NexusI18n i18n;
  final bool compact;
  final Map<ItemKind, int> counts;
  final Set<ItemKind> selected;
  final ValueChanged<Set<ItemKind>> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: i18n.t('rd.items.kindTabs'),
      child: SingleChildScrollView(
        key: const PageStorageKey('items-kinds'),
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.fromLTRB(
          compact ? 16 : 32,
          4,
          compact ? 16 : 32,
          10,
        ),
        child: Row(
          children: [
            _chip(null, counts.values.fold(0, (sum, count) => sum + count)),
            for (final MapEntry(key: kind, value: count) in counts.entries)
              if (count > 0 || selected.contains(kind)) ...[
                const SizedBox(width: 8),
                _chip(kind, count),
              ],
          ],
        ),
      ),
    );
  }

  Widget _chip(ItemKind? kind, int count) {
    final on = kind == null ? selected.isEmpty : selected.contains(kind);
    return RdChip(
      label: itemKindLabel(i18n, kind),
      selected: on,
      trailing: Text(
        '$count',
        style: RdText.mono(
          fontSize: 12,
          color: on ? RdColors.accentHover : RdColors.text3,
        ),
      ),
      onPressed: () {
        if (kind == null) {
          onChanged(const {});
        } else {
          onChanged(on ? ({...selected}..remove(kind)) : {...selected, kind});
        }
      },
    );
  }
}

/// Section title, its tile count and a hairline to the right edge.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Semantics(
          header: true,
          child: Text(title, style: RdText.sectionTitle),
        ),
        const SizedBox(width: 10),
        Text(
          '$count',
          style: RdText.mono(fontSize: 12, color: RdColors.text3),
        ),
        const SizedBox(width: 10),
        const Expanded(
          child: SizedBox(
            height: 1,
            child: ColoredBox(color: RdColors.hairline),
          ),
        ),
      ],
    );
  }
}

/// "Show more" box under the grid: the 30-per-batch hint, progress, and a
/// button for keyboard / assistive users (scrolling also loads more).
class _LoadMoreFooter extends StatelessWidget {
  const _LoadMoreFooter({
    required this.compact,
    required this.hint,
    required this.progress,
    required this.buttonLabel,
    required this.onLoadMore,
  });

  final bool compact;
  final String hint;
  final String progress;
  final String buttonLabel;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) {
    final label = Text(
      '$hint · $progress',
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: compact ? 12 : 13, color: RdColors.muted),
    );
    final button = RdButton(
      label: buttonLabel,
      variant: RdButtonVariant.ghost,
      height: compact ? 44 : 36,
      onPressed: onLoadMore,
    );
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(RdRadii.inner),
        border: Border.all(color: RdColors.hairline),
      ),
      child: compact
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [label, const SizedBox(height: 8), button],
            )
          : Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [label, button],
            ),
    );
  }
}

/// Pulsing placeholder tiles shown while items load.
class _LoadingGrid extends StatelessWidget {
  const _LoadingGrid({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final gap = compact ? 8.0 : 10.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = _columnsFor(constraints.maxWidth, compact);
        final width = ((constraints.maxWidth - gap * (columns - 1)) / columns)
            .floorToDouble();
        final iconSize = compact ? 40.0 : 48.0;
        final icon = RdSkeleton(
          width: iconSize,
          height: iconSize,
          radius: RdRadii.control,
          color: RdColors.surface3,
        );
        return RdPulse(
          child: Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (var i = 0; i < columns * 3; i++)
                Container(
                  width: width,
                  height: itemTileHeight(compact: compact),
                  padding: compact
                      ? const EdgeInsets.fromLTRB(6, 10, 6, 10)
                      : const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: RdColors.surface2,
                    borderRadius: BorderRadius.circular(RdRadii.tile),
                    border: Border.all(color: RdColors.hairline),
                  ),
                  child: compact
                      ? Column(
                          children: [
                            icon,
                            const SizedBox(height: 8),
                            const RdSkeleton(
                              height: 10,
                              widthFactor: 0.8,
                              color: RdColors.white8,
                            ),
                          ],
                        )
                      : Row(
                          children: [
                            icon,
                            const SizedBox(width: 12),
                            const Expanded(
                              child: RdSkeleton(
                                height: 12,
                                widthFactor: 0.7,
                                color: RdColors.white8,
                              ),
                            ),
                          ],
                        ),
                ),
            ],
          ),
        );
      },
    );
  }
}
