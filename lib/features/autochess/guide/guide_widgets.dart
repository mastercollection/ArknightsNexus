import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/packs/autochess.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../services/rich_description.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../operators/operators_common.dart';
import '../autochess_tool.dart';

/// The tag families of the mode's texts.
const _tagFamilies = {'ba', 'autochess', 'acdm'};

/// A text of the game with its colours; conditions in angle brackets stay as
/// they are.
class GuideText extends StatelessWidget {
  const GuideText(this.text, {this.style = bodyStyle, super.key});

  final String text;
  final TextStyle style;

  static const bodyStyle = TextStyle(
    fontSize: 14,
    height: 1.6,
    color: RdColors.text,
  );
  static const smallStyle = TextStyle(
    fontSize: 13,
    height: 1.55,
    color: RdColors.text2,
  );

  @override
  Widget build(BuildContext context) => RichTextContent(
        segments: parseRichMarkup(
          text,
          colors: true,
          highlightFamilies: _tagFamilies,
        ),
        style: style,
      );
}

/// A text in a tile of a fixed height. Every line is as tall as the style
/// says, whichever fonts its glyphs come from; [guideLines] says how much
/// room it needs.
class GuideTileText extends StatelessWidget {
  const GuideTileText(
    this.text, {
    required this.style,
    this.maxLines = 1,
    super.key,
  });

  final String text;

  /// With a font size and a line height.
  final TextStyle style;
  final int maxLines;

  static final title = RdText.sectionTitle.copyWith(height: 1.35);
  static final line = RdText.small.copyWith(height: 1.5);
  static final body = line.copyWith(color: RdColors.text2);

  @override
  Widget build(BuildContext context) => Text(
        text,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        strutStyle: _strutOf(style),
        style: style,
      );
}

StrutStyle _strutOf(TextStyle style) => StrutStyle(
      fontSize: style.fontSize,
      height: style.height,
      forceStrutHeight: true,
    );

/// The height of a [GuideTileText] of [lines] lines at the user's text size.
double guideLines(BuildContext context, TextStyle style, [int lines = 1]) {
  final painter = TextPainter(
    text: TextSpan(text: List.filled(lines, ' ').join('\n'), style: style),
    strutStyle: _strutOf(style),
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();
  final height = painter.height;
  painter.dispose();
  return height.ceilToDouble();
}

/// Space below the last entry of a page; the frame leaves it to the page.
double guideListEnd(BuildContext context) =>
    context.rdLayout == RdLayout.compact ? 24 : 48;

/// A card that can be tapped.
class GuideTile extends StatelessWidget {
  const GuideTile({required this.child, required this.onTap, super.key});

  static const padding = EdgeInsets.all(12);

  final Widget child;
  final VoidCallback? onTap;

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

/// The tier of an operator or an equipment, as a small box in its colour.
class GuideTierBadge extends StatelessWidget {
  const GuideTierBadge({required this.tier, required this.i18n, super.key});

  final int tier;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final color = guideTierColor(tier);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(RdRadii.chip),
      ),
      child: Text(
        i18n.t('autochess.tier', {'tier': tier}),
        maxLines: 1,
        softWrap: false,
        style: TextStyle(
          fontSize: 11,
          height: 1.4,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

Color guideTierColor(int tier) => switch (tier) {
      1 || 2 => RdColors.text2,
      3 || 4 => RdColors.accentHover,
      _ => RdColors.gold,
    };

/// "Our reading": what no table says and the app concludes.
class GuideReadingNote extends StatelessWidget {
  const GuideReadingNote({required this.text, required this.i18n, super.key});

  final String text;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(
          children: [
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: RdPill(
                  label: i18n.t('autochess.reading'),
                  color: RdColors.warningFill,
                  textColor: RdColors.estimate,
                  fontSize: 11,
                ),
              ),
            ),
            TextSpan(text: text),
          ],
        ),
        style: RdText.small.copyWith(height: 1.6, color: RdColors.text2),
      );
}

/// A quiet line of ours below something.
class GuideNote extends StatelessWidget {
  const GuideNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: RdText.small.copyWith(height: 1.5));
}

