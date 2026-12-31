import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/nexus_i18n.dart';
import '../../services/dps/dps_curve.dart';
import '../../services/dps/dps_engine.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'dps_controller.dart';
import 'dps_format.dart';

/// The colours of the lines. Neighbours stay apart for colour-blind eyes
/// too; the second half is drawn dashed, so that two lines never differ by
/// a similar hue alone.
const _lineColours = [
  Color(0xFF338CED),
  Color(0xFFE76624),
  Color(0xFF00A888),
  Color(0xFFD28E05),
  Color(0xFFE24D8B),
  Color(0xFF0AAC23),
  Color(0xFF9887EF),
  Color(0xFFEB6263),
];

const _solidLines = 4;

/// The metrics the chart draws: hits to kill jump from step to step and run
/// into the thousands at high DEF, so they stay in the table.
const dpsChartMetrics = [
  DpsMetric.average,
  DpsMetric.skill,
  DpsMetric.normal,
  DpsMetric.activation,
];

/// How the line of a colour looks: a box with a piece of it.
class DpsLineSwatch extends StatelessWidget {
  const DpsLineSwatch({required this.colour, this.size = 22, super.key});

  final int colour;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = _lineColours[colour % _lineColours.length];
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(RdRadii.chip),
        border: Border.all(color: color),
      ),
      child: CustomPaint(painter: _SwatchPainter(colour)),
    );
  }
}

class _SwatchPainter extends CustomPainter {
  const _SwatchPainter(this.colour);

  final int colour;

  @override
  void paint(Canvas canvas, Size size) {
    _drawLine(
      canvas,
      [
        Offset(3, size.height / 2),
        Offset(size.width - 3, size.height / 2),
      ],
      colour,
      dash: 4,
    );
  }

  @override
  bool shouldRepaint(_SwatchPainter oldDelegate) =>
      colour != oldDelegate.colour;
}

void _drawLine(
  Canvas canvas,
  List<Offset> points,
  int colour, {
  double dash = 7,
}) {
  final paint = Paint()
    ..color = _lineColours[colour % _lineColours.length]
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;
  final path = Path()..addPolygon(points, false);
  if (colour < _solidLines) {
    canvas.drawPath(path, paint);
    return;
  }
  for (final metric in path.computeMetrics()) {
    for (var at = 0.0; at < metric.length; at += dash * 1.9) {
      canvas.drawPath(
        metric.extractPath(at, math.min(at + dash, metric.length)),
        paint,
      );
    }
  }
}

/// One drawn skill.
class _Curve {
  const _Curve({required this.row, required this.values});

  final DpsRow row;

  /// One value every [DpsAxis.step].
  final List<double> values;
}

/// The chosen skills across DEF or RES, with their numbers under the chart
/// for the value the pointer is at (the enemy's own at first).
class DpsChart extends ConsumerStatefulWidget {
  const DpsChart({super.key});

  @override
  ConsumerState<DpsChart> createState() => _DpsChartState();
}

class _DpsChartState extends ConsumerState<DpsChart> {
  /// Where the pointer is, in units of the axis; null for the enemy's value.
  int? _at;

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final controller = ref.watch(dpsControllerProvider);
    final enemy = controller.enemy;
    final axis = controller.axis;
    final metric = controller.chartMetric;
    final rows = [
      for (final entry in ref.watch(dpsEntriesProvider))
        for (final row in entry.rows)
          if (row.colour != null) row,
    ];
    final curves = <_Curve>[];
    final without = <DpsRow>[];
    for (final row in rows) {
      final values = dpsCurve(
        row.profile,
        enemy,
        axis: axis,
        metric: metric,
        count: row.count,
      );
      if (values.isEmpty) {
        without.add(row);
      } else {
        curves.add(_Curve(row: row, values: values));
      }
    }
    final own = axis.of(enemy);
    final at = _at ?? own;
    final other =
        axis == DpsAxis.defense ? DpsAxis.resistance : DpsAxis.defense;

