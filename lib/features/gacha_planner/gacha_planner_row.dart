import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/gacha.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/gacha_engine.dart';
import '../../services/gacha_odds.dart';
import '../../services/gacha_planner_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../events/events_format.dart';
import '../gacha/gacha_providers.dart';
import '../gacha/gacha_tool.dart';
import '../gacha/gacha_widgets.dart';
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedLabel;
import '../shared/number_format.dart';
import '../shared/operator_picker.dart';
import 'gacha_planner_records.dart';
import 'gacha_planner_settings.dart';
import 'gacha_planner_widgets.dart';

/// What a banner of the user is called: its name, else its type.
String gachaPlannerName(NexusI18n i18n, GachaScheduleRow row) =>
    row.pool.name.isEmpty ? gachaKindLabel(i18n, row.pool) : row.pool.name;

/// A banner of the schedule: what can be pulled, what the user spends and
/// the odds of it; the rest when it is [open].
class GachaPlanRowCard extends StatelessWidget {
  const GachaPlanRowCard({
    required this.view,
    required this.plan,
    required this.entry,
    required this.ledger,
    required this.today,
    required this.first,
    required this.open,
    required this.canSimulate,
    required this.i18n,
    required this.onToggle,
    required this.onEdit,
    required this.onEditCustom,
    super.key,
  });

  final GachaView view;
  final GachaPlan plan;
  final GachaLedgerRow entry;
  final GachaLedger ledger;
  final int today;

  /// Whether no banner of the schedule comes before it.
  final bool first;
  final bool open;

  /// Whether the app has the simulator.
  final bool canSimulate;
  final NexusI18n i18n;
  final VoidCallback onToggle;
  final GachaPlanEdit onEdit;
  final VoidCallback onEditCustom;

  GachaPool get _pool => entry.pool;

  void _edit(GachaRowPlan Function(GachaRowPlan row) edit) =>
      onEdit((plan) => plan.withRow(entry.id, edit(plan.row(entry.id))));

