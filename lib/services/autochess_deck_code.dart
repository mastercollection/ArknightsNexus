import 'dart:convert';

import 'autochess_deck_rules.dart';
import 'share_code.dart';
import 'sim/sim_drawing.dart' show simOneLine;

/// The query parameter of a deck link:
/// `/tools/autochess/<season>/deck?code=<code>`.
const autochessDeckParameter = 'code';

const _kind = 'd';
const _version = 1;

/// More than board and bench of any season hold; a code with more is not ours.
const _maxPieces = 30;
const _maxItems = 12;
final _idPattern = RegExp(r'^[A-Za-z0-9_]{1,64}$');

/// [deck] as a share code: its season, pieces with form, place and
/// equipment, and its strategy.
String encodeAutochessDeck(AutochessDeck deck) => encodeShareCode(
      kind: _kind,
      version: _version,
      payload: utf8.encode(
        jsonEncode([
          deck.seasonId,
          deck.bandId ?? '',
          [
            for (final piece in deck.pieces)
              [
                piece.pieceId,
                (piece.golden ? 1 : 0) | (piece.onBoard ? 2 : 0),
                ...piece.itemIds,
              ],
          ],
        ]),
      ),
    );

/// The deck in [text]. What it names is not checked against any season; see
/// [AutochessDeckRules.fit]. Throws [ShareCodeException].
AutochessDeck decodeAutochessDeck(String text) {
  final code = decodeShareCode(text, kind: _kind, maxVersion: _version);
  try {
    final json = jsonDecode(utf8.decode(code.payload));
    if (json is! List || json.length < 3) {
      throw const FormatException('deck');
    }
    final pieces = json[2];
    if (pieces is! List || pieces.length > _maxPieces) {
      throw const FormatException('pieces');
    }
    return AutochessDeck(
      seasonId: _id(json[0]),
      bandId: json[1] == '' ? null : _id(json[1]),
      pieces: [for (final piece in pieces) _piece(piece)],
    );
  } on FormatException {
    throw const ShareCodeException(ShareCodeError.malformed);
  }
}

AutochessDeckPiece _piece(Object? json) {
  if (json is! List || json.length < 2 || json.length > _maxItems + 2) {
    throw const FormatException('piece');
  }
  final flags = json[1];
  if (flags is! int || flags < 0 || flags > 3) {
    throw const FormatException('flags');
  }
  return AutochessDeckPiece(
    pieceId: _id(json[0]),
    golden: flags & 1 != 0,
    onBoard: flags & 2 != 0,
    itemIds: [for (final item in json.skip(2)) _id(item)],
  );
}

String _id(Object? value) {
  if (value is! String || !_idPattern.hasMatch(value)) {
    throw const FormatException('id');
  }
  return value;
}

/// The most decks kept, those of all seasons together. Our own limit.
const autochessMaxDecks = 30;

/// The longest name of a deck, in characters.
const autochessMaxDeckName = 40;

/// A deck kept under a name, which tells the decks of a season apart.
final class AutochessSavedDeck {
  const AutochessSavedDeck({
    required this.seasonId,
    required this.name,
    required this.savedAt,
    required this.code,
  });

  final String seasonId;
  final String name;

  /// Epoch seconds.
  final int savedAt;

  /// As a link carries it ([encodeAutochessDeck]).
  final String code;

  AutochessSavedDeck renamed(String name) => AutochessSavedDeck(
        seasonId: seasonId,
        name: name,
        savedAt: savedAt,
        code: code,
      );
}

/// [name] as a deck can have it; empty when nothing is left.
String autochessDeckName(String name) => simOneLine(name, autochessMaxDeckName);

/// The decks of a stored document, the last saved first. What is no deck is
/// left out; a code that cannot be read (one of a newer version of the app)
/// stays, so that nothing is lost before its owner deletes it.
List<AutochessSavedDeck> autochessDecksFromJson(Map<String, Object?>? json) {
  final decks = <(String, String), AutochessSavedDeck>{};
  if (json?['decks'] case final List<Object?> entries) {
    for (final entry in entries) {
      if (entry
          case {
            'season': final String season,
            'name': final String name,
            'code': final String code,
          } when season.isNotEmpty && code.isNotEmpty) {
        final line = autochessDeckName(name);
        if (line.isEmpty) {
          continue;
        }
        final time = entry['time'];
        decks.putIfAbsent(
          (season, line),
          () => AutochessSavedDeck(
            seasonId: season,
            name: line,
            savedAt: time is int ? time : 0,
            code: code,
          ),
        );
      }
    }
  }
  return decks.values.toList();
}

Map<String, Object?> autochessDecksToJson(List<AutochessSavedDeck> decks) => {
      'decks': [
        for (final deck in decks)
          {
            'season': deck.seasonId,
            'name': deck.name,
            'time': deck.savedAt,
            'code': deck.code,
          },
      ],
    };
