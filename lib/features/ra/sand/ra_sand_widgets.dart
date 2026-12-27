import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../data_sources/image_source.dart';
import '../../../domain/packs/ra_sand.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../services/rich_description.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../../widgets/cached_image.dart';
import '../../enemies/enemy_widgets.dart';
import 'ra_sand_effects.dart';
import 'ra_sand_links.dart';
import 'ra_sand_providers.dart';
import 'ra_sand_routes.dart';
import 'ra_sand_search.dart';

/// A text of the game with its colours. Names in angle brackets stay as they
/// are.
class RaSandText extends StatelessWidget {
  const RaSandText(this.text, {this.style = body, super.key});

  final String text;
  final TextStyle style;

  static const body = TextStyle(
    fontSize: 13,
    height: 1.55,
    color: RdColors.text2,
  );

  /// The story text below what an entry does.
  static const story = TextStyle(
    fontSize: 12,
    height: 1.55,
    color: RdColors.text3,
  );

  @override
  Widget build(BuildContext context) => RichTextContent(
        segments: parseRichMarkup(
          text,
          colors: true,
          highlightFamilies: const {'ba', 'lv', 'cc'},
        ),
        style: style,
      );
}

/// [text] on as few lines as it fits, for texts that end in an ellipsis.
String raSandOneLine(String text) =>
    raSandPlain(text).replaceAll(RegExp(r'\s*\n\s*'), ' ');

/// Space below the last entry of a list that runs to the window's edge.
double raSandListEnd(BuildContext context) =>
    context.rdLayout == RdLayout.compact ? 24 : 48;

/// The colours the game gives the rarities of these items.
Color raSandRarityColor(int rarity) => switch (rarity) {
      1 => const Color(0xFFCBCBCB),
      2 => const Color(0xFFD2DC7A),
      3 => const Color(0xFF94BBCC),
      4 => const Color(0xFFC89DD1),
      5 => const Color(0xFFFFD02D),
      _ => RdColors.text3,
    };

IconData raSandTypeIcon(RaSandItemType type) => switch (type) {
      RaSandItemType.buildingMaterial => Icons.forest_outlined,
      RaSandItemType.special => Icons.water_drop_outlined,
      RaSandItemType.foodMaterial => Icons.egg_outlined,
      RaSandItemType.food => Icons.ramen_dining_outlined,
      RaSandItemType.drink => Icons.local_drink_outlined,
      RaSandItemType.building => Icons.house_siding_outlined,
      RaSandItemType.tactical => Icons.handyman_outlined,
      RaSandItemType.animal => Icons.cruelty_free_outlined,
      RaSandItemType.insect => Icons.pest_control_outlined,
      RaSandItemType.keepsake => Icons.map_outlined,
      RaSandItemType.currency => Icons.toll_outlined,
      RaSandItemType.other => Icons.inventory_2_outlined,
    };

/// What stands for an item. There are no pictures of the season's items to
/// load, so it is the sign of its kind in the colour of its rarity; a
/// building or tactical item shows the portrait of its device.
class RaSandItemIcon extends StatelessWidget {
  const RaSandItemIcon({
    required this.item,
    this.trapId = '',
    this.size = 40,
    super.key,
  });

  final RaSandItem? item;
  final String trapId;
  final double size;

  @override
  Widget build(BuildContext context) {
    final type = item?.type ?? RaSandItemType.other;
    final color = raSandRarityColor(item?.rarity ?? 0);
    final sign = Center(
      child: Icon(raSandTypeIcon(type), size: size * 0.52, color: color),
    );
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: RdColors.surface3,
        borderRadius: BorderRadius.circular(size < 32 ? 6 : 9),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: trapId.isEmpty
          ? sign
          : CachedImage(
              kind: CachedImageKind.portrait,
              id: trapId,
              size: size - 2,
              shape: BoxShape.rectangle,
              borderRadius: BorderRadius.zero,
              fit: BoxFit.cover,
              placeholder: sign,
            ),
    );
  }
}

