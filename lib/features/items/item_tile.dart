import 'package:flutter/material.dart';

import '../../domain/item.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/nexus_ui.dart' show ItemIcon;
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedLabel;
import '../shared/number_format.dart';
import 'item_codex.dart';
import 'item_format.dart';

/// Height of an [ItemTile].
double itemTileHeight({required bool compact}) => compact ? 116 : 72;

/// Compact item tile. The tile opens the detail page; the owned count is a
/// separate button that opens the count editor, and on PC hovering the tile
/// adds a pencil to that button.
class ItemTile extends StatefulWidget {
  const ItemTile({
    required this.i18n,
    required this.group,
    required this.compact,
    required this.onOpen,
    this.owned,
    this.onEditCount,
    this.short = 0,
    super.key,
  });

  final NexusI18n i18n;
  final ItemGroup group;
  final bool compact;
  final VoidCallback onOpen;

  /// The item with its owned count; null for one that is not in the depot,
  /// which then shows no count.
  final ItemEntry? owned;
  final VoidCallback? onEditCount;

  /// How many the plan still lacks.
  final double short;

  @override
  State<ItemTile> createState() => _ItemTileState();
}

class _ItemTileState extends State<ItemTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final item = widget.group.item;
    final compact = widget.compact;
    final owned = widget.owned;
    final onEditCount = widget.onEditCount;
    final versions = widget.group.versions.length;
    final unreleased = widget.group.unreleasedSource;
    final short = widget.short > 0 ? formatShortCount(widget.short) : null;
    final radius = BorderRadius.circular(RdRadii.tile);
    final name = Text(
      item.name,
      maxLines: compact && owned == null ? 3 : 2,
      overflow: TextOverflow.ellipsis,
      textAlign: compact ? TextAlign.center : TextAlign.start,
      style: TextStyle(
        fontSize: compact ? 11 : 13,
        height: compact ? 14 / 11 : 18 / 13,
        fontWeight: FontWeight.w500,
        color: RdColors.text,
      ),
    );
    final Widget icon = ExcludeSemantics(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          ItemIcon(
            itemId: item.itemId,
            iconId: item.iconId,
            name: item.name,
            size: compact ? 40 : 48,
          ),
          if (versions > 1)
            Positioned(
              right: -6,
              bottom: -4,
              child: _VersionsMark(count: versions),
            ),
          // The region alone: "Unreleased" is too long for a tile in some
          // languages. The label of the tile says it in full.
          if (unreleased != null)
            Positioned(
              right: compact ? 24 : 28,
              top: -5,
              child: ColoredBox(
                color: RdColors.surface2,
                child: UnreleasedBadge(
                  label: unreleased.toUpperCase(),
                  small: true,
                ),
              ),
            ),
        ],
      ),
    );
    final open = Semantics(
      link: true,
      label: [
        i18n.t('rd.items.openItem', {'name': item.name}),
        if (versions > 1) i18n.t('rd.items.versions', {'count': versions}),
        if (short != null)
          i18n.t(
            'rd.items.short',
            {'count': formatWholeNumber(widget.short)},
          ),
        if (unreleased != null) unreleasedLabel(i18n, unreleased),
      ].join(', '),
      excludeSemantics: true,
      child: InkWell(
        borderRadius: radius,
        onTap: widget.onOpen,
        child: compact
            ? Stack(
                fit: StackFit.expand,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(6, 10, 6, 0),
                    child: Column(
                      children: [
                        icon,
                        const SizedBox(height: 6),
                        Expanded(child: name),
                      ],
                    ),
                  ),
                  if (short != null)
                    Positioned(
                      left: 4,
                      right: 4,
                      top: 4,
                      // A cut number would read as a smaller one.
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerEnd,
                        child: _ShortMark(count: short),
                      ),
                    ),
                ],
              )
            : Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Row(
                  children: [
                    icon,
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Flexible(child: name),
                          if (short != null) ...[
                            const SizedBox(height: 2),
                            _ShortLine(
                              label: i18n.t('rd.items.short', {'count': short}),
                              count: short,
                            ),
                          ],
                        ],
                      ),
                    ),
                    SizedBox(width: owned == null ? 12 : 4),
                  ],
                ),
              ),
      ),
    );
    final count = owned == null || onEditCount == null
        ? null
        : _OwnedCountButton(
            item: owned,
            compact: compact,
            hovered: _hovered,
            semanticsLabel: i18n.t('rd.items.editCount', {'name': item.name}),
            onPressed: onEditCount,
          );
    final hovered = _hovered && !compact;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        color: hovered ? RdColors.surface3 : RdColors.surface2,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: hovered ? RdColors.accentLine : RdColors.hairline,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          height: itemTileHeight(compact: compact),
          child: compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [Expanded(child: open), if (count != null) count],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: open),
                    if (count != null)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Center(child: count),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// How many items share the name, on the corner of the icon.
