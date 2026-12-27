import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/packs/autochess.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../autochess_tool.dart';
import 'guide_filter.dart';
import 'guide_labels.dart';
import 'guide_lookup.dart';
import 'guide_widgets.dart';

/// The bond that adds one to the core bonds on the board.
const _harmonyBond = 'maniShip';

/// Stacks to read the text at.
const _stackChoices = [0, 20, 50, 100, 200];

Future<void> showAutochessBondSheet(
  BuildContext context, {
  required AutochessSeason season,
  required AutochessBond bond,
}) =>
    showGuideSheet(
      context,
      builder: (_) => _BondSheet(season: season, bond: bond),
    );

class _BondSheet extends ConsumerStatefulWidget {
  const _BondSheet({required this.season, required this.bond});

  final AutochessSeason season;
  final AutochessBond bond;

  @override
  ConsumerState<_BondSheet> createState() => _BondSheetState();
}

class _BondSheetState extends ConsumerState<_BondSheet> {
  int _stacks = 0;

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final season = widget.season;
    final bond = widget.bond;
    void open(String location) => Navigator.of(context).pop(location);
    final hasStacks = bond.values.any((value) => value.perStack != 0);
    final steps = autochessBondSteps(i18n, bond);
    final without = season.modesWithout(bond);
    final damazti = season.damazti;
    final items = [
      for (final item in season.items)
        if (item.damaztiBondId == bond.id) item,
    ];
    final bands = [
      for (final band in season.bands)
        if (band.relatedBondIds.contains(bond.id)) band,
    ];

    return GuideSheet(
      title: bond.name,
      season: season,
      i18n: i18n,
      pills: [
        RdPill(
          label: i18n.t('autochess.bond.kind.${bond.kind.name}'),
          textColor: bond.kind == AutochessBondKind.core
              ? RdColors.gold
              : RdColors.text2,
        ),
      ],
      children: [
        RdInset(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                autochessBondCondition(i18n, bond),
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  fontWeight: FontWeight.w600,
                  color: RdColors.text,
                ),
              ),
              const SizedBox(height: 4),
              GuideNote(
                steps.isEmpty
                    ? i18n.t('autochess.bond.stepsInText')
                    : i18n.t('autochess.bond.stepsLine', {'steps': steps}),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (hasStacks) ...[
          Text(i18n.t('autochess.bond.stacks'), style: RdText.small),
          const SizedBox(height: 6),
          RdSegmented<int>(
            semanticLabel: i18n.t('autochess.bond.stacks'),
            height: 36,
            selected: _stacks,
            onChanged: (stacks) => setState(() => _stacks = stacks),
            segments: [
              for (final stacks in _stackChoices)
                RdSegment(
                  stacks,
                  '$stacks',
                  key: ValueKey('autochess-stacks-$stacks'),
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        GuideText(bond.textAt(_stacks)),
        if (hasStacks)
          GuideBlock(
            title: i18n.t('autochess.bond.values'),
            children: [_ValueTable(bond: bond, i18n: i18n)],
          ),
        if (bond.id == _harmonyBond) ...[
          const SizedBox(height: 14),
          GuideReadingNote(
            text: i18n.t('autochess.bond.harmony'),
            i18n: i18n,
          ),
        ],
        if (bond.rule == AutochessBondRule.atLeast &&
            bond.pieceIds.length > 1) ...[
          const SizedBox(height: 14),
          GuideReadingNote(text: i18n.t('autochess.bond.copies'), i18n: i18n),
        ],
        if (without.isNotEmpty)
          GuideBlock(
            title: i18n.t('autochess.bond.modesWithout'),
            children: [
              GuideNote(autochessModeNames(i18n, season, without)),
            ],
          ),
        if (bond.pieceIds.isNotEmpty)
          GuideBlock(
            title: i18n.t(
              'autochess.bond.pieceCount',
              {'count': bond.pieceIds.length},
            ),
            children: [
              for (final MapEntry(key: tier, value: pieces)
                  in season.piecesOf(bond).entries)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GuideTierBadge(tier: tier, i18n: i18n),
                    const SizedBox(height: 6),
                    GuideLinkGrid(
                      minTileWidth: 160,
                      children: [
                        for (final piece in pieces)
                          GuidePieceLink(
                            piece: piece,
                            onTap: () => open(
                              autochessPiecePath(season.info.id, piece.id),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
            ],
          ),
        if (items.isNotEmpty && damazti != null)
          GuideBlock(
            title: i18n.t('autochess.bond.items', {'item': damazti.name}),
            children: [
              GuideNote(
                i18n.t('autochess.bond.itemsNote', {'item': damazti.name}),
              ),
              GuideLinkGrid(
                children: [
                  for (final item in items)
                    GuideLink(
                      label: item.name,
                      onTap: () =>
                          open(autochessItemPath(season.info.id, item.id)),
                    ),
                ],
              ),
            ],
          ),
        if (bands.isNotEmpty)
          GuideBlock(
            title: i18n.t('autochess.page.strategies'),
            children: [
              GuideLinkGrid(
                children: [
                  for (final band in bands)
                    GuideLink(
                      label: band.name,
                      onTap: () =>
                          open(autochessStrategyPath(season.info.id, band.id)),
                    ),
                ],
              ),
            ],
          ),
      ],
    );
  }
}

class _ValueTable extends StatelessWidget {
  const _ValueTable({required this.bond, required this.i18n});

  final AutochessBond bond;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    String write(AutochessTextValue value, double number) =>
        autochessValue(number, percent: value.percent);
    return GuideTable(
      header: [
        i18n.t('autochess.bond.value.number'),
        i18n.t('autochess.bond.value.base'),
        i18n.t('autochess.bond.value.perStack'),
        i18n.t('autochess.bond.value.max'),
      ],
      rows: [
        for (final (index, value) in bond.values.indexed)
          [
            Text('${index + 1}'),
            Text(write(value, value.base)),
            Text(
              value.perStack == 0
                  ? '–'
                  : '${value.perStack > 0 ? '+' : ''}'
                      '${write(value, value.perStack)}',
            ),
            Text(
              switch (value.max) {
                final max? => write(value, max),
                null => i18n.t('autochess.bond.value.noMax'),
              },
              textAlign: TextAlign.end,
            ),
          ],
      ],
    );
  }
}
