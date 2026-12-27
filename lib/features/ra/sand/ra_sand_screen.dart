import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/packs/ra_sand.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../shared/region_async.dart';
import '../ra_season_switch.dart';
import '../ra_tool.dart';
import 'ra_sand_crafts_tab.dart';
import 'ra_sand_dishes_tab.dart';
import 'ra_sand_encounters_tab.dart';
import 'ra_sand_foes_tabs.dart';
import 'ra_sand_items_tab.dart';
import 'ra_sand_merits_tab.dart';
import 'ra_sand_providers.dart';
import 'ra_sand_rift_tab.dart';
import 'ra_sand_routes.dart';
import 'ra_sand_season.dart';
import 'ra_sand_shop_tab.dart';
import 'ra_sand_sites_tab.dart';
import 'ra_sand_tech_tab.dart';
import 'ra_sand_weather_tab.dart';
import 'ra_sand_widgets.dart';

/// `/tools/ra/sand?tab=`: the guide to Tales Within the Sand. One search
/// goes over all of its tabs; while it is used, each says how much it has.
class RaSandScreen extends ConsumerStatefulWidget {
  const RaSandScreen({this.tab = RaSandTab.items, super.key});

  static const routeName = 'ra-sand';

  /// The page keeps the open tab in its address, so a link to it and the way
  /// back from an entry both lead there.
  final RaSandTab tab;

  @override
  ConsumerState<RaSandScreen> createState() => _RaSandScreenState();
}

class _RaSandScreenState extends ConsumerState<RaSandScreen> {
  late final TextEditingController _query;

  @override
  void initState() {
    super.initState();
    _query = TextEditingController(text: ref.read(raSandQueryProvider));
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _openTab(RaSandTab tab) => context.replace(raSandPath(tab));

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    for (final provider in raSandFilterProviders) {
      ref.watch(provider.select((_) => null));
    }
    final counts = _counts();
    final catalogue = ref.watch(raSandCatalogueProvider);
    final switcher = RaSeasonSwitch.maybeOf(ref, current: raSandSeason.id);

    return RdToolPage(
      title: i18n.t(raSandSeason.titleKey),
      backTooltip: i18n.t('kit.back'),
      backFallback: raTool.path,
      scrollable: false,
      headerBottom: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (switcher != null) ...[switcher, const SizedBox(height: 8)],
          RdSearchField(
            key: const ValueKey('ra-sand-search'),
            controller: _query,
            hintText: i18n.t('ra_sand.search'),
            onChanged: (text) =>
                ref.read(raSandQueryProvider.notifier).state = text,
          ),
          const SizedBox(height: 8),
          _TabBar(
            selected: widget.tab,
            counts: counts,
            i18n: i18n,
            onOpen: _openTab,
          ),
        ],
      ),
      child: catalogue.orLoading.when(
        skipLoadingOnReload: true,
        loading: () => _top(RdToolLoading(i18n: i18n)),
        error: (error, _) => _top(
          ToolFailureView(
            i18n: i18n,
            error: error,
            onRetry: () => ref.invalidate(raSandCatalogueOfProvider),
          ),
        ),
        data: (catalogue) => counts?[widget.tab] == 0
            ? _NoMatches(
                i18n: i18n,
                counts: counts!,
                onOpen: _openTab,
              )
            : _tab(i18n, catalogue),
      ),
    );
  }

  /// The matches of every tab; null while nothing is searched for. The
  /// parts are read for it, also those whose tab was never open.
  Map<RaSandTab, int?>? _counts() {
    final search = ref.watch(raSandSearchProvider);
    if (search == null || search.isEmpty) {
      return null;
    }
    final regions = ref.watch(raSandRegionsProvider).valueOrNull;
    final events = ref.watch(raSandEventsProvider).valueOrNull;
    final rift = ref.watch(raSandRiftProvider).valueOrNull;
    return {
      for (final tab in RaSandTab.values)
        tab: search.count(tab, regions: regions, events: events, rift: rift),
    };
  }

  Widget _tab(NexusI18n i18n, RaSandCatalogue catalogue) {
    return switch (widget.tab) {
      RaSandTab.items => const RaSandItemsTab(),
      RaSandTab.dishes => const RaSandDishesTab(),
      RaSandTab.crafts => const RaSandCraftsTab(),
      RaSandTab.sites => _part(
          i18n,
          ref.watch(raSandRegionsProvider),
          () => ref.invalidate(raSandRegionsOfProvider),
          (regions) => RaSandSitesTab(regions: regions),
        ),
      RaSandTab.enemies => _part(
          i18n,
          ref.watch(raSandRegionsProvider),
          () => ref.invalidate(raSandRegionsOfProvider),
          (regions) => RaSandFoesTab(regions: regions),
        ),
      RaSandTab.raids => _part(
          i18n,
          ref.watch(raSandRegionsProvider),
          () => ref.invalidate(raSandRegionsOfProvider),
          (regions) => RaSandRaidsTab(regions: regions),
        ),
      RaSandTab.weather => _part(
          i18n,
          ref.watch(raSandEventsProvider),
          () => ref.invalidate(raSandEventsOfProvider),
          (events) => RaSandWeatherTab(events: events),
        ),
      RaSandTab.encounters => _part(
          i18n,
          ref.watch(raSandEventsProvider),
          () => ref.invalidate(raSandEventsOfProvider),
          (events) => RaSandEncountersTab(events: events),
        ),
      RaSandTab.techs => const RaSandTechTab(),
      RaSandTab.merits => const RaSandMeritsTab(),
      RaSandTab.rift => _part(
          i18n,
          ref.watch(raSandRiftProvider),
          () => ref.invalidate(raSandRiftOfProvider),
          (rift) => RaSandRiftTab(rift: rift),
        ),
      RaSandTab.shop => const RaSandShopTab(),
    };
  }

  /// A tab over a part of its own.
  Widget _part<T extends RaSandPart>(
    NexusI18n i18n,
    AsyncValue<T> part,
    VoidCallback onRetry,
    Widget Function(T part) builder,
  ) =>
      part.orLoading.when(
        skipLoadingOnReload: true,
        loading: () => _top(RdToolLoading(i18n: i18n)),
        error: (error, _) => _top(
          ToolFailureView(i18n: i18n, error: error, onRetry: onRetry),
        ),
        data: builder,
      );

  Widget _top(Widget child) =>
      Align(alignment: Alignment.topCenter, child: child);
}

