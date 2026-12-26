import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data_sources/image_source.dart';
import '../../domain/packs/skins.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/rich_description.dart';
import '../../services/skin_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../../widgets/cached_image.dart';
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedDescription, unreleasedLabel;
import 'skins_filter.dart';
import 'skins_format.dart';

/// The `portraitId`s found to have no card this session. [SkinPortrait]
/// notes them, so the viewer does not wait for a preview that is not there.
final _missingCardsProvider = Provider<Set<String>>((ref) => {});

/// Opens the viewer on [arts], all of one operator, at [index]. Only then,
/// and only for the one on show, is a full illustration downloaded; until it
/// is there, the picture [SkinPortrait] shows stands in for it.
void showSkinArts(
  BuildContext context, {
  required NexusI18n i18n,
  required String operatorName,
  required List<SkinArt> arts,
  int index = 0,
}) {
  final withoutCard = ProviderScope.containerOf(context, listen: false)
      .read(_missingCardsProvider);
  showRdImageGallery(
    context,
    images: [
      for (final art in arts)
        RdViewerImage(
          kind: CachedImageKind.fullArt,
          id: art.portraitId,
          title: '$operatorName · ${skinArtLabel(i18n, art)}',
          previewKind: withoutCard.contains(art.portraitId)
              ? CachedImageKind.portrait
              : CachedImageKind.portraitCard,
          previewId: withoutCard.contains(art.portraitId)
              ? art.avatarId
              : art.portraitId,
        ),
    ],
    initialIndex: index < 0 ? 0 : index,
    closeLabel: i18n.t('kit.viewer.close'),
    previousLabel: i18n.t('kit.viewer.previous'),
    nextLabel: i18n.t('kit.viewer.next'),
  );
}

/// The half-body card of an art, [width] by twice that, or the upper part of
/// it that fits [height]. The newest outfits have none upstream for a while;
/// their avatar stands in then.
class SkinPortrait extends StatelessWidget {
  const SkinPortrait({
    required this.art,
    required this.width,
    double? height,
    this.radius = RdRadii.inner,
    super.key,
  }) : height = height ?? width * 2;

