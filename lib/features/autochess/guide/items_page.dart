import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/packs/autochess.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import 'guide_filter.dart';
import 'guide_lookup.dart';
import 'guide_page.dart';
import 'guide_widgets.dart';

/// Equipment and arts of a season, by tier.
class AutochessItemsPage extends ConsumerWidget {
  const AutochessItemsPage({required this.seasonId, this.itemId, super.key});

  final String seasonId;

  /// The item the address names.
  final String? itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return GuideSeason(
      seasonId: seasonId,
      linkedId: itemId,
      open: (context, season, id) => switch (season.itemById(id)) {
        final item? => () => _showItemSheet(context, season, item),
        null => null,
      },
      builder: (season, {required isLinkUnknown}) {
        final items = season.items;
        return GuideList<AutochessItem>(
          listId: '$seasonId/items',
          entries: items,
          facets: [
            GuideFacet(
              id: 'tier',
              label: i18n.t('autochess.facet.tier'),
              options: guideTierOptions(i18n, items.map((e) => e.tier)),
              valuesOf: (item) => ['${item.tier}'],
            ),
            GuideFacet(
              id: 'kind',
              label: i18n.t('autochess.facet.kind'),
              options: [
                for (final kind in const [
                  AutochessItemKind.equipment,
                  AutochessItemKind.magic,
                ])
                  if (items.any((item) => item.kind == kind))
                    (kind.name, i18n.t('autochess.item.kind.${kind.name}')),
              ],
              valuesOf: (item) => [item.kind.name],
            ),
            if (items.any((item) => item.fuseWithId != null))
              GuideFacet(
                id: 'fuse',
                label: i18n.t('autochess.item.fuse'),
                options: [
                  ('yes', i18n.t('autochess.item.fuses')),
                  ('no', i18n.t('autochess.item.fusesNot')),
                ],
                valuesOf: (item) => [item.fuseWithId == null ? 'no' : 'yes'],
              ),
          ],
          textOf: (item) => '${item.name}\n${item.text}\n${item.goldenText}',
          searchHint: i18n.t('autochess.item.search'),
          tileHeight: _ItemTile.heightOf,
          tileBuilder: (context, item) => _ItemTile(
            item: item,
            i18n: i18n,
            onTap: () => _showItemSheet(context, season, item),
          ),
          isLinkUnknown: isLinkUnknown,
        );
      },
    );
  }
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({
    required this.item,
    required this.i18n,
    required this.onTap,
  });

  final AutochessItem item;
  final NexusI18n i18n;
  final VoidCallback onTap;

  static double heightOf(BuildContext context) =>
      GuideTile.padding.vertical +
      2 +
      guideLines(context, GuideTileText.title) +
      4 +
      guideLines(context, GuideTileText.line) +
      4 +
      guideLines(context, GuideTileText.body, 3);

  @override
  Widget build(BuildContext context) => GuideTile(
        key: ValueKey('autochess-item-${item.id}'),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: GuideTileText(item.name, style: GuideTileText.title),
                ),
                const SizedBox(width: 6),
                GuideTierBadge(tier: item.tier, i18n: i18n),
              ],
            ),
            const SizedBox(height: 4),
            GuideTileText(
              [
                if (item.kind != AutochessItemKind.other)
                  i18n.t('autochess.item.kind.${item.kind.name}'),
                _price(i18n, item),
                if (item.fuseWithId != null) i18n.t('autochess.item.fuses'),
              ].join(' · '),
              style: GuideTileText.line,
            ),
            const SizedBox(height: 4),
            GuideTileText(
              autochessPlainText(item.text),
              style: GuideTileText.body,
              maxLines: 3,
            ),
          ],
        ),
      );
}

String _price(NexusI18n i18n, AutochessItem item) => !item.inShop
    ? i18n.t('autochess.item.notInShop')
    : switch (item.price) {
        final price? => i18n.t('autochess.funds', {'count': price}),
        null => i18n.t('autochess.item.noPrice'),
      };

