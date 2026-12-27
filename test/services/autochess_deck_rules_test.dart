import 'package:arknight_nexus/domain/packs/autochess.dart';
import 'package:arknight_nexus/services/autochess_deck_code.dart';
import 'package:arknight_nexus/services/autochess_deck_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/autochess_sample.dart';

final _rules = AutochessDeckRules(autochessSampleSeason);

AutochessDeckPiece _on(
  String name, {
  bool golden = false,
  List<String> items = const [],
}) =>
    AutochessDeckPiece(
      pieceId: 'sample_${name}_a',
      golden: golden,
      itemIds: items,
    );

AutochessDeckPiece _bench(String name) =>
    AutochessDeckPiece(pieceId: 'sample_${name}_a', onBoard: false);

AutochessDeck _deck(List<AutochessDeckPiece> pieces) =>
    AutochessDeck(seasonId: 'act2autochess', pieces: pieces);

AutochessBondState _bond(
  String id,
  List<AutochessDeckPiece> pieces, {
  AutochessDeckRules? rules,
}) =>
    (rules ?? _rules)
        .bondsOf(_deck(pieces))
        .singleWhere((state) => state.bond.id == id);

void main() {
  group('bonds', () {
    test('a core bond is on from its first count and has a next step', () {
      final off = _bond(sampleCoreBond, [_on('yan_1'), _on('yan_2')]);
      expect(off.status, AutochessBondStatus.off);
      expect((off.count, off.missing, off.nextStep), (2, 1, null));

      final on = _bond(
        sampleCoreBond,
        [_on('yan_1'), _on('yan_2'), _on('yan_3'), _on('yan_4')],
      );
      expect(on.status, AutochessBondStatus.on);
      expect((on.count, on.missing, on.nextStep, on.toNextStep), (4, 0, 6, 2));

      final all = _bond(
        sampleCoreBond,
        [for (var i = 1; i <= 6; i++) _on('yan_$i')],
      );
      expect((all.count, all.nextStep), (6, null));
    });

    test('the bench does not count for a bond of the board', () {
      final state = _bond(
        sampleCoreBond,
        [_on('yan_1'), _on('yan_2'), _bench('yan_3')],
      );
      expect((state.count, state.status), (2, AutochessBondStatus.off));
    });

    test('a golden piece counts once, and so do two copies', () {
      final state = _bond(sampleCoreBond, [
        _on('yan_1', golden: true),
        _on('yan_2'),
        _on('yan_2'),
        _on('yan_2', golden: true),
      ]);
      expect(state.count, 2);
      expect(state.pieceIds, ['sample_yan_1_a', 'sample_yan_2_a']);
      expect(state.status, AutochessBondStatus.off);
    });

    test('a bond whose steps only the text has names no next step', () {
      final state = _bond(sampleTextStepsBond, [
        _on('vic_1'),
        _on('vic_2'),
        _on('yan_1', items: const [sampleHammer, sampleDamazti]),
      ]);
      expect(state.status, AutochessBondStatus.on);
      expect(state.nextStep, isNull);
      expect(state.bond.phases, isNull);
    });

    test('the bond that works alone is off, on, off with 0, 1, 2 pieces', () {
      final none = _bond(sampleSoloBond, const []);
      expect((none.status, none.missing), (AutochessBondStatus.off, 1));
      final one = _bond(sampleSoloBond, [_on('solo')]);
      expect(one.status, AutochessBondStatus.on);
      final two = _bond(sampleSoloBond, [_on('solo'), _on('yan_6')]);
      expect(two.status, AutochessBondStatus.off);
      expect((two.missing, two.surplus), (0, 1));
      // Two copies are one operator.
      final copies = _bond(sampleSoloBond, [_on('solo'), _on('solo')]);
      expect(copies.status, AutochessBondStatus.on);
    });

    test('the bond of golden pieces counts those of the whole board', () {
      final one = _bond(
        sampleGoldenBond,
        [_on('yan_1', golden: true), _on('yan_2'), _on('solo')],
      );
      expect((one.count, one.missing), (1, 1));
      expect(one.status, AutochessBondStatus.off);

      final two = _bond(
        sampleGoldenBond,
        [_on('yan_1', golden: true), _on('solo', golden: true)],
      );
      expect(two.status, AutochessBondStatus.on);
      expect(two.nextStep, 5);

      final bench = _bond(sampleGoldenBond, [
        _on('yan_1', golden: true),
        const AutochessDeckPiece(
          pieceId: 'sample_solo_a',
          golden: true,
          onBoard: false,
        ),
      ]);
      expect(bench.count, 1);
    });

    test('the bench counts for a bond of board and deck, in act1 too', () {
      final season = autochessSampleSeason.toJson()
        ..['info'] = const AutochessSeasonInfo(
          id: 'act1autochess',
          name: 'act1',
          startTime: 0,
        ).toJson();
      final act1 = AutochessDeckRules(AutochessSeason.fromJson(season));
      for (final rules in [_rules, act1]) {
        final state = _bond(
          sampleDeckBond,
          [_on('visi'), _bench('yan_5')],
          rules: rules,
        );
        expect((state.count, state.status), (2, AutochessBondStatus.on));
        // Its steps count stacks, which a deck does not have.
        expect(state.nextStep, isNull);
      }
    });

    test('Harmony raises the core bonds with a piece on the board', () {
      final pieces = [_on('yan_1'), _on('yan_2'), _on('mani')];
      final core = _bond(sampleCoreBond, pieces);
      expect((core.count, core.harmony), (3, true));
      expect(core.status, AutochessBondStatus.on);
      // None on the board, so nothing to raise.
      final other = _bond(sampleTextStepsBond, pieces);
      expect((other.count, other.harmony), (0, false));
      final bench = _bond(sampleTextStepsBond, [_bench('vic_1'), _on('mani')]);
      expect((bench.count, bench.harmony), (0, false));
      // Not itself, nor the regular ones.
      expect(_bond(sampleHarmonyBond, pieces).count, 1);
      expect(_bond(sampleDeckBond, [_on('visi'), _on('mani')]).count, 1);
      // On the bench it does nothing.
      expect(_bond(sampleCoreBond, [_on('yan_1'), _bench('mani')]).count, 1);
    });

    test('what a core bond lacks allows for what Harmony will add', () {
      AutochessBondState core(int yan, {bool harmony = true}) =>
          _bond(sampleCoreBond, [
            if (harmony) _on('mani'),
            for (var i = 1; i <= yan; i++) _on('yan_$i'),
          ]);
      // Two operators are enough for the three it takes.
      final none = core(0);
      expect((none.count, none.missing, none.harmonyAhead), (0, 2, true));
      final one = core(1);
      expect((one.count, one.missing, one.harmonyAhead), (2, 1, false));
      final two = core(2);
      expect((two.count, two.missing), (3, 0));
      expect(two.status, AutochessBondStatus.on);

      expect(core(0, harmony: false).missing, 3);
      expect(core(0, harmony: false).harmonyAhead, isFalse);
      // A piece on the bench brings nothing yet.
      final bench = _bond(sampleCoreBond, [_on('mani'), _bench('yan_1')]);
      expect((bench.count, bench.missing), (0, 2));
      // Harmony does not touch the regular bonds.
      final regular = _bond(sampleDeckBond, [_on('mani')]);
      expect((regular.missing, regular.harmonyAhead), (2, false));
    });

    test('Harmony counts for the next step', () {
      final state = _bond(sampleCoreBond, [
        for (var i = 1; i <= 5; i++) _on('yan_$i'),
        _on('mani'),
      ]);
      expect((state.count, state.nextStep), (6, null));
    });

    test('a rule only the text says is neither on nor off', () {
      const season = AutochessSeason(
        info: autochessSampleInfo,
        rules: AutochessRules(
          maxDeck: 10,
          maxBoard: 8,
          storeSize: 6,
          refreshPrice: 1,
        ),
        bonds: [
          AutochessBond(
            id: 'other',
            name: 'other',
            kind: AutochessBondKind.regular,
            counts: [2],
            rule: AutochessBondRule.other,
            text: 'text',
          ),
          AutochessBond(
            id: 'empty',
            name: 'empty',
            kind: AutochessBondKind.regular,
            counts: [],
            text: 'text',
          ),
        ],
      );
      for (final state in AutochessDeckRules(season).bondsOf(_deck([]))) {
        expect(state.status, AutochessBondStatus.unknown);
        expect((state.missing, state.surplus, state.nextStep), (0, 0, null));
      }
    });
  });

  group('equipment that gives a bond', () {
    test('a hammer alone gives nothing, with Damazti it gives Victoria', () {
      expect(
        _rules.bondIdsOf(_on('solo', items: const [sampleHammer])),
        {sampleSoloBond},
      );
      expect(
        _rules.bondIdsOf(_on('solo', items: const [sampleDamazti])),
        {sampleSoloBond},
      );
      final both = _on('solo', items: const [sampleDamazti, sampleHammer]);
      expect(_rules.bondIdsOf(both), {sampleSoloBond, sampleTextStepsBond});
      expect(_bond(sampleTextStepsBond, [both]).count, 1);
    });

    test('on two pieces they give nothing', () {
      expect(
        _bond(sampleTextStepsBond, [
          _on('solo', items: const [sampleDamazti]),
          _on('yan_1', items: const [sampleHammer]),
        ]).count,
        0,
      );
    });
  });

  group('limits', () {
    AutochessPiece piece(String name) => _rules.pieces['sample_${name}_a']!;

    test('eight pieces on the board and ten more on the bench', () {
      var deck = _deck(const []);
      for (var i = 0; i < 18; i++) {
        final (next, problem) = _rules.add(deck, piece('yan_1'));
        expect(problem, isNull);
        deck = next;
      }
      expect((deck.boardCount, deck.benchCount), (8, 10));
      expect(
        _rules.add(deck, piece('yan_1')).$2,
        AutochessDeckProblem.deckFull,
      );
      // Neither has room for one of the other.
      expect(
        _rules.moveAt(deck, 9, onBoard: true).$2,
        AutochessDeckProblem.boardFull,
      );
      expect(
        _rules.moveAt(deck, 0, onBoard: false).$2,
        AutochessDeckProblem.benchFull,
      );
      // Where it is already it can stay.
      expect(_rules.moveAt(deck, 0, onBoard: true).$2, isNull);
      expect(_rules.moveAt(deck, 9, onBoard: false).$2, isNull);

      final room = _rules.removeAt(deck, 17);
      final (benched, problem) = _rules.moveAt(room, 0, onBoard: false);
      expect(problem, isNull);
      expect((benched.boardCount, benched.benchCount), (7, 10));
      // The next one goes to the board, with the bench full.
      final (added, _) = _rules.add(benched, piece('yan_1'));
      expect((added.boardCount, added.benchCount), (8, 10));
    });

    test('a full deck passes through a code unchanged', () {
      final deck = _deck([
        for (var i = 0; i < 8; i++) _on('yan_1'),
        for (var i = 0; i < 10; i++) _bench('yan_2'),
      ]);
      final (fitted, dropped) =
          _rules.fit(decodeAutochessDeck(encodeAutochessDeck(deck)));
      expect(dropped, 0);
      expect((fitted.boardCount, fitted.benchCount), (8, 10));
    });

    test('own-choice pieces up to the limit of their tier', () {
      final (deck, problem) = _rules.add(_deck(const []), piece('diy'));
      expect(problem, isNull);
      expect(_rules.add(deck, piece('diy')).$2, AutochessDeckProblem.diyFull);
    });

    test('equipment per piece: the number of its form, else our two', () {
      final item = _rules.items[samplePlainItem]!;
      int worn(String name, {required bool golden}) {
        var deck = _deck([_on(name, golden: golden)]);
        while (_rules.problemOfEquipping(deck, 0) == null) {
          deck = _rules.equipAt(deck, 0, item).$1;
        }
        expect(
          _rules.equipAt(deck, 0, item).$2,
          AutochessDeckProblem.slotsFull,
        );
        return deck.pieces.single.itemIds.length;
      }

      expect(worn('yan_1', golden: false), 2);
      expect(worn('yan_1', golden: true), 4);
      expect(worn('yan_2', golden: false), autochessAssumedEquipSlots);
      expect(autochessEquipSlotsAssumed(piece('yan_1'), golden: true), isFalse);
      expect(autochessEquipSlotsAssumed(piece('yan_2'), golden: true), isTrue);
    });

    test("the season's number for loose equipment limits nobody's own", () {
      expect(autochessSampleSeason.rules.maxEquipment, 5);
      final item = _rules.items[samplePlainItem]!;
      var deck = _deck([for (var i = 0; i < 8; i++) _on('yan_1')]);
      for (var index = 0; index < 8; index++) {
        for (var slot = 0; slot < 2; slot++) {
          final (next, problem) = _rules.equipAt(deck, index, item);
          expect(problem, isNull);
          deck = next;
        }
      }
      final (fitted, dropped) = _rules.fit(deck);
      expect(dropped, 0);
      expect(
        [for (final piece in fitted.pieces) piece.itemIds.length],
        everyElement(2),
      );
      expect(
        _rules.unequipAt(deck, 0, 0).pieces.first.itemIds,
        [samplePlainItem],
      );
    });

    test('a piece made normal takes off what it has no slot for', () {
      final deck = _deck([
        _on(
          'yan_1',
          golden: true,
          items: const [sampleHammer, sampleDamazti, samplePlainItem],
        ),
      ]);
      expect(
        _rules.setGoldenAt(deck, 0, golden: false).pieces.single.itemIds,
        [sampleHammer, sampleDamazti],
      );
    });

    test('what is used up in a run is no equipment', () {
      expect(_rules.items.keys, isNot(contains(sampleMagic)));
    });
  });

  test('the pieces by tier', () {
    expect(
      _rules.tiersOf(_deck([_on('yan_6'), _on('yan_1'), _bench('yan_2')])),
      {1: (all: 2, board: 1), 6: (all: 1, board: 1)},
    );
  });

  test('a foreign deck is cut to what the season has and allows', () {
    final (deck, dropped) = _rules.fit(
      AutochessDeck(
        seasonId: 'act2autochess',
        bandId: 'gone',
        pieces: [
          _on('gone', items: const [sampleHammer]),
          _on('diy'),
          _on('diy'),
          _on('yan_1', items: const ['gone', sampleHammer, sampleMagic]),
          for (var i = 0; i < 7; i++) _on('yan_2'),
        ],
      ),
    );
    expect(deck.pieces, hasLength(9));
    expect(deck.boardCount, 8);
    expect(deck.pieces[1].itemIds, [sampleHammer]);
    expect(deck.bandId, isNull);
    // The unknown piece with its hammer, the second own-choice piece, two
    // items and the strategy.
    expect(dropped, 6);
  });

  test('a foreign deck with too many pieces loses the last ones', () {
    final (deck, dropped) = _rules.fit(
      _deck([
        for (var i = 0; i < 11; i++) _bench('yan_1'),
        for (var i = 0; i < 9; i++) _on('yan_2'),
      ]),
    );
    expect((deck.boardCount, deck.benchCount), (8, 10));
    expect(dropped, 2);
  });
}
