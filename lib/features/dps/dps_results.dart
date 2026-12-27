import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/nexus_i18n.dart';
import '../../services/dps/dps_engine.dart';
import '../../services/dps/dps_loadout.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'dps_chart.dart';
import 'dps_controller.dart';
import 'dps_format.dart';

/// The width from which the results are a table; below it they are cards.
const dpsTableWidth = 840.0;

const _valueWidth = 84.0;

/// Every skill of the comparison against the enemy, in the chosen order.
class DpsResults extends ConsumerStatefulWidget {
  const DpsResults({super.key});

  @override
  ConsumerState<DpsResults> createState() => _DpsResultsState();
}

class _DpsResultsState extends ConsumerState<DpsResults> {
  /// The rows that show the values behind them, by loadout and skill.
  final _opened = <(int, int)>{};

  /// Set when a ninth line was asked for, until a line is taken out.
  bool _linesFull = false;

  void _toggleLine(DpsRow row) {
    final added =
        ref.read(dpsControllerProvider).toggleLine(row.loadout, row.lineSkill);
    setState(() => _linesFull = !added);
  }

  void _toggleRow(DpsRow row) {
    final key = (row.loadout.id, row.lineSkill);
    setState(() {
      if (!_opened.remove(key)) {
        _opened.add(key);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final controller = ref.watch(dpsControllerProvider);
    final heals = controller.mode == DpsMode.healing;
    final rows = sortDpsRows(
      [for (final entry in ref.watch(dpsEntriesProvider)) ...entry.rows],
      controller.sort,
      reversed: controller.reversed,
    );
    if (rows.isEmpty) {
      return RdStatePanel(
        kind: RdStateKind.empty,
        layout: RdStateLayout.left,
        title: i18n.t('dps.results.empty.title'),
        message: i18n.t(
          heals ? 'dps.heal.empty.message' : 'dps.results.empty.message',
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final table = constraints.maxWidth >= dpsTableWidth;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_linesFull && !heals) ...[
              RdNotice(
                text: i18n.t('dps.row.line.full', {'max': dpsChartLines}),
                tone: RdNoticeTone.warn,
              ),
              const SizedBox(height: 10),
            ],
            if (table)
              RdCard(
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _TableHead(i18n: i18n, controller: controller),
                    for (final row in rows) ...[
                      const Divider(
                        height: 1,
                        thickness: 1,
                        color: RdColors.hairline,
                      ),
                      _TableRow(
                        key: _keyOf(row),
                        i18n: i18n,
                        row: row,
                        sort: controller.sort,
                        mode: controller.mode,
                        opened:
                            _opened.contains((row.loadout.id, row.lineSkill)),
                        onLine: () => _toggleLine(row),
                        onToggle: () => _toggleRow(row),
                      ),
                    ],
                  ],
                ),
              )
            else ...[
              _SortBar(i18n: i18n, controller: controller),
              const SizedBox(height: 10),
              for (final row in rows) ...[
                _ResultCard(
                  key: _keyOf(row),
                  i18n: i18n,
                  row: row,
                  sort: controller.sort,
                  mode: controller.mode,
                  opened: _opened.contains((row.loadout.id, row.lineSkill)),
                  onLine: () => _toggleLine(row),
                  onToggle: () => _toggleRow(row),
                ),
                const SizedBox(height: 8),
              ],
            ],
          ],
        );
      },
    );
  }

  Key _keyOf(DpsRow row) =>
      ValueKey('dps-row-${row.loadout.id}-${row.lineSkill}');
}

class _TableHead extends StatelessWidget {
  const _TableHead({required this.i18n, required this.controller});

  final NexusI18n i18n;
  final DpsController controller;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(i18n.t('dps.column.skill'), style: RdText.small),
          ),
          for (final metric in dpsMetricsOf(controller.mode))
            _HeadCell(i18n: i18n, controller: controller, metric: metric),
        ],
      ),
    );
  }
}

class _HeadCell extends StatelessWidget {
  const _HeadCell({
    required this.i18n,
    required this.controller,
    required this.metric,
  });

  final NexusI18n i18n;
  final DpsController controller;
  final DpsMetric metric;

