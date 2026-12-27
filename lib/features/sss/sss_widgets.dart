import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/events.dart';
import '../../domain/packs/tower.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/rich_description.dart';
import '../../ui/nexus_media.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../enemies/enemy_widgets.dart';
import '../events/events_providers.dart';
import '../events/events_widgets.dart';
import '../operators/operators_common.dart';
import '../shared/number_format.dart';
import 'sss_providers.dart';
import 'sss_tool.dart';
import 'sss_view.dart';

/// A text of the mode with its colours: `<color=...>` headings, raised
/// values (`<@ba.vup>`) and item names (`<@lv.item>`).
class SssText extends StatelessWidget {
  const SssText(this.text, {this.style, super.key});

  final String text;
  final TextStyle? style;

  static const _style = TextStyle(
    fontSize: 13,
    height: 1.55,
    color: RdColors.text,
  );

  @override
  Widget build(BuildContext context) {
    return RichTextContent(
      segments: parseRichMarkup(
        text,
        highlightFamilies: const {'ba', 'lv'},
        colors: true,
      ),
      style: style ?? _style,
    );
  }
}

/// The unreleased badge with this tool's explanation.
class SssUnreleasedBadge extends StatelessWidget {
  const SssUnreleasedBadge({
    required this.source,
    required this.i18n,
    super.key,
  });

  final String source;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => UnreleasedBadge(
        label: unreleasedLabel(i18n, source),
        tooltip: i18n.t(
          'sss.unreleased.description',
          {'source': source.toUpperCase()},
        ),
      );
}

/// A group's title with the number of its entries and a line on what it is.
class SssGroupTitle extends StatelessWidget {
  const SssGroupTitle({
    required this.title,
    this.count,
    this.note,
    super.key,
  });

  final String title;
  final int? count;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final count = this.count;
    final note = this.note;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Flexible(child: RdHeading(title)),
              if (count != null) ...[
                const SizedBox(width: 8),
                Text('$count', style: RdText.muted),
              ],
            ],
          ),
          if (note != null) ...[
            const SizedBox(height: 3),
            Text(note, style: RdText.small),
          ],
        ],
      ),
    );
  }
}

/// A rewarded item with its name, opening the item's page.
class SssRewardChip extends ConsumerWidget {
  const SssRewardChip({required this.reward, this.onOpen, super.key});

  final TowerReward reward;

  /// See [EventLinkBox.onOpen].
  final ValueChanged<String>? onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return EventRewardChip(
      reward: EventReward(
        type: 'MATERIAL',
        id: reward.itemId,
        count: reward.count,
      ),
      lookup: EventsLookup(items: ref.watch(sssLookupProvider).items),
      i18n: ref.watch(i18nProvider),
      dense: true,
      onOpen: onOpen,
    );
  }
}

/// An item's icon and count alone, for the rows that repeat the same two
/// items; the name is in the tooltip.
class SssItemCount extends ConsumerWidget {
  const SssItemCount({
    required this.itemId,
    required this.min,
    int? max,
    super.key,
  }) : max = max ?? min;

  final String itemId;
  final int min;
  final int max;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = ref.watch(sssLookupProvider).items[itemId];
    final name = item?.name ?? itemId;
    final count = min == max
        ? formatWholeNumber(min)
        : '${formatWholeNumber(min)}–${formatWholeNumber(max)}';
    return Tooltip(
      message: name,
      excludeFromSemantics: true,
      child: Semantics(
        label: '$name ×$count',
        excludeSemantics: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ItemIcon(
              itemId: itemId,
              iconId: item?.iconId,
              name: name,
              size: 26,
            ),
            const SizedBox(width: 4),
            Text(
              '×$count',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: RdColors.text2,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A card with an outline that opens [target].
class SssTile extends StatelessWidget {
  const SssTile({required this.child, required this.onTap, super.key});

  final Widget child;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(RdRadii.tile);
    return Semantics(
      button: true,
      child: Material(
        color: RdColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: const BorderSide(color: RdColors.line2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.all(12), child: child),
        ),
      ),
    );
  }
}

/// The picture of an area: its boss, or the tool's icon for one without.
class SssTowerIcon extends ConsumerWidget {
  const SssTowerIcon({required this.tower, required this.size, super.key});

  /// Null for a retired area.
  final Tower? tower;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bossId = tower?.bossId;
    if (bossId != null) {
      return EnemyPortrait(
        enemyId: bossId,
        size: size,
        code: ref.watch(sssLookupProvider).enemyCodes[bossId],
      );
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: RdColors.portrait,
        borderRadius: BorderRadius.circular(size * 0.2),
      ),
      child: Icon(
        tower == null ? Icons.lock_clock_outlined : Icons.school_outlined,
        size: size * 0.45,
        color: RdColors.text3,
      ),
    );
  }
}

