import 'dart:math' as math;

import '../domain/packs/autochess.dart';

/// How much equipment a piece wears in a season whose tables have no number
/// for it (act1 and act2). Our own assumption, from the text of Damazti
/// Isomorph: "the other Equipment".
const autochessAssumedEquipSlots = 2;

/// The bond that adds one to the core bonds (Harmony). Only its text says
/// so; no field does.
const autochessHarmonyBondId = 'maniShip';

/// How much equipment [piece] wears in its normal or golden form.
int autochessEquipSlots(AutochessPiece piece, {required bool golden}) =>
    (golden ? piece.golden : piece.normal).equipSlots ??
    autochessAssumedEquipSlots;

/// Whether the number of [autochessEquipSlots] is our own.
bool autochessEquipSlotsAssumed(AutochessPiece piece, {required bool golden}) =>
    (golden ? piece.golden : piece.normal).equipSlots == null;

/// One piece of a deck.
final class AutochessDeckPiece {
  const AutochessDeckPiece({
    required this.pieceId,
    this.golden = false,
    this.onBoard = true,
    this.itemIds = const [],
  });

  /// [AutochessPiece.id], for the golden form too.
  final String pieceId;
  final bool golden;

  /// On the board, else on the bench.
  final bool onBoard;

  /// The equipment it wears, by [AutochessItem.id].
  final List<String> itemIds;

  AutochessDeckPiece copyWith({
    bool? golden,
    bool? onBoard,
    List<String>? itemIds,
  }) =>
      AutochessDeckPiece(
        pieceId: pieceId,
        golden: golden ?? this.golden,
        onBoard: onBoard ?? this.onBoard,
        itemIds: itemIds ?? this.itemIds,
      );
}

/// The pieces, their equipment and the strategy of one run.
final class AutochessDeck {
  const AutochessDeck({
    required this.seasonId,
    this.pieces = const [],
    this.bandId,
  });

  final String seasonId;
  final List<AutochessDeckPiece> pieces;

  /// The strategy, by [AutochessBand.id].
  final String? bandId;

  bool get isEmpty => pieces.isEmpty && bandId == null;

  int get boardCount => pieces.where((piece) => piece.onBoard).length;

  int get benchCount => pieces.length - boardCount;

  AutochessDeck withBand(String? bandId) =>
      AutochessDeck(seasonId: seasonId, pieces: pieces, bandId: bandId);

  AutochessDeck withPieces(List<AutochessDeckPiece> pieces) => AutochessDeck(
        seasonId: seasonId,
        pieces: List.unmodifiable(pieces),
        bandId: bandId,
      );
}

/// Why a change of a deck is refused.
enum AutochessDeckProblem {
  /// Neither the board nor the bench has a place left.
  deckFull,
  boardFull,
  benchFull,

  /// The season allows no more own-choice pieces of the tier.
  diyFull,

  /// The piece wears all it can.
  slotsFull,
}

/// How a bond stands in a deck.
enum AutochessBondStatus {
  on,
  off,

  /// Only the bond's text says when it is on.
  unknown,
}

final class AutochessBondState {
  const AutochessBondState({
    required this.bond,
    required this.count,
    required this.status,
    this.harmony = false,
    this.harmonyAhead = false,
    this.missing = 0,
    this.surplus = 0,
    this.nextStep,
    this.pieceIds = const [],
  });

  final AutochessBond bond;

  /// The operators (golden pieces for a bond that counts those) the bond
  /// has, [harmony] included.
  final int count;
  final AutochessBondStatus status;

  /// Whether one of [count] comes from Harmony.
  final bool harmony;

  /// Whether Harmony will add one as soon as the bond has a piece on the
  /// board; [missing] allows for it.
  final bool harmonyAhead;

  /// How many more turn an off bond on.
  final int missing;

  /// How many fewer turn it on: a bond that is off again from a number on.
  final int surplus;

