import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/level_ref.dart';
import '../../../domain/packs/ra_sand.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../shared/region_async.dart';
import '../../stages/stage_detail_body.dart';
import 'ra_sand_providers.dart';
import 'ra_sand_routes.dart';
import 'ra_sand_widgets.dart';

/// `/tools/ra/sand/sites/:siteId`: the map and the enemies of a site in the
/// shared stage view, below a bar with what the site gives.
class RaSandSiteScreen extends ConsumerWidget {
  const RaSandSiteScreen({required this.siteId, super.key});

  static const routeName = 'ra-sand-site';

  final String siteId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final catalogue = ref.watch(raSandCatalogueProvider);
    final regions = ref.watch(raSandRegionsProvider);
    final site = regions.valueOrNull?.site(siteId);
    final fallback = raSandPath(RaSandTab.sites);
    if (site != null && catalogue.hasValue) {
      return Scaffold(
        backgroundColor: RdColors.bg,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Bar(
              catalogue: catalogue.requireValue,
              site: site,
              i18n: i18n,
            ),
            Expanded(
              // The bar already keeps clear of the status bar.
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: StageDetailBody(
                  source: LevelSource(
                    LevelRef(levelId: site.levelId, title: site.name),
                  ),
                  onBack: () => toolBack(context, fallback: fallback),
                ),
              ),
            ),
          ],
        ),
      );
    }
    final failed = regions.hasError ? regions : catalogue;
    return RdToolPage(
      title: i18n.t('ra_sand.tab.sites'),
      backTooltip: i18n.t('kit.back'),
      backFallback: fallback,
      child: failed.orLoading.when(
        skipLoadingOnReload: true,
        loading: () => RdToolLoading(i18n: i18n),
        error: (error, _) => ToolFailureView(
          i18n: i18n,
          error: error,
          onRetry: () => ref
            ..invalidate(raSandCatalogueOfProvider)
            ..invalidate(raSandRegionsOfProvider),
        ),
        data: (_) => regions.hasValue
            ? RdStatePanel(
                kind: RdStateKind.empty,
                title: i18n.t('ra_sand.missing'),
              )
            : RdToolLoading(i18n: i18n),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.catalogue, required this.site, required this.i18n});

  final RaSandCatalogue catalogue;
  final RaSandSite site;
  final NexusI18n i18n;

  Future<void> _openInfo(BuildContext context) async {
    final itemId = await showRdSheet<String>(
      context: context,
      builder: (_) => _SiteSheet(site: site),
    );
    if (itemId != null && context.mounted) {
      await context.push(raSandItemPath(itemId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = context.rdLayout == RdLayout.compact;
    return Container(
      padding: compact
          ? const EdgeInsets.fromLTRB(16, 10, 16, 8)
          : const EdgeInsets.fromLTRB(24, 12, 32, 10),
      color: RdColors.surface1,
      child: SafeArea(
        bottom: false,
        child: Row(
          children: [
            Expanded(
              child: site.rewards.isEmpty
                  ? const SizedBox.shrink()
                  : RdScrollStrip(
                      background: RdColors.surface1,
                      child: Row(
                        children: [
                          for (final (index, id) in site.rewards.indexed) ...[
                            if (index > 0) const SizedBox(width: 6),
                            RaSandItemChip(catalogue: catalogue, itemId: id),
                          ],
                        ],
                      ),
                    ),
            ),
            const SizedBox(width: 10),
            RdButton(
              key: const ValueKey('ra-sand-site-info'),
              label: i18n.t('ra_sand.site.info'),
              icon: Icons.article_outlined,
              height: 44,
              onPressed: () => _openInfo(context),
            ),
          ],
        ),
      ),
    );
  }
}

/// The site's text, cost, rewards and resource nodes; closes with the item
/// that was picked.
class _SiteSheet extends ConsumerWidget {
  const _SiteSheet({required this.site});

  final RaSandSite site;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final catalogue = ref.watch(raSandCatalogueProvider).valueOrNull;
    if (catalogue == null) {
      return RdToolLoading(i18n: i18n);
    }
    void open(String itemId) => Navigator.of(context).pop(itemId);
    return RdSheetFrame(
      title: site.name,
      closeLabel: i18n.t('kit.viewer.close'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (site.isTraining) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: RdPill(label: i18n.t('ra_sand.site.training')),
            ),
            const SizedBox(height: 8),
          ],
          if (site.text.isNotEmpty) RaSandText(site.text),
          const SizedBox(height: 10),
          RaSandFacts([
            (i18n.t('ra_sand.site.cost'), '${site.cost}'),
            if (site.raidCost != site.cost)
              (i18n.t('ra_sand.site.raidCost'), '${site.raidCost}'),
          ]),
          const SizedBox(height: 6),
          if (site.rewards.isNotEmpty)
            RaSandBlock(
              label: i18n.t('ra_sand.site.rewards'),
              child: RaSandChips.items(catalogue, site.rewards, onOpen: open),
            ),
          if (site.chances.isNotEmpty)
            RaSandBlock(
              label: i18n.t('ra_sand.site.chances'),
              child: RaSandChips.items(catalogue, site.chances, onOpen: open),
            ),
          _Nodes(catalogue: catalogue, site: site, i18n: i18n, onOpen: open),
        ],
      ),
    );
  }
}

/// The resource nodes on the map with what each gives.
class _Nodes extends ConsumerWidget {
  const _Nodes({
    required this.catalogue,
    required this.site,
    required this.i18n,
    required this.onOpen,
  });

  final RaSandCatalogue catalogue;
  final RaSandSite site;
  final NexusI18n i18n;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // A map that cannot be read says so in the view behind the sheet.
    final counts = ref.watch(raSandNodesProvider(site.levelId)).valueOrNull;
    if (counts == null || counts.isEmpty) {
      return const SizedBox.shrink();
    }
    final names = ref.watch(raSandNamesProvider);
    return RaSandBlock(
      label: i18n.t('ra_sand.site.nodes'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final node in catalogue.nodes)
            if (counts[node.sourceId] case final count?)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${names.trap(node.sourceId)}  '
                      '${i18n.t('ra_sand.site.places', {'count': count})}',
                      style: RaSandText.body.copyWith(color: RdColors.text),
                    ),
                    const Icon(
                      Icons.arrow_forward,
                      size: 14,
                      color: RdColors.text3,
                    ),
                    RaSandItemChip(
                      catalogue: catalogue,
                      itemId: node.itemId,
                      trailing: '×${node.count}',
                      onOpen: onOpen,
                    ),
                  ],
                ),
              ),
          Text(
            i18n.t('ra_sand.site.nodesNote'),
            style: RdText.small.copyWith(height: 1.45),
          ),
        ],
      ),
    );
  }
}
