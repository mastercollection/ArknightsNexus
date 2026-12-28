import 'package:flutter/widgets.dart';

import 'rd_tokens.dart';

/// Column count of CSS `repeat(auto-fill, minmax(minTileWidth, 1fr))` with
/// [gap] between tracks, clamped to [min]..[max].
int rdAutoColumns(
  double width,
  double minTileWidth, {
  double gap = 0,
  int min = 1,
  int max = 99,
}) {
  final columns = ((width + gap) / (minTileWidth + gap)).floor();
  return columns.clamp(min, max < min ? min : max);
}

/// Equal-width grid: [columns] fixed, or as many [minTileWidth]-wide tracks
/// as fit (`repeat(auto-fill, minmax(...))`), at most [maxColumns].
///
/// [equalHeight] stretches the tiles of a row to the tallest one (CSS grid
/// rows); otherwise tiles keep their own height and align to the top.
class RdAutoGrid extends StatelessWidget {
  const RdAutoGrid({
    required this.children,
    this.minTileWidth,
    this.columns,
    this.maxColumns = 99,
    this.gap = 12,
    this.equalHeight = false,
    super.key,
  }) : assert(columns != null || minTileWidth != null);

  final List<Widget> children;
  final double? minTileWidth;
  final int? columns;
  final int maxColumns;
  final double gap;
  final bool equalHeight;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final count = columns ??
            rdAutoColumns(width, minTileWidth!, gap: gap, max: maxColumns);
        if (equalHeight) {
          return _rows(count);
        }
        // Floor so rounding never pushes the last tile onto a new row.
        final tile = ((width - gap * (count - 1)) / count).floorToDouble();
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final child in children) SizedBox(width: tile, child: child),
          ],
        );
      },
    );
  }

  Widget _rows(int count) {
    final rows = <Widget>[];
    for (var start = 0; start < children.length; start += count) {
      if (rows.isNotEmpty) {
        rows.add(SizedBox(height: gap));
      }
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < count; i++) ...[
                if (i > 0) SizedBox(width: gap),
                Expanded(
                  child: start + i < children.length
                      ? children[start + i]
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }
}

/// Inner tile inside a card (surface-3, radius 10).
class RdInset extends StatelessWidget {
  const RdInset({
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.radius = RdRadii.inner,
    this.color = RdColors.surface3,
    super.key,
  });

  /// Section block of the operator detail panels (a surface-2 card on the
  /// surface-1 pane, radius 14, padding 16).
  const RdInset.section({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = RdRadii.card,
    this.color = RdColors.surface2,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: child,
    );
  }
}

/// Section heading: bold [title] (announced as a header) with an optional
/// [description] line below it.
class RdHeading extends StatelessWidget {
  const RdHeading(
    this.title, {
    this.description,
    this.fontSize = 15,
    this.color = RdColors.text,
    this.letterSpacing,
    this.descriptionStyle = RdText.muted,
    super.key,
  });

  final String title;
  final String? description;
  final double fontSize;
  final Color color;
  final double? letterSpacing;
  final TextStyle descriptionStyle;

  @override
  Widget build(BuildContext context) {
    final heading = Semantics(
      header: true,
      child: Text(
        title,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          letterSpacing: letterSpacing,
          color: color,
        ),
      ),
    );
    if (description == null || description!.isEmpty) {
      return heading;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        heading,
        const SizedBox(height: 4),
        Text(description!, style: descriptionStyle),
      ],
    );
  }
}

/// The tiles of one of many sections in a scroll view. A grid builds its
/// first tile also far below the window, and with it the tile's picture is
/// loaded: one for every section. So a section that is not near the window is
/// only as high as its grid.
class RdSectionGrid extends StatelessWidget {
  const RdSectionGrid({
    required this.itemCount,
    required this.columns,
    required this.gap,
    required this.tileHeight,
    required this.itemBuilder,
    super.key,
  });

  final int itemCount;
  final int columns;
  final double gap;
  final double tileHeight;
  final IndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) {
    final rows = (itemCount / columns).ceil();
    final extent = rows == 0 ? 0.0 : rows * tileHeight + (rows - 1) * gap;
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final near = constraints.remainingCacheExtent > 0 &&
            constraints.scrollOffset + constraints.cacheOrigin < extent;
        return near
            ? SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisSpacing: gap,
                  crossAxisSpacing: gap,
                  mainAxisExtent: tileHeight,
                ),
                itemCount: itemCount,
                itemBuilder: itemBuilder,
              )
            : SliverToBoxAdapter(child: SizedBox(height: extent));
      },
    );
  }
}
