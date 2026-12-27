import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/enemy_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/number_format.dart';
import 'enemy_format.dart';
import 'enemy_widgets.dart';

/// The label of each graded stat (read-only keys of the stage page).
const _statLabels = {
  EnemyStat.hp: 'stages.col.hp',
  EnemyStat.atk: 'stages.col.atk',
  EnemyStat.def: 'stages.col.def',
  EnemyStat.res: 'stages.col.res',
  EnemyStat.moveSpeed: 'stages.col.speed',
  EnemyStat.attackInterval: 'stages.col.interval',
};

/// "Top 12%": the share of the archive a value does not beat, at least 1.
int enemyTopPercent(double shareBeaten) =>
    ((1 - shareBeaten) * 100).ceil().clamp(1, 100);

/// The stats of one enemy level: the six the archive grades, each with its
/// letter and a bar of where it stands in the archive, hints on the damage
/// floor, and the other numbers.
///
/// [base] are the stats of the base level when [stats] is a reinforced one:
/// values that differ show how far.
class EnemyStatGrid extends StatelessWidget {
  const EnemyStatGrid({
    required this.i18n,
    required this.codex,
    required this.stats,
    this.base,
    this.isAhead = false,
    super.key,
  });

  final NexusI18n i18n;
  final EnemyCodex codex;
  final EnemyStats stats;
  final EnemyStats? base;

  /// Whether the enemy is not in the region yet: it is then compared with an
  /// archive it is no part of, which the note says.
  final bool isAhead;

  @override
  Widget build(BuildContext context) {
    final floorAtk = minimumDamageAtk(stats.def);
    final artsShare = artsDamageShare(stats.magicResistance);
    final hints = [
      if (floorAtk != null)
        i18n.t('enemies.hint.physical', {
          'atk': formatWholeNumber(floorAtk),
        }),
      if (stats.magicResistance > 0)
        i18n.t('enemies.hint.arts', {
          // Whole percents but for the odd RES with a fraction.
          'percent': formatStageWhole((artsShare * 10000).round() / 100),
        }),
    ];
    final facts = [
      ('stages.col.range', formatEnemyRange(i18n, stats)),
      ('stages.col.weight', '${stats.massLevel}'),
      ('stages.col.block', '${stats.blockCnt}'),
      ('stages.col.lifeReduce', '${stats.lifePointReduce}'),
      (
        'stages.col.hpRegen',
        stats.hpRecoveryPerSec <= 0
            ? '-'
            : formatStageDecimal(stats.hpRecoveryPerSec),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RdAutoGrid(
          minTileWidth: 150,
          gap: 8,
          children: [
            for (final stat in EnemyStat.values) _tile(stat),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 18,
          runSpacing: 8,
          children: [
            for (final (key, value) in facts) EnemyFact(i18n.t(key), value),
          ],
        ),
        if (hints.isNotEmpty) ...[
          const SizedBox(height: 12),
          for (final hint in hints)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Icon(
                      Icons.shield_outlined,
                      size: 14,
                      color: RdColors.text3,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      hint,
                      style: RdText.caption.copyWith(color: RdColors.text),
                    ),
                  ),
                ],
              ),
            ),
          Text(i18n.t('enemies.hint.note'), style: RdText.caption),
        ],
        const SizedBox(height: 8),
        if (isAhead) ...[
          Text(
            i18n.t('enemies.ahead.stats', {
              'count': formatWholeNumber(codex.entries.length),
            }),
            style: RdText.caption.copyWith(color: RdColors.text),
          ),
          const SizedBox(height: 4),
        ],
        Text(
          i18n.t('enemies.stat.note', {
            'count': formatWholeNumber(codex.entries.length),
          }),
          style: RdText.caption,
        ),
      ],
    );
  }

  Widget _tile(EnemyStat stat) {
    final value = stat.of(stats);
    final before = base == null ? null : stat.of(base!);
    return _StatTile(
      i18n: i18n,
      label: i18n.t(_statLabels[stat]!),
      value: value == null ? '-' : _format(stat, value),
      delta: value == null || before == null || value == before
          ? null
          : _delta(stat, value - before),
      grade: value == null ? null : codex.grade(stat, value),
      share: value == null ? null : codex.shareBeaten(stat, value),
    );
  }

  String _format(EnemyStat stat, double value) => switch (stat) {
        EnemyStat.hp ||
        EnemyStat.atk ||
        EnemyStat.def =>
          formatWholeNumber(value),
        EnemyStat.res => formatStageWhole(value),
        EnemyStat.moveSpeed => formatStageDecimal(value),
        EnemyStat.attackInterval =>
          i18n.t('stages.seconds', {'value': formatStageDecimal(value)}),
      };

  String _delta(EnemyStat stat, double change) {
    final size = change.abs();
    final text = switch (stat) {
      EnemyStat.hp || EnemyStat.atk || EnemyStat.def => formatWholeNumber(size),
      _ => formatStageWhole(size),
    };
    return '${change > 0 ? '+' : '−'}$text';
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.i18n,
    required this.label,
    required this.value,
    required this.delta,
    required this.grade,
    required this.share,
  });

  final NexusI18n i18n;
  final String label;
  final String value;

  /// The change against the base level, with its sign.
  final String? delta;
  final String? grade;

  /// The share of the archive this value beats; null for no value.
  final double? share;

  @override
  Widget build(BuildContext context) {
    final share = this.share;
    final grade = this.grade;
    return RdInset(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: RdText.small,
                ),
              ),
              if (grade != null)
                Semantics(
                  label: i18n.t('enemies.stat.grade', {'grade': grade}),
                  excludeSemantics: true,
                  child: _GradeBadge(grade),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: RdText.mono(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
              if (delta != null) ...[
                const SizedBox(width: 6),
                Text(
                  delta!,
                  style: RdText.mono(fontSize: 12, color: RdColors.warningText),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(RdRadii.pill),
            child: SizedBox(
              height: 5,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: RdColors.white8),
                  if (share != null)
                    FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: share.clamp(0.0, 1.0),
                      child: const ColoredBox(color: RdColors.accent),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            share == null
                ? '-'
                : i18n.t('enemies.stat.top', {
                    'percent': enemyTopPercent(share),
                  }),
            style: const TextStyle(fontSize: 11, color: RdColors.text3),
          ),
        ],
      ),
    );
  }
}