/// A heading inside a sheet or card with what belongs to it.
class GuideBlock extends StatelessWidget {
  const GuideBlock({
    required this.title,
    required this.children,
    this.gap = 8,
    super.key,
  });

  final String title;
  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            RdHeading(title, fontSize: 14),
            for (final child in children) ...[SizedBox(height: gap), child],
          ],
        ),
      );
}

/// A one-line link to something else of the season.
class GuideLink extends StatelessWidget {
  const GuideLink({
    required this.label,
    required this.onTap,
    this.leading,
    this.note,
    super.key,
  });

  final String label;

  /// A quiet line below the name.
  final String? note;
  final Widget? leading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: onTap != null,
        child: Material(
          color: RdColors.surface3,
          borderRadius: BorderRadius.circular(RdRadii.control),
          child: InkWell(
            borderRadius: BorderRadius.circular(RdRadii.control),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
                child: Row(
                  children: [
                    if (leading != null) ...[
                      leading!,
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color:
                                  onTap == null ? RdColors.text : RdColors.link,
                            ),
                          ),
                          if (note != null)
                            Text(
                              note!,
                              style: RdText.small.copyWith(height: 1.45),
                            ),
                        ],
                      ),
                    ),
                    if (onTap != null)
                      const Icon(
                        Icons.chevron_right,
                        size: 18,
                        color: RdColors.text3,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

/// Links that stand side by side where there is room.
class GuideLinkGrid extends StatelessWidget {
  const GuideLinkGrid({
    required this.children,
    this.minTileWidth = 220,
    super.key,
  });

  final List<Widget> children;
  final double minTileWidth;

  @override
  Widget build(BuildContext context) => RdAutoGrid(
        minTileWidth: minTileWidth,
        gap: 6,
        children: children,
      );
}

/// An operator of the season with its picture, leading to it in the list.
class GuidePieceLink extends StatelessWidget {
  const GuidePieceLink({
    required this.piece,
    required this.onTap,
    super.key,
  });

  final AutochessPiece piece;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GuideLink(
        key: ValueKey('autochess-piece-link-${piece.id}'),
        leading: GuidePortrait(piece: piece, size: 32),
        label: piece.name,
        onTap: onTap,
      );
}

/// The picture of the operator of [piece], in the form it has.
class GuidePortrait extends StatelessWidget {
  const GuidePortrait({required this.piece, required this.size, super.key});

  final AutochessPiece piece;
  final double size;

  @override
  Widget build(BuildContext context) => RdPortrait(
        charId: piece.tmplId ?? piece.charId ?? '',
        name: piece.name,
        size: size,
        radius: math.min(RdRadii.control, size * 0.2),
      );
}

/// Label and value of a sheet's facts, one under the other in a small box.
class GuideFact extends StatelessWidget {
  const GuideFact({required this.label, required this.value, super.key});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => RdInset(
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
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
      );
}

/// A small table of numbers: the first column is left, the others right.
class GuideTable extends StatelessWidget {
  const GuideTable({
    required this.header,
    required this.rows,
    this.firstFlex = 1,
    super.key,
  });

  final List<String> header;
  final List<List<Widget>> rows;

  /// How much wider the first column is than another.
  final double firstFlex;

  @override
  Widget build(BuildContext context) {
    TableRow row(List<Widget> cells, {bool isHeader = false}) => TableRow(
          decoration: isHeader
              ? null
              : const BoxDecoration(
                  border: Border(top: BorderSide(color: RdColors.line)),
                ),
          children: [
            for (final (index, cell) in cells.indexed)
              Padding(
                padding: EdgeInsets.only(
                  left: index == 0 ? 0 : 8,
                  top: isHeader ? 0 : 8,
                  bottom: 8,
                ),
                child: Align(
                  alignment: index == 0
                      ? AlignmentDirectional.centerStart
                      : AlignmentDirectional.centerEnd,
                  child: cell,
                ),
              ),
          ],
        );
    return DefaultTextStyle.merge(
      style: const TextStyle(fontSize: 13, height: 1.4, color: RdColors.text),
      child: Table(
        columnWidths: {0: FlexColumnWidth(firstFlex)},
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          row(
            [
              for (final (index, label) in header.indexed)
                Text(
                  label,
                  textAlign: index == 0 ? TextAlign.start : TextAlign.end,
                  style: RdText.small,
                ),
            ],
            isHeader: true,
          ),
          for (final cells in rows) row(cells),
        ],
      ),
    );
  }
}

/// The frame of an entry's sheet: its name, what it is, and the badge of a
/// season the region does not have yet.
class GuideSheet extends StatelessWidget {
  const GuideSheet({
    required this.title,
    required this.season,
    required this.i18n,
    required this.children,
    this.leading,
    this.pills = const [],
    super.key,
  });