/// The tabs as one row of chips; it scrolls where they do not all fit.
class _TabBar extends StatefulWidget {
  const _TabBar({
    required this.selected,
    required this.counts,
    required this.i18n,
    required this.onOpen,
  });

  final RaSandTab selected;
  final Map<RaSandTab, int?>? counts;
  final NexusI18n i18n;
  final ValueChanged<RaSandTab> onOpen;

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

  /// A link can open a tab whose chip starts off the edge of the window.
  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chip = _selected.currentContext;
      if (chip != null && chip.mounted) {
        Scrollable.ensureVisible(chip, alignment: 0.5);
      }
    });
  }

  @override
  Widget build(BuildContext context) => RdScrollStrip(
        background: RdColors.surface1,
        child: Row(
          children: [
            for (final tab in RaSandTab.values) ...[
              if (tab != RaSandTab.values.first) const SizedBox(width: 6),
              KeyedSubtree(
                key: tab == widget.selected ? _selected : null,
                child: Opacity(
                  opacity: widget.counts?[tab] == 0 ? 0.45 : 1,
                  child: RdChip(
                    key: ValueKey('ra-sand-tab-${tab.name}'),
                    label: raSandTabLabel(widget.i18n, tab, widget.counts),
                    selected: tab == widget.selected,
                    height: 40,
                    onPressed: tab == widget.selected
                        ? null
                        : () => widget.onOpen(tab),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
}

String raSandTabLabel(
  NexusI18n i18n,
  RaSandTab tab, [
  Map<RaSandTab, int?>? counts,
]) {
  final name = i18n.t('ra_sand.tab.${tab.name}');
  final count = counts?[tab];
  return count == null ? name : '$name $count';
}

/// The open tab has nothing for the search: where there is something.
class _NoMatches extends StatelessWidget {
  const _NoMatches({
    required this.i18n,
    required this.counts,
    required this.onOpen,
  });

  final NexusI18n i18n;
  final Map<RaSandTab, int?> counts;
  final ValueChanged<RaSandTab> onOpen;

  @override
  Widget build(BuildContext context) {
    final others = [
      for (final tab in RaSandTab.values)
        if ((counts[tab] ?? 0) > 0) tab,
    ];
    return SingleChildScrollView(
      padding: EdgeInsets.only(bottom: raSandListEnd(context)),
      child: Column(
        children: [
          RdStatePanel(
            kind: RdStateKind.empty,
            title: i18n.t('ra_sand.empty'),
            message: others.isEmpty ? null : i18n.t('ra_sand.elsewhere'),
          ),
          if (others.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              children: [
                for (final tab in others)
                  RdChip(
                    key: ValueKey('ra-sand-elsewhere-${tab.name}'),
                    label: raSandTabLabel(i18n, tab, counts),
                    onPressed: () => onOpen(tab),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
