import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/packs/ra_sand.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../shared/region_async.dart';
import '../ra_browse.dart';
import '../ra_season_switch.dart';
import '../ra_tool.dart';
import 'ra_sand_challenges_tab.dart';
import 'ra_sand_crafts_tab.dart';
import 'ra_sand_dishes_tab.dart';
import 'ra_sand_encounters_tab.dart';
import 'ra_sand_foes_tabs.dart';
import 'ra_sand_items_tab.dart';
import 'ra_sand_logistics_tab.dart';
import 'ra_sand_merits_tab.dart';
import 'ra_sand_providers.dart';
import 'ra_sand_races_tab.dart';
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
    // A link of a tab can end the search.
    ref.listen(raSandQueryProvider, (_, query) {
      if (_query.text != query) {
        _query.text = query;
      }
    });
    final counts = _counts(i18n);
    final catalogue = ref.watch(raSandCatalogueProvider);
    String labelOf(RaSandTab tab) => i18n.t('ra_sand.tab.${tab.name}');

    return RdToolPage(
      title: i18n.t(raSandSeason.titleKey),
      backTooltip: i18n.t('kit.back'),
      backFallback: raTool.path,
      scrollable: false,
      headerBottom: RaBrowseHeader(
        seasons: RaSeasonSwitch.maybeOf(ref, current: raSandSeason.id),
        tabs: RaTabBar(
          season: raSandSeason.id,
          tabs: RaSandTab.values,
          selected: widget.tab,
          labelOf: labelOf,
          counts: counts,
          onOpen: _openTab,
        ),
        search: RdSearchField(
          key: const ValueKey('ra-sand-search'),
          controller: _query,
          hintText: i18n.t('ra.search'),
          onChanged: (text) =>
              ref.read(raSandQueryProvider.notifier).state = text,
        ),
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
            ? RaNoMatches(
                season: raSandSeason.id,
                tabs: RaSandTab.values,
                counts: counts!,
                labelOf: labelOf,
                onOpen: _openTab,
                i18n: i18n,
              )
            : _tab(i18n, catalogue),
      ),
    );
  }

  /// The matches of every tab; null while nothing is searched for. The
  /// parts are read for it, also those whose tab was never open.
  Map<RaSandTab, int?>? _counts(NexusI18n i18n) {
    final search = ref.watch(raSandSearchProvider);
    if (search == null || search.isEmpty) {
      return null;
    }
    final regions = ref.watch(raSandRegionsProvider).valueOrNull;
    final events = ref.watch(raSandEventsProvider).valueOrNull;
    final rift = ref.watch(raSandRiftProvider).valueOrNull;
    return {
      for (final tab in RaSandTab.values)
        tab: search.count(
          tab,
          regions: regions,
          events: events,
          rift: rift,
          className: (id) => raSandProfession(i18n, id),
        ),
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
      RaSandTab.challenges => _part(
          i18n,
          ref.watch(raSandRegionsProvider),
          () => ref.invalidate(raSandRegionsOfProvider),
          (regions) => RaSandChallengesTab(regions: regions),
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
      RaSandTab.races => const RaSandRacesTab(),
      RaSandTab.logistics => const RaSandLogisticsTab(),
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
