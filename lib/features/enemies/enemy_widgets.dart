import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data_sources/image_source.dart';
import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/enemy_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../../widgets/cached_image.dart';
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedLabel;
import '../shared/number_format.dart';
import '../shared/region_snapshot_providers.dart';
import 'enemy_format.dart';

/// An enemy's portrait in a rounded box; [code] (the archive code) stands
/// in while the image loads or is missing.
class EnemyPortrait extends StatelessWidget {
  const EnemyPortrait({
    required this.enemyId,
    required this.size,
    this.code,
    super.key,
  });

  final String enemyId;
  final double size;
  final String? code;

  /// Stands for an enemy that has neither a picture nor a number.
  static const unknownIcon = Icons.pest_control_outlined;

  @override
  Widget build(BuildContext context) {
    final code = this.code ?? '';
    final fallback = Center(
      child: code.isEmpty
          ? Icon(unknownIcon, size: size * 0.55, color: RdColors.muted)
          : Text(
              code,
              maxLines: 1,
              overflow: TextOverflow.clip,
              style: RdText.mono(fontSize: size * 0.3, color: RdColors.text2),
            ),
    );
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: RdColors.portrait,
        borderRadius: BorderRadius.circular(size * 0.2),
      ),
      child: CachedImage(
        kind: CachedImageKind.enemyIcon,
        id: enemyId,
        size: size,
        shape: BoxShape.rectangle,
        borderRadius: BorderRadius.zero,
        fit: BoxFit.contain,
        placeholder: fallback,
      ),
    );
  }
}

/// [EnemyPortrait] with the region an enemy comes from on its corner, for one
/// the selected region does not have yet.
///
/// The region alone: the whole badge does not fit a card. What the portrait
/// belongs to says it in full.
class EnemyAheadPortrait extends StatelessWidget {
  const EnemyAheadPortrait({
    required this.portrait,
    required this.source,
    super.key,
  });

  final Widget portrait;

  /// The region code; null shows the portrait alone.
  final String? source;

  @override
  Widget build(BuildContext context) {
    final source = this.source;
    return source == null
        ? portrait
        : Stack(
            clipBehavior: Clip.none,
            children: [
              portrait,
              PositionedDirectional(
                start: -5,
                top: -5,
                child: ExcludeSemantics(
                  child: UnreleasedBadge(
                    label: source.toUpperCase(),
                    small: true,
                  ),
                ),
              ),
            ],
          );
  }
}

/// The rank of an enemy (`NORMAL`, `ELITE`, `BOSS`) as a badge.
class EnemyRankPill extends StatelessWidget {
  const EnemyRankPill({
    required this.i18n,
    required this.levelType,
    super.key,
  });

  final NexusI18n i18n;
  final String levelType;

  @override
  Widget build(BuildContext context) {
    final (color, text) = switch (levelType) {
      'BOSS' => (RdColors.dangerFill, RdColors.dangerText),
      'ELITE' => (RdColors.warningFill, RdColors.warningText),
      _ => (RdColors.surface3, RdColors.text2),
    };
    return RdPill(
      label: i18n.t('stages.levelType.$levelType'),
      color: color,
      textColor: text,
    );
  }
}

/// A small label over a value, as the enemy panels list their facts.
/// Numbers (and the dash for none) are set in the monospace face, words in
/// the text face.
class EnemyFact extends StatelessWidget {
  const EnemyFact(this.label, this.value, {super.key});

  final String label;
  final String value;

  static final _digit = RegExp(r'\d');

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: RdText.small),
        const SizedBox(height: 2),
        Text(
          value,
          style: value == '-' || _digit.hasMatch(value)
              ? RdText.mono(fontSize: 13)
              : const TextStyle(fontSize: 13, color: RdColors.text),
        ),
      ],
    );
  }
}

/// The attack radius in tiles (`2.5`). Without one: the word for melee for
/// an enemy that fights hand to hand, a dash for one that does not attack
/// or whose ranged attack has no radius in the data.
String formatEnemyRange(NexusI18n i18n, EnemyStats stats) {
  if (stats.rangeRadius > 0) {
    return formatStageDecimal(stats.rangeRadius);
  }
  return stats.applyWay == 'MELEE' || stats.applyWay == 'ALL'
      ? i18n.t('stages.melee')
      : '-';
}

/// The names of an enemy's races, in the data's order.
List<String> enemyRaceNames(EnemyCodex codex, EnemyStats stats) =>
    [for (final race in stats.enemyTags) codex.raceName(race)];

/// One enemy of the list: portrait, name, code, rank, race and the four
/// base stats the archive leads with.
///
/// A card narrower than [narrowBelow] (two columns next to the pane of a
/// wide window) gives the race a line of its own and is taller for it.
class EnemyCard extends StatelessWidget {
  const EnemyCard({
    required this.i18n,
    required this.codex,
    required this.enemy,
    required this.onTap,
    this.selected = false,
    this.unreleasedSource,
    super.key,
  });

