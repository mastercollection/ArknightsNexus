import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../data_sources/image_source.dart';
import '../../../domain/packs/ra_anchor.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../services/rich_description.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../../widgets/cached_image.dart';
import '../../shared/number_format.dart';
import '../../shared/region_async.dart';
import 'ra_anchor_index.dart';
import 'ra_anchor_paths.dart';
import 'ra_anchor_providers.dart';

/// A text of the game with its highlights. Names in angle brackets stay.
class RaAnchorText extends StatelessWidget {
  const RaAnchorText(this.text, {this.style = defaultStyle, super.key});

  final String text;
  final TextStyle style;

  static const defaultStyle = TextStyle(
    fontSize: 13,
    height: 1.55,
    color: RdColors.text2,
  );

  @override
  Widget build(BuildContext context) => RichTextContent(
        segments: parseRichMarkup(
          text,
          colors: true,
          highlightFamilies: const {'ba', 'lv'},
        ),
        style: style,
      );
}

/// The name of a kind (`ra_anchor.type.RELIC`); [id] itself for one the app
/// does not know.
String raAnchorLabel(NexusI18n i18n, String group, String id) {
  final key = 'ra_anchor.$group.$id';
  return i18n.has(key) ? i18n.t(key) : id;
}

/// `44.5%`, without decimals a reader has no use for.
String raAnchorPercent(double chance) =>
    '${formatPlanNumber((chance * 1000).round() / 10)}%';

/// Space below the last entry of a page's own list; the frame leaves it to
/// the page.
double raAnchorListEnd(BuildContext context) =>
    context.rdLayout == RdLayout.compact ? 24 : 48;

/// Says that part of a page is in the language of another region: the game
/// has these texts in no table of the selected one. Null where the region
/// has them. It is not the unreleased badge: the season runs here.
Widget? raAnchorSourceNotice(NexusI18n i18n, RaAnchorGuide guide) =>
    guide.textRegion == i18n.region.value
        ? null
        : RdNotice(
            key: const ValueKey('ra-anchor-source'),
            text: i18n.t('ra_anchor.source'),
          );

IconData _typeIcon(String type) => switch (type) {
      'COIN' || 'BASECOIN' || 'CURRENCY' => Icons.toll_outlined,
      'TECHPOINT' => Icons.lightbulb_outline,
      'BUILDINGMAT' => Icons.view_in_ar_outlined,
      'SPECIALMAT' => Icons.water_drop_outlined,
      'PRODUCT' => Icons.inventory_2_outlined,
      'FOODMAT' => Icons.egg_alt_outlined,
      'COOKBOOK' => Icons.restaurant_outlined,
      'RELIC' || 'RANDRELIC' => Icons.auto_awesome_outlined,
      'RECIPE' || 'RANDRECIPE' => Icons.architecture_outlined,
      'BUILDING' || 'BASEBUILDING' => Icons.domain_outlined,
      'TACTICAL' || 'BASETACTICAL' => Icons.shield_outlined,
      'ANIMAL' || 'BASEANIMAL' => Icons.pets_outlined,
      _ => Icons.category_outlined,
    };

/// The picture of what can be built, else a glyph for the kind of item: the
/// image source has no pictures of the season's materials.
class RaAnchorItemIcon extends StatelessWidget {
  const RaAnchorItemIcon({required this.item, this.size = 48, super.key});

  /// Null for an item the guide does not have.
  final RaAnchorItem? item;
  final double size;

  @override
  Widget build(BuildContext context) {
    final item = this.item;
    final color = switch (item?.rarity ?? 0) {
      0 => RdColors.border,
      1 => RdColors.accentLine,
      _ => RdColors.gold.withValues(alpha: 0.55),
    };
    final glyph = Center(
      child: Icon(
        _typeIcon(item?.type ?? ''),
        size: size * 0.5,
        color: RdColors.text3,
      ),
    );
    final trapId = item?.trapId;
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: RdColors.surface3,
        borderRadius: BorderRadius.circular(size > 32 ? RdRadii.control : 6),
        border: Border.all(color: color),
      ),
      child: trapId == null
          ? glyph
          : CachedImage(
              kind: CachedImageKind.portrait,
              id: trapId,
              size: size - 2,
              shape: BoxShape.rectangle,
              fit: BoxFit.contain,
              placeholder: glyph,
            ),
    );
  }
}