  /// The next step counted in operators, of a bond that is on. Null when
  /// all are reached, when the steps count stacks, and when only the text
  /// names them.
  final int? nextStep;

  /// The different pieces it counts, by [AutochessPiece.id].
  final List<String> pieceIds;

  int get toNextStep => nextStep == null ? 0 : nextStep! - count;
}

/// The rules of a season for the decks built from its pieces.
///
/// The limits are the season's. [AutochessRules.maxDeck] is the size of the
/// bench, which comes on top of the board: the tables call the bench "deck"
/// (`isActiveInDeck` marks the bonds whose text says that operators on the
/// bench count), and every field of the maps has that many places for it.
/// [AutochessRules.maxEquipment] is in the same way the room for equipment
/// nobody wears, which a deck does not hold.
///
/// Three readings of the texts are ours: two
/// copies of a piece are one operator in every count of a bond (the texts
/// say "different" only for the steps and for the bond that works alone),
/// Harmony adds one to every core bond with a piece on the board, and a
/// piece wears [autochessAssumedEquipSlots] where the tables have no number.
final class AutochessDeckRules {
  AutochessDeckRules(this.season)
      : pieces = {for (final piece in season.pieces) piece.id: piece},
        items = {
          for (final item in season.items)
            if (item.kind == AutochessItemKind.equipment) item.id: item,
        },
        bands = {for (final band in season.bands) band.id: band};

  final AutochessSeason season;
  final Map<String, AutochessPiece> pieces;

  /// The equipment; what is used up in a run is worn by nobody.
  final Map<String, AutochessItem> items;
  final Map<String, AutochessBand> bands;

  /// The places on the board.
  int get maxBoard => season.rules.maxBoard;

  /// The places on the bench.
  int get maxBench => season.rules.maxDeck;

  int slotsOf(AutochessDeckPiece piece) {
    final data = pieces[piece.pieceId];
    return data == null ? 0 : autochessEquipSlots(data, golden: piece.golden);
  }

  /// Why one more of [piece] does not fit into [deck]; null when it does.
  AutochessDeckProblem? problemOfAdding(
    AutochessDeck deck,
    AutochessPiece piece,
  ) {
    if (deck.boardCount >= maxBoard && deck.benchCount >= maxBench) {
      return AutochessDeckProblem.deckFull;
    }
    return _diyFull(deck, piece) ? AutochessDeckProblem.diyFull : null;
  }

  bool _diyFull(AutochessDeck deck, AutochessPiece piece) {
    final limit = season.rules.diyLimits[piece.tier];
    return piece.kind == AutochessPieceKind.diy &&
        limit != null &&
        diyCount(deck, piece.tier) >= limit;
  }

  /// The own-choice pieces of [tier] in [deck].
  int diyCount(AutochessDeck deck, int tier) => deck.pieces.where((entry) {
        final piece = pieces[entry.pieceId];
        return piece?.kind == AutochessPieceKind.diy && piece?.tier == tier;
      }).length;

  /// Adds [piece] to the board, or to the bench when the board is full.
  (AutochessDeck, AutochessDeckProblem?) add(
    AutochessDeck deck,
    AutochessPiece piece,
  ) {
    final problem = problemOfAdding(deck, piece);
    if (problem != null) {
      return (deck, problem);
    }
    return (
      deck.withPieces([
        ...deck.pieces,
        AutochessDeckPiece(
          pieceId: piece.id,
          onBoard: deck.boardCount < maxBoard,
        ),
      ]),
      null,
    );
  }

  AutochessDeck removeAt(AutochessDeck deck, int index) => deck.withPieces([
        for (final (i, piece) in deck.pieces.indexed)
          if (i != index) piece,
      ]);

  (AutochessDeck, AutochessDeckProblem?) moveAt(
    AutochessDeck deck,
    int index, {
    required bool onBoard,
  }) {
    if (onBoard == deck.pieces[index].onBoard) {
      return (deck, null);
    }
    if (onBoard && deck.boardCount >= maxBoard) {
      return (deck, AutochessDeckProblem.boardFull);
    }
    if (!onBoard && deck.benchCount >= maxBench) {
      return (deck, AutochessDeckProblem.benchFull);
    }
    return (
      _replace(deck, index, deck.pieces[index].copyWith(onBoard: onBoard)),
      null,
    );
  }