  /// The width under which the race no longer fits next to the badges.
  static const narrowBelow = 280.0;

  /// The height the list gives every card of [width]; larger text needs
  /// more.
  static double heightFor(BuildContext context, double width) {
    final narrow = width < narrowBelow;
    final larger = MediaQuery.textScalerOf(context).scale(10) / 10 - 1;
    return (narrow ? 142 : 124) + math.max(0, larger) * (narrow ? 92 : 74);
  }

  final NexusI18n i18n;
  final EnemyCodex codex;
  final EnemyEntry enemy;
  final VoidCallback onTap;
  final bool selected;

  /// The region an enemy comes from that the selected one does not have yet.
  final String? unreleasedSource;

  @override
  Widget build(BuildContext context) {
    final stats = enemyBaseStats(enemy);
    final races = enemyRaceNames(codex, stats).join(' · ');
    final code = enemy.enemyIndex;
    final raceLine = Text(
      races,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: RdText.small,
    );
    final pills = [
      if (code != null) ...[RdPill(label: code), const SizedBox(width: 6)],
      EnemyRankPill(i18n: i18n, levelType: enemy.levelType),
    ];
    return Semantics(
      button: true,
      selected: selected,
      label: [
        [if (code != null) code, enemy.name].join(' '),
        if (unreleasedSource case final source?) unreleasedLabel(i18n, source),
      ].join(', '),
      child: Material(
        color: selected ? RdColors.accentSoft : RdColors.surface2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RdRadii.card),
          side: BorderSide(
            color: selected ? RdColors.accentLine : RdColors.hairline,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(RdRadii.card),
          onTap: onTap,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < narrowBelow;
              return Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        EnemyAheadPortrait(
                          source: unreleasedSource,
                          portrait: EnemyPortrait(
                            enemyId: enemy.enemyId,
                            code: code,
                            size: 52,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                enemy.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: RdColors.text,
                                ),
                              ),
                              const SizedBox(height: 6),
                              if (narrow)
                                // Large text is wider than the card.
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(children: pills),
                                )
                              else
                                Row(
                                  children: [
                                    ...pills,
                                    if (races.isNotEmpty) ...[
                                      const SizedBox(width: 8),
                                      Expanded(child: raceLine),
                                    ],
                                  ],
                                ),
                              if (races.isNotEmpty && narrow) ...[
                                const SizedBox(height: 4),
                                raceLine,
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _CardStat(
                          i18n.t('stages.col.hp'),
                          formatWholeNumber(stats.maxHp),
                          // A narrow card shares its width by need: HP runs
                          // to seven digits and the RES label is the longest.
                          flex: narrow ? 6 : 1,
                        ),
                        _CardStat(
                          i18n.t('stages.col.atk'),
                          formatWholeNumber(stats.atk),
                          flex: narrow ? 4 : 1,
                        ),
                        _CardStat(
                          i18n.t('stages.col.def'),
                          formatWholeNumber(stats.def),
                          flex: narrow ? 4 : 1,
                        ),
                        _CardStat(
                          i18n.t('stages.col.res'),
                          formatStageWhole(stats.magicResistance),
                          flex: narrow ? 5 : 1,
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// One base stat of a card: a small label over the number.
///
/// A number wider than its column is drawn smaller and stays whole: cut
/// short it would read as another number.
class _CardStat extends StatelessWidget {
  const _CardStat(this.label, this.value, {required this.flex});

  final String label;
  final String value;

  /// The column's share of the card's width.
  final int flex;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: flex,
      child: Padding(
        // Keeps a full column apart from the next number.
        padding: const EdgeInsetsDirectional.only(end: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: RdColors.text3),
            ),
            const SizedBox(height: 1),
            SizedBox(
              height: math.max(18, MediaQuery.textScalerOf(context).scale(18)),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  value,
                  maxLines: 1,
                  softWrap: false,
                  style: RdText.mono(fontSize: 13),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The state of a region without data: the first download failed (a first
/// start offline). The retry is a new readiness check of the region.
class EnemyNoData extends ConsumerWidget {
  const EnemyNoData({required this.i18n, super.key});

  final NexusI18n i18n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return RdStatePanel(
      kind: RdStateKind.empty,
      title: i18n.t('enemies.noData'),
      action: RdButton(
        key: const Key('enemy-no-data-retry'),
        label: i18n.t('kit.retry'),
        variant: RdButtonVariant.tonal,
        onPressed: () => ref.invalidate(regionSnapshotOfProvider),
      ),
    );
  }
}

/// A titled block of the enemy page.
class EnemySectionCard extends StatelessWidget {
  const EnemySectionCard({
    required this.title,
    required this.child,
    this.trailing,
    super.key,
  });

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: RdHeading(title)),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}