/// The device whose portrait [itemId] has. The caught animals all share one
/// bag, which says less than their own sign.
String raSandTrapOf(RaSandCatalogue catalogue, String itemId) =>
    catalogue.craft(itemId)?.trapId ?? '';

/// A card, tappable with [onTap].
class RaSandCard extends StatelessWidget {
  const RaSandCard({
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(12),
    this.color = RdColors.card,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
        button: onTap != null,
        child: Material(
          color: color,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(RdRadii.tile),
            side: const BorderSide(color: RdColors.line2),
          ),
          child: InkWell(
            onTap: onTap,
            child: Padding(padding: padding, child: child),
          ),
        ),
      );
}

/// A small box that leads to another page of the guide, or only names
/// something when [onTap] is null.
class RaSandLinkChip extends StatelessWidget {
  const RaSandLinkChip({
    required this.label,
    this.leading,
    this.trailing,
    this.onTap,
    super.key,
  });

  final String label;
  final Widget? leading;

  /// A number after the name.
  final String? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final trailing = this.trailing;
    return Semantics(
      button: onTap != null,
      child: RdTapTarget(
        child: Material(
          color: RdColors.surface3,
          borderRadius: BorderRadius.circular(RdRadii.chip),
          child: InkWell(
            borderRadius: BorderRadius.circular(RdRadii.chip),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 36),
              child: Padding(
                padding:
                    EdgeInsets.fromLTRB(leading == null ? 10 : 5, 4, 10, 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (leading != null) ...[
                      leading!,
                      const SizedBox(width: 7)
                    ],
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.25,
                          color: onTap == null ? RdColors.text2 : RdColors.text,
                        ),
                      ),
                    ),
                    if (trailing != null) ...[
                      const SizedBox(width: 6),
                      Text(
                        trailing,
                        style: RdText.mono(
                          fontSize: 12.5,
                          color: RdColors.accentText,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// An item that leads to its page.
class RaSandItemChip extends StatelessWidget {
  const RaSandItemChip({
    required this.catalogue,
    required this.itemId,
    this.trailing,
    this.onOpen,
    super.key,
  });

  final RaSandCatalogue catalogue;
  final String itemId;
  final String? trailing;

  /// Instead of opening the page from here (a sheet closes first).
  final ValueChanged<String>? onOpen;

  @override
  Widget build(BuildContext context) {
    final item = catalogue.item(itemId);
    return RaSandLinkChip(
      key: ValueKey('ra-sand-chip-$itemId'),
      label: item?.name ?? itemId,
      trailing: trailing,
      leading: RaSandItemIcon(
        item: item,
        trapId: raSandTrapOf(catalogue, itemId),
        size: 26,
      ),
      onTap: item == null
          ? null
          : () => onOpen == null
              ? context.push(raSandItemPath(itemId))
              : onOpen!(itemId),
    );
  }
}

/// Chips next to each other.
class RaSandChips extends StatelessWidget {
  const RaSandChips({required this.children, super.key});

  RaSandChips.counts(
    RaSandCatalogue catalogue,
    List<RaSandCount> counts, {
    ValueChanged<String>? onOpen,
    super.key,
  }) : children = [
          for (final entry in counts)
            RaSandItemChip(
              catalogue: catalogue,
              itemId: entry.itemId,
              trailing: '×${entry.count}',
              onOpen: onOpen,
            ),
        ];

  RaSandChips.items(
    RaSandCatalogue catalogue,
    Iterable<String> itemIds, {
    ValueChanged<String>? onOpen,
    super.key,
  }) : children = [
          for (final id in itemIds)
            RaSandItemChip(catalogue: catalogue, itemId: id, onOpen: onOpen),
        ];

  final List<Widget> children;

  @override
  Widget build(BuildContext context) =>
      Wrap(spacing: 6, runSpacing: 6, children: children);
}

/// An enemy that leads to its page of the guide.
class RaSandEnemyChip extends ConsumerWidget {
  const RaSandEnemyChip({
    required this.enemyId,
    this.trailing,
    this.linked = true,
    super.key,
  });

  final String enemyId;
  final String? trailing;
  final bool linked;

  @override
  Widget build(BuildContext context, WidgetRef ref) => RaSandLinkChip(
        label: ref.watch(raSandNamesProvider).enemy(enemyId),
        trailing: trailing,
        leading: EnemyPortrait(enemyId: enemyId, size: 26),
        onTap: linked ? () => context.push(raSandEnemyPath(enemyId)) : null,
      );
}

/// The title of a group of entries, with their number and a note.
class RaSandHeader extends StatelessWidget {
  const RaSandHeader({
    required this.title,
    this.count,
    this.note,
    this.pills = const [],
    super.key,
  });

  final String title;
  final int? count;
  final String? note;
  final List<Widget> pills;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              RdHeading(title),
              if (count != null) RdPill(label: '$count'),
              ...pills,
            ],
          ),
          if (note case final note?) ...[
            const SizedBox(height: 4),
            Text(note, style: RdText.small.copyWith(height: 1.45)),
          ],
        ],
      );
}

/// A titled card of a detail page.
class RaSandSection extends StatelessWidget {
  const RaSandSection({
    required this.title,
    required this.children,
    this.count,
    this.note,
    super.key,
  });

  final String title;
  final int? count;
  final String? note;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => RdCard.tile(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RaSandHeader(title: title, count: count, note: note),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      );
}

/// A label with chips or text below it, inside a [RaSandSection].
class RaSandBlock extends StatelessWidget {
  const RaSandBlock({required this.label, required this.child, super.key});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: RdText.small.copyWith(
                color: RdColors.text3,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            child,
          ],
        ),
      );
}