    return RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RdHeading(
            i18n.t('dps.chart.title'),
            description: i18n.t(
              'dps.chart.fixed',
              {
                'stat': dpsAxisLabel(i18n, other),
                'value': other.of(enemy),
                'count': enemy.count,
              },
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final axes = RdSegmented<DpsAxis>(
                semanticLabel: i18n.t('dps.chart.axis'),
                selected: axis,
                onChanged: (axis) {
                  setState(() => _at = null);
                  controller.setChart(axis: axis);
                },
                segments: [
                  for (final axis in DpsAxis.values)
                    RdSegment(
                      axis,
                      dpsAxisLabel(i18n, axis),
                      key: Key('dps-axis-${axis.name}'),
                    ),
                ],
              );
              final metrics = RdSelect<DpsMetric>(
                key: const Key('dps-chart-metric'),
                label: i18n.t('dps.chart.metric'),
                height: 46,
                value: metric,
                options: [
                  for (final metric in dpsChartMetrics)
                    RdSelectOption(metric, dpsMetricLabel(i18n, metric)),
                ],
                onChanged: (metric) => controller.setChart(metric: metric),
              );
              return Row(
                children: [
                  Expanded(flex: 3, child: axes),
                  const SizedBox(width: 8),
                  Expanded(flex: 2, child: metrics),
                  // The controls do not stretch over a wide pane.
                  if (constraints.maxWidth > 640) const Spacer(flex: 3),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                i18n.t('dps.chart.empty'),
                textAlign: TextAlign.center,
                style: RdText.muted,
              ),
            )
          else if (curves.isNotEmpty) ...[
            _Plot(
              i18n: i18n,
              curves: curves,
              axis: axis,
              metric: metric,
              at: at,
              own: own,
              onAt: (at) => setState(() => _at = at),
              onLeave: () => setState(() => _at = null),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 40,
              child: Row(
                children: [
                  Text(
                    i18n.t(
                      'dps.chart.at',
                      {
                        'stat': dpsAxisLabel(i18n, axis),
                        'value': formatDpsShort(at),
                      },
                    ),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: RdColors.text,
                    ),
                  ),
                  // A mouse leaves the chart, a finger does not.
                  if (_at != null)
                    RdIconButton(
                      key: const Key('dps-chart-back'),
                      icon: Icons.restart_alt,
                      iconSize: 18,
                      size: 40,
                      filled: false,
                      tooltip: i18n.t('dps.chart.back'),
                      onPressed: () => setState(() => _at = null),
                    ),
                  const Spacer(),
                  Text(dpsMetricLabel(i18n, metric), style: RdText.small),
                ],
              ),
            ),
            RdAutoGrid(
              minTileWidth: 300,
              maxColumns: 2,
              gap: 0,
              children: [
                for (final curve in curves)
                  _LegendRow(
                    i18n: i18n,
                    row: curve.row,
                    value: curve.row.profile
                        .against(axis.set(enemy, at))
                        .of(metric),
                    onRemove: () => controller.toggleLine(
                      curve.row.loadout,
                      curve.row.lineSkill,
                    ),
                  ),
              ],
            ),
          ],
          if (without.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              i18n.t(
                'dps.chart.noValue',
                {
                  'metric': dpsMetricLabel(i18n, metric),
                  'skills': [
                    for (final row in without)
                      '${dpsOperatorName(row.detail, row.copy)} '
                          '${dpsRowName(i18n, row)}',
                  ].join(', '),
                },
              ),
              style: RdText.muted,
            ),
          ],
        ],
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.i18n,
    required this.row,
    required this.value,
    required this.onRemove,
  });

  final NexusI18n i18n;
  final DpsRow row;
  final double? value;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final value = this.value;
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          DpsLineSwatch(colour: row.colour!, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${dpsOperatorName(row.detail, row.copy)} · '
              '${dpsRowName(i18n, row)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, color: RdColors.text2),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value == null ? '-' : formatDps(value),
            style: RdText.mono(fontSize: 13),
          ),
          RdIconButton(
            icon: Icons.close,
            iconSize: 16,
            size: 40,
            filled: false,
            tooltip: i18n.t('dps.row.line.remove'),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}

const _plotTop = 8.0;
const _plotBottom = 24.0;

class _Plot extends StatelessWidget {
  const _Plot({
    required this.i18n,
    required this.curves,
    required this.axis,
    required this.metric,
    required this.at,
    required this.own,
    required this.onAt,
    required this.onLeave,
  });

  final NexusI18n i18n;
  final List<_Curve> curves;
  final DpsAxis axis;
  final DpsMetric metric;
  final int at;
  final int own;
  final ValueChanged<int> onAt;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final highest = curves
        .expand((curve) => curve.values)
        .fold(0.0, (highest, value) => math.max(highest, value));
    final step = dpsGridStep(highest);
    final top = math.max(step, (highest / step).ceil() * step);
    final labels = [
      for (var value = 0.0; value <= top + step / 2; value += step)
        formatDpsShort(value),
    ];
    final style = RdText.mono(fontSize: 11, color: RdColors.text3);
    final widest = labels.fold(
      0.0,
      (widest, label) => math.max(widest, _measure(label, style).width),
    );
    final left = widest + 8;

