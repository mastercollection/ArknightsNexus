import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../i18n/nexus_i18n.dart';
import '../../services/gacha_planner_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../events/events_format.dart';
import '../shared/number_format.dart';

const gachaPlannerNote =
    TextStyle(fontSize: 12.5, height: 1.45, color: RdColors.text3);
const gachaPlannerLabel =
    TextStyle(fontSize: 13.5, height: 1.35, color: RdColors.text);

/// `62.3%`. A chance that is not certain never reads 100%, and one that is
/// there never 0%.
String gachaPlannerPercent(double chance) {
  if (chance >= 1) {
    return '100%';
  }
  if (chance > 0.999) {
    return '>99.9%';
  }
  if (chance > 0 && chance < 0.001) {
    return '<0.1%';
  }
  return '${(chance * 100).toStringAsFixed(1)}%';
}

/// `2026-12-26`.
String gachaPlannerDate(int day) =>
    formatEventDate(gachaPlannerNoon(day).millisecondsSinceEpoch ~/ 1000);

/// `2027년 1월`.
String gachaPlannerMonth(NexusI18n i18n, int day) => formatEventMonth(
      i18n,
      gachaPlannerNoon(day).millisecondsSinceEpoch ~/ 1000,
    );

/// [day] at noon on the device's clock.
DateTime gachaPlannerNoon(int day) {
  final date = gachaDateOf(day);
  return DateTime(date.year, date.month, date.day, 12);
}

/// `합성옥 1,200 · 허가증 1장`; the parts that are nothing are left out.
String gachaPlannerWallet(NexusI18n i18n, GachaWallet wallet) => [
      for (final (id, count) in [
        ('orundum', wallet.orundum),
        ('permits', wallet.permits),
        ('kernel', wallet.kernelPermits),
        ('prime', wallet.prime),
      ])
        if (count != 0)
          gachaPlannerCount(i18n, 'gacha_planner.currency.$id', count),
    ].join(' · ');

/// `합성옥 1,200`, by the key of the name.
String gachaPlannerCount(NexusI18n i18n, String nameKey, int count) =>
    i18n.t('gacha_planner.amount', {
      'name': i18n.t(nameKey),
      'count': formatWholeNumber(count),
    });

/// `35회`.
String gachaPlannerPulls(NexusI18n i18n, int count) =>
    i18n.t('gacha_planner.pulls', {'count': formatWholeNumber(count)});

/// The width of a number field that is [width] wide at the normal text size
/// and shows [digits] digits at any.
double gachaPlannerFieldWidth(BuildContext context, double width, int digits) =>
    math.max(
      width,
      // A digit of the field's font, its padding and the cursor.
      MediaQuery.textScalerOf(context).scale(9) * digits + 20,
    );

/// A number between two buttons.
class GachaPlannerStepper extends StatelessWidget {
  const GachaPlannerStepper({
    required this.id,
    required this.label,
    required this.value,
    required this.onChanged,
    required this.i18n,
    this.max = gachaPlanMaxAmount,
    this.step = 1,
    this.width = 92,
    super.key,
  });

  /// The key of the field is `gp-$id`, those of the buttons end in `-more`
  /// and `-less`.
  final String id;

  /// Names the number for screen readers.
  final String label;
  final int value;
  final int max;
  final int step;
  final double width;
  final ValueChanged<int> onChanged;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    Widget button({required bool increase}) {
      final next = (value + (increase ? step : -step)).clamp(0, max);
      return RdStepButton(
        key: Key('gp-$id-${increase ? 'more' : 'less'}'),
        increase: increase,
        width: 36,
        height: 44,
        tooltip: i18n.t(
          increase ? 'gacha_planner.step.more' : 'gacha_planner.step.less',
          {'label': label, 'count': step},
        ),
        onPressed: next == value ? null : () => onChanged(next),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        button(increase: false),
        SizedBox(
          // Of a larger number than five digits the end can be scrolled to.
          width: gachaPlannerFieldWidth(
            context,
            width,
            math.min(5, '$max'.length),
          ),
          child: RdNumberInput(
            key: Key('gp-$id'),
            value: value,
            min: 0,
            max: max,
            semanticLabel: label,
            onChanged: onChanged,
          ),
        ),
        button(increase: true),
      ],
    );
  }
}

/// A line of a form: what it is, a note, and the control at the end.
class GachaPlannerField extends StatelessWidget {
  const GachaPlannerField({
    required this.label,
    required this.child,
    this.note,
    this.noteColor,
    super.key,
  });

  final String label;
  final String? note;
  final Color? noteColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: gachaPlannerLabel),
              if (note case final note?)
                Text(note, style: gachaPlannerNote.copyWith(color: noteColor)),
            ],
          ),
        ),
        const SizedBox(width: 10),
        child,
      ],
    );
  }
}

/// An on/off switch with its label, in the style of the settings page.
class GachaPlannerSwitch extends StatelessWidget {
  const GachaPlannerSwitch({
    required this.label,
    required this.value,
    required this.onChanged,
    this.note,
    super.key,
  });

  final String label;
  final String? note;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: value,
      label: label,
      hint: note,
      excludeSemantics: true,
      onTap: () => onChanged(!value),
      child: InkWell(
        borderRadius: BorderRadius.circular(RdRadii.control),
        onTap: () => onChanged(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 40,
                height: 24,
                padding: const EdgeInsets.all(3),
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                decoration: BoxDecoration(
                  color: value ? RdColors.accent : RdColors.surface3,
                  borderRadius: BorderRadius.circular(RdRadii.pill),
                  border: Border.all(
                    color: value ? RdColors.accent : RdColors.border,
                  ),
                ),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: value ? RdColors.onAccent : RdColors.text3,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(label, style: gachaPlannerLabel),
                    if (note case final note?)
                      Text(note, style: gachaPlannerNote),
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

/// A number under what it counts, for the lines of the summary and a row.
class GachaPlannerFigure extends StatelessWidget {
  const GachaPlannerFigure({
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
        Text(label, style: gachaPlannerNote),
        Text(
          value,
          maxLines: 1,
          style: TextStyle(
            fontSize: 17,
            height: 1.35,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}