/// `label  value` lines of numbers.
class RaSandFacts extends StatelessWidget {
  const RaSandFacts(this.facts, {super.key});

  final List<(String, String)> facts;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 18,
        runSpacing: 6,
        children: [
          for (final (label, value) in facts)
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$label  ',
                    style: const TextStyle(color: RdColors.text3),
                  ),
                  TextSpan(
                    text: value,
                    style: const TextStyle(
                      color: RdColors.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              style: const TextStyle(fontSize: 12.5, height: 1.4),
            ),
        ],
      );
}

/// A group of cards of a [RaSandList]. Without [count] it is [child] alone,
/// over the whole width.
final class RaSandGroup {
  const RaSandGroup({
    required int this.count,
    required NullableIndexedWidgetBuilder this.builder,
    this.header,
    this.minWidth = 320,
  }) : child = null;

  const RaSandGroup.single(Widget this.child)
      : count = null,
        builder = null,
        header = null,
        minWidth = 0;

  final Widget? header;
  final int? count;
  final NullableIndexedWidgetBuilder? builder;
  final Widget? child;

  /// The least width of a card; the row holds as many as fit.
  final double minWidth;
}

/// The scrolling body of a tab: groups of cards, as many in a row as fit and
/// all of a row as tall as the tallest. Rows are built when they come into
/// view.
class RaSandList extends StatelessWidget {
  const RaSandList({required this.name, required this.groups, super.key});

  /// Keeps the tab's own scroll position while the page is open.
  final String name;
  final List<RaSandGroup> groups;