    return Semantics(
      container: true,
      image: true,
      label: i18n.t(
        'dps.chart.semantics',
        {
          'metric': dpsMetricLabel(i18n, metric),
          'stat': dpsAxisLabel(i18n, axis),
          'max': axis.max,
          'count': curves.length,
        },
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          void point(Offset position) {
            final width = constraints.maxWidth - left - 8;
            final share = ((position.dx - left) / width).clamp(0.0, 1.0);
            // To the points the curves are made of.
            onAt((share * axis.max / axis.step).round() * axis.step);
          }

          return MouseRegion(
            onHover: (event) => point(event.localPosition),
            onExit: (_) => onLeave(),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) => point(details.localPosition),
              onHorizontalDragStart: (details) => point(details.localPosition),
              onHorizontalDragUpdate: (details) => point(details.localPosition),
              child: CustomPaint(
                key: const Key('dps-chart'),
                size: Size(
                  constraints.maxWidth,
                  constraints.maxWidth > 640 ? 320 : 240,
                ),
                painter: _PlotPainter(
                  curves: curves,
                  axis: axis,
                  top: top,
                  labels: labels,
                  labelStyle: style,
                  left: left,
                  at: at,
                  own: own,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

TextPainter _measure(String text, TextStyle style) => TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();

class _PlotPainter extends CustomPainter {
  const _PlotPainter({
    required this.curves,
    required this.axis,
    required this.top,
    required this.labels,
    required this.labelStyle,
    required this.left,
    required this.at,
    required this.own,
  });

  final List<_Curve> curves;
  final DpsAxis axis;
  final double top;
  final List<String> labels;
  final TextStyle labelStyle;
  final double left;
  final int at;
  final int own;

  @override
  void paint(Canvas canvas, Size size) {
    final plot = Rect.fromLTRB(
      left,
      _plotTop,
      size.width - 8,
      size.height - _plotBottom,
    );
    double x(num value) => plot.left + plot.width * value / axis.max;
    double y(double value) => plot.bottom - plot.height * value / top;

    final grid = Paint()
      ..color = RdColors.white8
      ..strokeWidth = 1;
    for (final (index, label) in labels.indexed) {
      final line = plot.bottom - plot.height * index / (labels.length - 1);
      canvas.drawLine(Offset(plot.left, line), Offset(plot.right, line), grid);
      final text = _measure(label, labelStyle);
      text.paint(
        canvas,
        Offset(plot.left - 8 - text.width, line - text.height / 2),
      );
    }
    final ticks = axis == DpsAxis.defense ? 6 : 5;
    for (var tick = 0; tick <= ticks; tick++) {
      final value = axis.max * tick ~/ ticks;
      final text = _measure('$value', labelStyle);
      text.paint(
        canvas,
        Offset(
          (x(value) - text.width / 2).clamp(0.0, size.width - text.width),
          plot.bottom + 8,
        ),
      );
    }

    // The enemy's own value, unless it is beyond the axis.
    if (own <= axis.max) {
      final paint = Paint()
        ..color = RdColors.text3
        ..strokeWidth = 1;
      for (var line = plot.top; line < plot.bottom; line += 6) {
        canvas.drawLine(
          Offset(x(own), line),
          Offset(x(own), math.min(line + 3, plot.bottom)),
          paint,
        );
      }
    }

    for (final curve in curves) {
      _drawLine(
        canvas,
        [
          for (final (index, value) in curve.values.indexed)
            Offset(x(index * axis.step), y(value)),
        ],
        curve.row.colour!,
      );
    }

    if (at <= axis.max) {
      if (at != own) {
        canvas.drawLine(
          Offset(x(at), plot.top),
          Offset(x(at), plot.bottom),
          Paint()
            ..color = RdColors.text2
            ..strokeWidth = 1,
        );
      }
      for (final curve in curves) {
        final spot = Offset(x(at), y(_valueAt(curve.values, at)));
        canvas
          ..drawCircle(spot, 6, Paint()..color = RdColors.surface2)
          ..drawCircle(
            spot,
            4,
            Paint()
              ..color = _lineColours[curve.row.colour! % _lineColours.length],
          );
      }
    }
  }

  /// Between two points of the curve in a straight line.
  double _valueAt(List<double> values, int at) {
    final position = at / axis.step;
    final before = position.floor().clamp(0, values.length - 1);
    final after = math.min(before + 1, values.length - 1);
    return values[before] +
        (values[after] - values[before]) * (position - before);
  }

  @override
  bool shouldRepaint(_PlotPainter oldDelegate) => true;
}
