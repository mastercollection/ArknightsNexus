import 'package:flutter/material.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'account_widgets.dart';
import 'roster.dart';

/// The classes in the game's order, as the operator data writes them.
const accountProfessions = [
  'Vanguard',
  'Guard',
  'Defender',
  'Sniper',
  'Caster',
  'Medic',
  'Supporter',
  'Specialist',
];

/// Heading, cell and relative width.
typedef _Column = (String, String? Function(RosterCounts), double);

/// Class chips; picking the picked one clears it. One line that scrolls on
/// phones.
class ProfessionChips extends StatelessWidget {
  const ProfessionChips({
    required this.i18n,
    required this.compact,
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final NexusI18n i18n;
  final bool compact;
  final String? selected;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final chips = [
      RdChip(
        key: const Key('account-class-all'),
        label: i18n.t('account.ownedFilter.all'),
        height: compact ? 40 : 34,
        selected: selected == null,
        onPressed: () => onChanged(null),
      ),
      for (final profession in accountProfessions)
        RdChip(
          key: ValueKey('account-class-$profession'),
          label: i18n.profession(profession),
          height: compact ? 40 : 34,
          selected: selected == profession,
          onPressed: () =>
              onChanged(selected == profession ? null : profession),
        ),
    ];
    return compact
        ? SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(spacing: 6, children: chips),
          )
        : Wrap(spacing: 6, runSpacing: 6, children: chips);
  }
}

/// Training of a roster: totals, and a table with a row per rarity, for all
/// classes or one.
class RosterOverviewCard extends StatelessWidget {
  const RosterOverviewCard({
    required this.roster,
    required this.i18n,
    required this.compact,
    required this.profession,
    required this.onProfession,
    super.key,
  });

  /// From this width on one table has every column.
  static const _wideTable = 760.0;

  final Roster roster;
  final NexusI18n i18n;
  final bool compact;

  /// Only operators of this class are counted; all when null.
  final String? profession;
  final ValueChanged<String?> onProfession;

