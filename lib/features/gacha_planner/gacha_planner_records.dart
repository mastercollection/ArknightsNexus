import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/packs/gacha.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/gacha_odds.dart';
import '../../services/gacha_planner_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../gacha/gacha_providers.dart';
import 'gacha_planner_settings.dart';
import 'gacha_planner_widgets.dart';

/// Who [target] is: its name, or what the odds of a banner without a name
/// are about.
String gachaTargetName(
  NexusI18n i18n,
  GachaView view,
  GachaPool pool,
  String? target,
) =>
    target != null
        ? view.nameOf(target)
        : pool.only6.isNotEmpty
            ? i18n.t('gacha_planner.odds.oneOf', {'count': pool.only6.length})
            : i18n.t('gacha_planner.odds.anyone');

/// The pulls really made on a banner, and who came with them.
class GachaRecordsPanel extends StatelessWidget {
  const GachaRecordsPanel({
    required this.view,
    required this.plan,
    required this.pool,
    required this.holdings,
    required this.today,
    required this.i18n,
    required this.onEdit,
    super.key,
  });

  final GachaView view;
  final GachaPlan plan;
  final GachaPool pool;
  final GachaHoldings holdings;
  final int today;
  final NexusI18n i18n;
  final GachaPlanEdit onEdit;

  GachaRowPlan get _row => plan.row(pool.id);

  void _edit(GachaRowPlan Function(GachaRowPlan row) edit) =>
      onEdit((plan) => plan.withRow(pool.id, edit(plan.row(pool.id))));

  Future<void> _open(BuildContext context, [GachaRecord? record]) async {
    // A banner of the user's own has no dates: a year is far enough back.
    final last = pool.endTime == 0
        ? today
        : math.min(today, gachaDayOfSeconds(pool.endTime));
    final first = pool.openTime == 0
        ? today - 366
        : math.min(last, gachaDayOfSeconds(pool.openTime));
    final saved = await showGachaRecordSheet(
      context,
      first: first,
      last: last,
      orundumDay: holdings.dayOf(GachaCurrency.orundum),
      record: record,
    );
    if (saved != null) {
      _edit((row) => row.withRecord(saved, old: record));
    }
  }

  @override
  Widget build(BuildContext context) {
    final row = _row;
    final targets = row.targetsOn(pool);
    final full = plan.recordCount >= gachaPlanMaxRecords;
    return Column(
      key: Key('gp-records-${pool.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (row.records.isEmpty)
          Text(i18n.t('gacha_planner.record.none'), style: gachaPlannerNote),
        for (final (index, record) in row.records.indexed)
          Row(
            children: [
              Expanded(
                child: Semantics(
                  button: true,
                  hint: i18n.t('gacha_planner.record.edit'),
                  child: InkWell(
                    key: Key('gp-record-${pool.id}-$index'),
                    borderRadius: BorderRadius.circular(RdRadii.control),
                    onTap: () => _open(context, record),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  gachaPlannerDate(record.day),
                                  style: gachaPlannerLabel,
                                ),
                                Text(
                                  i18n.t(
                                    record.isPaid(holdings)
                                        ? 'gacha_planner.record.paid'
                                        : 'gacha_planner.record.unpaid',
                                  ),
                                  style: gachaPlannerNote,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            gachaPlannerPulls(i18n, record.pulls),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: RdColors.text,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(
                            Icons.edit_outlined,
                            size: 16,
                            color: RdColors.text3,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              RdIconButton(
                key: Key('gp-record-remove-${pool.id}-$index'),
                icon: Icons.close,
                size: 40,
                iconSize: 16,
                filled: false,
                tooltip: i18n.t('gacha_planner.record.remove', {
                  'date': gachaPlannerDate(record.day),
                }),
                onPressed: () => _edit((row) => row.withoutRecord(record)),
              ),
            ],
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            RdButton(
              key: Key('gp-record-add-${pool.id}'),
              label: i18n.t('gacha_planner.record.add'),
              icon: Icons.add,
              height: 40,
              onPressed: full ? null : () => _open(context),
            ),
            if (row.records.isNotEmpty)
              for (final target in targets)
                RdChip(
                  key: Key('gp-came-${pool.id}-${target ?? ''}'),
                  label: i18n.t('gacha_planner.record.came', {
                    'name': gachaTargetName(i18n, view, pool, target),
                  }),
                  height: 40,
                  selected: row.hasCome(target),
                  leading: Icon(
                    row.hasCome(target)
                        ? Icons.check_box_outlined
                        : Icons.check_box_outline_blank,
                    size: 16,
                    color: row.hasCome(target)
                        ? RdColors.accentText
                        : RdColors.text3,
                  ),
                  onPressed: () => _edit(
                    (row) => row.withCome(
                      target,
                      came: !row.hasCome(target),
                      targets: targets,
                    ),
                  ),
                ),
          ],
        ),
        if (full)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              i18n.t('gacha_planner.record.full', {
                'count': gachaPlanMaxRecords,
              }),
              style: gachaPlannerNote,
            ),
          ),
      ],
    );
  }
}

/// The pulls since the last six-star at the first planned banner of a count:
/// the number, and the day the six-star came.
class GachaPityField extends StatelessWidget {
  const GachaPityField({
    required this.plan,
    required this.entry,
    required this.today,
    required this.i18n,
    required this.onEdit,
    super.key,
  });

