import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../ra_browse.dart';
import '../ra_season_switch.dart';
import '../ra_tool.dart';
import 'ra_anchor_animals_tab.dart';
import 'ra_anchor_buildings_tab.dart';
import 'ra_anchor_energy_tab.dart';
import 'ra_anchor_events_tab.dart';
import 'ra_anchor_items_tab.dart';
import 'ra_anchor_paths.dart';
import 'ra_anchor_plans_tab.dart';
import 'ra_anchor_providers.dart';
import 'ra_anchor_recipes_tab.dart';
import 'ra_anchor_season.dart';
import 'ra_anchor_shops_tab.dart';
import 'ra_anchor_stages_tab.dart';
import 'ra_anchor_widgets.dart';

/// `/tools/ra/anchor?tab=&q=`: the guide of Relaunch Anchor. A page opened
/// with a search over another one leaves the search of that one alone.
class RaAnchorScreen extends StatefulWidget {
  const RaAnchorScreen({this.tab = RaAnchorTab.items, this.query, super.key});

  static const routeName = 'ra-anchor';

  /// The page keeps the open tab in its address, so a link to it and the way
  /// back from an entry both lead there.
  final RaAnchorTab tab;

  /// What the page starts with in its search, which the user then changes;
  /// null for nothing. On the events it is a scene that is looked for.
  final String? query;

  @override
  State<RaAnchorScreen> createState() => _RaAnchorScreenState();
}

class _RaAnchorScreenState extends State<RaAnchorScreen> {
  late String _query = widget.query ?? '';
  int _searches = 0;

  /// Changing the tab drops the search from the address, not from the page.
  @override
  void didUpdateWidget(RaAnchorScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.query case final query? when query != oldWidget.query) {
      _query = query;
      _searches++;
    }
  }

  @override
  Widget build(BuildContext context) => ProviderScope(
        key: ValueKey(_searches),
        overrides: [
          raAnchorQueryProvider.overrideWith((ref) => _query),
          raAnchorSectionProvider(RaAnchorTab.events).overrideWith(
            (ref) => _query.isEmpty ? 0 : raAnchorScenesSection,
          ),
        ],
        child: _Guide(tab: widget.tab),
      );
}

class _Guide extends ConsumerWidget {
  const _Guide({required this.tab});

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
    final query = ref.watch(raAnchorQueryProvider);
    // One search serves every tab: each says whether to look there.
    final counts = query.trim().isEmpty
        ? null
        : ref.watch(raAnchorIndexProvider).valueOrNull?.countsOf(query);
    String labelOf(RaAnchorTab tab) => i18n.t('ra_anchor.tab.${tab.name}');
    void open(RaAnchorTab tab) => context.replace(raAnchorTabPath(tab));

    return RdToolPage(
      title: i18n.t(raAnchorSeason.titleKey),
      backTooltip: i18n.t('kit.back'),
      backFallback: raTool.path,
      scrollable: false,
      headerBottom: RaBrowseHeader(
        seasons: RaSeasonSwitch.maybeOf(ref, current: raAnchorSeason.id),
        tabs: RaTabBar(
          season: raAnchorSeason.id,
          tabs: RaAnchorTab.values,
          selected: tab,
          labelOf: labelOf,
          counts: counts,
          onOpen: open,
        ),
        search: const _Search(),
      ),
      child: RaAnchorLoaded(
        builder: (index) => switch (tab) {
          _ when counts?[tab] == 0 => RaNoMatches(
              season: raAnchorSeason.id,
              tabs: RaAnchorTab.values,
              counts: counts!,
              labelOf: labelOf,
              onOpen: open,
              i18n: i18n,
            ),
          RaAnchorTab.items => RaAnchorItemsTab(index: index),
          RaAnchorTab.recipes => RaAnchorRecipesTab(index: index),
          RaAnchorTab.buildings => RaAnchorBuildingsTab(index: index),
          RaAnchorTab.shops => RaAnchorShopsTab(index: index),
          RaAnchorTab.animals => RaAnchorAnimalsTab(index: index),
          RaAnchorTab.energy => RaAnchorEnergyTab(index: index),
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
      hintText: ref.watch(i18nProvider).t('ra.search'),
      onChanged: _set,
      onCleared: () => _set(''),
    );
  }
}
