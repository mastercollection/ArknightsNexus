import 'dart:math' as math;

import 'dps_engine.dart';
import 'dps_loadout.dart';

/// The value the chart runs along.
enum DpsAxis {
  /// No enemy of the archive is far beyond it, and most stay under 1000.
  defense(max: 3000, step: 25),
  resistance(max: 100, step: 1);

  const DpsAxis({required this.max, required this.step});

  final int max;

  /// The distance of two points of a curve. Damage falls in straight lines
  /// down to the minimum damage, so a curve needs no more of them.
  final int step;

  int of(DpsEnemy enemy) => switch (this) {
        defense => enemy.defense,
        resistance => enemy.resistance,
      };

  DpsEnemy set(DpsEnemy enemy, int value) => switch (this) {
        defense => enemy.withValues(defense: value),
        resistance => enemy.withValues(resistance: value),
      };
}

/// [metric] of [profile] against [enemy] along [axis], one value every
/// [DpsAxis.step]; empty when the skill has no such number. [count]: how
/// many of the attacker there are.
List<double> dpsCurve(
  DpsProfile profile,
  DpsEnemy enemy, {
  required DpsAxis axis,
  required DpsMetric metric,
  int count = 1,
}) {
  final values = <double>[];
  for (var x = 0; x <= axis.max; x += axis.step) {
    final value = profile.against(axis.set(enemy, x)).times(count).of(metric);
    if (value == null) {
      return const [];
    }
    values.add(value);
  }
  return values;
}

/// The round distance of the grid lines (1, 2 or 5 times a power of ten)
/// that puts at most [lines] of them under [top].
double dpsGridStep(double top, {int lines = 5}) {
  if (!top.isFinite || top <= 0) {
    return 1;
  }
  final raw = top / lines;
  final power = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  for (final factor in const [1, 2, 5]) {
    // A hair of room, so that a rounded quotient does not skip a step.
    if (factor * power >= raw * (1 - 1e-9)) {
      return factor * power;
    }
  }
  return 10 * power;
}
