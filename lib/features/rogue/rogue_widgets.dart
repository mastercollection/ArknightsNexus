import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data_sources/image_source.dart';
import '../../domain/packs/rogue_guide.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/rich_description.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../../widgets/cached_image.dart';
import '../operators/operators_common.dart';
import 'rogue_filter.dart';

/// The tag families of Integrated Strategies texts. Every theme brings its
/// own (`ro4.get`, `ro4.lose`).
const _rogueTagFamilies = {
  'ba',
  'lv',
  'rolv',
  'ro',
  'ro1',
  'ro2',
  'ro3',
  'ro4',
  'ro5',
  'ro6',
  'ro7',
  'ro8',
};

/// A text of the game with its colours. Names in angle brackets stay as they
/// are.
class RogueText extends StatelessWidget {
  const RogueText(this.text, {this.style, super.key});

  final String text;
  final TextStyle? style;

  static const defaultStyle = TextStyle(
    fontSize: 13,
    height: 1.55,
    color: RdColors.text2,
  );

  @override
  Widget build(BuildContext context) {
    return RichTextContent(
      segments: parseRichMarkup(
        text,
        colors: true,
        highlightFamilies: _rogueTagFamilies,
      ),
      style: style ?? defaultStyle,
    );
  }
}

/// [text] without its markup, for lines that end in an ellipsis.
String roguePlainText(String text) =>
    stripRogueMarkup(text).replaceAll(RegExp(r'\s*\n\s*'), ' ');

/// How much larger than usual the user has text: what has a fixed height
/// grows with it.
double rogueTextScale(BuildContext context) =>
    math.max(1, MediaQuery.textScalerOf(context).scale(14) / 14);

/// A text in a card of a fixed height. Every line is as tall as the style
/// says, whichever fonts the glyphs come from: left alone, a Korean or
/// Chinese line is taller in one font than in the next, and the last one is
/// cut off. [rogueCardLines] says how much room it needs.
class RogueCardText extends StatelessWidget {
  const RogueCardText(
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
  static final body = RdText.small.copyWith(height: 1.5);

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

/// The height of a [RogueCardText] of [lines] lines at the user's text size.
double rogueCardLines(BuildContext context, TextStyle style, [int lines = 1]) {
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

/// Space below the last entry of a page's own list; the frame leaves it to
/// the page.
double rogueListEnd(BuildContext context) =>
    context.rdLayout == RdLayout.compact ? 24 : 48;

/// `제3구역` for the floors a run always passes; null from the sixth on. The
/// table goes on counting there, but those are places a run may end in
/// instead of one another (two of them call themselves the sixth), so a
/// number would say an order that is not there.
String? rogueFloorLabel(NexusI18n i18n, int? number) =>
    number == null || number > 5
        ? null
        : i18n.t('rogue.floor.number', {'number': number});

/// The game's name of the node type [id], when the theme has it.
String? rogueNodeName(RogueGuide? guide, String id) =>
    guide?.nodeType(id)?.name;

/// What the theme calls an emergency operation.
String rogueEmergencyLabel(NexusI18n i18n, RogueGuide guide) =>
    rogueNodeName(guide, 'BATTLE_ELITE') ?? i18n.t('rogue.op.emergency');

Color rogueRarityColor(RogueRarity rarity) => switch (rarity) {
      RogueRarity.normal => RdColors.text3,
      RogueRarity.rare => RdColors.accentHover,
      RogueRarity.superRare => RdColors.gold,
    };

/// The picture of a collectible, framed in the colour of its rarity.
class RogueRelicIcon extends StatelessWidget {
  const RogueRelicIcon({required this.relic, this.size = 52, super.key});

  final RogueRelic relic;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = rogueRarityColor(relic.rarity);
    final inner = size - 8;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: RdColors.surface3,
        borderRadius: BorderRadius.circular(RdRadii.control),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: CachedImage(
        kind: CachedImageKind.rogueItemIcon,
        id: relic.id,
        size: inner,
        shape: BoxShape.rectangle,
        fit: BoxFit.contain,
        placeholder: Center(
          child: Icon(
            Icons.diamond_outlined,
            size: size * 0.4,
            color: RdColors.text3,
          ),
        ),
      ),
    );
  }
}

/// The badge of an entry only a region ahead ([source]) has. Its texts are
/// that region's.
class RogueUnreleasedBadge extends StatelessWidget {
  const RogueUnreleasedBadge({
    required this.source,
    required this.i18n,
    this.small = false,
    super.key,
  });

  final String source;
  final NexusI18n i18n;

  /// In a line of a list card.
  final bool small;

  /// The badge for a line that names something from [source]; null for what
  /// the region has.
  static Widget? inLine(NexusI18n i18n, String? source) => source == null
      ? null
      : RogueUnreleasedBadge(source: source, i18n: i18n, small: true);

  @override
  Widget build(BuildContext context) => UnreleasedBadge(
        label: unreleasedLabel(i18n, source),
        tooltip: i18n.t(
          'rogue.unreleased.note',
          {'source': source.toUpperCase()},
        ),
        small: small,
      );
}

/// A card that can be tapped, with the page's card colours.
class RogueTapCard extends StatelessWidget {
  const RogueTapCard({
    required this.child,
    required this.onTap,
    this.semanticLabel,
    this.padding = defaultPadding,
    this.color = RdColors.card,
    super.key,
  });

  static const defaultPadding = EdgeInsets.all(12);

  final Widget child;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final EdgeInsets padding;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: onTap != null,
      label: semanticLabel,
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
}

/// A one-line link to another entry of the guide: icon, name, chevron.
class RogueLink extends StatelessWidget {
  const RogueLink({
    required this.label,
    required this.onTap,
    this.leading,
    this.badge,
    this.note,
    super.key,
  });

  final String label;

  /// A quiet line below the name.
  final String? note;
  final Widget? leading;

  /// After the name.
  final Widget? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final note = this.note;
    return Semantics(
      button: true,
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
                  if (leading != null) ...[leading!, const SizedBox(width: 10)],
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              label,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: RdColors.link,
                              ),
                            ),
                            if (badge != null) badge!,
                          ],
                        ),
                        if (note != null && note.isNotEmpty)
                          Text(note, style: RdText.small),
                      ],
                    ),
                  ),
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
}

/// A section title with the number of entries and an optional note.
class RogueSectionHeader extends StatelessWidget {
  const RogueSectionHeader({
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
  Widget build(BuildContext context) {
    final note = this.note;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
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
          if (note != null) ...[
            const SizedBox(height: 4),
            Text(note, style: RdText.small.copyWith(height: 1.45)),
          ],
        ],
      ),
    );
  }
}

/// A line with an icon before it: a condition, a hint, a remark.
class RogueNoteLine extends StatelessWidget {
  const RogueNoteLine({
    required this.icon,
    required this.text,
    this.color = RdColors.text3,
    super.key,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Icon(icon, size: 14, color: color),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: RogueText(
            text,
            style: TextStyle(fontSize: 12, height: 1.5, color: color),
          ),
        ),
      ],
    );
  }
}

/// The scrolling body of a tab whose content is short enough to build whole.
class RogueTabScroll extends StatelessWidget {
  const RogueTabScroll({required this.name, required this.children, super.key});

  /// Keeps the tab's own scroll position while the page is open.
  final String name;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: PageStorageKey('rogue-$name'),
      padding: EdgeInsets.only(bottom: rogueListEnd(context)),
      children: children,
    );
  }
}
