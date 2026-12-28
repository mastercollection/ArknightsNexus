import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../domain/packs/autochess.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../services/autochess_deck_rules.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../battle/autochess_season_view.dart';
import 'deck_pieces.dart';

/// The bonds of the deck: those that are on, those it has pieces for, and on
/// demand all others.
class AutochessDeckBonds extends StatefulWidget {
  const AutochessDeckBonds({
    required this.i18n,
    required this.rules,
    required this.deck,
    super.key,
  });

  final NexusI18n i18n;
  final AutochessDeckRules rules;
  final AutochessDeck deck;

  @override
  State<AutochessDeckBonds> createState() => _AutochessDeckBondsState();
}

class _AutochessDeckBondsState extends State<AutochessDeckBonds> {
  bool _all = false;
  final _open = <String>{};

  static int _rank(AutochessBondState state) => switch (state) {
        AutochessBondState(status: AutochessBondStatus.on) => 0,
        AutochessBondState(count: > 0) => 1,
        _ => 2,
      };

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final states = widget.rules.bondsOf(widget.deck);
    final ranked = [
      for (var rank = 0; rank < 3; rank++)
        for (final state in states)
          if (_rank(state) == rank) state,
    ];
    final shown = [
      for (final state in ranked)
        if (_all || _rank(state) < 2) state,
    ];
    final on =
        states.where((state) => state.status == AutochessBondStatus.on).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          spacing: 8,
          children: [
            Text(i18n.t('autochess.page.bonds'), style: RdText.sectionTitle),
            Expanded(
              child: Text(
                i18n.t('autochess_deck.bonds.active', {'count': on}),
                style: RdText.small,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              i18n.t('autochess_deck.bonds.empty'),
              style: RdText.muted,
            ),
          ),
        for (final state in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _BondRow(
              key: ValueKey('autochess-bond-${state.bond.id}'),
              i18n: i18n,
              rules: widget.rules,
              state: state,
              deckIds: {
                for (final piece in widget.deck.pieces) piece.pieceId,
              },
              open: _open.contains(state.bond.id),
              onToggle: () => setState(() {
                if (!_open.remove(state.bond.id)) {
                  _open.add(state.bond.id);
                }
              }),
            ),
          ),
        if (ranked.any((state) => _rank(state) == 2))
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: RdButton(
              key: const ValueKey('autochess-bonds-all'),
              label: i18n.t(
                _all ? 'autochess_deck.bonds.less' : 'autochess_deck.bonds.all',
              ),
              variant: RdButtonVariant.ghost,
              height: 40,
              onPressed: () => setState(() => _all = !_all),
            ),
          ),
      ],
    );
  }
}

class _BondRow extends StatefulWidget {
  const _BondRow({
    required this.i18n,
    required this.rules,
    required this.state,
    required this.deckIds,
    required this.open,
    required this.onToggle,
    super.key,
  });

  final NexusI18n i18n;
  final AutochessDeckRules rules;
  final AutochessBondState state;

  /// The pieces the deck has already, on the board or not.
  final Set<String> deckIds;
  final bool open;
  final VoidCallback onToggle;

  @override
  State<_BondRow> createState() => _BondRowState();
}

class _BondRowState extends State<_BondRow> {
  /// The stacks the numbers of the text are shown for.
  int _stacks = 0;

  /// What the count is of: `2/3`, for the bond that works alone `1`.
  String get _count {
    final state = widget.state;
    final target = state.nextStep ??
        (state.bond.rule == AutochessBondRule.other
            ? null
            : state.bond.counts.firstOrNull);
    return target == null || state.count >= target
        ? '${state.count}'
        : '${state.count}/$target';
  }