  final GachaPlan plan;
  final GachaLedgerRow entry;
  final int today;
  final NexusI18n i18n;
  final GachaPlanEdit onEdit;

  String get _group => entry.pityGroup;

  Future<void> _pickDay(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: gachaPlannerNoon(plan.pity[_group]?.sixDay ?? today),
      // Older than that and nobody has the pulls since in the planner.
      firstDate: gachaPlannerNoon(today - 3 * 366),
      lastDate: gachaPlannerNoon(today),
    );
    if (picked != null) {
      final day = math.min(today, gachaDayOf(picked));
      onEdit(
        (plan) => plan.withPityEntry(_group, GachaPityEntry.sixOn(day)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final sixDay = plan.pity[_group]?.sixDay;
    // A six-star can only have come on a banner of the count that was open.
    final dated = entry.pityGroup != entry.id || entry.canRecord(today);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GachaPlannerField(
          label: i18n.t('gacha_planner.pity'),
          note: i18n.t(
            'gacha_planner.pity.note.${switch (_group) {
              'standard' => 'standard',
              'kernel' => 'kernel',
              _ => 'own',
            }}',
          ),
          child: GachaPlannerStepper(
            id: 'pity-${entry.id}',
            label: i18n.t('gacha_planner.pity'),
            value: math.min(entry.pityToday, gachaMaxPity),
            max: gachaMaxPity,
            width: 60,
            i18n: i18n,
            onChanged: (value) => onEdit(
              (plan) => plan.withPity(
                _group,
                value,
                today: today,
                records: entry.groupRecords,
              ),
            ),
          ),
        ),
        if (dated) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Flexible(
                child: RdButton(
                  key: Key('gp-sixday-${entry.id}'),
                  label: sixDay == null
                      ? i18n.t('gacha_planner.pity.day.set')
                      : i18n.t('gacha_planner.pity.day', {
                          'date': gachaPlannerDate(sixDay),
                        }),
                  icon: Icons.calendar_today_outlined,
                  height: 40,
                  maxLines: 2,
                  onPressed: () => _pickDay(context),
                ),
              ),
              if (sixDay != null)
                RdIconButton(
                  key: Key('gp-sixday-remove-${entry.id}'),
                  icon: Icons.close,
                  size: 40,
                  iconSize: 16,
                  filled: false,
                  tooltip: i18n.t('gacha_planner.pity.day.remove'),
                  onPressed: () =>
                      onEdit((plan) => plan.withPityEntry(_group, null)),
                ),
            ],
          ),
          if (sixDay != null) ...[
            const SizedBox(height: 6),
            Text(
              i18n.t('gacha_planner.pity.day.note'),
              style: gachaPlannerNote,
            ),
          ],
        ],
        if (entry.pityImpossible || entry.pityMissesSix) ...[
          const SizedBox(height: 8),
          RdNotice(
            key: Key('gp-pity-check-${entry.id}'),
            tone: RdNoticeTone.warn,
            text: entry.pityImpossible
                ? i18n.t('gacha_planner.pity.impossible', {
                    'count': entry.pityToday,
                    'max': gachaMaxPity,
                    'mean': entry.pity.mean.toStringAsFixed(1),
                  })
                : i18n.t('gacha_planner.pity.came'),
          ),
        ],
      ],
    );
  }
}

/// Asks for pulls made on one day between [first] and [last], or changes
/// [record]; null when it is closed without saving.
Future<GachaRecord?> showGachaRecordSheet(
  BuildContext context, {
  required int first,
  required int last,
  required int orundumDay,
  GachaRecord? record,
}) {
  return showRdSheet<GachaRecord>(
    context: context,
    builder: (_) => _RecordSheet(
      first: first,
      last: last,
      orundumDay: orundumDay,
      record: record,
    ),
  );
}

class _RecordSheet extends ConsumerStatefulWidget {
  const _RecordSheet({
    required this.first,
    required this.last,
    required this.orundumDay,
    required this.record,
  });

  final int first;
  final int last;
  final int orundumDay;
  final GachaRecord? record;

  @override
  ConsumerState<_RecordSheet> createState() => _RecordSheetState();
}

class _RecordSheetState extends ConsumerState<_RecordSheet> {
  late int _day =
      (widget.record?.day ?? widget.last).clamp(widget.first, widget.last);
  late int _pulls = widget.record?.pulls ?? 10;