  final SkinArt art;
  final double width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: ColoredBox(
        color: RdColors.portrait,
        child: SizedBox(
          width: width,
          height: height,
          // The box cuts off the lower part of the art, never the head.
          child: OverflowBox(
            alignment: Alignment.topCenter,
            maxHeight: width * 2,
            child: CachedImage(
              kind: CachedImageKind.portraitCard,
              id: art.portraitId,
              width: width,
              height: width * 2,
              shape: BoxShape.rectangle,
              borderRadius: BorderRadius.zero,
              loading: const SizedBox.expand(),
              placeholder: Align(
                alignment: Alignment.topCenter,
                child: SizedBox(
                  height: height,
                  child: Center(child: _CardlessAvatar(art: art, width: width)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Stands in for a card that is not there, which it notes for the viewer: it
/// is only built once that is known.
class _CardlessAvatar extends ConsumerStatefulWidget {
  const _CardlessAvatar({required this.art, required this.width});

  final SkinArt art;
  final double width;

  @override
  ConsumerState<_CardlessAvatar> createState() => _CardlessAvatarState();
}

class _CardlessAvatarState extends ConsumerState<_CardlessAvatar> {
  @override
  void initState() {
    super.initState();
    _note();
  }

  @override
  void didUpdateWidget(_CardlessAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.art.portraitId != widget.art.portraitId) {
      _note();
    }
  }

  void _note() => ref.read(_missingCardsProvider).add(widget.art.portraitId);

  @override
  Widget build(BuildContext context) {
    return CachedImage(
      kind: CachedImageKind.portrait,
      id: widget.art.avatarId,
      size: widget.width,
      shape: BoxShape.rectangle,
      borderRadius: BorderRadius.zero,
      loading: const SizedBox.expand(),
      placeholder: Center(
        child: Icon(
          Icons.checkroom_outlined,
          size: widget.width * 0.3,
          color: RdColors.text3,
        ),
      ),
    );
  }
}

/// A [SkinPortrait] that opens the full art.
class SkinPortraitButton extends StatelessWidget {
  const SkinPortraitButton({
    required this.art,
    required this.width,
    required this.label,
    required this.onPressed,
    super.key,
  });

  final SkinArt art;
  final double width;

  /// For screen readers and the tooltip.
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: label,
        child: Stack(
          children: [
            SkinPortrait(art: art, width: width),
            const Positioned(
              right: 6,
              bottom: 6,
              child: _CornerIcon(icon: Icons.zoom_out_map),
            ),
            Positioned.fill(
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: BorderRadius.circular(RdRadii.inner),
                  onTap: onPressed,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A small mark over a portrait, readable on any picture.
class _CornerIcon extends StatelessWidget {
  const _CornerIcon({required this.icon, this.tooltip, this.onTap});

  final IconData icon;
  final String? tooltip;

  /// What a tap on the picture below does.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final mark = Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: RdColors.disabledVeil,
        borderRadius: BorderRadius.circular(RdRadii.chip),
      ),
      child: Icon(icon, size: 15, color: RdColors.text),
    );
    final tooltip = this.tooltip;
    if (tooltip == null) {
      return mark;
    }
    return MouseRegion(
      // That of the ink well below.
      cursor: WidgetStateMouseCursor.adaptiveClickable.resolve(const {}),
      child: GestureDetector(
        onTap: onTap,
        excludeFromSemantics: true,
        child: Tooltip(message: tooltip, child: mark),
      ),
    );
  }
}

IconData skinTraitIcon(SkinTrait trait) => switch (trait) {
      SkinTrait.onSale => Icons.storefront_outlined,
      SkinTrait.rerun => Icons.replay,
      SkinTrait.dynamicArt => Icons.animation,
      SkinTrait.ownVoice => Icons.record_voice_over_outlined,
    };

/// An outfit in the gallery: its card art, name and operator.
class OutfitCard extends StatelessWidget {
  const OutfitCard({
    required this.i18n,
    required this.outfit,
    required this.operatorName,
    required this.width,
    required this.now,
    required this.onTap,
    super.key,
  });

  final NexusI18n i18n;
  final Outfit outfit;
  final String operatorName;
  final double width;

  /// Seconds since 1970.
  final int now;
  final VoidCallback onTap;

  /// Two text lines at the largest text size the card allows.
  static const _textHeight = 58.0;

  /// The lower fifth of the art stays out: the face is in the upper part, and
  /// a row more fits a screen.
  static double _artHeight(double width) => width * 1.6;

  static double heightFor(double width) => _artHeight(width) + _textHeight;

  @override
  Widget build(BuildContext context) {
    final source = outfit.unreleasedSource;
    final onSale = outfitHasTrait(outfit, SkinTrait.onSale, now);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: Semantics(
        button: true,
        child: Material(
          color: RdColors.surface2,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(RdRadii.inner),
            side: const BorderSide(color: RdColors.hairline),
          ),
          child: Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SkinPortrait(
                    art: outfit,
                    width: width,
                    height: _artHeight(width),
                    radius: 0,
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            outfit.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              height: 1.35,
                              fontWeight: FontWeight.w600,
                              color: RdColors.text,
                            ),
                          ),
                          Text(
                            operatorName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              height: 1.35,
                              color: RdColors.text2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              Positioned(
                left: 6,
                top: 6,
                right: 6,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (source != null)
                      Flexible(
                        child: UnreleasedBadge(
                          label: unreleasedLabel(i18n, source),
                          small: true,
                        ),
                      )
                    else if (onSale)
                      Flexible(child: _OnSaleBadge(i18n: i18n)),
                  ],
                ),
              ),
              Positioned.fill(
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(onTap: onTap),
                ),
              ),
              // Over the tap area, or their tooltips would never see the
              // mouse; so they pass a tap on themselves.
              Positioned(
                right: 6,
                top: _artHeight(width) - 30,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final trait in const [
                      SkinTrait.ownVoice,
                      SkinTrait.dynamicArt,
                    ])
                      if (outfitHasTrait(outfit, trait, now))
                        Padding(
                          padding: const EdgeInsetsDirectional.only(start: 4),
                          child: _CornerIcon(
                            icon: skinTraitIcon(trait),
                            tooltip: skinTraitLabel(i18n, trait),
                            onTap: onTap,
                          ),
                        ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OnSaleBadge extends StatelessWidget {
  const _OnSaleBadge({required this.i18n});

  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: const Color(0xFF12291F),
        borderRadius: BorderRadius.circular(RdRadii.chip),
        border: Border.all(color: RdColors.success.withValues(alpha: 0.45)),
      ),
      child: Text(
        skinTraitLabel(i18n, SkinTrait.onSale),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 10,
          height: 1.3,
          fontWeight: FontWeight.w700,
          color: RdColors.success,
        ),
      ),
    );
  }
}

/// The badges of an outfit's details: unreleased, on sale or about to be,
/// animated, own voice lines.
class OutfitBadges extends StatelessWidget {
  const OutfitBadges({
    required this.i18n,
    required this.outfit,
    required this.clock,
    super.key,
  });

  final NexusI18n i18n;
  final Outfit outfit;
  final DateTime Function() clock;

  @override
  Widget build(BuildContext context) {
    final now = skinSecondsOf(clock());
    final source = outfit.unreleasedSource;
    final form = outfit.formProfession;
    // The sales of an unreleased outfit run in another region.
    final running = source == null ? outfit.saleAt(now) : null;
    final next =
        source == null && running == null ? outfit.nextSaleAfter(now) : null;
    final badges = [
      if (source != null)
        UnreleasedBadge(
          label: unreleasedLabel(i18n, source),
          tooltip: unreleasedDescription(i18n, source),
        ),
      if (running != null)
        RdCountdownChip(
          // The end is the last second of the sale.
          until: skinTimeOf(running.end + 1),
          i18n: i18n,
          prefix: i18n.t('skins.sale.endsIn'),
          endedLabel: i18n.t('skins.sale.ended'),
          now: clock,
        ),
      if (next != null)
        RdCountdownChip(
          until: skinTimeOf(next.start),
          i18n: i18n,
          prefix: i18n.t('skins.sale.startsIn'),
          endedLabel: i18n.t('skins.trait.onSale'),
          now: clock,
        ),
      if (form != null) RdPill(label: i18n.profession(form)),
      for (final trait in const [SkinTrait.dynamicArt, SkinTrait.ownVoice])
        if (outfitHasTrait(outfit, trait, now))
          RdPill(
            label: skinTraitLabel(i18n, trait),
            color: RdColors.accentSoft,
            textColor: RdColors.accentText,
          ),
    ];
    return badges.isEmpty
        ? const SizedBox.shrink()
        : Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: badges,
          );
  }
}

/// Everything the game says about an outfit: art, series, illustrator, how
/// and when it is to be had, and its texts.
class OutfitDetails extends StatelessWidget {
  const OutfitDetails({
    required this.i18n,
    required this.outfit,
    required this.brand,
    required this.clock,
    required this.onOpenArt,
    this.text,
    this.showName = true,
    super.key,
  });

  final NexusI18n i18n;
  final Outfit outfit;
  final SkinBrand? brand;
  final DateTime Function() clock;
  final VoidCallback onOpenArt;

  /// Null while the texts are loading or when they cannot be had.
  final OutfitText? text;

  /// False where the name stands above already (a sheet's header).
  final bool showName;

  @override
  Widget build(BuildContext context) {
    final text = this.text;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 520;
        final portrait = SkinPortraitButton(
          art: outfit,
          width: wide ? 132 : 104,
          label: i18n.t('skins.openArt'),
          onPressed: onOpenArt,
        );
        final facts = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showName) ...[
              RdHeading(outfit.name, fontSize: 16),
              const SizedBox(height: 8),
            ],
            OutfitBadges(i18n: i18n, outfit: outfit, clock: clock),
            const SizedBox(height: 10),
            _Facts(
              i18n: i18n,
              outfit: outfit,
              brand: brand,
              wide: wide,
            ),
          ],
        );
        final texts = text == null || text.isEmpty
            ? null
            : OutfitTexts(text: text, i18n: i18n);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                portrait,
                SizedBox(width: wide ? 18 : 12),
                Expanded(
                  child: wide && texts != null
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            facts,
                            const SizedBox(height: 14),
                            texts,
                          ],
                        )
                      : facts,
                ),
              ],
            ),
            if (!wide && texts != null) ...[const SizedBox(height: 14), texts],
          ],
        );
      },
    );
  }
}

