import 'dart:convert';

import 'package:arknight_nexus/services/autochess_deck_code.dart';
import 'package:arknight_nexus/services/autochess_deck_rules.dart';
import 'package:arknight_nexus/services/share_code.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/autochess_sample.dart';

const _deck = AutochessDeck(
  seasonId: 'act2autochess',
  bandId: 'sample_band_yan',
  pieces: [
    AutochessDeckPiece(
      pieceId: 'sample_yan_1_a',
      golden: true,
      itemIds: [sampleHammer, sampleDamazti],
    ),
    AutochessDeckPiece(pieceId: 'sample_mani_a', onBoard: false),
  ],
);

String _codeOf(Object? json) => encodeShareCode(
      kind: 'd',
      version: 1,
      payload: utf8.encode(jsonEncode(json)),
    );

Matcher _throws(ShareCodeError error) => throwsA(
      isA<ShareCodeException>().having((e) => e.error, 'error', error),
    );

void main() {
  test('a deck comes back from its code', () {
    final code = encodeAutochessDeck(_deck);
    expect(code, startsWith('d1.'));
    final deck = decodeAutochessDeck(code);
    expect(deck.seasonId, 'act2autochess');
    expect(deck.bandId, 'sample_band_yan');
    expect(deck.pieces.first.pieceId, 'sample_yan_1_a');
    expect(deck.pieces.first.golden, isTrue);
    expect(deck.pieces.first.onBoard, isTrue);
    expect(deck.pieces.first.itemIds, [sampleHammer, sampleDamazti]);
    expect(deck.pieces.last.golden, isFalse);
    expect(deck.pieces.last.onBoard, isFalse);
    expect(encodeAutochessDeck(deck), code);
    expect(
      decodeAutochessDeck(
        encodeAutochessDeck(const AutochessDeck(seasonId: 'act1autochess')),
      ).bandId,
      isNull,
    );
  });

  test('the code of a full deck is short', () {
    final code = encodeAutochessDeck(
      AutochessDeck(
        seasonId: 'act3autochess',
        bandId: 'band_sarkazb',
        pieces: [
          for (var i = 0; i < 10; i++)
            AutochessDeckPiece(
              pieceId: 'chess_char_${i % 6 + 1}_1${i}_a',
              golden: i.isEven,
              itemIds: ['chess_item_${i % 6 + 1}_0${i}_e_a'],
            ),
        ],
      ),
    );
    expect(code.length, lessThan(400));
  });

  test('what is no deck is malformed', () {
    for (final json in [
      null,
      const <Object>[],
      ['act2autochess', '', 3],
      ['act2 autochess', '', <Object>[]],
      ['act2autochess', 4, <Object>[]],
      [
        'act2autochess',
        '',
        [
          ['p', 4],
        ],
      ],
      [
        'act2autochess',
        '',
        [
          ['../p', 1],
        ],
      ],
      [
        'act2autochess',
        '',
        [
          ['p', 1, null],
        ],
      ],
      [
        'act2autochess',
        '',
        [
          for (var i = 0; i < 31; i++) ['p', 1],
        ],
      ],
    ]) {
      expect(
        () => decodeAutochessDeck(_codeOf(json)),
        _throws(ShareCodeError.malformed),
        reason: '$json',
      );
    }
    expect(
      () => decodeAutochessDeck(
        encodeShareCode(kind: 'p', version: 1, payload: const [1]),
      ),
      _throws(ShareCodeError.wrongKind),
    );
    expect(
      () => decodeAutochessDeck(
        encodeShareCode(kind: 'd', version: 2, payload: const [1]),
      ),
      _throws(ShareCodeError.newerVersion),
    );
  });

  test('saved decks come back, what is none is left out', () {
    final code = encodeAutochessDeck(_deck);
    final decks = [
      AutochessSavedDeck(
        seasonId: 'act2autochess',
        name: '염국',
        savedAt: 5,
        code: code,
      ),
      // The name is taken only within a season.
      AutochessSavedDeck(
        seasonId: 'act1autochess',
        name: '염국',
        savedAt: 4,
        code: 'd9.kept',
      ),
    ];
    final json = jsonDecode(jsonEncode(autochessDecksToJson(decks)))
        as Map<String, Object?>;
    (json['decks']! as List)
      ..add({'season': 'act2autochess', 'name': '염국', 'code': 'x'})
      ..add({'season': 'act2autochess', 'name': '  ', 'code': 'x'})
      ..add(3);
    final read = autochessDecksFromJson(json);
    expect(read.map((deck) => deck.seasonId), [
      'act2autochess',
      'act1autochess',
    ]);
    expect(read.first.code, code);
    expect(read.first.savedAt, 5);
    expect(autochessDecksFromJson(null), isEmpty);
    expect(autochessDecksFromJson({'decks': 'x'}), isEmpty);
    expect(autochessDeckName(' a\nb '), 'a b');
  });
}