  /// Makes the piece golden or normal. Equipment the new form has no slot
  /// for is taken off.
  AutochessDeck setGoldenAt(
    AutochessDeck deck,
    int index, {
    required bool golden,
  }) {
    final piece = deck.pieces[index].copyWith(golden: golden);
    return _replace(
      deck,
      index,
      piece.copyWith(itemIds: piece.itemIds.take(slotsOf(piece)).toList()),
    );
  }

  /// Why the piece at [index] cannot wear one more; null when it can.
  AutochessDeckProblem? problemOfEquipping(AutochessDeck deck, int index) {
    final piece = deck.pieces[index];
    if (piece.itemIds.length >= slotsOf(piece)) {
      return AutochessDeckProblem.slotsFull;
    }
    return null;
  }

  (AutochessDeck, AutochessDeckProblem?) equipAt(
    AutochessDeck deck,
    int index,
    AutochessItem item,
  ) {
    final problem = problemOfEquipping(deck, index);
    if (problem != null) {
      return (deck, problem);
    }
    final piece = deck.pieces[index];
    return (
      _replace(
        deck,
        index,
        piece.copyWith(itemIds: [...piece.itemIds, item.id]),
      ),
      null,
    );
  }

  /// Takes off the [slot]th equipment of the piece at [index].
  AutochessDeck unequipAt(AutochessDeck deck, int index, int slot) {
    final piece = deck.pieces[index];
    return _replace(
      deck,
      index,
      piece.copyWith(
        itemIds: [
          for (final (i, id) in piece.itemIds.indexed)
            if (i != slot) id,
        ],
      ),
    );
  }

  static AutochessDeck _replace(
    AutochessDeck deck,
    int index,
    AutochessDeckPiece piece,
  ) =>
      deck.withPieces([
        for (final (i, old) in deck.pieces.indexed) i == index ? piece : old,
      ]);

  /// [deck] cut to what the season has and allows, for one that comes from
  /// a code: what it names may be gone from the tables, or never have been
  /// there. Also returns how many pieces, equipment and strategies were left
  /// out; a piece the board has no room for moves to the bench.
  (AutochessDeck, int) fit(AutochessDeck deck) {
    var dropped = 0;
    var fitted = AutochessDeck(seasonId: season.info.id);
    for (final entry in deck.pieces) {
      final piece = pieces[entry.pieceId];
      final onBoard = entry.onBoard && fitted.boardCount < maxBoard;
      if (piece == null ||
          _diyFull(fitted, piece) ||
          !onBoard && fitted.benchCount >= maxBench) {
        dropped += 1 + entry.itemIds.length;
        continue;
      }
      final index = fitted.pieces.length;
      fitted = fitted.withPieces([
        ...fitted.pieces,
        AutochessDeckPiece(
          pieceId: piece.id,
          golden: entry.golden,
          onBoard: onBoard,
        ),
      ]);
      for (final id in entry.itemIds) {
        final item = items[id];
        final (next, problem) = item == null
            ? (fitted, AutochessDeckProblem.slotsFull)
            : equipAt(fitted, index, item);
        fitted = next;
        dropped += problem == null ? 0 : 1;
      }
    }
    final band = bands[deck.bandId];
    if (deck.bandId != null && band == null) {
      dropped++;
    }
    return (fitted.withBand(band?.id), dropped);
  }

  /// The bonds [entry] belongs to: its own and, wearing equipment that gives
  /// a bond, those its other equipment stands for.
  Set<String> bondIdsOf(AutochessDeckPiece entry) {
    final worn = [
      for (final id in entry.itemIds)
        if (items[id] case final item?) item,
    ];
    return {
      ...?pieces[entry.pieceId]?.bondIds,
      if (worn.any((item) => item.givesBond))
        for (final item in worn)
          if (!item.givesBond)
            if (item.damaztiBondId case final bondId?) bondId,
    };
  }