/// A card that opens something.
class RaAnchorTapCard extends StatelessWidget {
  const RaAnchorTapCard({
    required this.child,
    required this.onTap,
    this.padding = const EdgeInsets.all(12),
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Semantics(
        button: onTap != null,
        child: Material(
          color: RdColors.card,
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

/// Opens the page of an item over the current one.
void openRaAnchorItem(BuildContext context, String itemId) =>
    context.push(raAnchorItemPath(itemId));

/// An item in a few words, `Wood ×8`, that opens its page.
class RaAnchorItemChip extends StatelessWidget {
  const RaAnchorItemChip({
    required this.index,
    required this.itemId,
    this.note,
    super.key,
  });

  final RaAnchorIndex index;
  final String itemId;

  /// After the name: how many, or how likely.
  final String? note;

  @override
  Widget build(BuildContext context) {
    final item = index.item(itemId);
    final note = this.note;
    return Semantics(
      button: item != null,
      child: Material(
        color: RdColors.surface3,
        // Some chips lie on a surface of their own colour.
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RdRadii.chip),
          side: const BorderSide(color: RdColors.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(RdRadii.chip),
          onTap: item == null ? null : () => openRaAnchorItem(context, itemId),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(5, 4, 10, 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RaAnchorItemIcon(item: item, size: 26),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      index.nameOf(itemId),
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.3,
                        color: RdColors.text,
                      ),
                    ),
                  ),
                  if (note != null) ...[
                    const SizedBox(width: 6),
                    Text(
                      note,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: RdColors.text2,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// [RaAnchorItemChip]s of [amounts], each with its count.
class RaAnchorAmounts extends StatelessWidget {
  const RaAnchorAmounts({
    required this.index,
    required this.amounts,
    super.key,
  });

  final RaAnchorIndex index;
  final List<RaAnchorAmount> amounts;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final amount in amounts)
            RaAnchorItemChip(
              index: index,
              itemId: amount.itemId,
              note: '×${formatPlanNumber(amount.count)}',
            ),
        ],
      );
}

/// Chips of [itemIds]; more than a few are folded behind a button.
class RaAnchorItemWrap extends StatelessWidget {
  const RaAnchorItemWrap({
    required this.index,
    required this.itemIds,
    required this.i18n,
    this.limit = 8,
    super.key,
  });

  final RaAnchorIndex index;
  final List<String> itemIds;
  final NexusI18n i18n;
  final int limit;

  @override
  Widget build(BuildContext context) => RaAnchorFoldedWrap(
        i18n: i18n,
        limit: limit,
        children: [
          for (final id in itemIds) RaAnchorItemChip(index: index, itemId: id),
        ],
      );
}

/// The first [limit] of [children], and all of them after a tap.
class RaAnchorFoldedWrap extends StatefulWidget {
  const RaAnchorFoldedWrap({
    required this.children,
    required this.i18n,
    this.limit = 8,
    super.key,
  });

  final List<Widget> children;
  final NexusI18n i18n;
  final int limit;

  @override
  State<RaAnchorFoldedWrap> createState() => _RaAnchorFoldedWrapState();
}

class _RaAnchorFoldedWrapState extends State<RaAnchorFoldedWrap> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final all = widget.children;
    // A button in place of one or two chips saves nothing.
    final folds = all.length > widget.limit + 2;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        ...folds && !_open ? all.take(widget.limit) : all,
        if (folds)
          RdChip(
            label: widget.i18n.t(
              _open ? 'ra_anchor.less' : 'ra_anchor.more',
              {'count': all.length - widget.limit},
            ),
            trailing: Icon(
              _open ? Icons.expand_less : Icons.expand_more,
              size: 16,
              color: RdColors.text3,
            ),
            onPressed: () => setState(() => _open = !_open),
          ),
      ],
    );
  }
}

/// A small heading over a part of a card.
class RaAnchorCaption extends StatelessWidget {
  const RaAnchorCaption(this.text, {this.first = false, super.key});

  final String text;

  /// Nothing is above it.
  final bool first;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: first ? 0 : 12, bottom: 6),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: RdColors.text3,
          ),
        ),
      );
}

/// A card with a heading: one section of a detail page.
class RaAnchorSection extends StatelessWidget {
  const RaAnchorSection({
    required this.title,
    required this.child,
    this.note,
    super.key,
  });