Future<void> _showItemSheet(
  BuildContext context,
  AutochessSeason season,
  AutochessItem item,
) =>
    showGuideSheet(
      context,
      builder: (_) => _ItemSheet(season: season, item: item),
    );

class _ItemSheet extends ConsumerWidget {
  const _ItemSheet({required this.season, required this.item});

  final AutochessSeason season;
  final AutochessItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    void open(String location) => Navigator.of(context).pop(location);
    Widget itemLink(AutochessItem other, {String? note}) => GuideLink(
          key: ValueKey('autochess-item-link-${other.id}'),
          label: other.name,
          note: note,
          onTap: () => open(autochessItemPath(season.info.id, other.id)),
        );
    AutochessItem? itemOf(String? id) =>
        id == null ? null : season.itemById(id);

    final bondId = item.damaztiBondId;
    final bond = bondId == null ? null : season.bondById(bondId);
    final damazti = season.damazti;
    final partner = itemOf(item.fuseWithId);
    final result = itemOf(item.fuseResultId);
    // The two that fuse into this one.
    final parts = [
      for (final other in season.items)
        if (other.fuseResultId == item.id) other,
    ];

    return GuideSheet(
      title: item.name,
      season: season,
      i18n: i18n,
      pills: [
        GuideTierBadge(tier: item.tier, i18n: i18n),
        Text(
          [
            if (item.kind != AutochessItemKind.other)
              i18n.t('autochess.item.kind.${item.kind.name}'),
            _price(i18n, item),
          ].join(' · '),
          style: RdText.small,
        ),
      ],
      children: [
        if (item.goldenText.isEmpty)
          GuideText(item.text)
        else
          LayoutBuilder(
            builder: (context, constraints) => RdAutoGrid(
              columns: constraints.maxWidth < 460 ? 1 : 2,
              gap: 8,
              children: [
                _FormText(
                  title: i18n.t('autochess.item.normal'),
                  text: item.text,
                ),
                _FormText(
                  title: i18n.t('autochess.item.golden'),
                  text: item.goldenText,
                  isGolden: true,
                ),
              ],
            ),
          ),
        if (item.goldenText.isNotEmpty) ...[
          const SizedBox(height: 8),
          GuideNote(i18n.t('autochess.item.goldenNote')),
        ],
        if (partner != null && result != null)
          GuideBlock(
            title: i18n.t('autochess.item.fuse'),
            children: [
              GuideLinkGrid(
                children: [
                  itemLink(
                    partner,
                    note: i18n.t('autochess.item.fusePartner'),
                  ),
                  itemLink(result, note: i18n.t('autochess.item.fuseResult')),
                ],
              ),
            ],
          ),
        if (parts.isNotEmpty)
          GuideBlock(
            title: i18n.t('autochess.item.fusedFrom'),
            children: [
              GuideLinkGrid(
                children: [for (final part in parts) itemLink(part)],
              ),
            ],
          ),
        if (bond != null && damazti != null)
          GuideBlock(
            title: i18n.t('autochess.item.damazti', {'item': damazti.name}),
            children: [
              GuideNote(
                i18n.t('autochess.item.damaztiNote', {'item': damazti.name}),
              ),
              GuideLinkGrid(
                children: [
                  GuideLink(
                    key: ValueKey('autochess-item-bond-${bond.id}'),
                    label: bond.name,
                    note: i18n.t('autochess.bond.kind.${bond.kind.name}'),
                    onTap: () =>
                        open(autochessBondPath(season.info.id, bond.id)),
                  ),
                  itemLink(damazti),
                ],
              ),
            ],
          ),
      ],
    );
  }
}

class _FormText extends StatelessWidget {
  const _FormText({
    required this.title,
    required this.text,
    this.isGolden = false,
  });

  final String title;
  final String text;
  final bool isGolden;

  @override
  Widget build(BuildContext context) => RdInset(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: isGolden ? RdColors.gold : RdColors.text2,
              ),
            ),
            const SizedBox(height: 6),
            GuideText(text, style: GuideText.smallStyle),
          ],
        ),
      );
}