  /// The pieces of [deck] by tier: all, and those on the board.
  Map<int, ({int all, int board})> tiersOf(AutochessDeck deck) {
    final tiers = <int, ({int all, int board})>{};
    for (final entry in deck.pieces) {
      final tier = pieces[entry.pieceId]?.tier;
      if (tier == null) {
        continue;
      }
      final old = tiers[tier] ?? (all: 0, board: 0);
      tiers[tier] = (
        all: old.all + 1,
        board: old.board + (entry.onBoard ? 1 : 0),
      );
    }
    return {
      for (final tier in tiers.keys.toList()..sort()) tier: tiers[tier]!,
    };
  }

  /// How every bond of the season stands in [deck], in the season's order.
  List<AutochessBondState> bondsOf(AutochessDeck deck) {
    final bondIds = [for (final entry in deck.pieces) bondIdsOf(entry)];
    final harmony =
        season.bonds.where((bond) => bond.id == autochessHarmonyBondId).any(
              (bond) =>
                  _state(bond, deck, bondIds).status == AutochessBondStatus.on,
            );
    return [
      for (final bond in season.bonds)
        _state(bond, deck, bondIds, harmony: harmony),
    ];
  }

  AutochessBondState _state(
    AutochessBond bond,
    AutochessDeck deck,
    List<Set<String>> bondIds, {
    bool harmony = false,
  }) {
    bool counts(int index) {
      final onBoard = deck.pieces[index].onBoard;
      return switch (bond.scope) {
        AutochessBondScope.board => onBoard && bondIds[index].contains(bond.id),
        AutochessBondScope.boardAndDeck => bondIds[index].contains(bond.id),
        AutochessBondScope.boardAllPieces => onBoard,
      };
    }

    final counted = [
      for (final (index, piece) in deck.pieces.indexed)
        if (counts(index)) piece,
    ];
    final golden = bond.rule == AutochessBondRule.goldenAtLeast;
    // Its text asks for golden operators, not for different ones.
    final own = golden
        ? counted.where((piece) => piece.golden).length
        : {for (final piece in counted) piece.pieceId}.length;
    final harmonic = harmony && bond.kind == AutochessBondKind.core;
    final raised = harmonic && counted.any((piece) => piece.onBoard);
    final count = own + (raised ? 1 : 0);

    final first = bond.counts.firstOrNull;
    final end = bond.counts.length > 1 ? bond.counts[1] : null;
    final status = switch (bond.rule) {
      AutochessBondRule.atLeast ||
      AutochessBondRule.goldenAtLeast when first != null =>
        count >= first ? AutochessBondStatus.on : AutochessBondStatus.off,
      AutochessBondRule.below when first != null && end != null =>
        count >= first && count < end
            ? AutochessBondStatus.on
            : AutochessBondStatus.off,
      _ => AutochessBondStatus.unknown,
    };
    final off = status == AutochessBondStatus.off;
    final ahead = harmonic && !raised && off;
    final phases = bond.phases;
    return AutochessBondState(
      bond: bond,
      count: count,
      status: status,
      harmony: raised,
      harmonyAhead: ahead,
      missing: !off
          ? 0
          : ahead
              // The first piece on the board brings one more with it.
              ? math.max(1, first! - count - 1)
              : math.max(0, first! - count),
      surplus: off && bond.rule == AutochessBondRule.below
          ? math.max(0, count - end! + 1)
          : 0,
      nextStep: status == AutochessBondStatus.on &&
              phases?.kind == AutochessPhaseKind.people
          ? phases!.counts.where((step) => step > count).firstOrNull
          : null,
      pieceIds: {
        for (final piece in counted)
          if (!golden || piece.golden) piece.pieceId,
      }.toList(),
    );
  }
}
