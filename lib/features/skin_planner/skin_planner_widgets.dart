import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data_sources/image_source.dart';
import '../../domain/packs/skins.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/skin_planner_service.dart';
import '../../services/skin_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../../widgets/cached_image.dart';
import '../events/events_format.dart' show formatEventMonth;
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedContentDescription, unreleasedLabel;
import '../shared/number_format.dart';
import '../skins/outfit_widgets.dart';
import '../skins/skins_filter.dart';
import '../skins/skins_format.dart';
import 'skin_planner_controller.dart';

/// When an outfit can be bought: the days the tables name, or an estimated
/// month that says so.
String plannerWhen(NexusI18n i18n, PlannerOutfit entry) {
  final sale = entry.sale;
  return switch (entry.timing) {
    OutfitTiming.onSale || OutfitTiming.announced => formatOutfitSale(sale!),
    OutfitTiming.estimated => i18n.t('skin_planner.when.estimate', {
        'month': formatEventMonth(i18n, entry.estimatedAt!),
      }),
    OutfitTiming.undated => i18n.t('skin_planner.when.none'),
    OutfitTiming.past => sale == null
        ? i18n.t('skin_planner.when.never')
        : i18n.t('skin_planner.when.last', {'dates': formatOutfitSale(sale)}),
  };
}

/// Days in the text colour, an estimate and what has no date apart from it.
Color _whenColor(OutfitTiming timing) => switch (timing) {
      OutfitTiming.onSale => RdColors.success,
      OutfitTiming.announced => RdColors.text,
      OutfitTiming.estimated => RdColors.estimate,
      _ => RdColors.text3,
    };

/// A whole number that may be missing. While the field is empty, [fallback]
/// stands in it: the value that counts instead, or what belongs here.
class PlannerAmountField extends StatefulWidget {
  const PlannerAmountField({
    required this.value,
    required this.fallback,
    required this.semanticLabel,
    required this.onChanged,
    this.width = 92,
    this.height = 40,
    this.fallbackCounts = false,
    super.key,
  });

  final int? value;
  final String fallback;

  /// Whether [fallback] is a number the page works with, and not a label.
  final bool fallbackCounts;
  final String semanticLabel;
  final ValueChanged<int?> onChanged;
  final double width;
  final double height;

  @override
  State<PlannerAmountField> createState() => _PlannerAmountFieldState();
}

class _PlannerAmountFieldState extends State<PlannerAmountField> {
  late final _controller = TextEditingController(text: _text);
  final _focus = FocusNode();

  String get _text => widget.value?.toString() ?? '';

  @override
  void initState() {
    super.initState();
    _focus.addListener(_handleFocus);
  }

