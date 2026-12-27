import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../ra_season_switch.dart';
import '../ra_tool.dart';
import 'ra_anchor_buildings_tab.dart';
import 'ra_anchor_events_tab.dart';
import 'ra_anchor_items_tab.dart';
import 'ra_anchor_paths.dart';
import 'ra_anchor_plans_tab.dart';
import 'ra_anchor_providers.dart';
import 'ra_anchor_recipes_tab.dart';
import 'ra_anchor_season.dart';
import 'ra_anchor_stages_tab.dart';
import 'ra_anchor_widgets.dart';

/// `/tools/ra/anchor?tab=`: the guide of Relaunch Anchor.
class RaAnchorScreen extends ConsumerWidget {
  const RaAnchorScreen({this.tab = RaAnchorTab.items, super.key});

  static const routeName = 'ra-anchor';

  /// The page keeps the open tab in its address, so a link to it and the way
  /// back from an entry both lead there.
  final RaAnchorTab tab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    // Held here so that a tab keeps its place while another one is open.
    for (final tab in RaAnchorTab.values) {
      ref.watch(raAnchorSectionProvider(tab).select((_) => null));
    }
    for (final filter in raAnchorFilterNames) {
      ref.watch(raAnchorFilterProvider(filter).select((_) => null));
    }
    final seasons = RaSeasonSwitch.maybeOf(ref, current: raAnchorSeason.id);
    final compact = context.rdLayout == RdLayout.compact;
    final query = ref.watch(raAnchorQueryProvider);
    final tabs = _TabBar(
      selected: tab,
      i18n: i18n,
      // One search serves every tab: each says whether to look there.
      counts: query.trim().isEmpty
          ? null
          : ref.watch(raAnchorIndexProvider).valueOrNull?.countsOf(query),
    );
    const search = _Search();

    return RdToolPage(
      title: i18n.t(raAnchorSeason.titleKey),
      backTooltip: i18n.t('kit.back'),
      backFallback: raTool.path,
      scrollable: false,
      headerBottom: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (seasons != null) ...[seasons, const SizedBox(height: 10)],
          if (compact) ...[
            tabs,
            const SizedBox(height: 10),
            search,
          ] else
            Row(
              children: [
                Expanded(child: tabs),
                const SizedBox(width: 16),
                const SizedBox(width: 300, child: search),
              ],
            ),
        ],
      ),
      child: RaAnchorLoaded(
        builder: (index) => switch (tab) {
          RaAnchorTab.items => RaAnchorItemsTab(index: index),
          RaAnchorTab.recipes => RaAnchorRecipesTab(index: index),
          RaAnchorTab.buildings => RaAnchorBuildingsTab(index: index),
          RaAnchorTab.stages => RaAnchorStagesTab(index: index),
          RaAnchorTab.plans => RaAnchorPlansTab(index: index),
          RaAnchorTab.events => RaAnchorEventsTab(index: index),
        },
      ),
    );
  }
}

/// The names of `raAnchorFilterProvider` the tabs use.
const raAnchorFilterNames = [
  raAnchorItemTypeFilter,
  raAnchorTaskKindFilter,
  raAnchorTaskDifficultyFilter,
  raAnchorMeritKindFilter,
];

/// The one search box: it stays while tabs change and narrows each of them.
class _Search extends ConsumerStatefulWidget {
  const _Search();

  @override
  ConsumerState<_Search> createState() => _SearchState();
}

class _SearchState extends ConsumerState<_Search> {
  late final _text =
      TextEditingController(text: ref.read(raAnchorQueryProvider));

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _set(String query) =>
      ref.read(raAnchorQueryProvider.notifier).state = query;

  @override
  Widget build(BuildContext context) {
    ref.watch(raAnchorQueryProvider.select((_) => null));
    return RdSearchField(
      key: const ValueKey('ra-anchor-search'),
      controller: _text,
      hintText: ref.watch(i18nProvider).t('ra_anchor.search'),
      onChanged: _set,
      onCleared: () => _set(''),
    );
  }
}

/// The tabs as one row of chips; it scrolls where they do not all fit.
class _TabBar extends StatefulWidget {
  const _TabBar({
    required this.selected,
    required this.i18n,
    required this.counts,
  });

  final RaAnchorTab selected;
  final NexusI18n i18n;

  /// What a search found on each tab; null without one.
  final Map<RaAnchorTab, int>? counts;

  @override
  State<_TabBar> createState() => _TabBarState();
}

class _TabBarState extends State<_TabBar> {
  final _selected = GlobalKey();

  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(_TabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected) {
      _reveal();
    }
  }

  /// A link can open a tab whose chip starts off the edge of a phone.
  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chip = _selected.currentContext;
      if (chip != null && chip.mounted) {
        Scrollable.ensureVisible(chip, alignment: 0.5);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return RdScrollStrip(
      background: RdColors.surface1,
      child: Row(
        children: [
          for (final tab in RaAnchorTab.values) ...[
            if (tab != RaAnchorTab.values.first) const SizedBox(width: 6),
            KeyedSubtree(
              key: tab == widget.selected ? _selected : null,
              child: RdChip(
                key: ValueKey('ra-anchor-tab-${tab.name}'),
                label: [
                  widget.i18n.t('ra_anchor.tab.${tab.name}'),
                  if (widget.counts?[tab] case final count?) '$count',
                ].join(' '),
                selected: tab == widget.selected,
                height: 40,
                onPressed: tab == widget.selected
                    ? null
                    : () => context.replace(raAnchorTabPath(tab)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
