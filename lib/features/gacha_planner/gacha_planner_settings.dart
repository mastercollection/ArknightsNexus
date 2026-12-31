import 'package:flutter/material.dart';

import '../../domain/packs/gacha.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/gacha_planner_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/number_format.dart';
import 'gacha_planner_widgets.dart';

typedef GachaPlanEdit = void Function(GachaPlan Function(GachaPlan plan) edit);

/// What the player has, and as of when.
class GachaHoldingsCard extends StatelessWidget {
  const GachaHoldingsCard({
    required this.plan,
    required this.holdings,
    required this.account,
    required this.charges,
    required this.charged,
    required this.costs,
    required this.today,
    required this.i18n,
    required this.onEdit,
    super.key,
  });

  final GachaPlan plan;
  final GachaHoldings holdings;

  /// The account's numbers; null without one on this server.
  final GachaHoldings? account;

  /// The recorded pulls that still come out of [holdings], and what they
  /// take together.
  final List<GachaCharge> charges;
  final GachaWallet charged;
  final GachaIncome costs;
  final int today;
  final NexusI18n i18n;
  final GachaPlanEdit onEdit;

  /// What the account has a number for.
  static const _accountCurrencies = {
    GachaCurrency.orundum,
    GachaCurrency.prime,
  };

  @override
  Widget build(BuildContext context) {
    final account = this.account;
    final pulls = GachaWallet(
      orundum: holdings.orundum,
      permits: holdings.permits,
      prime: holdings.prime,
    ).pulls(costs, convertPrime: plan.convertPrime);
    Widget amount(GachaCurrency currency) {
      final label = i18n.t('gacha_planner.currency.${currency.name}');
      final entry = plan.entered[currency];
      final notes = [
        if (currency == GachaCurrency.kernel)
          i18n.t('gacha_planner.holdings.kernel'),
        if (entry != null)
          i18n.t('gacha_planner.holdings.entered', {
            'date': gachaPlannerDate(entry.day),
          }),
      ];
      return GachaPlannerField(
        key: Key('gp-holding-${currency.name}'),
        label: label,
        note: notes.isEmpty ? null : notes.join(' · '),
        child: GachaPlannerStepper(
          id: 'have-${currency.name}',
          label: label,
          value: holdings.amountOf(currency),
          step: currency == GachaCurrency.orundum ? costs.pullOrundum : 1,
          i18n: i18n,
          onChanged: (value) => onEdit(
            (plan) => plan.withEntered(
              currency,
              value,
              today,
              charges: charges,
            ),
          ),
        ),
      );
    }

    return RdCard.tile(
      key: const Key('gp-holdings'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            children: [
              Expanded(
                child: RdHeading(i18n.t('gacha_planner.holdings.title')),
              ),
              const SizedBox(width: 8),
              Text(
                gachaPlannerPulls(i18n, pulls),
                key: const Key('gp-have-pulls'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: RdColors.accentText,
                ),
              ),
            ],
          ),
          Text(
            i18n.t(
              account != null
                  ? 'gacha_planner.holdings.account'
                  : 'gacha_planner.holdings.day',
              {'date': gachaPlannerDate(holdings.day)},
            ),
            style: gachaPlannerNote,
          ),
          for (final currency in GachaCurrency.values) amount(currency),
          if (!charged.isEmpty)
            Text(
              i18n.t('gacha_planner.holdings.charged', {
                'amount': gachaPlannerWallet(i18n, charged),
              }),
              key: const Key('gp-charged'),
              style: gachaPlannerNote.copyWith(color: RdColors.warningText),
            ),
          GachaPlannerSwitch(
            key: const Key('gp-convert'),
            label: i18n.t('gacha_planner.convert'),
            note: i18n.t('gacha_planner.convert.note', {
              'prime': costs.primeOrundum,
              'pull': costs.pullOrundum,
            }),
            value: plan.convertPrime,
            onChanged: (on) =>
                onEdit((plan) => plan.copyWith(convertPrime: on)),
          ),
          if (account != null &&
              _accountCurrencies.any(plan.entered.containsKey))
            RdButton(
              key: const Key('gp-use-account'),
              label: i18n.t('gacha_planner.holdings.use', {
                'date': gachaPlannerDate(account.day),
              }),
              icon: Icons.sync,
              maxLines: 2,
              // The account has no permits: the user's stay.
              onPressed: () =>
                  onEdit((plan) => plan.withoutEntered(_accountCurrencies)),
            ),
        ],
      ),
    );
  }
}

/// What comes in: the tables' numbers with a switch each, and the user's
/// own estimates.
class GachaIncomeCard extends StatelessWidget {
  const GachaIncomeCard({
    required this.settings,
    required this.table,
    required this.open,
    required this.onToggle,
    required this.i18n,
    required this.onEdit,
    super.key,
  });

  final GachaIncomeSettings settings;

  /// Null for a pack written before it had them.
  final GachaIncome? table;
  final bool open;
  final VoidCallback onToggle;
  final NexusI18n i18n;
  final GachaPlanEdit onEdit;

  void _set(GachaIncomeSettings Function(GachaIncomeSettings) edit) =>
      onEdit((plan) => plan.copyWith(income: edit(plan.income)));

