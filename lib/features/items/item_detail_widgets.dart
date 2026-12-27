import 'package:flutter/material.dart';

import '../../domain/item.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/nexus_ui.dart' show ItemIcon;
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedLabel;
import 'item_format.dart';
import 'items_filter_panel.dart' show itemKindLabel;

/// Opens the page of an item.
typedef ItemOpener = void Function(String itemId);

const itemCaptionStyle = TextStyle(fontSize: 12, color: RdColors.text3);

/// Surface-2 card with a section title (and controls or chips after it).
class ItemSectionCard extends StatelessWidget {
  const ItemSectionCard({
    required this.title,
    required this.children,
    this.trailing = const [],
    super.key,
  });

  final String title;
  final List<Widget> trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final compact = context.rdLayout == RdLayout.compact;
    return RdCard(
      padding: EdgeInsets.all(compact ? 16 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              Semantics(
                header: true,
                child: Text(title, style: RdText.sectionTitle),
              ),
              if (trailing.isNotEmpty)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final (index, widget) in trailing.indexed) ...[
                      if (index > 0) const SizedBox(width: 8),
                      widget,
                    ],
                  ],
                ),
            ],
          ),
          for (final child in children) ...[
            const SizedBox(height: 14),
            child,
          ],
        ],
      ),
    );
  }
}

/// A heading inside a section.
class ItemSubheading extends StatelessWidget {
  const ItemSubheading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: RdColors.text2,
        ),
      ),
    );
  }
}

/// A row that opens another page: a picture, a name, a second line and what
/// stands at the end.
class ItemLinkRow extends StatelessWidget {
  const ItemLinkRow({
    required this.title,
    this.leading,
    this.subtitle,
    this.badge,
    this.trailing,
    this.openLabel,
    this.onOpen,
    super.key,
  });

  /// An item with [subtitle] or its tier and category, and [amount] at the
  /// end, and the unreleased badge on one that is not out in the region. An id
  /// the region does not have is shown as it is, without a link.
  factory ItemLinkRow.item({
    required NexusI18n i18n,
    required String itemId,
    required ItemEntry? item,
    required ItemOpener onOpen,
    String? subtitle,
    String? amount,
    Key? key,
  }) {
    final name = item == null || item.name.isEmpty ? itemId : item.name;
    final unreleased = item?.unreleasedSource;
    return ItemLinkRow(
      key: key,
      leading: ItemIcon(
        itemId: itemId,
        iconId: item?.iconId,
        name: name,
        size: 40,
      ),
      title: name,
      badge: unreleased == null
          ? null
          : UnreleasedBadge(
              label: unreleasedLabel(i18n, unreleased),
              small: true,
            ),
      subtitle: subtitle ?? (item == null ? null : itemClassLabel(i18n, item)),
      trailing: amount == null
          ? null
          : Text(amount, style: RdText.mono(fontSize: 14)),
      openLabel: i18n.t('rd.items.openItem', {'name': name}),
      onOpen: item == null ? null : () => onOpen(itemId),
    );
  }

  final Widget? leading;
  final String title;
  final String? subtitle;

  /// Beside the title.
  final Widget? badge;
  final Widget? trailing;

  /// What a screen reader says instead of the title.
  final String? openLabel;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(RdRadii.control);
    final leading = this.leading;
    final subtitle = this.subtitle;
    final badge = this.badge;
    final trailing = this.trailing;
    return Semantics(
      link: onOpen != null,
      label: onOpen == null ? null : openLabel,
      child: Material(
        color: RdColors.surface3,
        shape: RoundedRectangleBorder(borderRadius: radius),
        child: InkWell(
          borderRadius: radius,
          onTap: onOpen,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: EdgeInsets.fromLTRB(leading == null ? 14 : 8, 8, 14, 8),
            child: Row(
              children: [
                if (leading != null) ...[
                  ExcludeSemantics(child: leading),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: RdColors.text,
                              ),
                            ),
                          ),
                          if (badge != null) ...[
                            const SizedBox(width: 8),
                            badge,
                          ],
                        ],
                      ),
                      if (subtitle != null && subtitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: itemCaptionStyle,
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 12),
                  trailing,
                ],
                if (onOpen != null) ...[
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.chevron_right,
                    size: 16,
                    color: RdColors.text3,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "T3 · Materials", or the category alone where a tier says nothing.
String itemClassLabel(NexusI18n i18n, ItemEntry item) {
  final kind = itemKindOf(item);
  final tier = itemShownTierOf(item, kind);
  final label = itemKindLabel(i18n, kind);
  return tier > 0 ? 'T$tier · $label' : label;
}

/// The first [initial] of [count] rows, with a button for the rest.
///
/// A long rest comes in steps of [step], since every row can load a
/// picture.
class ItemMoreList extends StatefulWidget {
  const ItemMoreList({
    required this.i18n,
    required this.count,
    required this.builder,
    this.initial = 5,
    this.step = 60,
    this.minTileWidth,
    super.key,
  });

  final NexusI18n i18n;
  final int count;
  final Widget Function(BuildContext context, int index) builder;
  final int initial;
  final int step;

  /// Puts the rows in as many columns of this width as fit; one column
  /// without it.
  final double? minTileWidth;

  @override
  State<ItemMoreList> createState() => _ItemMoreListState();
}

class _ItemMoreListState extends State<ItemMoreList> {
  late int _shown = widget.initial;

  @override
  Widget build(BuildContext context) {
    final count = widget.count;
    // A single hidden row takes the place of its own button.
    final shown = _shown >= count - 1 ? count : _shown;
    final rows = [
      for (var index = 0; index < shown; index++)
        widget.builder(context, index),
    ];
    final minTileWidth = widget.minTileWidth;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (minTileWidth != null)
          RdAutoGrid(minTileWidth: minTileWidth, gap: 8, children: rows)
        else
          for (final (index, row) in rows.indexed) ...[
            if (index > 0) const SizedBox(height: 8),
            row,
          ],
        if (shown < count || _shown > widget.initial) ...[
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: RdButton(
              label: shown == count
                  ? widget.i18n.t('rd.items.showLess')
                  : _shown + widget.step >= count
                      ? widget.i18n.t('rd.items.showAll', {'count': count})
                      : widget.i18n.t(
                          'rd.items.showMore',
                          {'shown': shown, 'count': count},
                        ),
              variant: RdButtonVariant.ghost,
              height: 40,
              onPressed: () => setState(
                () => _shown =
                    shown < count ? _shown + widget.step : widget.initial,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// A line of the description card: what it is about and its value.
class ItemFactRow extends StatelessWidget {
  const ItemFactRow({required this.label, required this.child, super.key});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 84,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              height: 20 / 13,
              color: RdColors.text3,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(child: child),
      ],
    );
  }
}

/// 56px placeholder rows of a list that loads.
class ItemSkeletonRows extends StatelessWidget {
  const ItemSkeletonRows({this.count = 3, super.key});

  final int count;

  @override
  Widget build(BuildContext context) {
    return RdPulse(
      child: Column(
        children: [
          for (var i = 0; i < count; i++)
            Container(
              height: 56,
              margin: EdgeInsets.only(top: i == 0 ? 0 : 8),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: RdColors.surface3,
                borderRadius: BorderRadius.circular(RdRadii.control),
              ),
              child: const Row(
                children: [
                  RdSkeleton(width: 64, height: 14),
                  SizedBox(width: 14),
                  Expanded(child: RdSkeleton(height: 10, widthFactor: 0.6)),
                  SizedBox(width: 14),
                  RdSkeleton(width: 52, height: 14),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
