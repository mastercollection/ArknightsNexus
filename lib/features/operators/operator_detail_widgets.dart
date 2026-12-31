import 'package:flutter/material.dart';

import '../../ui/redesign/rd_widgets.dart';
import 'operator_detail_view_model.dart';
import 'operators_common.dart';
import 'potential_diff_display.dart';

export '../../ui/redesign/rd_rich_text.dart'
    show RichTextContent, TermTapCallback, detailBodyStyle;

/// Canvas chip (`chipPlain` / `chipCaution`) with inline children.
class DetailChip extends StatelessWidget {
  const DetailChip({required this.children, this.caution = false, super.key});

  DetailChip.text(String label, {bool caution = false, Key? key})
      : this(children: [Text(label)], caution: caution, key: key);

  final List<Widget> children;
  final bool caution;

  @override
  Widget build(BuildContext context) {
    return OpChip(
      kind: caution ? OpChipKind.caution : OpChipKind.plain,
      children: children,
    );
  }
}

/// Condition chip: elite icon + `Lv.N`, or the plain [label] when there is no
/// level (common trait fallback).
class ConditionChip extends StatelessWidget {
  const ConditionChip({
    this.elite,
    this.level,
    this.label = '',
    super.key,
  });

  final int? elite;
  final int? level;
  final String label;

  @override
  Widget build(BuildContext context) {
    return DetailChip(
      children: [
        if (elite != null && rdEliteAsset(elite) != null)
          RdEliteIcon(elite!, size: 18),
        Text(level != null ? 'Lv.$level' : label),
      ],
    );
  }
}

/// Attack range grid: `●` marks the operator, blue cells are in range. In a
/// matrix of `buildRangeDiffMatrix` the cells a skill adds are green with a
/// `+` and the ones it leaves out are outlined red with a `−`.
class RangeGrid extends StatelessWidget {
  const RangeGrid(
    this.matrix, {
    this.cell = 28,
    this.shrinkWrap = false,
    super.key,
  });

  final RangeMatrix matrix;
  final double cell;

  /// As wide as the grid instead of the whole row, to put two grids side by
  /// side.
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) {
    final active =
        matrix.rows.expand((row) => row).where((cell) => cell.isActive).length;
    final added = matrix.addedCount;
    final removed = matrix.removedCount;
    final grid = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Semantics(
        image: true,
        label: [
          '$active',
          matrix.id,
          if (added > 0) '+$added',
          if (removed > 0) '−$removed',
        ].join(' · '),
        excludeSemantics: true,
        child: Container(
          key: ValueKey('range-${matrix.id}'),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: RdColors.surface3,
            borderRadius: BorderRadius.circular(RdRadii.inner),
            border: Border.all(color: RdColors.hairline),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              for (final row in matrix.rows)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    for (final value in row) RangeCellBox(value, size: cell),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
    return shrinkWrap
        ? grid
        : Align(alignment: Alignment.centerLeft, child: grid);
  }
}

/// One cell of a [RangeGrid]; also the sample in the legend of a range
/// comparison.
class RangeCellBox extends StatelessWidget {
  const RangeCellBox(this.cell, {required this.size, super.key});

  final RangeMatrixCell cell;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (
      Color border,
      Color fill,
      String glyph,
      Color glyphColor
    ) = cell.isOrigin
        ? (RdColors.warning, RdColors.warningFill, '●', RdColors.warningText)
        : switch (cell.change) {
            RangeCellChange.added => (
                RdColors.success,
                RdColors.successFill,
                '+',
                RdColors.success,
              ),
            RangeCellChange.removed => (
                RdColors.dangerLine,
                Colors.transparent,
                '−',
                RdColors.dangerText,
              ),
            RangeCellChange.none => cell.isActive
                ? (
                    RdColors.accentLine,
                    RdColors.accentSoft,
                    '',
                    RdColors.accentText,
                  )
                : (RdColors.hairline, RdColors.white3, '', RdColors.text3),
          };
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(RdRadii.chip),
        border: Border.all(color: border),
      ),
      child: glyph.isEmpty
          ? null
          : Text(
              glyph,
              style: TextStyle(
                fontSize: cell.isOrigin ? 11 : 13,
                height: cell.isOrigin ? null : 1,
                fontWeight: FontWeight.w700,
                color: glyphColor,
              ),
            ),
    );
  }
}

/// Potential variants that could not be folded into inline badges, shared by
/// talent cards and module candidates (top border, one card per variant).
class PotentialVariantList extends StatelessWidget {
  const PotentialVariantList({
    required this.variants,
    this.ranges = const {},
    this.rangeCell = 28,
    this.onTermTap,
    super.key,
  });

  final List<TalentPotentialVariant> variants;

  /// Range matrix per variant key (module candidates only).
  final Map<String, RangeMatrix?> ranges;
  final double rangeCell;
  final TermTapCallback? onTermTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(top: 10),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: RdColors.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          for (final variant in variants)
            if (variant.hasFallback || ranges[variant.key] != null)
              Container(
                key: ValueKey(variant.key),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: RdColors.white3,
                  borderRadius: BorderRadius.circular(RdRadii.card),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    if (variant.hasFallback) ...[
                      DetailChip.text(variant.potentialLabel),
                      RichTextContent(
                        segments: variant.fallbackDescriptionSegments!,
                        style: const TextStyle(
                          fontSize: 13,
                          height: 1.6,
                          color: RdColors.text,
                        ),
                        onTermTap: onTermTap,
                      ),
                    ],
                    if (ranges[variant.key] case final range?)
                      RangeGrid(range, cell: rangeCell),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

/// Wrap of header pieces (`flex flex-wrap items-center gap-2`).
class DetailHeaderWrap extends StatelessWidget {
  const DetailHeaderWrap({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: children,
    );
  }
}
