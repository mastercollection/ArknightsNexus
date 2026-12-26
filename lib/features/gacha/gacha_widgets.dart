import 'package:flutter/material.dart';

import '../../domain/packs/gacha.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/gacha_engine.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../events/events_format.dart';
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedLabel;
import 'gacha_providers.dart';

/// `6★` or `★6`, in the region's order.
String gachaStars(NexusI18n i18n, int rarity) =>
    i18n.t('gacha.stars', {'rarity': rarity});

/// `2%`, `46%`, `16.7%`.
String gachaPercent(double part) {
  final text = (part * 100).toStringAsFixed(1);
  return '${text.endsWith('.0') ? text.substring(0, text.length - 2) : text}%';
}

/// What the game calls a banner of [kind].
String gachaKindLabel(NexusI18n i18n, GachaPool pool) =>
    pool.kind == GachaBannerKind.other
        ? i18n.t('gacha.kind.other', {'type': pool.ruleType})
        : i18n.t('gacha.kind.${pool.kind.name}');

String gachaTypeLabel(NexusI18n i18n, GachaBannerType type) =>
    i18n.t('gacha.type.${type.name}');

/// The dates of [pool] in the device's time zone. Those of a banner of
/// another region say whose they are.
String gachaPoolDates(NexusI18n i18n, GachaPool pool) {
  // A few banners stay for good and end decades from now.
  final open = pool.endTime - pool.openTime > _permanentSeconds
      ? i18n.t('gacha.dates.from', {'date': formatEventDate(pool.openTime)})
      : formatEventDateRange(pool.openTime, pool.endTime);
  final source = pool.unreleasedSource;
  return source == null
      ? open
      : i18n.t('gacha.dates.source', {
          'source': source.toUpperCase(),
          'dates': open,
        });
}

const _permanentSeconds = 3 * 365 * 86400;

/// When an unreleased banner may open here, a month and never a day; null
/// for the region's own banners.
String? gachaEstimate(NexusI18n i18n, GachaPool pool) {
  if (!pool.isUnreleased) {
    return null;
  }
  final time = pool.estimatedOpenTime;
  return time == null
      ? i18n.t('gacha.estimate.none')
      : i18n.t('gacha.estimate', {'month': formatEventMonth(i18n, time)});
}

/// The colour of a rarity: gold for six stars, iris for five.
Color gachaRarityColor(int rarity) => switch (rarity) {
      6 => RdColors.rarity,
      5 => RdColors.accentHover,
      4 => RdColors.text2,
      _ => RdColors.text3,
    };

/// The type of a banner, whether it is out here and whose dates it has.
class GachaPoolTags extends StatelessWidget {
  const GachaPoolTags({required this.pool, required this.i18n, super.key});

  final GachaPool pool;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final estimate = gachaEstimate(i18n, pool);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        RdPill(
          label: gachaKindLabel(i18n, pool),
          color: RdColors.accentSoft,
          textColor: RdColors.accentText,
        ),
        if (pool.unreleasedSource case final source?)
          UnreleasedBadge(label: unreleasedLabel(i18n, source)),
        Text(
          gachaPoolDates(i18n, pool),
          style: const TextStyle(fontSize: 12.5, color: RdColors.text2),
        ),
        if (estimate != null)
          Text(
            estimate,
            style: const TextStyle(fontSize: 12.5, color: RdColors.unreleased),
          ),
      ],
    );
  }
}

/// An operator with an edge in the colour of the rarity: a pull or a stack
/// of copies.
class GachaOperatorTile extends StatelessWidget {
  const GachaOperatorTile({
    required this.view,
    required this.operatorId,
    required this.rarity,
    this.corner,
    this.caption,
    this.captionColor = RdColors.text3,
    this.onTap,
    super.key,
  });

  final GachaView view;
  final String operatorId;
  final int rarity;

  /// Over the portrait's corner: the pull's number or the copies.
  final String? corner;

  /// Under the name.
  final String? caption;
  final Color captionColor;
  final VoidCallback? onTap;

  /// The narrowest tile of a grid: four beside each other on a phone, a
  /// batch of ten in one row beside the banner.
  static const minWidth = 74.0;
  static const _portrait = 68.0;

  @override
  Widget build(BuildContext context) {
    final name = view.nameOf(operatorId);
    final color = gachaRarityColor(rarity);
    return Semantics(
      button: onTap != null,
      child: Material(
        color: RdColors.surface3,
        borderRadius: BorderRadius.circular(RdRadii.inner),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: color, width: 2)),
            ),
            padding: const EdgeInsets.fromLTRB(3, 6, 3, 7),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  children: [
                    RdPortrait(
                      charId: operatorId,
                      name: name,
                      size: _portrait,
                      radius: 8,
                    ),
                    if (corner case final corner?)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: const BoxDecoration(
                            color: Color(0xE60B0D11),
                            borderRadius: BorderRadius.only(
                              topLeft: Radius.circular(6),
                              bottomRight: Radius.circular(8),
                            ),
                          ),
                          child: Text(
                            corner,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: color,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12, color: RdColors.text),
                ),
                if (caption case final caption?)
                  Text(
                    caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: captionColor),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// How a pull came, for the line under its name.
String gachaPullCaption(NexusI18n i18n, GachaPull pull) => pull.guaranteed
    ? i18n.t('gacha.pull.guaranteed')
    : pull.featured
        ? i18n.t('gacha.pull.featured')
        : gachaStars(i18n, pull.rarity);

Color gachaPullCaptionColor(GachaPull pull) => pull.guaranteed
    ? RdColors.success
    : pull.featured
        ? RdColors.warningText
        : RdColors.text3;

/// A number with what it counts under it.
class GachaStat extends StatelessWidget {
  const GachaStat({
    required this.label,
    required this.value,
    this.color = RdColors.text,
    super.key,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          maxLines: 1,
          style: TextStyle(
            fontSize: 19,
            height: 1.2,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 12,
            height: 1.25,
            color: RdColors.text3,
          ),
        ),
      ],
    );
  }
}

/// The numbers of the status line, in its order.
List<GachaStat> gachaStats(NexusI18n i18n, GachaPlay play) => [
      GachaStat(
        label: i18n.t('gacha.stat.pulls'),
        value: '${play.pulls.length}',
      ),
      GachaStat(
        label: gachaStars(i18n, 6),
        value: '${play.countOf(6)}',
        color: gachaRarityColor(6),
      ),
      GachaStat(
        label: gachaStars(i18n, 5),
        value: '${play.countOf(5)}',
        color: gachaRarityColor(5),
      ),
      GachaStat(
        label: i18n.t('gacha.stat.since'),
        value: '${play.pullsSinceSix}',
      ),
      GachaStat(
        label: i18n.t('gacha.stat.next'),
        value: gachaPercent(play.nextSixChance),
        color: play.pullsSinceSix >= gachaPityStart
            ? RdColors.warningText
            : RdColors.text,
      ),
    ];