  static const _gap = 10.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final rows = <WidgetBuilder>[];
          for (final (index, group) in groups.indexed) {
            if (index > 0) {
              rows.add((_) => const SizedBox(height: 14));
            }
            if (group.child case final child?) {
              rows.add((_) => child);
              continue;
            }
            if (group.header case final header?) {
              rows.add(
                (_) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: header,
                ),
              );
            }
            final columns = math.max(
              1,
              ((constraints.maxWidth + _gap) / (group.minWidth + _gap)).floor(),
            );
            final count = group.count!;
            for (var first = 0; first < count; first += columns) {
              rows.add(
                (context) => _row(context, group, first, columns, count),
              );
            }
          }
          return ListView.builder(
            key: PageStorageKey('ra-sand-$name'),
            padding: EdgeInsets.only(bottom: raSandListEnd(context)),
            itemCount: rows.length,
            itemBuilder: (context, index) => rows[index](context),
          );
        },
      );

  Widget _row(
    BuildContext context,
    RaSandGroup group,
    int first,
    int columns,
    int count,
  ) {
    final cards = [
      for (var column = 0; column < columns; column++)
        if (first + column < count)
          group.builder!(context, first + column) ?? const SizedBox.shrink()
        else
          const SizedBox.shrink(),
    ];
    final last = first + columns >= count;
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : _gap),
      child: columns == 1
          ? cards.single
          : IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, card) in cards.indexed) ...[
                    if (index > 0) const SizedBox(width: _gap),
                    Expanded(child: card),
                  ],
                ],
              ),
            ),
    );
  }
}

/// The filter chips of a tab above its list.
class RaSandTabBody extends StatelessWidget {
  const RaSandTabBody({required this.filters, required this.child, super.key});

  final List<Widget> filters;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final filter in filters) ...[filter, const SizedBox(height: 8)],
          if (filters.isNotEmpty) const SizedBox(height: 4),
          Expanded(child: child),
        ],
      );
}

/// Nothing left with these filters.
class RaSandNothing extends StatelessWidget {
  const RaSandNothing({required this.i18n, super.key});

  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: RdStatePanel(
          kind: RdStateKind.empty,
          title: i18n.t('ra.empty'),
        ),
      );
}

/// What an effect does in battle, where the game's rules say more of it than
/// the text above. [guessed]: that it is this entry's is read from an id.
class RaSandInBattle extends ConsumerWidget {
  const RaSandInBattle(
    this.text, {
    required this.shown,
    this.name = '',
    this.guessed = false,
    this.numbersOnly = true,
    super.key,
  });

  final String text;

  /// The texts of the page it is measured against.
  final Iterable<String> shown;
  final String name;
  final bool guessed;

  /// See [raSandMoreInBattle].
  final bool numbersOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final more = raSandMoreInBattle(
      text,
      shown: shown,
      name: name,
      numbersOnly: numbersOnly,
    );
    if (more.isEmpty) {
      return const SizedBox.shrink();
    }
    final i18n = ref.watch(i18nProvider);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(
            left: BorderSide(color: RdColors.accentLine, width: 2),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.only(left: 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                i18n.t(guessed ? 'ra_sand.inBattleGuess' : 'ra_sand.inBattle'),
                style: RdText.small.copyWith(color: RdColors.accentText),
              ),
              const SizedBox(height: 1),
              RaSandText(
                more,
                style: RaSandText.body.copyWith(fontSize: 12.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const _professions = {
  'PIONEER': 'Vanguard',
  'WARRIOR': 'Guard',
  'TANK': 'Defender',
  'SNIPER': 'Sniper',
  'CASTER': 'Caster',
  'MEDIC': 'Medic',
  'SUPPORT': 'Supporter',
  'SPECIAL': 'Specialist',
};

/// The class the table calls [id].
String raSandProfession(NexusI18n i18n, String id) =>
    i18n.profession(_professions[id] ?? id);

/// The name of a raid: its own, or its kind with its number in the table.
String raSandRaidName(RaSandNumberedRaid entry) => entry.raid.name.isNotEmpty
    ? entry.raid.name
    : '${entry.type.name} ${entry.number}';

/// `6 days`; an effect without an end has null [days].
String raSandDays(NexusI18n i18n, int? days) => days == null
    ? i18n.t('ra_sand.dish.forever')
    : days == 1
        ? i18n.t('ra_sand.day')
        : i18n.t('ra_sand.days', {'count': days});
