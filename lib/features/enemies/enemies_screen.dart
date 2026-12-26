import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/enemy_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/number_format.dart';
import '../shared/region_snapshot_providers.dart';
import 'enemies_tool.dart';
import 'enemy_detail_screen.dart';
import 'enemy_filters.dart';
import 'enemy_providers.dart';
import 'enemy_widgets.dart';

/// Window width from which the enemy tool shows the list and one enemy side
/// by side instead of pushing the enemy's page.
const enemiesMasterDetailWidth = 1000.0;

/// Whether `/tools/enemies` and `/tools/enemies/:id` render
/// [EnemiesWorkspace].
bool enemiesMasterDetail(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= enemiesMasterDetailWidth;

/// `/tools/enemies`, with the search in `?q=` when there is one.
String enemiesListLocation(String query) => query.trim().isEmpty
    ? enemiesTool.path
    : '${enemiesTool.path}?q=${Uri.encodeQueryComponent(query.trim())}';

/// `/tools/enemies`: the archive's enemies as a searchable, filterable
/// grid.
class EnemiesScreen extends ConsumerStatefulWidget {
  const EnemiesScreen({this.initialQuery, super.key});

  static const routeName = 'enemies';

  /// `?q=` of the route: the search to start with.
  final String? initialQuery;

  @override
  ConsumerState<EnemiesScreen> createState() => _EnemiesScreenState();
}

class _EnemiesScreenState extends ConsumerState<EnemiesScreen> {
  @override
  void initState() {
    super.initState();
    // A `?q=` replaces the search; a route without one keeps the search of
    // the session. Runs while the tree builds, so it does not notify: the
    // page below reads the list when it builds.
    final query = widget.initialQuery;
    if (query != null) {
      ref.read(enemiesListControllerProvider).setQuery(query, notify: false);
    }
  }

  @override
  void didUpdateWidget(EnemiesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final query = widget.initialQuery;
    if (query != null && oldWidget.initialQuery != query) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        // The page's own write of the search into the URL comes back here;
        // the field may have moved on since.
        final list = ref.read(enemiesListControllerProvider);
        if (query != list.urlQuery) {
          list.setQuery(query);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return enemiesMasterDetail(context)
        ? const EnemiesWorkspace()
        : const _EnemiesListPage();
  }
}

/// The list as its own page (phones, narrow windows): an enemy opens on
/// top of it.
class _EnemiesListPage extends ConsumerWidget {
  const _EnemiesListPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return RdToolPage(
      title: i18n.t('enemies.tool.title'),
      backTooltip: i18n.t('kit.back'),
      scrollable: false,
      actions: const [_FilterButton()],
      headerBottom: const _ListToolbar(writeUrl: true, wide: false),
      child: _EnemyGrid(
        onOpen: (enemy) => context.push(enemyPath(enemy.enemyId)),
      ),
    );
  }
}

/// Wide windows: filters (expanded layouts) | list | the selected enemy.
///
/// Both routes of the tool render it and the selection is the route, so
/// picking an enemy uses `context.go`: the stack does not grow and the list
/// keeps its place.
class EnemiesWorkspace extends ConsumerWidget {
  const EnemiesWorkspace({this.selectedId, super.key});

  final String? selectedId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final withSidebar = context.rdLayout == RdLayout.expanded;
    final selectedId = this.selectedId;
    final pane = selectedId == null
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                i18n.t('enemies.pane.none'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, color: RdColors.text3),
              ),
            ),
          )
        : SingleChildScrollView(
            // A new enemy starts at the top.
            key: ValueKey('enemy-pane-$selectedId'),
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: RdIconButton(
                    icon: Icons.close,
                    tooltip: i18n.t('stages.closeEnemy'),
                    filled: false,
                    size: 40,
                    onPressed: () => context.go(_listLocation(ref)),
                  ),
                ),
                EnemyDetailView(
                  enemyId: selectedId,
                  onOpenEnemy: (enemy) => context.go(enemyPath(enemy.enemyId)),
                  onBackToList: () => context.go(_listLocation(ref)),
                ),
              ],
            ),
          );
    return RdToolPage(
      title: i18n.t('enemies.tool.title'),
      subtitle: i18n.t('enemies.tool.summary'),
      backTooltip: i18n.t('kit.back'),
      scrollable: false,
      actions: [if (!withSidebar) const _FilterButton()],
      headerBottom: _ListToolbar(writeUrl: selectedId == null, wide: true),
      child: LayoutBuilder(
        builder: (context, constraints) {
          const gap = 16.0;
          final sidebar = withSidebar ? 264.0 : 0.0;
          final rest = constraints.maxWidth - sidebar - (withSidebar ? gap : 0);
          final paneWidth = (rest * 0.5).clamp(380.0, 520.0);
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (withSidebar) ...[
                SizedBox(
                  width: sidebar,
                  child: const Padding(
                    padding: EdgeInsets.only(bottom: 24),
                    child: RdCard.tile(child: EnemyFilterPanel()),
                  ),
                ),
                const SizedBox(width: gap),
              ],
              Expanded(
                child: _EnemyGrid(
                  selectedId: selectedId,
                  onOpen: (enemy) => context.go(enemyPath(enemy.enemyId)),
                ),
              ),
              const SizedBox(width: gap),
              Padding(
                padding: const EdgeInsets.only(bottom: 24),
                child: Container(
                  key: const Key('enemy-pane'),
                  width: paneWidth,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: RdColors.surface1,
                    borderRadius: BorderRadius.circular(RdRadii.card),
                    border: Border.all(color: RdColors.hairline),
                  ),
                  child: pane,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  String _listLocation(WidgetRef ref) => enemiesListLocation(
        ref.read(enemiesListControllerProvider).filters.query,
      );
}

/// Opens the filter sheet; lit while a filter is set.
class _FilterButton extends ConsumerWidget {
  const _FilterButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final active = ref.watch(
      enemiesListControllerProvider.select((list) => list.filters.activeCount),
    );
    return RdIconButton(
      key: const Key('enemy-filter-button'),
      icon: Icons.filter_alt_outlined,
      tooltip: active == 0
          ? i18n.t('kit.filter.title')
          : '${i18n.t('kit.filter.title')} · '
              '${i18n.t('kit.filter.active', {'count': active})}',
      size: 40,
      active: active > 0,
      onPressed: () => showEnemyFilters(context, i18n),
    );
  }
}

/// Search, the number of results and the order.
class _ListToolbar extends ConsumerStatefulWidget {
  const _ListToolbar({required this.writeUrl, required this.wide});

  /// Keeps `?q=` of the list route in step with the search field. Off while
  /// an enemy is selected: its route has no search of its own.
  final bool writeUrl;

  /// One row instead of two.
  final bool wide;

  @override
  ConsumerState<_ListToolbar> createState() => _ListToolbarState();
}

class _ListToolbarState extends ConsumerState<_ListToolbar> {
  late final TextEditingController _search;
  Timer? _urlTimer;

  @override
  void initState() {
    super.initState();
    _search = TextEditingController(
      text: ref.read(enemiesListControllerProvider).filters.query,
    );
  }

  @override
  void dispose() {
    _urlTimer?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _setQuery(String query) {
    ref.read(enemiesListControllerProvider).setQuery(query);
    if (!widget.writeUrl) {
      return;
    }
    // After a pause in the typing, and without a history entry per letter.
    _urlTimer?.cancel();
    _urlTimer = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) {
        return;
      }
      final list = ref.read(enemiesListControllerProvider);
      list.urlQuery = list.filters.query.trim();
      final location = enemiesListLocation(list.filters.query);
      Router.neglect(context, () => context.go(location));
    });
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final list = ref.watch(enemiesListControllerProvider);
    final codex = ref.watch(enemyCodexProvider).valueOrNull;
    // Keep the field in step when the search changes elsewhere (`?q=`, the
    // reset of an empty result).
    if (_search.text != list.filters.query) {
      _search.value = TextEditingValue(
        text: list.filters.query,
        selection: TextSelection.collapsed(offset: list.filters.query.length),
      );
    }
    final search = RdSearchField(
      controller: _search,
      hintText: i18n.t('enemies.search.hint'),
      onChanged: _setQuery,
      onCleared: () => _setQuery(''),
    );
    final total = codex?.entries.length ?? 0;
    final shown = codex == null ? 0 : list.results(codex).length;
    final count = Text(
      codex == null
          ? ''
          : list.filters.isEmpty
              ? i18n.t('enemies.count', {'count': formatWholeNumber(total)})
              : i18n.t('enemies.countOf', {
                  'count': formatWholeNumber(shown),
                  'total': formatWholeNumber(total),
                }),
      key: const Key('enemy-count'),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 13, color: RdColors.text2),
    );
    final sort = RdSelect<EnemySort>(
      key: const Key('enemy-sort'),
      label: i18n.t('enemies.sort.label'),
      value: list.sort,
      width: 148,
      height: 40,
      onChanged: list.setSort,
      options: [
        for (final sort in EnemySort.values)
          RdSelectOption(sort, i18n.t('enemies.sort.${sort.name}')),
      ],
    );
    final direction = RdIconButton(
      key: const Key('enemy-sort-direction'),
      icon: list.descending ? Icons.arrow_downward : Icons.arrow_upward,
      tooltip: i18n.t(
        list.descending ? 'enemies.sort.descending' : 'enemies.sort.ascending',
      ),
      size: 40,
      onPressed: list.toggleDirection,
    );
    if (widget.wide) {
      return Row(
        children: [
          Expanded(child: search),
          const SizedBox(width: 14),
          count,
          const SizedBox(width: 14),
          sort,
          const SizedBox(width: 8),
          direction,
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
            sort,
            const SizedBox(width: 8),
            direction,
          ],
        ),
      ],
    );
  }
}