/// An area in a list, opening its page.
class SssTowerTile extends ConsumerWidget {
  const SssTowerTile({
    required this.tower,
    this.seasons = const [],
    this.returning = false,
    super.key,
  });

  final Tower tower;

  /// The seasons it was or is part of.
  final List<TowerSeason> seasons;

  /// An earlier season had it already.
  final bool returning;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final source = tower.unreleasedSource;
    final numbers = [
      for (final season in seasons)
        if (season.unreleasedSource == source) season.number,
    ]..sort();
    return SssTile(
      onTap: () => context.push(sssTowerPath(tower.id)),
      child: Row(
        children: [
          SssTowerIcon(tower: tower, size: 56),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  tower.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: RdText.sectionTitle,
                ),
                if (tower.client.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    tower.client,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: RdText.small,
                  ),
                ],
                if (source != null || returning || numbers.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (source != null)
                        SssUnreleasedBadge(source: source, i18n: i18n),
                      if (returning)
                        RdPill(
                          label: i18n.t('sss.area.returning'),
                          fontSize: 11,
                        ),
                      if (numbers.isNotEmpty)
                        RdPill(
                          label: i18n.t(
                            'sss.season.numbers',
                            {'numbers': numbers.join(', ')},
                          ),
                          fontSize: 11,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 6),
          const Icon(Icons.chevron_right, size: 20, color: RdColors.text3),
        ],
      ),
    );
  }
}

/// A leader card with its two auxiliary modules, all their text shown.
class SssCardView extends ConsumerWidget {
  const SssCardView({required this.card, super.key});

  final TowerCard card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final source = card.unreleasedSource;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(card.name, style: RdText.sectionTitle),
            if (source != null) SssUnreleasedBadge(source: source, i18n: i18n),
          ],
        ),
        const SizedBox(height: 6),
        SssText(card.description),
        if (card.modules.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(i18n.t('sss.card.components'), style: RdText.small),
          const SizedBox(height: 6),
          for (final (index, module) in card.modules.indexed) ...[
            if (index > 0) const SizedBox(height: 8),
            SssModuleBox(module: module),
          ],
        ],
      ],
    );
  }
}

/// A card's module or a curse card: name and effect in an inner box.
class SssModuleBox extends StatelessWidget {
  const SssModuleBox({required this.module, super.key});

  final TowerModule module;

  @override
  Widget build(BuildContext context) {
    return RdInset(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            module.name,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: RdColors.text,
            ),
          ),
          const SizedBox(height: 4),
          SssText(module.description),
        ],
      ),
    );
  }
}

/// The name of an area the game no longer lists.
String sssRetiredName(NexusI18n i18n, String towerId) =>
    i18n.t('sss.retired.name', {'n': towerNumberOf(towerId)});

/// The most of each token the floors give, with what the tables do not say
/// about it.
class SssCaps extends ConsumerWidget {
  const SssCaps({required this.data, super.key});

  final TowerData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return EventSection(
      title: i18n.t('sss.caps.title'),
      note: i18n.t('sss.caps.note'),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final cap in data.rules.caps) SssRewardChip(reward: cap),
        ],
      ),
    );
  }
}