  @override
  Widget build(BuildContext context) {
    final unpaid = entry.row.isCustom ? ledger.unpaidOf({entry.id}) : 0;
    return RdCard.tile(
      key: Key('gp-row-${entry.id}'),
      borderColor: entry.isPlanned || entry.isRecorded
          ? RdColors.accentLine
          : RdColors.line2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(),
          const SizedBox(height: 10),
          _spend(),
          if (entry.isPlanned || entry.isRecorded) ...[
            const SizedBox(height: 10),
            _outcome(),
          ],
          if (open) ...[
            const Divider(height: 28, color: RdColors.hairline),
            _RowDetail(
              view: view,
              plan: plan,
              entry: entry,
              ledger: ledger,
              today: today,
              first: first,
              i18n: i18n,
              onEdit: onEdit,
              onRow: _edit,
            ),
            if (canSimulate && !entry.row.isCustom) ...[
              const SizedBox(height: 14),
              RdButton(
                key: Key('gp-simulate-${entry.id}'),
                label: i18n.t('gacha_planner.row.simulate'),
                icon: Icons.casino_outlined,
                onPressed: () => context.push(gachaPoolPath(entry.id)),
              ),
            ],
            if (entry.row.isCustom) ...[
              const SizedBox(height: 14),
              if (unpaid > 0) ...[
                Text(
                  i18n.t('gacha_planner.custom.unpaid', {'count': unpaid}),
                  key: Key('gp-unpaid-${entry.id}'),
                  style: gachaPlannerNote.copyWith(color: RdColors.warningText),
                ),
                const SizedBox(height: 8),
              ],
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: RdButton(
                      key: Key('gp-edit-${entry.id}'),
                      label: i18n.t('gacha_planner.custom.edit'),
                      icon: Icons.edit_outlined,
                      expand: true,
                      onPressed: onEditCustom,
                    ),
                  ),
                  Expanded(
                    child: RdButton(
                      key: Key('gp-remove-${entry.id}'),
                      label: i18n.t('gacha_planner.custom.remove'),
                      icon: Icons.delete_outline,
                      variant: RdButtonVariant.danger,
                      expand: true,
                      onPressed: () => onEdit(
                        (plan) => gachaForget(view.data, plan, {entry.id}),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _header() {
    final row = entry.row;
    return Semantics(
      button: true,
      expanded: open,
      child: InkWell(
        key: Key('gp-toggle-${entry.id}'),
        borderRadius: BorderRadius.circular(RdRadii.control),
        onTap: onToggle,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    gachaPlannerName(i18n, row),
                    style: const TextStyle(
                      fontSize: 15.5,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                      color: RdColors.text,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (row.isOpen)
                  RdPill(
                    label: i18n.t('gacha_planner.row.open'),
                    color: RdColors.successFill,
                    textColor: RdColors.success,
                  ),
                Icon(
                  open ? Icons.expand_less : Icons.expand_more,
                  color: RdColors.text2,
                ),
              ],
            ),
            if (row.isCustom)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  RdPill(
                    label: gachaKindLabel(i18n, _pool),
                    color: RdColors.accentSoft,
                    textColor: RdColors.accentText,
                  ),
                  RdPill(label: i18n.t('gacha_planner.custom.tag')),
                  Text(
                    gachaPlannerDate(row.day),
                    style:
                        const TextStyle(fontSize: 12.5, color: RdColors.text2),
                  ),
                ],
              )
            else
              GachaPoolTags(pool: _pool, i18n: i18n),
            if (_pool.featured6.isNotEmpty)
              Wrap(
                spacing: 10,
                runSpacing: 6,
                children: [
                  for (final id in _pool.featured6)
                    _Operator(id: id, name: view.nameOf(id)),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _spend() {
    final all = entry.available;
    final label = i18n.t('gacha_planner.row.spend');
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: '${i18n.t('gacha_planner.row.available')} '),
              TextSpan(
                text: gachaPlannerPulls(i18n, all),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: RdColors.text,
                ),
              ),
            ],
          ),
          key: Key('gp-available-${entry.id}'),
          style: const TextStyle(fontSize: 13, color: RdColors.text2),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            GachaPlannerStepper(
              id: 'spend-${entry.id}',
              label: '$label, ${gachaPlannerName(i18n, entry.row)}',
              value: entry.plan.pulls,
              max: gachaPlanMaxPulls,
              step: 10,
              width: 68,
              i18n: i18n,
              onChanged: (pulls) => _edit((row) => row.copyWith(pulls: pulls)),
            ),
            RdButton(
              key: Key('gp-all-${entry.id}'),
              label: i18n.t('gacha_planner.row.all'),
              onPressed: all == 0 || all == entry.plan.pulls
                  ? null
                  : () => _edit(
                        (row) => row.copyWith(
                          pulls: all.clamp(0, gachaPlanMaxPulls),
                        ),
                      ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _outcome() {
    final missing = entry.spending.missing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        RdInset(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              // The open row has them below, with what they depend on.
              if (!open && (entry.isPlanned || entry.plan.came.isNotEmpty))
                GachaTargetOdds(
                  key: Key('gp-odds-${entry.id}'),
                  view: view,
                  plan: plan,
                  entry: entry,
                  pulls: entry.plan.pulls,
                  i18n: i18n,
                ),
              if (entry.isRecorded)
                _KeyValue(
                  key: Key('gp-recorded-${entry.id}'),
                  label: i18n.t('gacha_planner.record.title'),
                  value: gachaPlannerPulls(i18n, entry.plan.recorded),
                ),
              _KeyValue(
                key: Key('gp-left-${entry.id}'),
                label: i18n.t('gacha_planner.row.left'),
                value: gachaPlannerPulls(i18n, entry.remaining),
              ),
            ],
          ),
        ),
        // The open row has it with the number it is about.
        if (!open && entry.isPlanned && entry.count.isEstimate)
          GachaPityNotice(id: entry.id, count: entry.count, i18n: i18n),
        if (missing > 0)
          RdNotice(
            key: Key('gp-missing-${entry.id}'),
            text: i18n.t('gacha_planner.row.missing', {
              'count': formatWholeNumber(missing),
            }),
            tone: RdNoticeTone.warn,
          ),
      ],
    );
  }
}

class _Operator extends StatelessWidget {
  const _Operator({required this.id, required this.name});

  final String id;
  final String name;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        RdPortrait(charId: id, name: name, size: 32, radius: 8),
        Flexible(
          child: Text(
            name,
            style: const TextStyle(fontSize: 13, color: RdColors.text),
          ),
        ),
      ],
    );
  }
}