  @override
  Widget build(BuildContext context) {
    final sorted = controller.sort == metric;
    // The arrow points down while the numbers fall from top to bottom.
    final falls = metric.lowerIsBetter == controller.reversed;
    return SizedBox(
      width: _valueWidth,
      child: Tooltip(
        message: dpsMetricHint(i18n, metric, controller.mode),
        child: Semantics(
          button: true,
          selected: sorted,
          child: InkWell(
            key: Key('dps-sort-${metric.name}'),
            borderRadius: BorderRadius.circular(RdRadii.chip),
            onTap: () => controller.sortBy(metric),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 8),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: dpsMetricLabel(i18n, metric, controller.mode),
                        ),
                        if (sorted)
                          WidgetSpan(
                            alignment: PlaceholderAlignment.middle,
                            child: Icon(
                              falls ? Icons.arrow_downward : Icons.arrow_upward,
                              size: 13,
                              color: RdColors.accentText,
                            ),
                          ),
                      ],
                    ),
                    maxLines: 2,
                    textAlign: TextAlign.end,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: sorted ? FontWeight.w600 : FontWeight.w400,
                      color: sorted ? RdColors.accentText : RdColors.text2,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The order of the cards on phones.
class _SortBar extends StatelessWidget {
  const _SortBar({required this.i18n, required this.controller});

  final NexusI18n i18n;
  final DpsController controller;

  @override
  Widget build(BuildContext context) {
    final direction = i18n.t(
      controller.reversed ? 'dps.sort.worst' : 'dps.sort.best',
    );
    return Row(
      children: [
        Text(i18n.t('dps.sort'), style: RdText.muted),
        const SizedBox(width: 10),
        Expanded(
          child: RdSelect<DpsMetric>(
            key: const Key('dps-sort'),
            label: i18n.t('dps.sort'),
            height: 44,
            value: controller.sort,
            options: [
              for (final metric in dpsMetricsOf(controller.mode))
                RdSelectOption(
                  metric,
                  dpsMetricLabel(i18n, metric, controller.mode),
                ),
            ],
            onChanged: controller.sortBy,
          ),
        ),
        const SizedBox(width: 8),
        RdButton(
          key: const Key('dps-sort-direction'),
          label: direction,
          icon: Icons.swap_vert,
          onPressed: () => controller.sortBy(controller.sort),
        ),
      ],
    );
  }
}

class _TableRow extends StatelessWidget {
  const _TableRow({
    required this.i18n,
    required this.row,
    required this.sort,
    required this.mode,
    required this.opened,
    required this.onLine,
    required this.onToggle,
    super.key,
  });

  final NexusI18n i18n;
  final DpsRow row;
  final DpsMetric sort;
  final DpsMode mode;
  final bool opened;
  final VoidCallback onLine;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onToggle,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 8, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                // The chart is one of damage.
                if (mode == DpsMode.damage) ...[
                  _LineBox(i18n: i18n, row: row, onPressed: onLine),
                  const SizedBox(width: 4),
                ] else
                  const SizedBox(width: 8),
                Expanded(child: _Name(i18n: i18n, row: row, opened: opened)),
                for (final metric in dpsMetricsOf(mode))
                  SizedBox(
                    width: _valueWidth,
                    child: _Value(
                      dpsValueText(i18n, row, metric),
                      sorted: metric == sort,
                    ),
                  ),
              ],
            ),
            Padding(
              padding: EdgeInsets.only(left: mode == DpsMode.damage ? 48 : 8),
              child: _Notes(i18n: i18n, row: row, opened: opened),
            ),
          ],
        ),
      ),
    );
  }
}

/// A number, drawn smaller rather than cut when its column is too narrow.
class _Value extends StatelessWidget {
  const _Value(this.text, {required this.sorted, this.start = false});