  /// Null until the user says it: by the days.
  late bool? _paid = widget.record?.paid;

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: gachaPlannerNoon(_day),
      firstDate: gachaPlannerNoon(widget.first),
      lastDate: gachaPlannerNoon(widget.last),
    );
    if (picked != null && mounted) {
      setState(
        () => _day = gachaDayOf(picked).clamp(widget.first, widget.last),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final paid = _paid ?? _day < widget.orundumDay;
    return RdSheetFrame(
      title: i18n.t(
        widget.record == null
            ? 'gacha_planner.record.add'
            : 'gacha_planner.record.edit',
      ),
      closeLabel: i18n.t('kit.viewer.close'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(i18n.t('gacha_planner.record.date'), style: gachaPlannerNote),
          const SizedBox(height: 6),
          RdButton(
            key: const Key('gp-record-date'),
            label: gachaPlannerDate(_day),
            icon: Icons.calendar_today_outlined,
            expand: true,
            onPressed: _pickDate,
          ),
          const SizedBox(height: 14),
          GachaPlannerField(
            label: i18n.t('gacha_planner.record.pulls'),
            child: GachaPlannerStepper(
              id: 'record-pulls',
              label: i18n.t('gacha_planner.record.pulls'),
              value: _pulls,
              max: gachaPlanMaxPulls,
              step: 10,
              width: 68,
              i18n: i18n,
              onChanged: (value) => setState(() => _pulls = value),
            ),
          ),
          const SizedBox(height: 10),
          GachaPlannerSwitch(
            key: const Key('gp-record-paid'),
            label: i18n.t('gacha_planner.record.paid.switch'),
            note: i18n.t('gacha_planner.record.paid.note'),
            value: paid,
            onChanged: (value) => setState(() => _paid = value),
          ),
          const SizedBox(height: 18),
          RdButton(
            key: const Key('gp-record-save'),
            label: i18n.t('gacha_planner.custom.save'),
            variant: RdButtonVariant.primary,
            expand: true,
            onPressed: _pulls == 0
                ? null
                : () => Navigator.of(context).pop(
                      GachaRecord(day: _day, pulls: _pulls, paid: _paid),
                    ),
          ),
        ],
      ),
    );
  }
}

/// Banners with planned or recorded pulls that are over: what was planned
/// can still be recorded, and the records be corrected.
class GachaGoneCard extends StatefulWidget {
  const GachaGoneCard({
    required this.view,
    required this.plan,
    required this.ledger,
    required this.today,
    required this.i18n,
    required this.onEdit,
    super.key,
  });

  final GachaView view;
  final GachaPlan plan;
  final GachaLedger ledger;
  final int today;
  final NexusI18n i18n;
  final GachaPlanEdit onEdit;

  @override
  State<GachaGoneCard> createState() => _GachaGoneCardState();
}

class _GachaGoneCardState extends State<GachaGoneCard> {
  String? _open;

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final plan = widget.plan;
    final data = widget.view.data;
    // The banner that ended last is the one to look after.
    final ids = [...widget.ledger.gone]..sort((a, b) {
        final byEnd =
            (data.pool(b)?.endTime ?? 0) - (data.pool(a)?.endTime ?? 0);
        return byEnd != 0 ? byEnd : a.compareTo(b);
      });
    final open = ids.any((id) => plan.row(id).records.isEmpty);
    final unpaid = widget.ledger.goneUnpaid;
    return RdCard.tile(
      key: const Key('gp-gone'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          RdHeading(i18n.t('gacha_planner.gone.title'), fontSize: 14),
          Text(
            i18n.t(open ? 'gacha_planner.gone' : 'gacha_planner.gone.recorded'),
            style: gachaPlannerNote,
          ),
          for (final id in ids) _banner(id, data.pool(id)),
          if (unpaid > 0)
            Text(
              i18n.t('gacha_planner.gone.unpaid', {'count': unpaid}),
              style: gachaPlannerNote.copyWith(color: RdColors.warningText),
            ),
          RdButton(
            key: const Key('gp-gone-clear'),
            label: i18n.t('gacha_planner.gone.clear'),
            onPressed: () => widget.onEdit(
              (plan) => gachaForget(data, plan, widget.ledger.gone),
            ),
          ),
        ],
      ),
    );
  }

  Widget _banner(String id, GachaPool? pool) {
    final i18n = widget.i18n;
    final row = widget.plan.row(id);
    final open = pool != null && _open == id;
    return RdInset(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: pool != null,
            expanded: pool == null ? null : open,
            child: InkWell(
              key: Key('gp-gone-$id'),
              borderRadius: BorderRadius.circular(RdRadii.control),
              onTap: pool == null
                  ? null
                  : () => setState(() => _open = open ? null : id),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(pool?.name ?? id, style: gachaPlannerLabel),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      row.records.isEmpty
                          ? i18n.t('gacha_planner.gone.planned', {
                              'count': row.pulls,
                            })
                          : [
                              gachaPlannerPulls(i18n, row.recorded),
                              if (row.came.isNotEmpty)
                                i18n.t('gacha_planner.odds.came'),
                            ].join(' · '),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: RdColors.text2,
                      ),
                    ),
                    if (pool != null)
                      Icon(
                        open ? Icons.expand_less : Icons.expand_more,
                        color: RdColors.text2,
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GachaRecordsPanel(
                view: widget.view,
                plan: widget.plan,
                pool: pool,
                holdings: widget.ledger.holdings,
                today: widget.today,
                i18n: i18n,
                onEdit: widget.onEdit,
              ),
            ),
        ],
      ),
    );
  }
}
