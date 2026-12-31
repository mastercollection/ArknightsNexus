import '../../../domain/packs/autochess.dart';

/// The entries of a season by id, as its lists and links name them.
extension AutochessSeasonLookup on AutochessSeason {
  AutochessBond? bondById(String id) => _byId(bonds, (bond) => bond.id, id);

  AutochessItem? itemById(String id) => _byId(items, (item) => item.id, id);

  AutochessBand? bandById(String id) => _byId(bands, (band) => band.id, id);

  AutochessPiece? pieceById(String id) =>
      _byId(pieces, (piece) => piece.id, id);

  AutochessBoss? bossById(String id) => _byId(bosses, (boss) => boss.id, id);

  /// The item that gives its wearer the bond of the equipment beside it:
  /// Damazti Isomorph.
  AutochessItem? get damazti =>
      items.where((item) => item.givesBond).firstOrNull;

  /// Those for an operator of the player's choice.
  List<AutochessPiece> get ownChoicePieces => [
        for (final piece in pieces)
          if (piece.kind == AutochessPieceKind.diy) piece,
      ];

  List<AutochessPiece> get operatorPieces => [
        for (final piece in pieces)
          if (piece.kind != AutochessPieceKind.diy) piece,
      ];

  /// The operators of [bond] by tier, the lowest first.
  Map<int, List<AutochessPiece>> piecesOf(AutochessBond bond) {
    final ids = bond.pieceIds.toSet();
    final byTier = <int, List<AutochessPiece>>{};
    for (final piece in pieces) {
      if (ids.contains(piece.id)) {
        (byTier[piece.tier] ??= []).add(piece);
      }
    }
    return {
      for (final tier in byTier.keys.toList()..sort()) tier: byTier[tier]!,
    };
  }

  /// The modes [bond] does not exist in.
  List<AutochessMode> modesWithout(AutochessBond bond) => [
        for (final mode in modes)
          if (mode.bondIds.isNotEmpty && !mode.bondIds.contains(bond.id)) mode,
      ];

  static T? _byId<T>(List<T> entries, String Function(T) idOf, String id) =>
      entries.where((entry) => idOf(entry) == id).firstOrNull;
}