  final String title;
  final AutochessSeason season;
  final NexusI18n i18n;
  final List<Widget> children;
  final Widget? leading;
  final List<Widget> pills;

  @override
  Widget build(BuildContext context) {
    final source = season.info.unreleasedSource;
    return RdSheetFrame(
      semanticLabel: title,
      closeLabel: i18n.t('kit.viewer.close'),
      header: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 14)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(title, style: RdText.mobileTitle),
                ),
                if (pills.isNotEmpty || source != null) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ...pills,
                      if (source != null)
                        UnreleasedBadge(label: unreleasedLabel(i18n, source)),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }
}

/// Opens [builder]'s sheet. Its links close it with the address they lead
/// to, which is then pushed: back leads to the page the sheet was over.
Future<void> showGuideSheet(
  BuildContext context, {
  required WidgetBuilder builder,
  double maxWidth = 620,
}) async {
  final target = await showRdSheet<String>(
    context: context,
    maxWidth: maxWidth,
    builder: builder,
  );
  if (target != null && context.mounted) {
    await context.push(target);
  }
}

/// The bonds of a season with one open.
String autochessBondPath(String seasonId, String bondId) =>
    '${autochessSeasonPath(seasonId, page: 'bonds')}'
    '?bond=${Uri.encodeQueryComponent(bondId)}';

/// The items of a season with one open.
String autochessItemPath(String seasonId, String itemId) =>
    '${autochessSeasonPath(seasonId, page: 'items')}'
    '?item=${Uri.encodeQueryComponent(itemId)}';

/// The strategies of a season with one open.
String autochessStrategyPath(String seasonId, String bandId) =>
    '${autochessSeasonPath(seasonId, page: 'strategies')}'
    '?strategy=${Uri.encodeQueryComponent(bandId)}';

/// One line of a list, with a dot.
class GuideBullet extends StatelessWidget {
  const GuideBullet(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('·  ', style: GuideText.smallStyle),
            Expanded(child: GuideText(text, style: GuideText.smallStyle)),
          ],
        ),
      );
}

/// A card that shows [child] only once its heading is tapped.
class GuideFold extends StatefulWidget {
  const GuideFold({required this.title, required this.child, super.key});

  final String title;
  final Widget child;

  @override
  State<GuideFold> createState() => _GuideFoldState();
}

class _GuideFoldState extends State<GuideFold> {
  bool _isOpen = false;

  @override
  Widget build(BuildContext context) => Material(
        color: RdColors.card,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RdRadii.card),
          side: const BorderSide(color: RdColors.line2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: true,
              expanded: _isOpen,
              child: InkWell(
                onTap: () => setState(() => _isOpen = !_isOpen),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                  child: Row(
                    children: [
                      Expanded(child: RdHeading(widget.title)),
                      Icon(
                        _isOpen ? Icons.expand_less : Icons.expand_more,
                        size: 20,
                        color: RdColors.text3,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_isOpen)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: widget.child,
              ),
          ],
        ),
      );
}