  /// What the deck lacks for the bond, or for its next step.
  String? _need(NexusI18n i18n) {
    final state = widget.state;
    final golden = state.bond.rule == AutochessBondRule.goldenAtLeast;
    if (state.status == AutochessBondStatus.unknown) {
      return i18n.t('autochess_deck.bond.unknownNote');
    }
    if (state.missing > 0) {
      return i18n.t(
        golden
            ? 'autochess_deck.bond.missingGolden'
            : 'autochess_deck.bond.missing',
        {'count': state.missing},
      );
    }
    if (state.surplus > 0) {
      return i18n.t(
        'autochess_deck.bond.surplus',
        {'count': state.surplus},
      );
    }
    if (state.nextStep case final step?) {
      return i18n.t(
        golden ? 'autochess_deck.bond.nextGolden' : 'autochess_deck.bond.next',
        {'count': state.toNextStep, 'step': step},
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final state = widget.state;
    final bond = state.bond;
    final on = state.status == AutochessBondStatus.on;
    final need = _need(i18n);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(RdRadii.inner),
      side: BorderSide(color: on ? RdColors.accentLine : RdColors.hairline),
    );
    return Material(
      color: on ? RdColors.accentSoft : RdColors.surface2,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: widget.open,
            child: InkWell(
              onTap: widget.onToggle,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                child: Row(
                  spacing: 10,
                  children: [
                    SizedBox(
                      // Room for `2/3` at any text size.
                      width: math.max(
                        38,
                        MediaQuery.textScalerOf(context).scale(30),
                      ),
                      child: Text(
                        _count,
                        style: RdText.mono(
                          fontSize: 15,
                          color: on ? RdColors.accentText : RdColors.text2,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          Text(
                            bond.name,
                            style: RdText.body.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (need != null) Text(need, style: RdText.small),
                        ],
                      ),
                    ),
                    RdPill(
                      label: i18n.t('autochess_deck.bond.${state.status.name}'),
                      color: on ? RdColors.successFill : RdColors.surface3,
                      textColor: on ? RdColors.success : RdColors.text2,
                    ),
                    Icon(
                      widget.open ? Icons.expand_less : Icons.expand_more,
                      size: 18,
                      color: RdColors.text3,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (widget.open)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: _details(i18n, bond),
            ),
        ],
      ),
    );
  }

  Widget _details(NexusI18n i18n, AutochessBond bond) {
    final state = widget.state;
    final phases = bond.phases;
    final grows = bond.values.any((value) => value.perStack != 0);
    final notes = [
      if (bond.scope == AutochessBondScope.boardAndDeck)
        i18n.t('autochess_deck.bond.scope.deck'),
      if (bond.scope == AutochessBondScope.boardAllPieces)
        i18n.t('autochess_deck.bond.scope.all'),
      if (state.harmony) i18n.t('autochess_deck.bond.harmony'),
      if (state.harmonyAhead) i18n.t('autochess_deck.bond.harmonyAhead'),
      if (phases?.kind == AutochessPhaseKind.people)
        i18n.t(
          'autochess_deck.bond.steps',
          {'steps': phases!.counts.join(' / ')},
        ),
      if (phases?.kind == AutochessPhaseKind.stacks)
        i18n.t(
          'autochess_deck.bond.stackSteps',
          {'steps': phases!.counts.join(' / ')},
        ),
      if (phases == null || phases.kind == AutochessPhaseKind.other)
        i18n.t('autochess_deck.bond.textSteps'),
    ];
    final counted = [
      for (final id in state.pieceIds)
        if (widget.rules.pieces[id] case final piece?)
          autochessPieceName(i18n, piece),
    ];
    final others = [
      for (final id in bond.pieceIds)
        if (widget.rules.pieces[id] case final piece?
            when !widget.deckIds.contains(id))
          autochessPieceName(i18n, piece),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        AutochessText(bond.textAt(_stacks)),
        if (grows)
          Row(
            spacing: 6,
            children: [
              Expanded(
                child: Text(
                  i18n.t('autochess_deck.bond.stacks', {'count': _stacks}),
                  style: RdText.small,
                ),
              ),
              for (final step in const [-10, -1, 1, 10])
                RdButton(
                  key: ValueKey('autochess-stacks-$step'),
                  label: step > 0 ? '+$step' : '−${-step}',
                  height: 40,
                  onPressed: _stacks + step < 0 && _stacks == 0
                      ? null
                      : () => setState(
                            () => _stacks =
                                math.min(999, math.max(0, _stacks + step)),
                          ),
                ),
            ],
          ),
        for (final note in notes) Text(note, style: RdText.small),
        if (counted.isNotEmpty)
          Text(
            i18n.t(
              'autochess_deck.bond.counted',
              {'names': counted.join(', ')},
            ),
            style: RdText.small.copyWith(color: RdColors.accentText),
          ),
        if (others.isNotEmpty)
          Text(
            i18n.t(
              'autochess_deck.bond.others',
              {'names': others.join(', ')},
            ),
            style: RdText.small,
          ),
      ],
    );
  }
}

/// The pieces of the deck by tier.
class AutochessDeckTiers extends StatelessWidget {
  const AutochessDeckTiers({
    required this.i18n,
    required this.rules,
    required this.deck,
    super.key,
  });

  final NexusI18n i18n;
  final AutochessDeckRules rules;
  final AutochessDeck deck;

  @override
  Widget build(BuildContext context) {
    final tiers = rules.tiersOf(deck);
    final all = {for (final piece in rules.season.pieces) piece.tier}.toList()
      ..sort();
    // The bars start and end at the same place in every row, also with large
    // text.
    final scaler = MediaQuery.textScalerOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(i18n.t('autochess_deck.tiers'), style: RdText.sectionTitle),
        for (final tier in all)
          Semantics(
            label: i18n.t('autochess_deck.tiers.row', {
              'tier': tier,
              'count': tiers[tier]?.all ?? 0,
              'board': tiers[tier]?.board ?? 0,
            }),
            excludeSemantics: true,
            child: Row(
              spacing: 10,
              children: [
                SizedBox(
                  width: math.max(62, scaler.scale(42)),
                  child: Text(
                    i18n.t('autochess_deck.tier', {'tier': tier}),
                    style: RdText.small,
                  ),
                ),
                Expanded(
                  child: _TierBar(
                    all: tiers[tier]?.all ?? 0,
                    board: tiers[tier]?.board ?? 0,
                    max: rules.maxBoard + rules.maxBench,
                  ),
                ),
                SizedBox(
                  width: math.max(24, scaler.scale(20)),
                  child: Text(
                    '${tiers[tier]?.all ?? 0}',
                    textAlign: TextAlign.end,
                    style: RdText.mono(fontSize: 13, color: RdColors.text2),
                  ),
                ),
              ],
            ),
          ),
        Text(i18n.t('autochess_deck.tiers.note'), style: RdText.small),
      ],
    );
  }
}

/// A mark per piece, those on the bench fainter.
class _TierBar extends StatelessWidget {
  const _TierBar({required this.all, required this.board, required this.max});

  final int all;
  final int board;
  final int max;

  @override
  Widget build(BuildContext context) => Row(
        spacing: 3,
        children: [
          for (var i = 0; i < max; i++)
            Expanded(
              child: Container(
                height: 8,
                decoration: BoxDecoration(
                  color: i < board
                      ? RdColors.accent
                      : i < all
                          ? RdColors.accentLine
                          : RdColors.white5,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
        ],
      );
}