/// The archive's letter: the S grades amber, the A grades accent, the rest
/// plain.
class _GradeBadge extends StatelessWidget {
  const _GradeBadge(this.grade);

  final String grade;

  @override
  Widget build(BuildContext context) {
    final (fill, text) = switch (grade[0]) {
      'S' => (RdColors.warningFill, RdColors.warningText),
      'A' => (RdColors.accentSoft, RdColors.accentText),
      _ => (RdColors.white8, RdColors.text2),
    };
    return Container(
      constraints: const BoxConstraints(minWidth: 26),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(RdRadii.chip),
      ),
      child: Text(
        grade,
        textAlign: TextAlign.center,
        style: RdText.mono(
          fontSize: 12,
          color: text,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// The attack radius drawn on a patch of tiles around the enemy: the circle
/// as the data gives it, and the tiles it reaches as an estimate.
class EnemyRangeDiagram extends StatelessWidget {
  const EnemyRangeDiagram({
    required this.i18n,
    required this.radius,
    super.key,
  });

  /// The widest radius the picture holds; the few enemies that reach across
  /// the map get the number alone.
  static const maxDrawnRadius = 5.0;

  final NexusI18n i18n;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final label = formatStageDecimal(radius);
    if (radius > maxDrawnRadius) {
      return Text(
        i18n.t('enemies.range.wide', {'radius': label}),
        style: RdText.caption,
      );
    }
    final reach = math.max(1, radius.ceil());
    final tiles = reach * 2 + 1;
    // Small radii get tiles large enough to read, wide ones a patch that
    // still fits a phone.
    final side = (tiles * 26.0).clamp(130.0, 230.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          image: true,
          label: i18n.t('enemies.range.label', {'radius': label}),
          child: SizedBox.square(
            dimension: side,
            child: CustomPaint(
              painter: _RangePainter(radius: radius, reach: reach),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          i18n.t('enemies.range.caption', {'radius': label}),
          style: RdText.caption,
        ),
      ],
    );
  }
}

class _RangePainter extends CustomPainter {
  _RangePainter({required this.radius, required this.reach});

  final double radius;

  /// Tiles drawn on each side of the enemy's own.
  final int reach;

  @override
  void paint(Canvas canvas, Size size) {
    final count = reach * 2 + 1;
    final cell = size.shortestSide / count;
    final reached = enemyRangeTiles(radius).toSet();
    const gap = 1.5;
    for (var row = 0; row < count; row++) {
      for (var col = 0; col < count; col++) {
        final offset = (col - reach, row - reach);
        final own = offset == (0, 0);
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(
            col * cell + gap,
            row * cell + gap,
            cell - gap * 2,
            cell - gap * 2,
          ),
          const Radius.circular(3),
        );
        canvas.drawRRect(
          rect,
          Paint()
            ..color = own
                ? RdColors.warning
                : reached.contains(offset)
                    ? RdColors.accentLine
                    : RdColors.white5,
        );
      }
    }
    final centre = Offset(size.width / 2, size.height / 2);
    canvas.drawCircle(
      centre,
      radius * cell,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = RdColors.accentText,
    );
  }

  @override
  bool shouldRepaint(_RangePainter oldDelegate) =>
      oldDelegate.radius != radius || oldDelegate.reach != reach;
}
