import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../domain/rich_text_segment.dart';
import 'rd_tokens.dart';

typedef TermTapCallback = void Function(String key, String label);

/// Description paragraph style of the detail canvas (14px, line-height 1.75).
const detailBodyStyle = TextStyle(
  fontSize: 14,
  height: 1.75,
  color: RdColors.body,
);

/// Colour of a highlight span by the [tag] that opened it. Every `ba.*` tag
/// and a run without a tag keep the one highlight colour of operator pages.
/// In the other families a worsened value (`.vdown`) or a loss (`.lose`) is
/// red and a remark (`.rem`) amber, as `richTextStyles` of `gamedata_const`
/// colours `cc.vdown` and `cc.rem`.
Color rdHighlightColor(String? tag) {
  // The parser's own test for the `ba` family.
  if (tag == null || tag.contains('ba.')) {
    return RdColors.accentHover;
  }
  if (tag.endsWith('.vdown') || tag.endsWith('.lose')) {
    return RdColors.danger;
  }
  if (tag.endsWith('.rem')) {
    return RdColors.warningText;
  }
  return RdColors.accentHover;
}

/// Colour of a `<color=...>` span on the app's dark surfaces, or null when it
/// says nothing here: white is the body colour of the game's own pages, and
/// a colour below 3:1 against surface-1 (the black of a light outfit page)
/// could not be read.
Color? rdMarkupColor(int argb) {
  if (argb == 0xFFFFFFFF) {
    return null;
  }
  final color = Color(argb);
  final a = color.computeLuminance() + 0.05;
  final b = RdColors.surface1.computeLuminance() + 0.05;
  return (a > b ? a / b : b / a) < 3 ? null : color;
}

/// Port of `components/RichTextContent.vue`.
///
/// Values render as plain text with potential-diff badges appended inline;
/// highlights are 600 weight in [rdHighlightColor], or in the colour their
/// markup names ([rdMarkupColor]); `<$...>` terms are underlined links that
/// open the term sheet.
class RichTextContent extends StatefulWidget {
  const RichTextContent({
    required this.segments,
    this.style,
    this.onTermTap,
    super.key,
  });

  final List<RichTextSegment> segments;
  final TextStyle? style;
  final TermTapCallback? onTermTap;

  @override
  State<RichTextContent> createState() => _RichTextContentState();
}

class _RichTextContentState extends State<RichTextContent> {
  final List<TapGestureRecognizer> _recognizers = [];
  int? _hoveredTerm;

  @override
  void dispose() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    super.dispose();
  }

  /// The tap recognizer of the [index]th term link. Recognizers outlive
  /// rebuilds: hovering a link rebuilds the text to recolour it, and a
  /// recognizer disposed by that rebuild would drop the click that follows.
  TapGestureRecognizer _recognizerAt(int index) {
    while (_recognizers.length <= index) {
      _recognizers.add(TapGestureRecognizer());
    }
    return _recognizers[index];
  }

  // The mouse can leave a link after this text was removed from the tree.
  void _setHovered(int? index) {
    if (mounted) {
      setState(() => _hoveredTerm = index);
    }
  }

  /// Drops recognizers for term links that no longer exist.
  void _trimRecognizers(int count) {
    while (_recognizers.length > count) {
      _recognizers.removeLast().dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style.merge(widget.style);
    var termIndex = 0;

    List<InlineSpan> badgesFor(List<RichInlineBadge> badges) {
      return [
        for (final badge in badges) ...[
          const WidgetSpan(child: SizedBox(width: 5)),
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: _InlineBadge(badge: badge, fontSize: base.fontSize ?? 14),
          ),
        ],
      ];
    }

    List<InlineSpan> spansFor(List<RichTextSegment> segments) {
      final spans = <InlineSpan>[];
      for (final segment in segments) {
        switch (segment) {
          case RichTextRun(:final text):
            spans.add(TextSpan(text: text));
          case RichValueRun(:final text, :final badges):
            spans.add(TextSpan(text: text));
            spans.addAll(badgesFor(badges));
          case RichHighlightRun(:final children, :final tag, color: final argb):
            final color =
                argb == null ? rdHighlightColor(tag) : rdMarkupColor(argb);
            spans.add(
              TextSpan(
                style: color == null
                    ? null
                    : TextStyle(color: color, fontWeight: FontWeight.w600),
                children: spansFor(children),
              ),
            );
          case RichTermRun(:final key, :final text, :final badges):
            final index = termIndex++;
            final recognizer = _recognizerAt(index)
              ..onTap = () => widget.onTermTap?.call(key, text);
            final hovered = _hoveredTerm == index;
            final color = hovered ? RdColors.accentText : RdColors.accentHover;
            spans.add(
              TextSpan(
                text: text,
                recognizer: recognizer,
                mouseCursor: SystemMouseCursors.click,
                onEnter: (_) => _setHovered(index),
                onExit: (_) {
                  if (_hoveredTerm == index) {
                    _setHovered(null);
                  }
                },
                style: TextStyle(
                  color: color,
                  decoration: TextDecoration.underline,
                  decorationColor: color,
                ),
              ),
            );
            spans.addAll(badgesFor(badges));
        }
      }
      return spans;
    }

    final spans = spansFor(widget.segments);
    _trimRecognizers(termIndex);
    return Text.rich(TextSpan(children: spans), style: base);
  }
}

/// Potential-diff badge (`값(+delta)` with the potential icon).
class _InlineBadge extends StatelessWidget {
  const _InlineBadge({required this.badge, required this.fontSize});

  final RichInlineBadge badge;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final icon = badge.iconAsset;
    return Container(
      padding: EdgeInsets.fromLTRB(icon != null ? 3 : 8, 1, 8, 1),
      decoration: BoxDecoration(
        color: RdColors.soft,
        borderRadius: BorderRadius.circular(RdRadii.chip),
        border: Border.all(color: RdColors.white8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Image.asset(icon, width: 15, height: 15, fit: BoxFit.contain),
            const SizedBox(width: 4),
          ],
          Text(
            badge.text,
            style: TextStyle(
              fontSize: fontSize * 0.8,
              height: 1.4,
              fontWeight: FontWeight.w500,
              decoration: TextDecoration.none,
              color: RdColors.text,
            ),
          ),
        ],
      ),
    );
  }
}