  @override
  void didUpdateWidget(PlannerAmountField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // `007` while typing is 7 already.
    if (int.tryParse(_controller.text) != widget.value) {
      _controller.text = _text;
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleFocus() {
    if (!_focus.hasFocus && _controller.text != _text) {
      _controller.text = _text;
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.width,
      child: Stack(
        alignment: Alignment.center,
        children: [
          RdNumberField(
            controller: _controller,
            focusNode: _focus,
            height: widget.height,
            fontSize: 14,
            semanticLabel: widget.semanticLabel,
            semanticHint: _text.isEmpty ? widget.fallback : null,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(
                '${SkinPlannerState.maxAmount}'.length,
              ),
            ],
            onChanged: (text) => widget.onChanged(int.tryParse(text)),
          ),
          ListenableBuilder(
            listenable: Listenable.merge([_controller, _focus]),
            builder: (context, _) =>
                _controller.text.isNotEmpty || _focus.hasFocus
                    ? const SizedBox.shrink()
                    : ExcludeSemantics(
                        child: IgnorePointer(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text(
                              widget.fallback,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: widget.fallbackCounts
                                  ? RdText.mono(
                                      fontSize: 14,
                                      color: RdColors.text2,
                                    )
                                  : const TextStyle(
                                      fontSize: 13,
                                      color: RdColors.text3,
                                    ),
                            ),
                          ),
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

/// The square avatar of an outfit; a tap opens the full art.
class _Avatar extends StatelessWidget {
  const _Avatar({
    required this.i18n,
    required this.outfit,
    required this.operatorName,
    required this.size,
    this.marksDynamicArt = false,
  });

  final NexusI18n i18n;
  final Outfit outfit;
  final String operatorName;
  final double size;

  /// Marks art that moves in the game; the app shows the still.
  final bool marksDynamicArt;

  @override
  Widget build(BuildContext context) {
    final label = i18n.t('skin_planner.openArt', {'name': outfit.name});
    void open() => showSkinArts(
          context,
          i18n: i18n,
          operatorName: operatorName,
          arts: [outfit],
        );
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: label,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(RdRadii.inner),
          child: ColoredBox(
            color: RdColors.portrait,
            child: Stack(
              children: [
                CachedImage(
                  kind: CachedImageKind.portrait,
                  id: outfit.avatarId,
                  size: size,
                  shape: BoxShape.rectangle,
                  borderRadius: BorderRadius.zero,
                  loading: SizedBox.square(dimension: size),
                  placeholder: SizedBox.square(
                    dimension: size,
                    child: const Icon(
                      Icons.checkroom_outlined,
                      size: 24,
                      color: RdColors.text3,
                    ),
                  ),
                ),
                Positioned.fill(
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(onTap: open),
                  ),
                ),
                if (marksDynamicArt && outfit.dynamicArt)
                  Positioned(
                    right: 5,
                    bottom: 5,
                    child: SkinCornerIcon(
                      icon: skinTraitIcon(SkinTrait.dynamicArt),
                      tooltip: skinTraitLabel(i18n, SkinTrait.dynamicArt),
                      onTap: open,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// An outfit in the sale calendar.
class PlannerCard extends StatelessWidget {
  const PlannerCard({
    required this.i18n,
    required this.entry,
    required this.operatorName,
    required this.series,
    required this.wanted,
    required this.price,
    required this.defaultPrice,
    required this.onToggle,
    required this.onPrice,
    required this.onOpen,
    super.key,
  });

  static const _padding = 10.0;
  static const _avatarSize = 104.0;
  static const _maxTextScale = 2.0;

  static double _textScale(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(10) / 10;

  /// Large text leaves too little of a name on one line.
  static int _nameLines(BuildContext context) =>
      _textScale(context) > 1.3 ? 2 : 1;

  /// Of the card at the user's text size: the lines of text above the row
  /// with the price.
  static double heightOf(BuildContext context) {
    final scale = _textScale(context).clamp(1.0, _maxTextScale);
    const line = 1.35;
    final head = (14 * _nameLines(context) + 12) * line * scale;
    return math.max(
      _avatarSize + 2 * _padding,
      // The button beside the head has 40, like the price below.
      2 * _padding + math.max(40, head) + 12 * line * scale + 40 + 6,
    );
  }

  final NexusI18n i18n;
  final PlannerOutfit entry;
  final String operatorName;
  final String series;
  final bool wanted;

  /// The outfit's own price.
  final int? price;
  final int? defaultPrice;
  final VoidCallback onToggle;
  final ValueChanged<int?> onPrice;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final outfit = entry.outfit;
    final source = outfit.unreleasedSource;
    final defaultPrice = this.defaultPrice;
    final nameLines = _nameLines(context);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: _maxTextScale,
      child: Material(
        color: RdColors.card,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RdRadii.tile),
          side: BorderSide(
            color: wanted ? RdColors.accentLine : RdColors.line2,
          ),
        ),
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.all(_padding),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.topCenter,
                  child: _Avatar(
                    i18n: i18n,
                    outfit: outfit,
                    operatorName: operatorName,
                    size: _avatarSize,
                    marksDynamicArt: true,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  outfit.name,
                                  maxLines: nameLines,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    height: 1.35,
                                    fontWeight: FontWeight.w600,
                                    color: RdColors.text,
                                  ),
                                ),
                                Text(
                                  series.isEmpty
                                      ? operatorName
                                      : '$operatorName · $series',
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
                          const SizedBox(width: 6),
                          PlannerToggle(
                            i18n: i18n,
                            outfitId: outfit.id,
                            wanted: wanted,
                            onPressed: onToggle,
                          ),
                        ],
                      ),
                      Text(
                        plannerWhen(i18n, entry),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          color: _whenColor(entry.timing),
                        ),
                      ),
                      const Spacer(),
                      Row(
                        children: [
                          Expanded(
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: source != null
                                  ? UnreleasedBadge(
                                      label: unreleasedLabel(i18n, source),
                                      tooltip: unreleasedContentDescription(
                                          i18n, source),
                                      small: true,
                                    )
                                  // The heading says it of what was sold
                                  // before.
                                  : entry.isRerun &&
                                          entry.timing != OutfitTiming.past
                                      ? _RerunBadge(
                                          label: i18n.t('skin_planner.rerun'),
                                        )
                                      : null,
                            ),
                          ),
                          const SizedBox(width: 6),
                          const PrimeIcon(size: 18),
                          const SizedBox(width: 4),
                          PlannerAmountField(
                            key: ValueKey('planner-price-${outfit.id}'),
                            value: price,
                            width: 72 * _textScale(context).clamp(1, 1.5),
                            fallback: defaultPrice == null
                                ? i18n.t('skin_planner.price')
                                : '$defaultPrice',
                            fallbackCounts: defaultPrice != null,
                            semanticLabel: i18n.t(
                              'skin_planner.price.of',
                              {'name': outfit.name},
                            ),
                            onChanged: onPrice,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Puts an outfit on the buy list or takes it off.
class PlannerToggle extends StatelessWidget {
  const PlannerToggle({
    required this.i18n,
    required this.outfitId,
    required this.wanted,
    required this.onPressed,
    super.key,
  });

  final NexusI18n i18n;
  final String outfitId;
  final bool wanted;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return RdIconButton(
      key: ValueKey('planner-toggle-$outfitId'),
      icon: wanted ? Icons.shopping_bag : Icons.add_shopping_cart,
      tooltip: i18n.t(wanted ? 'skin_planner.remove' : 'skin_planner.add'),
      active: wanted,
      toggled: wanted,
      onPressed: onPressed,
    );
  }
}

class _RerunBadge extends StatelessWidget {
  const _RerunBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: RdColors.surface3,
        borderRadius: BorderRadius.circular(RdRadii.chip),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 11,
          height: 1.3,
          color: RdColors.text2,
        ),
      ),
    );
  }
}

/// The game's icon of Originite Prime.
class PrimeIcon extends StatelessWidget {
  const PrimeIcon({required this.size, super.key});

  final double size;

  /// `iconId` of the item in every region's `item_table`.
  static const _iconId = 'DIAMOND';

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CachedImage(
        kind: CachedImageKind.itemIcon,
        id: _iconId,
        size: size,
        shape: BoxShape.rectangle,
        borderRadius: BorderRadius.zero,
        fit: BoxFit.contain,
        loading: SizedBox.square(dimension: size),
        placeholder: Icon(
          Icons.diamond_outlined,
          size: size * 0.9,
          color: RdColors.warningText,
        ),
      ),
    );
  }
}

/// An outfit of the buy list with what its purchase leaves.
class PlannerStepTile extends StatelessWidget {
  const PlannerStepTile({
    required this.i18n,
    required this.step,
    required this.operatorName,
    required this.price,
    required this.defaultPrice,
    required this.onPrice,
    required this.onRemove,
    required this.onOpen,
    super.key,
  });

  final NexusI18n i18n;
  final PlannerStep step;
  final String operatorName;

  /// The outfit's own price.
  final int? price;
  final int? defaultPrice;
  final ValueChanged<int?> onPrice;
  final VoidCallback onRemove;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final entry = step.entry;
    final outfit = entry.outfit;
    final source = outfit.unreleasedSource;
    final defaultPrice = this.defaultPrice;
    final after = i18n.t(
      'skin_planner.list.after',
      {'left': formatPlanNumber(step.left)},
    );
    return Material(
      color: RdColors.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(RdRadii.tile),
        side: const BorderSide(color: RdColors.line2),
      ),
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 4, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Avatar(
                i18n: i18n,
                outfit: outfit,
                operatorName: operatorName,
                size: 48,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(
                      outfit.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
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
                    Text(
                      plannerWhen(i18n, entry),
                      maxLines: 3,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        color: _whenColor(entry.timing),
                      ),
                    ),
                    if (source != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: UnreleasedBadge(
                          label: unreleasedLabel(i18n, source),
                          small: true,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  PlannerAmountField(
                    key: ValueKey('planner-step-price-${outfit.id}'),
                    value: price,
                    width: 78,
                    fallback: defaultPrice == null
                        ? i18n.t('skin_planner.price')
                        : '$defaultPrice',
                    fallbackCounts: defaultPrice != null,
                    semanticLabel: i18n.t(
                      'skin_planner.price.of',
                      {'name': outfit.name},
                    ),
                    onChanged: onPrice,
                  ),
                  const SizedBox(height: 6),
                  if (step.price != null)
                    Text(
                      step.isEstimate
                          ? '$after\n${i18n.t('skin_planner.list.estimate')}'
                          : after,
                      key: ValueKey('planner-left-${outfit.id}'),
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: step.left < 0 ? RdColors.danger : RdColors.text2,
                      ),
                    ),
                ],
              ),
              RdIconButton(
                key: ValueKey('planner-remove-${outfit.id}'),
                icon: Icons.close,
                tooltip: i18n.t('skin_planner.remove'),
                filled: false,
                size: 38,
                iconSize: 18,
                onPressed: onRemove,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The heading of a part of the sale calendar.
class PlannerSectionHeader extends StatelessWidget {
  const PlannerSectionHeader({
    required this.i18n,
    required this.section,
    super.key,
  });

  final NexusI18n i18n;
  final PlannerSection section;

  @override
  Widget build(BuildContext context) {
    final month = section.month;
    final title = month != null
        ? formatEventMonth(i18n, skinSecondsOf(month))
        : i18n.t('skin_planner.section.${section.timing.name}');
    final note = switch (section.timing) {
      OutfitTiming.undated ||
      OutfitTiming.past =>
        i18n.t('skin_planner.section.${section.timing.name}.note'),
      _ => null,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(child: RdHeading(title, fontSize: 16)),
              const SizedBox(width: 8),
              Text('${section.outfits.length}', style: RdText.muted),
            ],
          ),
          if (note != null) ...[
            const SizedBox(height: 2),
            Text(note, style: RdText.small),
          ],
        ],
      ),
    );
  }
}