class _VersionsMark extends StatelessWidget {
  const _VersionsMark({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 16,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: RdColors.surface3,
        borderRadius: BorderRadius.circular(RdRadii.chip),
        border: Border.all(color: RdColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.layers_outlined,
            size: 10,
            color: RdColors.text2,
          ),
          const SizedBox(width: 2),
          Text(
            '$count',
            style: RdText.mono(fontSize: 10, color: RdColors.text2),
          ),
        ],
      ),
    );
  }
}

/// How many the plan lacks, under the name on PC: in words where they fit,
/// else as the phone writes it. The number is never cut, since the rest of
/// it would read as a smaller one.
class _ShortLine extends StatelessWidget {
  const _ShortLine({required this.label, required this.count});

  final String label;
  final String count;

  static const _style = TextStyle(
    fontSize: 12,
    height: 16 / 12,
    color: RdColors.warningText,
  );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(
            text: label,
            style: DefaultTextStyle.of(context).style.merge(_style),
          ),
          maxLines: 1,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        final fits = painter.width <= constraints.maxWidth;
        painter.dispose();
        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(fits ? label : '-$count', maxLines: 1, style: _style),
        );
      },
    );
  }
}

/// How many the plan lacks, on the corner of the phone tile.
class _ShortMark extends StatelessWidget {
  const _ShortMark({required this.count});

  final String count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        // Opaque: it lies over the icon.
        color: Color.alphaBlend(RdColors.warningFill, RdColors.surface2),
        borderRadius: BorderRadius.circular(RdRadii.chip),
        border: Border.all(color: RdColors.warning.withValues(alpha: 0.4)),
      ),
      child: Text(
        '-$count',
        maxLines: 1,
        style: RdText.mono(fontSize: 10, color: RdColors.warningText),
      ),
    );
  }
}

/// Owned count of a tile: text-3 at 0, text colour above. Tapping it opens
/// the count editor.
class _OwnedCountButton extends StatelessWidget {
  const _OwnedCountButton({
    required this.item,
    required this.compact,
    required this.hovered,
    required this.semanticsLabel,
    required this.onPressed,
  });

  final ItemEntry item;
  final bool compact;
  final bool hovered;
  final String semanticsLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final owned = item.ownedCount > 0;
    final pencil = hovered && !compact;
    final label = Text(
      formatOwnedCount(item.ownedCount, item.itemId),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: RdText.mono(
        fontSize: compact ? 12 : 13,
        color: owned ? RdColors.text : RdColors.text3,
      ),
    );
    final radius = BorderRadius.circular(RdRadii.chip);
    return Semantics(
      button: true,
      label: semanticsLabel,
      child: Material(
        color: pencil ? RdColors.accentSoft : Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: radius),
        child: InkWell(
          borderRadius: radius,
          hoverColor: RdColors.white5,
          onTap: onPressed,
          child: Container(
            height: compact ? 32 : 36,
            constraints: BoxConstraints(minWidth: compact ? 0 : 36),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.center,
            child: pencil
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.edit_outlined,
                        size: 14,
                        color: RdColors.accentHover,
                      ),
                      const SizedBox(width: 6),
                      Flexible(child: label),
                    ],
                  )
                : label,
          ),
        ),
      ),
    );
  }
}