  @override
  Widget build(BuildContext context) {
    final own = settings.otherPulls;
    final month = [
      gachaPlannerWallet(
        i18n,
        gachaMonthlyIncome(settings.withOtherPulls(0), table),
      ),
      if (own > 0) gachaPlannerCount(i18n, 'gacha_planner.income.other', own),
    ].where((part) => part.isNotEmpty).join(' · ');
    return RdCard.tile(
      key: const Key('gp-income'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: open,
            child: InkWell(
              key: const Key('gp-income-toggle'),
              borderRadius: BorderRadius.circular(RdRadii.control),
              onTap: onToggle,
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        RdHeading(i18n.t('gacha_planner.income.title')),
                        const SizedBox(height: 2),
                        Text(
                          i18n.t('gacha_planner.income.month', {
                            'amount': month.isEmpty ? '0' : month,
                          }),
                          key: const Key('gp-income-month'),
                          style: gachaPlannerNote,
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    open ? Icons.expand_less : Icons.expand_more,
                    color: RdColors.text2,
                  ),
                ],
              ),
            ),
          ),
          if (open) ...[
            const SizedBox(height: 12),
            if (table == null) ...[
              RdNotice(
                text: i18n.t('gacha_planner.income.missing'),
                tone: RdNoticeTone.warn,
              ),
              const SizedBox(height: 10),
            ],
            for (final source in GachaIncomeSource.values) ...[
              _Source(
                source: source,
                settings: settings,
                table: table,
                i18n: i18n,
                onChange: _set,
              ),
              const SizedBox(height: 8),
            ],
            const Divider(height: 20, color: RdColors.hairline),
            RdHeading(i18n.t('gacha_planner.income.own'), fontSize: 13.5),
            const SizedBox(height: 4),
            Text(
              i18n.t('gacha_planner.income.own.note'),
              style: gachaPlannerNote,
            ),
            const SizedBox(height: 10),
            _pulls(
              'other',
              i18n.t('gacha_planner.income.other'),
              i18n.t('gacha_planner.income.other.note'),
              settings.otherPulls,
              (settings, value) => settings.withOtherPulls(value),
            ),
            for (final group in GachaEventGroup.values) ...[
              const SizedBox(height: 10),
              _pulls(
                'event-${group.name}',
                i18n.t('gacha_planner.event.${group.name}'),
                i18n.t('gacha_planner.event.${group.name}.note'),
                settings.allowanceOf(group),
                (settings, value) => settings.withAllowance(group, value),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _pulls(
    String id,
    String label,
    String note,
    int value,
    GachaIncomeSettings Function(GachaIncomeSettings settings, int value) apply,
  ) =>
      GachaPlannerField(
        label: label,
        note: note,
        child: GachaPlannerStepper(
          id: id,
          label: label,
          value: value,
          max: 999,
          width: 60,
          i18n: i18n,
          onChanged: (value) => _set((settings) => apply(settings, value)),
        ),
      );
}

class _Source extends StatelessWidget {
  const _Source({
    required this.source,
    required this.settings,
    required this.table,
    required this.i18n,
    required this.onChange,
  });

  final GachaIncomeSource source;
  final GachaIncomeSettings settings;
  final GachaIncome? table;
  final NexusI18n i18n;
  final void Function(GachaIncomeSettings Function(GachaIncomeSettings))
      onChange;

  @override
  Widget build(BuildContext context) {
    final label = i18n.t('gacha_planner.income.${source.name}');
    final amount = settings.amountOf(source, table);
    final original = source.tableAmount(table);
    return Row(
      children: [
        Expanded(
          child: GachaPlannerSwitch(
            key: Key('gp-on-${source.name}'),
            label: label,
            note: amount == original
                ? i18n.t('gacha_planner.income.${source.name}.unit')
                : i18n.t('gacha_planner.income.changed', {
                    'unit': i18n.t('gacha_planner.income.${source.name}.unit'),
                    'count': formatWholeNumber(original),
                  }),
            value: settings.isOn(source),
            onChanged: (on) =>
                onChange((settings) => settings.withSwitch(source, on: on)),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: gachaPlannerFieldWidth(context, 76, 5),
          child: RdNumberInput(
            key: Key('gp-amount-${source.name}'),
            value: amount,
            min: 0,
            max: 99999,
            semanticLabel: label,
            onChanged: (value) => onChange(
              (settings) => settings.withAmount(
                source,
                value == original ? null : value,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// What the whole plan takes.
class GachaSummaryCard extends StatelessWidget {
  const GachaSummaryCard({required this.ledger, required this.i18n, super.key});

  final GachaLedger ledger;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final total = ledger.total;
    final last = ledger.lastPlanned;
    return RdCard.tile(
      key: const Key('gp-summary'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          RdHeading(i18n.t('gacha_planner.summary.title')),
          if (last == null)
            Text(i18n.t('gacha_planner.summary.empty'), style: gachaPlannerNote)
          else ...[
            Wrap(
              spacing: 24,
              runSpacing: 10,
              children: [
                GachaPlannerFigure(
                  label: i18n.t('gacha_planner.summary.pulls', {
                    'banners': ledger.planned.length,
                  }),
                  value: formatWholeNumber(ledger.plannedPulls),
                ),
                for (final (label, count) in [
                  ('currency.orundum', total.orundum),
                  ('currency.permits', total.permits),
                  ('currency.kernel', total.kernelPermits),
                  ('currency.prime', total.prime),
                  ('summary.only', total.freePulls + total.ticketPulls),
                ])
                  if (count > 0)
                    GachaPlannerFigure(
                      label: i18n.t('gacha_planner.$label'),
                      value: formatWholeNumber(count),
                    ),
                GachaPlannerFigure(
                  label: i18n.t('gacha_planner.summary.left'),
                  value: gachaPlannerPulls(i18n, last.remaining),
                  color: RdColors.accentText,
                ),
              ],
            ),
            if (total.missing > 0)
              RdNotice(
                text: i18n.t('gacha_planner.summary.missing', {
                  'count': formatWholeNumber(total.missing),
                }),
                tone: RdNoticeTone.warn,
              ),
          ],
        ],
      ),
    );
  }
}