class _KeyValue extends StatelessWidget {
  const _KeyValue({
    required this.label,
    required this.value,
    this.tags = const [],
    this.muted = false,
    super.key,
  });

  final String label;
  final String value;

  /// Under the label.
  final List<Widget> tags;

  /// Struck through: it does not count.
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: muted ? RdColors.text3 : RdColors.text2,
                ),
              ),
              if (tags.isNotEmpty)
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: tags,
                ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 190),
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              fontWeight: FontWeight.w600,
              color: muted ? RdColors.text3 : RdColors.text,
              decoration: muted ? TextDecoration.lineThrough : null,
            ),
          ),
        ),
      ],
    );
  }
}

/// The chance of at least one copy of every target within [pulls] more
/// pulls, or why it is not known. A target that came with the recorded pulls
/// has no chance any more.
class GachaTargetOdds extends StatelessWidget {
  const GachaTargetOdds({
    required this.view,
    required this.plan,
    required this.entry,
    required this.pulls,
    required this.i18n,
    this.onRemove,
    super.key,
  });

  final GachaView view;
  final GachaPlan plan;
  final GachaLedgerRow entry;
  final int pulls;
  final NexusI18n i18n;

  /// Takes a chosen target back; null where none can be.
  final ValueChanged<String>? onRemove;

  @override
  Widget build(BuildContext context) {
    final lines = <Widget>[];
    for (final target in entry.targets) {
      final name = gachaTargetName(i18n, view, entry.pool, target);
      if (entry.plan.hasCome(target)) {
        lines.add(
          _line(
            i18n.t('gacha_planner.odds.recorded', {
              'name': name,
              'count': formatWholeNumber(entry.plan.recorded),
            }),
            i18n.t('gacha_planner.odds.came'),
            RdColors.success,
            target,
            name,
          ),
        );
        continue;
      }
      if (pulls == 0 && entry.isRecorded) {
        continue;
      }
      final (:odds, :gap) = gachaOddsOf(
        entry.pool,
        target: target,
        rateUps: entry.plan.rateUps,
        selectionRule: plan.selectionRule,
      );
      if (odds == null) {
        return Text(
          i18n.t('gacha_planner.odds.${gap!.name}'),
          style: gachaPlannerNote,
        );
      }
      final chance = odds
          .afterMiss(entry.plan.recorded)
          .run(pulls, start: entry.pity)
          .chances
          .last;
      lines.add(
        _line(
          i18n.t(
            entry.isRecorded
                ? 'gacha_planner.odds.line.more'
                : 'gacha_planner.odds.line',
            {'name': name, 'count': formatWholeNumber(pulls)},
          ),
          gachaPlannerPercent(chance),
          chance >= 1 ? RdColors.success : RdColors.rarity,
          target,
          name,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: lines,
    );
  }

  Widget _line(
    String label,
    String value,
    Color color,
    String? target,
    String name,
  ) =>
      Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                height: 1.4,
                color: RdColors.text2,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          if (onRemove case final onRemove?
              when target != null && entry.plan.targets.contains(target))
            RdIconButton(
              key: Key('gp-target-remove-$target'),
              icon: Icons.close,
              size: 36,
              iconSize: 16,
              filled: false,
              tooltip: i18n.t('gacha_planner.odds.remove', {'name': name}),
              onPressed: () => onRemove(target),
            ),
        ],
      );
}

/// The odds, the pulls of this banner alone, and where the rest came from.
class _RowDetail extends StatelessWidget {
  const _RowDetail({
    required this.view,
    required this.plan,
    required this.entry,
    required this.ledger,
    required this.today,
    required this.first,
    required this.i18n,
    required this.onEdit,
    required this.onRow,
  });