/// The results as a grid that builds only the cards in view, or the state
/// that stands in for them.
class _EnemyGrid extends ConsumerStatefulWidget {
  const _EnemyGrid({required this.onOpen, this.selectedId});

  final ValueChanged<EnemyEntry> onOpen;
  final String? selectedId;

  @override
  ConsumerState<_EnemyGrid> createState() => _EnemyGridState();
}

class _EnemyGridState extends ConsumerState<_EnemyGrid> {
  late final ScrollController _scroll;

  /// The list the grid last showed: a new one starts at the top.
  List<EnemyEntry>? _shown;

  @override
  void initState() {
    super.initState();
    final list = ref.read(enemiesListControllerProvider);
    _scroll = ScrollController(initialScrollOffset: list.scrollOffset)
      ..addListener(() => list.scrollOffset = _scroll.offset);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final codexState = ref.watch(enemyCodexProvider);
    final list = ref.watch(enemiesListControllerProvider);
    if (codexState.hasError && !codexState.hasValue) {
      return _state(
        ToolFailureView(
          i18n: i18n,
          error: codexState.error!,
          onRetry: () => ref.invalidate(regionSnapshotProvider),
        ),
      );
    }
    if (!codexState.hasValue) {
      return _state(RdToolLoading(i18n: i18n));
    }
    final codex = codexState.value;
    if (codex == null || codex.entries.isEmpty) {
      return _state(
        EnemyNoData(i18n: i18n),
      );
    }
    final results = list.results(codex);
    if (results.isEmpty) {
      return _state(
        RdStatePanel(
          kind: RdStateKind.empty,
          title: i18n.t('enemies.empty'),
          message: i18n.t('enemies.empty.hint'),
          action: RdButton(
            label: i18n.t('enemies.empty.reset'),
            variant: RdButtonVariant.tonal,
            onPressed: () {
              list
                ..resetFilters()
                ..setQuery('');
            },
          ),
        ),
      );
    }
    if (_shown != null && !identical(_shown, results)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients) {
          _scroll.jumpTo(0);
        }
      });
    }
    _shown = results;
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 10.0;
        final columns = rdAutoColumns(constraints.maxWidth, 230, gap: gap);
        return GridView.builder(
          key: const Key('enemy-grid'),
          controller: _scroll,
          padding: const EdgeInsets.only(bottom: 24),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: gap,
            crossAxisSpacing: gap,
            mainAxisExtent: EnemyCard.height,
          ),
          itemCount: results.length,
          itemBuilder: (context, index) {
            final enemy = results[index];
            return EnemyCard(
              key: ValueKey(enemy.enemyId),
              i18n: i18n,
              codex: codex,
              enemy: enemy,
              selected: enemy.enemyId == widget.selectedId,
              onTap: () => widget.onOpen(enemy),
            );
          },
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