  final String title;
  final String? note;
  final Widget child;

  @override
  Widget build(BuildContext context) => RdCard.tile(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            RdHeading(title),
            if (note case final note?) ...[
              const SizedBox(height: 4),
              Text(note, style: RdText.small.copyWith(height: 1.45)),
            ],
            const SizedBox(height: 10),
            child,
          ],
        ),
      );
}

/// A label over a value, as cells of a row of facts.
class RaAnchorFacts extends StatelessWidget {
  const RaAnchorFacts({required this.facts, super.key});

  final List<(String, String)> facts;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (label, value) in facts)
            RdInset(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(label, style: RdText.small),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: RdColors.text,
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
}

/// Sections side by side where there is room, in reading order on a phone.
class RaAnchorColumns extends StatelessWidget {
  const RaAnchorColumns({required this.left, required this.right, super.key});

  final List<Widget> left;
  final List<Widget> right;

  @override
  Widget build(BuildContext context) {
    Widget column(List<Widget> children) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, child) in children.indexed) ...[
              if (index > 0) const SizedBox(height: 12),
              child,
            ],
          ],
        );
    if (context.rdLayout != RdLayout.expanded ||
        left.isEmpty ||
        right.isEmpty) {
      return column([...left, ...right]);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: column(left)),
        const SizedBox(width: 12),
        Expanded(child: column(right)),
      ],
    );
  }
}

/// One group of a [RaAnchorList]: a heading and cards.
class RaAnchorGroup {
  const RaAnchorGroup({
    required this.count,
    required this.builder,
    this.title,
    this.note,
    this.total,
    this.minTileWidth = 320,
  });

  /// None when null.
  final String? title;
  final String? note;
  final int count;

  /// What the heading counts, where a card holds more than one entry.
  final int? total;
  final Widget Function(int index) builder;

  /// As many cards share a row as fit at this width.
  final double minTileWidth;
}

/// The list of a tab: groups of cards in as many columns as fit, built only
/// where they are seen.
class RaAnchorList extends StatelessWidget {
  const RaAnchorList({
    required this.name,
    required this.groups,
    required this.i18n,
    this.leading = const [],
    super.key,
  });

  /// Keeps the list's own scroll position while the page is open.
  final String name;

  /// Above the first group: notices, explanations.
  final List<Widget> leading;
  final List<RaAnchorGroup> groups;
  final NexusI18n i18n;

  static const _gap = 10.0;

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final group in groups)
        if (group.count > 0) group,
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final rows = <Widget Function()>[
          for (final widget in leading)
            () => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: widget,
                ),
          if (shown.isEmpty)
            () => RdStatePanel(
                  kind: RdStateKind.empty,
                  title: i18n.t('ra_anchor.empty'),
                ),
          for (final (place, group) in shown.indexed) ...[
            if (group.title case final title?)
              () => Padding(
                    padding: EdgeInsets.only(
                      top: place == 0 ? 0 : 14,
                      bottom: 10,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(child: RdHeading(title)),
                            const SizedBox(width: 8),
                            RdPill(label: '${group.total ?? group.count}'),
                          ],
                        ),
                        if (group.note case final note?) ...[
                          const SizedBox(height: 4),
                          Text(
                            note,
                            style: RdText.small.copyWith(height: 1.45),
                          ),
                        ],
                      ],
                    ),
                  ),
            ..._rowsOf(group, constraints.maxWidth),
          ],
        ];
        return ListView.builder(
          key: PageStorageKey('ra-anchor-$name'),
          padding: EdgeInsets.only(bottom: raAnchorListEnd(context)),
          itemCount: rows.length,
          itemBuilder: (context, index) => rows[index](),
        );
      },
    );
  }

  Iterable<Widget Function()> _rowsOf(RaAnchorGroup group, double width) sync* {
    final columns = rdAutoColumns(width, group.minTileWidth, gap: _gap);
    for (var start = 0; start < group.count; start += columns) {
      yield () => Padding(
            padding: const EdgeInsets.only(bottom: _gap),
            child: columns == 1
                ? group.builder(start)
                : IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < columns; i++) ...[
                          if (i > 0) const SizedBox(width: _gap),
                          Expanded(
                            child: start + i < group.count
                                ? group.builder(start + i)
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ],
                    ),
                  ),
          );
    }
  }
}

