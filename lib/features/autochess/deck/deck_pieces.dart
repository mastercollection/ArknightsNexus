import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/packs/autochess.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../services/autochess_deck_rules.dart';
import '../../../ui/nexus_overlays.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../autochess_shell.dart';
import '../autochess_tool.dart';
import '../battle/autochess_season_view.dart';
import 'deck_providers.dart';

/// The operator's name; an own-choice piece has none.
String autochessPieceName(NexusI18n i18n, AutochessPiece piece) =>
    piece.name.isEmpty ? i18n.t('autochess_deck.piece.diy') : piece.name;

/// Says why a change was refused.
void showAutochessDeckProblem(
  BuildContext context,
  NexusI18n i18n,
  AutochessDeckRules rules,
  AutochessDeckProblem problem, {
  int tier = 0,
}) =>
    showNexusMessage(
      context,
      i18n.t('autochess_deck.problem.${problem.name}', {
        'deck': rules.season.rules.maxDeck,
        'board': rules.season.rules.maxBoard,
        'equipment': rules.season.rules.maxEquipment ?? 0,
        'diy': rules.season.rules.diyLimits[tier] ?? 0,
        'tier': tier,
      }),
      type: NexusMessageType.error,
    );

/// The deck of [rules]' season, cut to what the season has: the one kept may
/// come from another region.
AutochessDeck watchAutochessDeck(WidgetRef ref, AutochessDeckRules rules) =>
    rules.fit(ref.watch(autochessDeckProvider(rules.season.info.id))).$1;

/// The picture of a piece, marked when it is golden. An own-choice piece and
/// one whose picture is missing show a letter in a box of the same size.
class AutochessPiecePortrait extends StatelessWidget {
  const AutochessPiecePortrait({
    required this.piece,
    required this.size,
    this.golden = false,
    super.key,
  });

  final AutochessPiece piece;
  final double size;
  final bool golden;

  @override
  Widget build(BuildContext context) => Container(
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(RdRadii.chip),
          border: golden ? Border.all(color: RdColors.gold, width: 2) : null,
        ),
        child: RdPortrait(
          charId: piece.tmplId ?? piece.charId ?? '',
          name: piece.name.isEmpty ? '?' : piece.name,
          size: size,
          radius: RdRadii.chip,
        ),
      );
}

String _tierLabel(NexusI18n i18n, int tier) =>
    i18n.t('autochess_deck.tier', {'tier': tier});

String _bondNames(AutochessDeckRules rules, Iterable<String> ids) => [
      for (final bond in rules.season.bonds)
        if (ids.contains(bond.id)) bond.name,
    ].join(' · ');

/// The board or the bench of the deck.
class AutochessDeckPlace extends StatelessWidget {
  const AutochessDeckPlace({
    required this.i18n,
    required this.rules,
    required this.deck,
    required this.board,
    super.key,
  });

  final NexusI18n i18n;
  final AutochessDeckRules rules;
  final AutochessDeck deck;
  final bool board;