  final String text;
  final bool sorted;
  final bool start;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: start
          ? AlignmentDirectional.centerStart
          : AlignmentDirectional.centerEnd,
      child: Padding(
        padding: EdgeInsetsDirectional.only(start: start ? 0 : 6),
        child: Text(
          text,
          style: RdText.mono(
            fontSize: 13,
            fontWeight: sorted ? FontWeight.w700 : FontWeight.w500,
            color: text == '-'
                ? RdColors.text3
                : (sorted ? RdColors.text : RdColors.text2),
          ).copyWith(
            // The unit of the hits to kill is a word.
            fontFamilyFallback: const [
              ...RdText.monoFallback,
              RdText.fontFamily,
              ...RdText.fontFallback,
            ],
          ),
        ),
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({
    required this.i18n,
    required this.row,
    required this.sort,
    required this.mode,
    required this.opened,
    required this.onLine,
    required this.onToggle,
    super.key,
  });

  final NexusI18n i18n;
  final DpsRow row;
  final DpsMetric sort;
  final DpsMode mode;
  final bool opened;
  final VoidCallback onLine;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: RdColors.surface2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(RdRadii.card),
        side: const BorderSide(color: RdColors.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onToggle,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 8, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (mode == DpsMode.damage) ...[
                    _LineBox(i18n: i18n, row: row, onPressed: onLine),
                    const SizedBox(width: 2),
                  ] else
                    const SizedBox(width: 8),
                  Expanded(child: _Name(i18n: i18n, row: row, opened: opened)),
                ],
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    RdAutoGrid(
                      columns: 3,
                      gap: 10,
                      children: [
                        for (final metric in dpsMetricsOf(mode))
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                dpsMetricLabel(i18n, metric, mode),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: metric == sort
                                      ? RdColors.accentText
                                      : RdColors.text3,
                                ),
                              ),
                              const SizedBox(height: 2),
                              _Value(
                                dpsValueText(i18n, row, metric),
                                sorted: metric == sort,
                                start: true,
                              ),
                            ],
                          ),
                      ],
                    ),
                    _Notes(i18n: i18n, row: row, opened: opened),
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

/// The operator, its build and the skill of a row.
class _Name extends StatelessWidget {
  const _Name({required this.i18n, required this.row, required this.opened});

  final NexusI18n i18n;
  final DpsRow row;
  final bool opened;

  @override
  Widget build(BuildContext context) {
    final skill = row.skill;
    final token = row.token;
    return Row(
      children: [
        RdPortrait(
          charId: token?.id ?? row.detail.id,
          name: token?.detail.name ?? row.detail.name,
          size: 36,
          radius: RdRadii.chip,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                [
                  dpsRowName(i18n, row),
                  if (skill != null)
                    dpsSkillRank(i18n, row.loadout.skillLevelOf(skill)),
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: RdColors.text,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${dpsOperatorName(row.detail, row.copy)} · '
                '${dpsBuildText(i18n, row.detail, row.loadout)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: RdText.small,
              ),
            ],
          ),
        ),
        Icon(
          opened ? Icons.expand_less : Icons.expand_more,
          size: 18,
          color: RdColors.text3,
          semanticLabel: i18n.t('dps.row.details'),
        ),
      ],
    );
  }
}

/// The badge of a row that is only partly modelled with what it leaves out,
/// and the values behind the numbers when the row is [opened].
class _Notes extends StatelessWidget {
  const _Notes({required this.i18n, required this.row, required this.opened});

  final NexusI18n i18n;
  final DpsRow row;
  final bool opened;

  @override
  Widget build(BuildContext context) {
    final profile = row.profile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!profile.isComplete)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text.rich(
              TextSpan(
                children: [
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: RdPill(
                        label: i18n.t('dps.row.partial'),
                        color: RdColors.warningFill,
                        textColor: RdColors.warningText,
                      ),
                    ),
                  ),
                  TextSpan(text: dpsGapsText(i18n, profile)),
                ],
              ),
              style: const TextStyle(
                fontSize: 12,
                height: 1.6,
                color: RdColors.text2,
              ),
            ),
          ),
        if (row.token != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              i18n.t('dps.summon.note'),
              style: const TextStyle(
                fontSize: 12,
                height: 1.6,
                color: RdColors.text2,
              ),
            ),
          ),
        if (opened)
          for (final (label, text) in dpsWorkings(i18n, profile))
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '$label  ',
                      style: const TextStyle(color: RdColors.text3),
                    ),
                    TextSpan(text: text),
                  ],
                ),
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: RdColors.text2,
                ),
              ),
            ),
      ],
    );
  }
}

/// Puts the row's line in the chart and shows its colour while it is there.
class _LineBox extends StatelessWidget {
  const _LineBox({
    required this.i18n,
    required this.row,
    required this.onPressed,
  });

  final NexusI18n i18n;
  final DpsRow row;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colour = row.colour;
    final label = i18n.t(
      colour == null ? 'dps.row.line.add' : 'dps.row.line.remove',
    );
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        checked: colour != null,
        label: '$label: ${dpsRowName(i18n, row)}',
        child: InkResponse(
          key: Key('dps-line-${row.loadout.id}-${row.lineSkill}'),
          radius: 22,
          onTap: onPressed,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: colour == null
                  ? Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(RdRadii.chip),
                        border: Border.all(color: RdColors.text3),
                      ),
                    )
                  : DpsLineSwatch(colour: colour),
            ),
          ),
        ),
      ),
    );
  }
}