/// The game's texts of an outfit.
class OutfitTexts extends StatelessWidget {
  const OutfitTexts({required this.text, required this.i18n, super.key});

  final OutfitText text;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 13, height: 1.65, color: RdColors.text2);
    final parts = <Widget>[
      if (text.usage.isNotEmpty)
        Text(
          text.usage,
          style: const TextStyle(
            fontSize: 13,
            height: 1.5,
            fontWeight: FontWeight.w600,
            color: RdColors.text,
          ),
        ),
      if (text.content.isNotEmpty)
        RichTextContent(
          segments: parseRichMarkup(text.content, colors: true),
          style: style,
        ),
      if (text.description.isNotEmpty)
        Container(
          padding: const EdgeInsetsDirectional.only(start: 10),
          decoration: const BoxDecoration(
            border: BorderDirectional(
              start: BorderSide(color: RdColors.border, width: 2),
            ),
          ),
          child: RichTextContent(
            segments: parseRichMarkup(text.description, colors: true),
            style: style.copyWith(color: RdColors.text3),
          ),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (index, part) in parts.indexed) ...[
          if (index > 0) const SizedBox(height: 8),
          part,
        ],
      ],
    );
  }
}

class _Facts extends StatelessWidget {
  const _Facts({
    required this.i18n,
    required this.outfit,
    required this.brand,
    required this.wide,
  });