  @override
  Widget build(BuildContext context) {
    final total = roster.counts(profession: profession);
    final rows = [
      for (var rarity = 6; rarity >= 1; rarity--)
        (rarity, roster.counts(rarity: rarity, profession: profession)),
    ];
    String share(int part, int whole) =>
        whole == 0 ? '' : ' · ${(part * 100 / whole).round()}%';

    final figures = <(String, int, String?)>[
      (
        i18n.t('account.stats.owned'),
        total.owned,
        '/ ${total.total}${share(total.owned, total.total)}',
      ),
      (i18n.t('account.stats.elite', {'value': 2}), total.elites[2], null),
      (i18n.t('account.stats.maxLevel'), total.maxLevel, null),
      (i18n.t('account.stats.fullPotential'), total.fullPotential, null),
      (i18n.t('account.stats.mastered'), total.masteredOperators, null),
      (i18n.t('account.stats.mastery3Skills'), total.masteries[2], null),
      (
        i18n.t('account.stats.modules'),
        total.unlockedModules,
        '/ ${total.modules}${share(total.unlockedModules, total.modules)}',
      ),
      (
        i18n.t('account.stats.lastStage'),
        total.lastStageModules,
        '/ ${total.modules}${share(total.lastStageModules, total.modules)}',
      ),
    ];

    return AccountCard(
      compact: compact,
      title: i18n.t('account.stats.overview'),
      children: [
        ProfessionChips(
          i18n: i18n,
          compact: compact,
          selected: profession,
          onChanged: onProfession,
        ),
        const SizedBox(height: 12),
        RdAutoGrid(
          minTileWidth: compact ? 140 : 200,
          maxColumns: 4,
          gap: compact ? 8 : 10,
          children: [
            for (final (label, value, detail) in figures)
              AccountFigure(label: label, value: '$value', detail: detail),
          ],
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = _columns();
            // Phones get the training and the skills and modules apart.
            final tables = constraints.maxWidth >= _wideTable
                ? [columns]
                : [columns.sublist(0, 6), columns.sublist(6)];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, table) in tables.indexed) ...[
                  if (index > 0) const SizedBox(height: 14),
                  _table(table, rows, total),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 10),
        Text(i18n.t('account.stats.note'), style: RdText.small),
        if (roster.unknown > 0) ...[
          const SizedBox(height: 4),
          Text(
            i18n.t('account.stats.unknown', {'count': roster.unknown}),
            key: const Key('account-roster-unknown'),
            style: RdText.small,
          ),
        ],
      ],
    );
  }

  /// The columns; a cell is null where the rarity cannot have the value.
  List<_Column> _columns() {
    String elite(int value) => i18n.t('account.stats.elite', {'value': value});
    String mastery(int value) =>
        i18n.t('account.stats.mastery', {'value': value});
    return [
      // `98/134` needs more room than a plain count.
      (i18n.t('account.stats.owned'), (c) => '${c.owned}/${c.total}', 1.6),
      (elite(0), (c) => '${c.elites[0]}', 1),
      (elite(1), (c) => c.lastElite < 1 ? null : '${c.elites[1]}', 1),
      (elite(2), (c) => c.lastElite < 2 ? null : '${c.elites[2]}', 1),
      (i18n.t('account.stats.maxLevel'), (c) => '${c.maxLevel}', 1),
      (i18n.t('account.stats.fullPotential'), (c) => '${c.fullPotential}', 1),
      for (var rank = 1; rank <= 3; rank++)
        (
          mastery(rank),
          (c) => c.canMaster ? '${c.masteries[rank - 1]}' : null,
          1.25,
        ),
      (
        i18n.t('account.stats.moduleColumn'),
        (c) => c.modules == 0 ? null : '${c.unlockedModules}/${c.modules}',
        1.5,
      ),
      (
        i18n.t('account.stats.moduleStage', {
          'value': RosterCounts.moduleLastStage,
        }),
        (c) => c.modules == 0 ? null : '${c.lastStageModules}',
        1.4,
      ),
    ];
  }

  Widget _table(
    List<_Column> columns,
    List<(int, RosterCounts)> rows,
    RosterCounts total,
  ) {
    const headerStyle = TextStyle(
      fontSize: 12,
      height: 1.25,
      color: RdColors.text3,
    );
    final fontSize = compact ? 12.5 : 14.0;

    Widget cell(Widget child, {bool first = false}) => Padding(
          padding: EdgeInsets.fromLTRB(first ? 0 : 3, 8, first ? 3 : 0, 8),
          child: Align(
            alignment: first ? Alignment.centerLeft : Alignment.centerRight,
            child: child,
          ),
        );
    TableRow row(Widget head, RosterCounts counts, {bool bold = false}) =>
        TableRow(
          children: [
            cell(head, first: true),
            for (final (_, value, _) in columns)
              cell(
                // A number that lost a digit would still read as a number.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value(counts) ?? '—',
                    maxLines: 1,
                    softWrap: false,
                    style: RdText.mono(
                      fontSize: fontSize,
                      fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                      color: value(counts) == null
                          ? RdColors.text3
                          : RdColors.text,
                    ),
                  ),
                ),
              ),
          ],
        );

    return Table(
      columnWidths: {
        0: FlexColumnWidth(compact ? 1.1 : 1),
        for (final (index, (_, _, flex)) in columns.indexed)
          index + 1: FlexColumnWidth(flex),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      border: const TableBorder(
        horizontalInside: BorderSide(color: RdColors.hairline),
      ),
      children: [
        TableRow(
          children: [
            cell(
              Text(i18n.t('account.stats.rarity'), style: headerStyle),
              first: true,
            ),
            for (final (header, _, _) in columns)
              cell(
                // Two lines on phones, broken between the words: Korean and
                // Chinese would break within one.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    compact ? header.replaceFirst(' ', '\n') : header,
                    textAlign: TextAlign.end,
                    style: headerStyle,
                  ),
                ),
              ),
          ],
        ),
        for (final (rarity, counts) in rows)
          // Low rarities have neither masteries nor modules.
          if (columns.any((column) => column.$2(counts) != null))
            row(
              Text(
                '$rarity★',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: RdColors.rarity,
                ),
              ),
              counts,
            ),
        row(
          Text(
            i18n.t('account.stats.all'),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: RdColors.text2,
            ),
          ),
          total,
          bold: true,
        ),
      ],
    );
  }
}