  @override
  Widget build(BuildContext context) {
    final indexes = [
      for (final (index, piece) in deck.pieces.indexed)
        if (piece.onBoard == board) index,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          spacing: 8,
          children: [
            Text(
              i18n.t(board ? 'autochess_deck.board' : 'autochess_deck.bench'),
              style: RdText.sectionTitle,
            ),
            Text(
              board
                  ? '${indexes.length}/${rules.season.rules.maxBoard}'
                  : '${indexes.length}',
              style: RdText.mono(fontSize: 13, color: RdColors.muted),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (indexes.isEmpty)
          Text(
            i18n.t(
              board
                  ? 'autochess_deck.board.empty'
                  : 'autochess_deck.bench.empty',
            ),
            style: RdText.muted,
          )
        else
          RdAutoGrid(
            minTileWidth: 240,
            gap: 8,
            children: [
              for (final index in indexes)
                _PieceCard(
                  key: ValueKey('autochess-deck-piece-$index'),
                  i18n: i18n,
                  rules: rules,
                  entry: deck.pieces[index],
                  onTap: () => unawaited(
                    showRdSheet<void>(
                      context: context,
                      maxWidth: 520,
                      builder: (_) => _PieceSheet(rules: rules, index: index),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _PieceCard extends StatelessWidget {
  const _PieceCard({
    required this.i18n,
    required this.rules,
    required this.entry,
    required this.onTap,
    super.key,
  });

  final NexusI18n i18n;
  final AutochessDeckRules rules;
  final AutochessDeckPiece entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final piece = rules.pieces[entry.pieceId]!;
    final bonds = _bondNames(rules, rules.bondIdsOf(entry));
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(RdRadii.inner),
      side: const BorderSide(color: RdColors.hairline),
    );
    return Material(
      color: RdColors.surface2,
      shape: shape,
      child: Semantics(
        button: true,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: [
                AutochessPiecePortrait(
                  piece: piece,
                  size: 48,
                  golden: entry.golden,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 3,
                    children: [
                      Text(
                        autochessPieceName(i18n, piece),
                        style: RdText.body.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        [
                          _tierLabel(i18n, piece.tier),
                          if (entry.golden) i18n.t('autochess_deck.golden'),
                        ].join(' · '),
                        style: RdText.small.copyWith(
                          color: entry.golden ? RdColors.gold : null,
                        ),
                      ),
                      if (bonds.isNotEmpty) Text(bonds, style: RdText.small),
                      if (entry.itemIds.isNotEmpty)
                        Text(
                          [
                            for (final id in entry.itemIds)
                              rules.items[id]!.name,
                          ].join(', '),
                          style: RdText.small.copyWith(
                            color: RdColors.accentText,
                          ),
                        ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right,
                  size: 18,
                  color: RdColors.text3,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A piece of the deck: its form, its place and its equipment.
class _PieceSheet extends ConsumerWidget {
  const _PieceSheet({required this.rules, required this.index});

  final AutochessDeckRules rules;
  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final deck = watchAutochessDeck(ref, rules);
    if (index >= deck.pieces.length) {
      // Being closed after the piece was taken out.
      return const RdSheetFrame(child: SizedBox.shrink());
    }
    final entry = deck.pieces[index];
    final piece = rules.pieces[entry.pieceId]!;
    final seasonId = rules.season.info.id;
    final controller = ref.read(autochessDeckProvider(seasonId).notifier);
    final slots = rules.slotsOf(entry);
    final assumed = autochessEquipSlotsAssumed(piece, golden: entry.golden);
    final height = RdSheetFrame.isSheet(context) ? 48.0 : 40.0;
    final bonds = _bondNames(rules, rules.bondIdsOf(entry));
    final hasPage = piece.kind != AutochessPieceKind.diy &&
        ref
            .watch(autochessPagesProvider)
            .any((page) => page.id == 'operators' && page.available);
    const gap = SizedBox(height: 18);

    void apply((AutochessDeck, AutochessDeckProblem?) change) {
      final (next, problem) = change;
      if (problem != null) {
        showAutochessDeckProblem(context, i18n, rules, problem);
      } else {
        controller.set(next);
      }
    }

    Widget label(String key) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(i18n.t(key), style: RdText.small),
        );

    return RdSheetFrame(
      title: autochessPieceName(i18n, piece),
      closeLabel: i18n.t('kit.viewer.close'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              AutochessPiecePortrait(
                piece: piece,
                size: 64,
                golden: entry.golden,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text(_tierLabel(i18n, piece.tier), style: RdText.secondary),
                    Text(
                      bonds.isNotEmpty
                          ? bonds
                          : i18n.t(
                              piece.kind == AutochessPieceKind.diy
                                  ? 'autochess_deck.piece.diy.note'
                                  : 'autochess_deck.piece.noBond',
                            ),
                      style: RdText.muted,
                    ),
                  ],
                ),
              ),
            ],
          ),
          gap,
          label('autochess_deck.form'),
          RdSegmented<bool>(
            height: height,
            selected: entry.golden,
            segments: [
              RdSegment(
                false,
                i18n.t('autochess_deck.normal'),
                key: const ValueKey('autochess-form-normal'),
              ),
              RdSegment(
                true,
                i18n.t('autochess_deck.golden'),
                key: const ValueKey('autochess-form-golden'),
              ),
            ],
            onChanged: (golden) => controller.set(
              rules.setGoldenAt(deck, index, golden: golden),
            ),
          ),
          gap,
          label('autochess_deck.place'),
          RdSegmented<bool>(
            height: height,
            selected: entry.onBoard,
            segments: [
              RdSegment(
                true,
                i18n.t('autochess_deck.board'),
                key: const ValueKey('autochess-place-board'),
              ),
              RdSegment(
                false,
                i18n.t('autochess_deck.bench'),
                key: const ValueKey('autochess-place-bench'),
              ),
            ],
            onChanged: (board) =>
                apply(rules.moveAt(deck, index, onBoard: board)),
          ),
          gap,
          Row(
            children: [
              Expanded(
                child: Text(
                  i18n.t('autochess_deck.equipment'),
                  style: RdText.small,
                ),
              ),
              Text(
                '${entry.itemIds.length}/$slots',
                style: RdText.mono(fontSize: 13, color: RdColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final (slot, id) in entry.itemIds.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _WornItem(
                i18n: i18n,
                rules: rules,
                item: rules.items[id]!,
                onRemove: () =>
                    controller.set(rules.unequipAt(deck, index, slot)),
                removeKey: ValueKey('autochess-unequip-$slot'),
              ),
            ),
          RdButton(
            key: const ValueKey('autochess-equip'),
            label: i18n.t('autochess_deck.equipment.add'),
            icon: Icons.add,
            height: height,
            expand: true,
            onPressed: entry.itemIds.length >= slots
                ? null
                : () => unawaited(() async {
                      final item = await showRdSheet<AutochessItem>(
                        context: context,
                        maxWidth: 560,
                        builder: (_) => _ItemPicker(rules: rules),
                      );
                      if (item != null && context.mounted) {
                        apply(rules.equipAt(deck, index, item));
                      }
                    }()),
          ),
          if (assumed) ...[
            const SizedBox(height: 8),
            Text(
              i18n.t('autochess_deck.equipment.assumed', {'slots': slots}),
              style: RdText.small.copyWith(color: RdColors.estimate),
            ),
          ],
          gap,
          Row(
            spacing: 8,
            children: [
              if (hasPage)
                Expanded(
                  child: RdButton(
                    key: const ValueKey('autochess-piece-page'),
                    label: i18n.t('autochess_deck.piece.open'),
                    height: height,
                    expand: true,
                    onPressed: () {
                      final path = autochessPiecePath(seasonId, piece.id);
                      final router = GoRouter.of(context);
                      Navigator.of(context).pop();
                      unawaited(router.push(path));
                    },
                  ),
                ),
              Expanded(
                child: RdButton(
                  key: const ValueKey('autochess-piece-remove'),
                  label: i18n.t('autochess_deck.piece.remove'),
                  icon: Icons.delete_outline,
                  variant: RdButtonVariant.danger,
                  height: height,
                  expand: true,
                  onPressed: () {
                    Navigator.of(context).pop();
                    controller.set(rules.removeAt(deck, index));
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The bond an equipment stands for beside one that gives a bond.
String? _itemBond(
  NexusI18n i18n,
  AutochessDeckRules rules,
  AutochessItem item,
) {
  final bond = rules.season.bonds
      .where((bond) => bond.id == item.damaztiBondId)
      .firstOrNull;
  final giver =
      rules.items.values.where((item) => item.givesBond).firstOrNull?.name;
  return bond == null || giver == null
      ? null
      : i18n.t(
          'autochess_deck.equipment.bond',
          {'item': giver, 'bond': bond.name},
        );
}

class _WornItem extends StatelessWidget {
  const _WornItem({
    required this.i18n,
    required this.rules,
    required this.item,
    required this.onRemove,
    required this.removeKey,
  });

  final NexusI18n i18n;
  final AutochessDeckRules rules;
  final AutochessItem item;
  final VoidCallback onRemove;
  final Key removeKey;

  @override
  Widget build(BuildContext context) => RdInset(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Row(
          children: [
            Expanded(child: _ItemText(i18n: i18n, rules: rules, item: item)),
            RdIconButton(
              key: removeKey,
              icon: Icons.close,
              tooltip: i18n.t('autochess_deck.equipment.remove'),
              filled: false,
              onPressed: onRemove,
            ),
          ],
        ),
      );
}

class _ItemText extends StatelessWidget {
  const _ItemText({
    required this.i18n,
    required this.rules,
    required this.item,
  });

  final NexusI18n i18n;
  final AutochessDeckRules rules;
  final AutochessItem item;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 3,
        children: [
          Text.rich(
            TextSpan(
              text: item.name,
              style: RdText.body.copyWith(fontWeight: FontWeight.w600),
              children: [
                TextSpan(
                  text: '  ${_tierLabel(i18n, item.tier)}',
                  style: RdText.small,
                ),
              ],
            ),
          ),
          AutochessText(item.text),
          if (_itemBond(i18n, rules, item) case final text?)
            Text(
              text,
              style: RdText.small.copyWith(color: RdColors.accentText),
            ),
        ],
      );
}

/// The height of a list inside a sheet that scrolls by itself.
double _listHeight(BuildContext context) {
  final media = MediaQuery.of(context);
  final sheet = RdSheetFrame.isSheet(context);
  return math.max(
    220,
    (media.size.height - media.viewInsets.bottom) * (sheet ? 0.72 : 0.68),
  );
}

/// A row of a list to pick from.
class _PickRow extends StatelessWidget {
  const _PickRow({
    required this.child,
    required this.onTap,
    this.selected = false,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(RdRadii.inner),
      side: BorderSide(
        color: selected ? RdColors.accentLine : RdColors.hairline,
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? RdColors.accentSoft : RdColors.surface3,
        shape: shape,
        child: Semantics(
          button: true,
          selected: selected,
          child: InkWell(
            customBorder: shape,
            onTap: onTap,
            child: Padding(padding: const EdgeInsets.all(10), child: child),
          ),
        ),
      ),
    );
  }
}

class _ItemPicker extends ConsumerStatefulWidget {
  const _ItemPicker({required this.rules});

  final AutochessDeckRules rules;

  @override
  ConsumerState<_ItemPicker> createState() => _ItemPickerState();
}

class _ItemPickerState extends ConsumerState<_ItemPicker> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final rules = widget.rules;
    final needle = _search.text.trim().toLowerCase();
    final items = [
      for (final item in rules.items.values)
        if (item.name.toLowerCase().contains(needle)) item,
    ]..sort((a, b) => a.tier.compareTo(b.tier));
    return RdSheetFrame(
      title: i18n.t('autochess_deck.equipment.add'),
      closeLabel: i18n.t('kit.viewer.close'),
      sheetMaxHeightFactor: 0.92,
      scrollable: false,
      child: SizedBox(
        height: _listHeight(context),
        child: Column(
          children: [
            RdSearchField(
              controller: _search,
              hintText: i18n.t('autochess_deck.equipment.search'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Text(
                        i18n.t('autochess_deck.noMatch'),
                        style: RdText.muted,
                      ),
                    )
                  : ListView.builder(
                      itemCount: items.length,
                      itemBuilder: (context, index) => _PickRow(
                        key: ValueKey('autochess-item-${items[index].id}'),
                        onTap: () => Navigator.of(context).pop(items[index]),
                        child: _ItemText(
                          i18n: i18n,
                          rules: rules,
                          item: items[index],
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens the pieces of the season to add some.
Future<void> openAutochessPiecePicker(
  BuildContext context,
  AutochessDeckRules rules,
) =>
    showRdSheet<void>(
      context: context,
      maxWidth: 620,
      builder: (_) => _PiecePicker(rules: rules),
    );

class _PiecePicker extends ConsumerStatefulWidget {
  const _PiecePicker({required this.rules});

  final AutochessDeckRules rules;

  @override
  ConsumerState<_PiecePicker> createState() => _PiecePickerState();
}

class _PiecePickerState extends ConsumerState<_PiecePicker> {
  final _search = TextEditingController();
  Set<int> _tiers = const {};
  String _bondId = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final rules = widget.rules;
    final season = rules.season;
    final deck = watchAutochessDeck(ref, rules);
    final needle = _search.text.trim().toLowerCase();
    final pieces = [
      for (final piece in season.pieces)
        if ((_tiers.isEmpty || _tiers.contains(piece.tier)) &&
            (_bondId.isEmpty || piece.bondIds.contains(_bondId)) &&
            autochessPieceName(i18n, piece).toLowerCase().contains(needle))
          piece,
    ];
    final tiers = {for (final piece in season.pieces) piece.tier}.toList()
      ..sort();
    return RdSheetFrame(
      title: i18n.t('autochess_deck.piece.add'),
      closeLabel: i18n.t('kit.viewer.close'),
      sheetMaxHeightFactor: 0.92,
      scrollable: false,
      child: SizedBox(
        height: _listHeight(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            RdSearchField(
              controller: _search,
              hintText: i18n.t('autochess_deck.piece.search'),
              onChanged: (_) => setState(() {}),
            ),
            RdFacetChips<int>(
              compact: true,
              facet: RdFacet(
                label: '',
                selected: _tiers,
                options: [
                  for (final tier in tiers)
                    RdFacetOption(value: tier, label: _tierLabel(i18n, tier)),
                ],
                onChanged: (tiers) => setState(() => _tiers = tiers),
              ),
            ),
            Row(
              spacing: 10,
              children: [
                Expanded(
                  child: RdSelect<String>(
                    key: const ValueKey('autochess-pick-bond'),
                    label: i18n.t('autochess.page.bonds'),
                    value: _bondId,
                    height: 40,
                    options: [
                      RdSelectOption('', i18n.t('autochess_deck.bonds.any')),
                      for (final bond in season.bonds)
                        if (bond.pieceIds.isNotEmpty)
                          RdSelectOption(bond.id, bond.name),
                    ],
                    onChanged: (id) => setState(() => _bondId = id),
                  ),
                ),
                Text(
                  '${deck.pieces.length}/${season.rules.maxDeck}',
                  style: RdText.mono(fontSize: 14, color: RdColors.text2),
                ),
              ],
            ),
            Expanded(
              child: pieces.isEmpty
                  ? Center(
                      child: Text(
                        i18n.t('autochess_deck.noMatch'),
                        style: RdText.muted,
                      ),
                    )
                  : ListView.builder(
                      itemCount: pieces.length,
                      itemBuilder: (context, index) =>
                          _row(context, i18n, deck, pieces[index]),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(
    BuildContext context,
    NexusI18n i18n,
    AutochessDeck deck,
    AutochessPiece piece,
  ) {
    final rules = widget.rules;
    final count =
        deck.pieces.where((entry) => entry.pieceId == piece.id).length;
    final bonds = _bondNames(rules, piece.bondIds);
    return _PickRow(
      key: ValueKey('autochess-pick-${piece.id}'),
      selected: count > 0,
      onTap: () {
        final (next, problem) = rules.add(deck, piece);
        if (problem != null) {
          showAutochessDeckProblem(
            context,
            i18n,
            rules,
            problem,
            tier: piece.tier,
          );
        } else {
          ref
              .read(autochessDeckProvider(rules.season.info.id).notifier)
              .set(next);
        }
      },
      child: Row(
        spacing: 10,
        children: [
          AutochessPiecePortrait(piece: piece, size: 40),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  autochessPieceName(i18n, piece),
                  style: RdText.body.copyWith(fontWeight: FontWeight.w600),
                ),
                Text(
                  [
                    _tierLabel(i18n, piece.tier),
                    if (bonds.isNotEmpty) bonds,
                  ].join(' · '),
                  style: RdText.small,
                ),
              ],
            ),
          ),
          if (count > 0)
            Text(
              i18n.t('autochess_deck.piece.inDeck', {'count': count}),
              style: RdText.small.copyWith(color: RdColors.accentText),
            ),
          const Icon(Icons.add, size: 18, color: RdColors.text2),
        ],
      ),
    );
  }
}

/// The strategy of the deck, with the way to choose another.
class AutochessDeckBand extends ConsumerWidget {
  const AutochessDeckBand({
    required this.i18n,
    required this.rules,
    required this.deck,
    super.key,
  });

  final NexusI18n i18n;
  final AutochessDeckRules rules;
  final AutochessDeck deck;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final band = rules.bands[deck.bandId];
    final controller =
        ref.read(autochessDeckProvider(rules.season.info.id).notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(i18n.t('autochess_deck.strategy'), style: RdText.sectionTitle),
        const SizedBox(height: 10),
        if (band != null) ...[
          RdInset(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _BandText(i18n: i18n, rules: rules, band: band),
                ),
                RdIconButton(
                  key: const ValueKey('autochess-band-remove'),
                  icon: Icons.close,
                  tooltip: i18n.t('autochess_deck.strategy.remove'),
                  filled: false,
                  onPressed: () => controller.set(deck.withBand(null)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: RdButton(
            key: const ValueKey('autochess-band'),
            label: i18n.t(
              band == null
                  ? 'autochess_deck.strategy.choose'
                  : 'autochess_deck.strategy.change',
            ),
            height: 40,
            onPressed: () => unawaited(() async {
              final picked = await showRdSheet<AutochessBand>(
                context: context,
                maxWidth: 560,
                builder: (_) => _BandPicker(rules: rules, selected: band?.id),
              );
              if (picked != null) {
                controller.set(deck.withBand(picked.id));
              }
            }()),
          ),
        ),
      ],
    );
  }
}

class _BandText extends StatelessWidget {
  const _BandText({
    required this.i18n,
    required this.rules,
    required this.band,
  });

  final NexusI18n i18n;
  final AutochessDeckRules rules;
  final AutochessBand band;

  /// One season has 26 simulations.
  static const _maxModeNames = 4;

  @override
  Widget build(BuildContext context) {
    final modes = [
      for (final mode in rules.season.modes)
        if (band.modeIds.contains(mode.id)) autochessModeLabel(i18n, mode),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Text(
          band.name,
          style: RdText.body.copyWith(fontWeight: FontWeight.w600),
        ),
        Text(
          i18n.t('autochess_deck.strategy.hp', {'hp': band.totalHp}),
          style: RdText.small,
        ),
        AutochessText(band.text),
        // A single skill says what the text above says; more are its stages.
        if (band.skills.length > 1)
          for (final skill in band.skills)
            if (!band.text.contains(skill.text)) AutochessText(skill.text),
        // A strategy for all of them needs no list.
        if (modes.isNotEmpty && modes.length < rules.season.modes.length)
          Text(
            modes.length <= _maxModeNames
                ? i18n.t(
                    'autochess_deck.strategy.modes',
                    {'modes': modes.join(', ')},
                  )
                : i18n.t('autochess_deck.strategy.modeCount', {
                    'count': modes.length,
                    'all': rules.season.modes.length,
                  }),
            style: RdText.small,
          ),
      ],
    );
  }
}

class _BandPicker extends ConsumerWidget {
  const _BandPicker({required this.rules, required this.selected});

  final AutochessDeckRules rules;
  final String? selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final bands = rules.season.bands;
    return RdSheetFrame(
      title: i18n.t('autochess_deck.strategy.choose'),
      closeLabel: i18n.t('kit.viewer.close'),
      sheetMaxHeightFactor: 0.92,
      scrollable: false,
      child: SizedBox(
        height: _listHeight(context),
        child: ListView.builder(
          itemCount: bands.length,
          itemBuilder: (context, index) => _PickRow(
            key: ValueKey('autochess-band-${bands[index].id}'),
            selected: bands[index].id == selected,
            onTap: () => Navigator.of(context).pop(bands[index]),
            child: _BandText(i18n: i18n, rules: rules, band: bands[index]),
          ),
        ),
      ),
    );
  }
}