/// The parts of a tab as a switch above its list. While something is
/// searched for, each part says how much of it was found.
class RaAnchorSections extends ConsumerWidget {
  const RaAnchorSections({
    required this.tab,
    required this.sections,
    super.key,
  });

  final RaAnchorTab tab;
  final List<RaAnchorSectionView> sections;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open =
        ref.watch(raAnchorSectionProvider(tab)).clamp(0, sections.length - 1);
    final searching = ref.watch(raAnchorQueryProvider).trim().isNotEmpty;
    final segments = RdSegmented<int>(
      selected: open,
      onChanged: (index) =>
          ref.read(raAnchorSectionProvider(tab).notifier).state = index,
      segments: [
        for (final (index, section) in sections.indexed)
          RdSegment(
            index,
            searching ? '${section.title} ${section.count}' : section.title,
            key: ValueKey('ra-anchor-section-${section.id}'),
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (context.rdLayout == RdLayout.compact)
          segments
        else
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: segments,
            ),
          ),
        const SizedBox(height: 12),
        Expanded(child: sections[open].builder()),
      ],
    );
  }
}

class RaAnchorSectionView {
  const RaAnchorSectionView({
    required this.id,
    required this.title,
    required this.count,
    required this.builder,
  });

  final String id;
  final String title;

  /// How many entries match the search.
  final int count;
  final Widget Function() builder;
}

/// A row of chips that narrows a list to one of [options]; "All" first.
class RaAnchorFilterBar extends ConsumerWidget {
  const RaAnchorFilterBar({required this.filters, super.key});

  final List<RaAnchorFilter> filters;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (place, filter) in filters.indexed) ...[
            if (place > 0) const SizedBox(height: 6),
            RdScrollStrip(
              background: RdColors.bg,
              child: Row(
                children: [
                  for (final (index, (id, label)) in [
                    (null, filter.allLabel ?? i18n.t('ra_anchor.all')),
                    ...filter.options,
                  ].indexed) ...[
                    if (index > 0) const SizedBox(width: 6),
                    RdChip(
                      key: ValueKey('ra-anchor-${filter.name}-${id ?? 'all'}'),
                      label: label,
                      selected:
                          ref.watch(raAnchorFilterProvider(filter.name)) == id,
                      onPressed: () => ref
                          .read(raAnchorFilterProvider(filter.name).notifier)
                          .state = id,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class RaAnchorFilter {
  const RaAnchorFilter({
    required this.name,
    required this.options,
    this.allLabel,
  });

  /// The key of `raAnchorFilterProvider`.
  final String name;
  final List<(String?, String)> options;
  final String? allLabel;
}

/// Wraps the states of a detail page around its [builder].
class RaAnchorPage extends ConsumerWidget {
  const RaAnchorPage({
    required this.title,
    required this.backTab,
    required this.builder,
    super.key,
  });

  final String Function(RaAnchorIndex? index) title;

  /// Where back leads when the page was opened by its address.
  final RaAnchorTab backTab;

  /// Null when the guide has no such entry.
  final Widget? Function(BuildContext context, RaAnchorIndex index) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final index = ref.watch(raAnchorIndexProvider);
    return RdToolPage(
      title: title(index.valueOrNull),
      backTooltip: i18n.t('kit.back'),
      backFallback: raAnchorTabPath(backTab),
      child: RaAnchorLoaded(
        builder: (index) =>
            builder(context, index) ??
            ToolMissingView(
              title: i18n.t('ra_anchor.missing'),
              label: i18n.t('kit.toList'),
              path: raAnchorTabPath(backTab),
            ),
      ),
    );
  }
}

/// The guide once it is there; until then how the loading goes.
class RaAnchorLoaded extends ConsumerWidget {
  const RaAnchorLoaded({required this.builder, super.key});

  final Widget Function(RaAnchorIndex index) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    Widget top(Widget child) =>
        Align(alignment: Alignment.topCenter, heightFactor: 1, child: child);
    return ref.watch(raAnchorIndexProvider).orLoading.when(
          skipLoadingOnReload: true,
          loading: () => top(RdToolLoading(i18n: i18n)),
          error: (error, _) => top(
            ToolFailureView(
              i18n: i18n,
              error: error,
              onRetry: () => ref.invalidate(raAnchorIndexOfProvider),
            ),
          ),
          data: builder,
        );
  }
}