  final GachaView view;
  final GachaPlan plan;
  final GachaLedgerRow entry;
  final GachaLedger ledger;
  final int today;
  final bool first;
  final NexusI18n i18n;
  final GachaPlanEdit onEdit;
  final void Function(GachaRowPlan Function(GachaRowPlan row)) onRow;

  GachaPool get _pool => entry.pool;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._odds(context),
        const SizedBox(height: 18),
        if (entry.canRecord(today) || entry.isRecorded) ...[
          _title('gacha_planner.record.title'),
          GachaRecordsPanel(
            view: view,
            plan: plan,
            pool: _pool,
            ledger: ledger,
            today: today,
            i18n: i18n,
            onEdit: onEdit,
          ),
          const SizedBox(height: 18),
        ],
        ..._only(),
        const SizedBox(height: 18),
        ..._income(),
        if (entry.isPlanned || entry.isRecorded) ...[
          const SizedBox(height: 18),
          ..._payment(),
        ],
      ],
    );
  }

  Widget _title(String key) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: RdHeading(i18n.t(key), fontSize: 13.5),
      );

  Widget _note(String key, [Map<String, Object?> values = const {}]) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(i18n.t(key, values), style: gachaPlannerNote),
      );

  List<Widget> _odds(BuildContext context) {
    // Without the user's number: whether the data is enough on its own.
    final asks = gachaOddsOf(_pool).gap == GachaOddsGap.rateUpsUnknown;
    final guarantee = _pool.guarantee;
    final guaranteed = guarantee?.operatorId;
    final ready = gachaOddsOf(_pool, rateUps: entry.plan.rateUps).odds != null;
    final pulls = entry.isPlanned ? entry.plan.pulls : entry.available;
    return [
      _title('gacha_planner.odds.title'),
      if (asks) ...[
        GachaPlannerField(
          label: i18n.t('gacha_planner.odds.rateUps'),
          child: SizedBox(
            width: 170,
            child: RdSegmented<int>(
              key: Key('gp-rateups-${entry.id}'),
              semanticLabel: i18n.t('gacha_planner.odds.rateUps'),
              height: 36,
              selected: entry.plan.rateUps,
              segments: [
                for (var number = 1; number <= gachaPlanMaxRateUps; number++)
                  RdSegment(number, '$number'),
              ],
              onChanged: (number) =>
                  onRow((row) => row.copyWith(rateUps: number)),
            ),
          ),
        ),
        const SizedBox(height: 8),
      ],
      // Without a plan it says what all available pulls would do.
      GachaTargetOdds(
        key: Key('gp-odds-open-${entry.id}'),
        view: view,
        plan: plan,
        entry: entry,
        pulls: pulls,
        i18n: i18n,
        onRemove: (id) => onRow(
          (row) => row.withTargets(
            [
              for (final target in row.targets)
                if (target != id) target,
            ],
            _pool,
          ),
        ),
      ),
      if (ready) ...[
        if (pulls > 0) ...[
          const SizedBox(height: 4),
          Text(
            i18n.t('gacha_planner.odds.any', {
              'count': formatWholeNumber(pulls),
              'chance': gachaPlannerPercent(
                GachaOdds.anySix.run(pulls, start: entry.pity).chances.last,
              ),
            }),
            key: Key('gp-anysix-${entry.id}'),
            style: gachaPlannerNote,
          ),
        ],
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: RdButton(
            key: Key('gp-target-${entry.id}'),
            label: i18n.t('gacha_planner.odds.choose'),
            icon: Icons.person_search_outlined,
            height: 40,
            onPressed: () => _choose(context),
          ),
        ),
        const SizedBox(height: 10),
        if (entry.pityCarried) ...[
          Text(
            i18n.t('gacha_planner.pity.carried', {
              'mean': entry.pity.mean.toStringAsFixed(1),
            }),
            key: Key('gp-pity-carried-${entry.id}'),
            style: gachaPlannerNote.copyWith(color: RdColors.estimate),
          ),
          if (entry.count.isEstimate) ...[
            const SizedBox(height: 8),
            _pityNotice(),
          ],
        ] else
          GachaPityField(
            plan: plan,
            entry: entry,
            today: today,
            i18n: i18n,
            onEdit: onEdit,
          ),
        if (gachaHasSelectionRule(_pool)) ...[
          const SizedBox(height: 8),
          GachaPlannerSwitch(
            key: Key('gp-selection-${entry.id}'),
            label: i18n.t('gacha_planner.selection', {
              'count': gachaSelectionPulls,
            }),
            note: i18n.t('gacha_planner.selection.note', {
              'name': _pool.selectionName,
            }),
            value: plan.selectionRule,
            onChanged: (on) =>
                onEdit((plan) => plan.copyWith(selectionRule: on)),
          ),
        ],
        if (gachaHasUncountedRule(_pool))
          _note('gacha_planner.odds.uncounted', {'name': _pool.selectionName}),
        if (guarantee != null)
          _note('gacha_planner.odds.guarantee', {
            'count': guarantee.pulls,
            'name': guaranteed == null
                ? i18n.t('gacha_planner.odds.anyone')
                : view.nameOf(guaranteed),
          }),
        if (_pool.featured6.any(_pool.inferred.contains))
          _note('gacha_planner.odds.inferred'),
      ] else if (entry.count.isEstimate) ...[
        const SizedBox(height: 10),
        _pityNotice(),
      ],
    ];
  }

  /// Where the number since the last six-star cannot be corrected: with a way
  /// to enter its day.
  Widget _pityNotice() => GachaPityNotice(
        id: entry.id,
        count: entry.count,
        i18n: i18n,
        day: GachaSixDayButton(
          id: entry.id,
          group: entry.pityGroup,
          plan: plan,
          today: today,
          i18n: i18n,
          onEdit: onEdit,
        ),
      );

  Future<void> _choose(BuildContext context) async {
    final setup = GachaSetup.ofPool(_pool);
    final count = gachaRateUpCount(_pool) ?? entry.plan.rateUps ?? 1;
    // Where the data names every rate-up nobody else has these odds.
    final named = _pool.only6.isNotEmpty
        ? _pool.only6
        : _pool.featured6.length >= count &&
                !_pool.featured6.any(_pool.inferred.contains)
            ? _pool.featured6
            : null;
    final picked = await showOperatorMultiPicker(
      context,
      title: i18n.t('gacha_planner.odds.choose'),
      selected: entry.plan.targets,
      max: _pool.only6.isNotEmpty
          ? gachaPlanMaxTargets
          : count.clamp(1, gachaPlanMaxTargets),
      where: (operator) => named != null
          ? named.contains(operator.id)
          : view.allows(
              entry.row.isCustom ? GachaSetup(type: setup.type) : setup,
              6,
              operator,
            ),
    );
    if (picked != null) {
      onRow((row) => row.withTargets(picked, _pool));
    }
  }

  List<Widget> _only() => [
        _title('gacha_planner.only.title'),
        GachaPlannerField(
          label: i18n.t('gacha_planner.only.free'),
          note: entry.freeDefault == 0
              ? null
              : i18n.t(
                  entry.row.isOpen
                      ? 'gacha_planner.only.free.note.open'
                      : 'gacha_planner.only.free.note',
                  {'count': entry.freeDefault},
                ),
          noteColor: RdColors.warningText,
          child: GachaPlannerStepper(
            id: 'free-${entry.id}',
            label: i18n.t('gacha_planner.only.free'),
            value: entry.freePulls,
            max: 999,
            width: 60,
            i18n: i18n,
            onChanged: (value) =>
                onRow((row) => row.copyWith(freePulls: value)),
          ),
        ),
        const SizedBox(height: 10),
        GachaPlannerField(
          label: i18n.t('gacha_planner.only.tickets'),
          note: entry.ticketDefault == 0
              ? null
              : i18n.t('gacha_planner.only.tickets.note', {
                  'count': entry.ticketDefault,
                }),
          child: GachaPlannerStepper(
            id: 'tickets-${entry.id}',
            label: i18n.t('gacha_planner.only.tickets'),
            value: entry.ticketPulls,
            max: 999,
            width: 60,
            i18n: i18n,
            onChanged: (value) =>
                onRow((row) => row.copyWith(ticketPulls: value)),
          ),
        ),
        if (entry.recorded.freePulls + entry.recorded.ticketPulls case final own
            when own > 0)
          _note('gacha_planner.only.recorded', {'count': own}),
        if (_pool.kind.isKernel)
          _note('gacha_planner.only.kernel', {'count': entry.kernelPulls}),
      ];

  List<Widget> _income() {
    final hasSignIn =
        entry.income.any((line) => line.kind == GachaIncomeKind.signIn);
    return [
      _title(
        first ? 'gacha_planner.row.income.first' : 'gacha_planner.row.income',
      ),
      if (entry.income.isEmpty)
        Text(i18n.t('gacha_planner.row.income.none'), style: gachaPlannerNote),
      Column(
        key: Key('gp-income-${entry.id}'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          for (final line in entry.income)
            _KeyValue(
              label: _lineLabel(line),
              value: '+${_lineValue(line)}',
              tags: [
                if (line.unreleasedSource case final source?)
                  UnreleasedBadge(label: unreleasedLabel(i18n, source)),
                if (line.estimatedTime case final time?)
                  Text(
                    i18n.t('gacha.estimate', {
                      'month': formatEventMonth(i18n, time),
                    }),
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: RdColors.estimate,
                    ),
                  ),
              ],
              muted: !line.counted,
            ),
        ],
      ),
      if (hasSignIn) ...[
        const SizedBox(height: 6),
        GachaPlannerSwitch(
          key: Key('gp-signin-${entry.id}'),
          label: i18n.t('gacha_planner.row.signIn'),
          value: entry.plan.signIn,
          onChanged: (on) => onRow((row) => row.copyWith(signIn: on)),
        ),
      ],
    ];
  }

  /// The user's estimates are pulls, whatever they come as.
  String _lineValue(GachaIncomeLine line) => switch (line.kind) {
        GachaIncomeKind.other ||
        GachaIncomeKind.allowance =>
          gachaPlannerPulls(i18n, line.gives.permits),
        _ => gachaPlannerWallet(i18n, line.gives),
      };

  String _lineLabel(GachaIncomeLine line) => switch (line.kind) {
        GachaIncomeKind.signIn =>
          i18n.t('gacha_planner.line.signIn', {'name': line.eventName}),
        GachaIncomeKind.allowance =>
          i18n.t('gacha_planner.line.allowance', {'name': line.eventName}),
        final kind => i18n.t('gacha_planner.line.${kind.name}', {
            'count': line.times,
          }),
      };

  List<Widget> _payment() {
    Iterable<Widget> lines(GachaSpending spending) => [
          for (final (label, count) in [
            ('only.free', spending.freePulls),
            ('only.tickets', spending.ticketPulls),
            ('currency.kernel', spending.kernelPermits),
            ('currency.permits', spending.permits),
            ('currency.orundum', spending.orundum),
            ('currency.prime', spending.prime),
          ])
            if (count > 0)
              _KeyValue(
                label: i18n.t('gacha_planner.$label'),
                value: formatWholeNumber(count),
              ),
        ];
    final recorded = lines(entry.recorded);
    return [
      if (recorded.isNotEmpty) ...[
        _title('gacha_planner.row.payment.recorded'),
        Column(
          key: Key('gp-paid-${entry.id}'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [...recorded],
        ),
        const SizedBox(height: 18),
      ],
      _title('gacha_planner.row.payment'),
      Column(
        key: Key('gp-payment-${entry.id}'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          ...lines(entry.spending),
          if (gachaPlannerWallet(i18n, entry.after) case final left
              when left.isNotEmpty)
            _KeyValue(label: i18n.t('gacha_planner.row.after'), value: left),
        ],
      ),
    ];
  }
}