  final NexusI18n i18n;
  final Outfit outfit;
  final SkinBrand? brand;

  /// Side by side instead of one per line.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final brand = this.brand;
    // `에포크/XXIX` names its brand; a collaboration (`Ave Mujica`) does not.
    final series = brand == null || outfit.series.contains(brand.name)
        ? outfit.series
        : '${brand.name} · ${outfit.series}';
    // The dates of another region say so.
    final source = outfit.unreleasedSource;
    final region = source == null ? '' : ' (${source.toUpperCase()})';
    final facts = [
      if (series.isNotEmpty) _fact('skins.field.brand', [series]),
      if (outfit.artist.isNotEmpty)
        _fact('skins.field.artist', [outfit.artist]),
      if (outfit.obtain.isNotEmpty)
        _fact('skins.field.obtain', [outfit.obtain]),
      if (outfit.releasedAt > 0)
        _fact(
          'skins.field.released',
          ['${formatSkinDate(outfit.releasedAt)}$region'],
        ),
      if (outfit.sales.isNotEmpty)
        _fact(
          'skins.field.sales',
          [
            for (final sale in outfit.sales.reversed)
              '${formatOutfitSale(sale)}$region',
          ],
          note: i18n.t('skins.field.salesNote'),
        ),
    ];
    return wide
        ? Wrap(spacing: 28, runSpacing: 10, children: facts)
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: facts,
          );
  }

  Widget _fact(String labelKey, List<String> lines, {String? note}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: Text(i18n.t(labelKey), style: RdText.small)),
            if (note != null) ...[
              const SizedBox(width: 4),
              Tooltip(
                message: note,
                triggerMode: TooltipTriggerMode.tap,
                child: const Icon(
                  Icons.info_outline,
                  size: 14,
                  color: RdColors.text3,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 1),
        for (final line in lines)
          Text(
            line,
            style: const TextStyle(
              fontSize: 13,
              height: 1.45,
              color: RdColors.text,
            ),
          ),
      ],
    );
  }
}
