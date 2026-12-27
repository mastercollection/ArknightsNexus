import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/autochess.dart';
import 'package:arknight_nexus/features/autochess/autochess_page.dart';
import 'package:arknight_nexus/features/autochess/autochess_shell.dart';
import 'package:arknight_nexus/features/autochess/autochess_tool.dart';
import 'package:arknight_nexus/features/autochess/deck/deck_pages.dart';
import 'package:arknight_nexus/features/autochess/deck/deck_pieces.dart';
import 'package:arknight_nexus/features/autochess/deck/deck_providers.dart';
import 'package:arknight_nexus/features/autochess/deck/deck_saved_sheet.dart';
import 'package:arknight_nexus/features/events/events_providers.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/i18n/extra/autochess_deck.dart';
import 'package:arknight_nexus/services/autochess_deck_code.dart';
import 'package:arknight_nexus/services/autochess_deck_rules.dart';
import 'package:arknight_nexus/services/normalizers/packs/autochess_pack.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/autochess_sample.dart';
import '../../../support/fake_pack_service.dart';
import '../../../support/tool_test_support.dart';
import '../../home/home_test_support.dart';

const _tool = NexusTool(
  id: 'autochess',
  slug: 'autochess',
  group: NexusToolGroup.modes,
  icon: Icons.grid_view_outlined,
  routes: autochessRoutes,
  available: true,
);

const _phone = Size(390, 844);
const _pc = Size(1440, 900);
const _season = 'act2autochess';

String _text(String key, [Map<String, Object> values = const {}]) {
  var text = autochessDeckExtraMessages['kr']!['autochess_deck.$key']!;
  for (final MapEntry(:key, :value) in values.entries) {
    text = text.replaceAll('{$key}', '$value');
  }
  return text;
}

AutochessDeckPiece _piece(
  String id, {
  bool golden = false,
  bool onBoard = true,
  List<String> items = const [],
}) =>
    AutochessDeckPiece(
      pieceId: id,
      golden: golden,
      onBoard: onBoard,
      itemIds: items,
    );

AutochessDeck _deck(
  List<AutochessDeckPiece> pieces, {
  String season = _season,
  String? band,
}) =>
    AutochessDeck(seasonId: season, bandId: band, pieces: pieces);

/// Pages of the other owner, there or not.
AutochessPage _operators({required bool available}) => AutochessPage(
      id: 'operators',
      titleKey: 'autochess.page.operators',
      available: available,
      builder: (seasonId, state) => const Text('operators'),
    );

void main() {
  late FakePackService packs;
  late HomeMemoryUserDataRepository repository;
  setUp(() {
    packs = FakePackService();
    putAutochessSample(packs);
    repository = HomeMemoryUserDataRepository();
  });

  Future<void> open(
    WidgetTester tester, {
    AutochessDeck? deck,
    String? code,
    String season = _season,
    Size size = _pc,
    bool unreleased = true,
    bool operatorsPage = false,
  }) =>
      pumpTool(
        tester,
        tool: _tool,
        location: autochessDeckPath(
          season,
          code: code ?? (deck == null ? null : encodeAutochessDeck(deck)),
        ),
        size: size,
        overrides: [
          packServiceProvider.overrideWithValue(packs),
          userDataServiceProvider
              .overrideWithValue(UserDataService(repository)),
          eventsClockProvider.overrideWithValue(() => DateTime.utc(2026, 9)),
          autochessClockProvider
              .overrideWithValue(() => DateTime.utc(2026, 9, 2)),
          includeUnreleasedProvider.overrideWithValue(unreleased),
          autochessPagesProvider.overrideWithValue([
            _operators(available: operatorsPage),
            ...autochessDeckPages,
          ]),
        ],
      );

  Finder key(String value) => find.byKey(ValueKey(value));

  Finder inside(String of, String text) => find.descendant(
        of: key(of),
        matching: find.textContaining(text, findRichText: true),
      );

  Future<void> tap(WidgetTester tester, String value) async {
    if (key(value).evaluate().isEmpty) {
      final list = tester.state<ScrollableState>(find.byType(Scrollable).last);
      list.position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        key(value),
        150,
        scrollable: find.byType(Scrollable).last,
      );
    }
    await tester.ensureVisible(key(value));
    await tester.pumpAndSettle();
    await tester.tap(key(value));
    await tester.pumpAndSettle();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.tap(find.byTooltip('닫기').last);
    await tester.pumpAndSettle();
  }

  /// Lets a message go away: its timer must not outlive the test.
  Future<void> letMessagePass(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  }

  AutochessDeck current(WidgetTester tester, [String season = _season]) =>
      ProviderScope.containerOf(tester.element(find.byType(Navigator).first))
          .read(autochessDeckProvider(season));

  for (final size in const [_phone, _pc]) {
    testWidgets('building a deck from nothing at ${size.width}',
        (tester) async {
      await open(tester, size: size);
      expect(find.text(_text('board.empty')), findsOneWidget);
      expect(find.text(_text('bonds.empty')), findsOneWidget);

      await tap(tester, 'autochess-add');
      await tap(tester, 'autochess-pick-sample_yan_1_a');
      expect(
        inside(
          'autochess-pick-sample_yan_1_a',
          _text('piece.inDeck', {'count': 1}),
        ),
        findsOneWidget,
      );
      await tap(tester, 'autochess-pick-sample_yan_2_a');
      expect(
        tester.widget<Text>(key('autochess-pick-places')).data,
        '전장 2/8 · 정비 구역 0/10',
      );
      await close(tester);

      expect(inside('autochess-deck-piece-0', '쿠오라'), findsOneWidget);
      expect(inside('autochess-deck-piece-1', '커터'), findsOneWidget);
      // Two of the three it takes.
      expect(inside('autochess-bond-$sampleCoreBond', '2/3'), findsOneWidget);
      expect(
        inside(
          'autochess-bond-$sampleCoreBond',
          _text('bond.missing', {'count': 1}),
        ),
        findsOneWidget,
      );
      expect(find.text(_text('bonds.active', {'count': 0})), findsOneWidget);

      await tap(tester, 'autochess-add');
      await tap(tester, 'autochess-pick-sample_yan_3_a');
      await close(tester);
      expect(
        inside('autochess-bond-$sampleCoreBond', _text('bond.on')),
        findsOneWidget,
      );
      expect(
        inside(
          'autochess-bond-$sampleCoreBond',
          _text('bond.next', {'step': 6, 'count': 3}),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('the parts of a full deck fit at ${size.width}',
        (tester) async {
      await open(
        tester,
        size: size,
        deck: _deck(
          [
            _piece(
              'sample_yan_1_a',
              golden: true,
              items: [sampleDamazti, sampleHammer],
            ),
            _piece('sample_yan_2_a', golden: true),
            _piece('sample_yan_3_a'),
            _piece('sample_yan_4_a'),
            _piece('sample_vic_1_a'),
            _piece('sample_mani_a'),
            _piece('sample_diy_a'),
            _piece('sample_solo_a'),
            _piece('sample_visi_a', onBoard: false),
            _piece('sample_yan_5_a', onBoard: false),
          ],
          band: 'sample_band_yan',
        ),
      );
      expect(find.text('8/8'), findsOneWidget);
      expect(find.text('2/10'), findsOneWidget);
      expect(find.text('전장 8/8 · 정비 구역 2/10'), findsOneWidget);
      expect(find.text('염국의 벗'), findsOneWidget);
      // Harmony adds one to the four on the board.
      expect(inside('autochess-bond-$sampleCoreBond', '5/6'), findsOneWidget);
      // The bench counts for this one.
      expect(
        inside('autochess-bond-$sampleDeckBond', _text('bond.on')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('full places and own-choice limits say so', (tester) async {
    await open(
      tester,
      deck: _deck([
        for (var i = 0; i < 8; i++) _piece('sample_yan_1_a'),
        for (var i = 0; i < 8; i++) _piece('sample_yan_1_a', onBoard: false),
      ]),
    );
    await tap(tester, 'autochess-add');
    await tap(tester, 'autochess-pick-sample_diy_a');
    // The board is full: the next goes to the bench.
    expect(current(tester).pieces.last.onBoard, isFalse);
    await tap(tester, 'autochess-pick-sample_diy_a');
    expect(
      find.text(_text('problem.diyFull', {'tier': 5, 'diy': 1})),
      findsOneWidget,
    );
    await letMessagePass(tester);
    await tap(tester, 'autochess-pick-sample_yan_2_a');
    await tap(tester, 'autochess-pick-sample_yan_2_a');
    expect(
      find.text(_text('problem.deckFull', {'board': 8, 'bench': 10})),
      findsOneWidget,
    );
    expect(current(tester).pieces, hasLength(18));
    await letMessagePass(tester);
    await close(tester);

    await tap(tester, 'autochess-deck-piece-8');
    await tap(tester, 'autochess-place-board');
    expect(
      find.text(_text('problem.boardFull', {'board': 8})),
      findsOneWidget,
    );
    expect(current(tester).pieces[8].onBoard, isFalse);
    await letMessagePass(tester);
    await close(tester);

    await tap(tester, 'autochess-deck-piece-0');
    await tap(tester, 'autochess-place-bench');
    expect(
      find.text(_text('problem.benchFull', {'bench': 10})),
      findsOneWidget,
    );
    expect(current(tester).pieces.first.onBoard, isTrue);
    await letMessagePass(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Harmony brings the first operator of a core bond one more',
      (tester) async {
    await open(tester, deck: _deck([_piece('sample_mani_a')]));
    await tap(tester, 'autochess-bonds-all');
    const bond = 'autochess-bond-$sampleCoreBond';
    expect(inside(bond, '0/3'), findsOneWidget);
    expect(inside(bond, _text('bond.missing', {'count': 2})), findsOneWidget);
    await tester.ensureVisible(inside(bond, '염국').first);
    await tester.pumpAndSettle();
    await tester.tap(inside(bond, '염국').first);
    await tester.pumpAndSettle();
    expect(inside(bond, _text('bond.harmonyAhead')), findsOneWidget);
    expect(inside(bond, _text('bond.harmony')), findsNothing);
  });

  testWidgets('the picker filters by name, tier and bond', (tester) async {
    await open(tester);
    await tap(tester, 'autochess-add');
    await tester.enterText(find.byType(TextField), '무스');
    await tester.pumpAndSettle();
    expect(key('autochess-pick-sample_vic_2_a'), findsOneWidget);
    expect(key('autochess-pick-sample_yan_1_a'), findsNothing);

    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    await tester.tap(find.text(_text('tier', {'tier': 6})).last);
    await tester.pumpAndSettle();
    expect(key('autochess-pick-sample_yan_6_a'), findsOneWidget);
    expect(key('autochess-pick-sample_yan_1_a'), findsNothing);

    await tester.enterText(find.byType(TextField), '무스');
    await tester.pumpAndSettle();
    expect(find.text(_text('noMatch')), findsOneWidget);
  });

  testWidgets('form, place, equipment and removal of a piece', (tester) async {
    await open(tester, deck: _deck([_piece('sample_yan_2_a')]));
    await tap(tester, 'autochess-deck-piece-0');
    await tap(tester, 'autochess-form-golden');
    expect(current(tester).pieces.single.golden, isTrue);
    await tap(tester, 'autochess-place-bench');
    expect(current(tester).pieces.single.onBoard, isFalse);

    // The data has no number of slots for it: ours, and marked as such.
    expect(
      find.text(
        _text(
          'equipment.assumed',
          {'slots': autochessAssumedEquipSlots},
        ),
      ),
      findsOneWidget,
    );
    await tap(tester, 'autochess-equip');
    // Magic is not worn.
    expect(key('autochess-item-$sampleMagic'), findsNothing);
    // Nor is what is destroyed at once.
    expect(key('autochess-item-$sampleUsedUp'), findsNothing);
    await tap(tester, 'autochess-item-$sampleHammer');
    await tap(tester, 'autochess-equip');
    await tap(tester, 'autochess-item-$sampleDamazti');
    expect(
      current(tester).pieces.single.itemIds,
      [sampleHammer, sampleDamazti],
    );
    expect(find.text('2/2'), findsOneWidget);
    // Both slots are taken.
    await tap(tester, 'autochess-equip');
    expect(key('autochess-item-$sampleHammer'), findsNothing);

    await tap(tester, 'autochess-unequip-0');
    expect(current(tester).pieces.single.itemIds, [sampleDamazti]);
    await tap(tester, 'autochess-piece-remove');
    expect(current(tester).pieces, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a number of slots from the data is not called an assumption',
      (tester) async {
    await open(tester, deck: _deck([_piece('sample_yan_1_a', golden: true)]));
    await tap(tester, 'autochess-deck-piece-0');
    expect(find.text('0/4'), findsOneWidget);
    expect(find.textContaining('가정'), findsNothing);
  });

  testWidgets('only the slots of a piece limit its equipment', (tester) async {
    await open(
      tester,
      deck: _deck([
        _piece(
          'sample_yan_1_a',
          golden: true,
          items: [
            for (var i = 0; i < 4; i++) samplePlainItem,
          ],
        ),
        _piece('sample_yan_2_a', items: [samplePlainItem]),
      ]),
    );
    await tap(tester, 'autochess-deck-piece-1');
    await tap(tester, 'autochess-equip');
    await tap(tester, 'autochess-item-$samplePlainItem');
    // The season's 5 are those nobody wears.
    expect(
      [for (final piece in current(tester).pieces) piece.itemIds.length],
      [4, 2],
    );
  });

  testWidgets('the page of a piece is linked only when it is there',
      (tester) async {
    final deck = _deck([_piece('sample_yan_2_a')]);
    await open(tester, deck: deck);
    await tap(tester, 'autochess-deck-piece-0');
    expect(key('autochess-piece-page'), findsNothing);
    await tester.pumpWidget(const SizedBox());

    await open(tester, deck: deck, operatorsPage: true);
    await tap(tester, 'autochess-deck-piece-0');
    await tap(tester, 'autochess-piece-page');
    expect(
      toolTopLocation(tester),
      Uri.parse(autochessPiecePath(_season, 'sample_yan_2_a')).path,
    );
  });

  testWidgets('a bond shows its text at the chosen stacks', (tester) async {
    await open(
      tester,
      deck: _deck([
        for (final id in ['sample_yan_1_a', 'sample_yan_2_a', 'sample_yan_3_a'])
          _piece(id),
      ]),
    );
    const bond = 'autochess-bond-$sampleCoreBond';
    await tester.tap(inside(bond, '염국').first);
    await tester.pumpAndSettle();
    expect(inside(bond, '+23%'), findsOneWidget);
    expect(inside(bond, '+10.0%'), findsOneWidget);
    expect(inside(bond, '3 / 6'), findsOneWidget);
    // Those it counts, and those the deck lacks.
    expect(
      inside(bond, _text('bond.counted', {'names': '쿠오라, 커터, 로프'})),
      findsOneWidget,
    );
    expect(
      inside(bond, _text('bond.others', {'names': '스와이어, 첸, 시'})),
      findsOneWidget,
    );

    await tap(tester, 'autochess-stacks-10');
    expect(inside(bond, '+32%'), findsOneWidget);
    expect(inside(bond, '+22.5%'), findsOneWidget);
    expect(
      inside(bond, _text('bond.stacks', {'count': 10})),
      findsOneWidget,
    );
  });

  testWidgets('all bonds of the season on demand', (tester) async {
    await open(tester);
    expect(key('autochess-bond-$sampleSoloBond'), findsNothing);
    await tap(tester, 'autochess-bonds-all');
    expect(key('autochess-bond-$sampleSoloBond'), findsOneWidget);
    // Golden pieces of any bond.
    expect(
      inside(
        'autochess-bond-$sampleGoldenBond',
        _text('bond.missingGolden', {'count': 2}),
      ),
      findsOneWidget,
    );
  });

  testWidgets('one strategy, chosen, changed and taken away', (tester) async {
    await open(tester);
    await tap(tester, 'autochess-band');
    await tap(tester, 'autochess-band-sample_band_amiya');
    expect(find.text('일치단결'), findsOneWidget);
    expect(find.text(_text('strategy.hp', {'hp': 25})), findsOneWidget);

    await tap(tester, 'autochess-band');
    await tap(tester, 'autochess-band-sample_band_yan');
    expect(find.text('일치단결'), findsNothing);
    // Not in every simulation.
    expect(
      find.text(
        _text('strategy.modes', {'modes': 'AC-M-2 · 연합 방어 · 연합 · +13'}),
      ),
      findsOneWidget,
    );

    await tap(tester, 'autochess-band-remove');
    expect(current(tester).bandId, isNull);
  });

  testWidgets('the parts of the deck by tier', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(
      tester,
      deck: _deck([
        _piece('sample_yan_1_a'),
        _piece('sample_yan_2_a', onBoard: false),
        _piece('sample_yan_3_a'),
      ]),
    );
    expect(
      find.bySemanticsLabel(
        _text('tiers.row', {'tier': 1, 'count': 2, 'board': 1}),
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(
        _text('tiers.row', {'tier': 2, 'count': 1, 'board': 1}),
      ),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('emptying the deck asks first', (tester) async {
    await open(tester, deck: _deck([_piece('sample_yan_1_a')]));
    await tap(tester, 'autochess-clear');
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(current(tester).pieces, hasLength(1));

    await tap(tester, 'autochess-clear');
    await tester.tap(find.text(_text('clear')).last);
    await tester.pumpAndSettle();
    expect(current(tester).pieces, isEmpty);
    // Nothing to empty.
    expect(key('autochess-clear'), findsNothing);
  });

  testWidgets('a piece without a picture keeps its place', (tester) async {
    await open(
      tester,
      deck: _deck([_piece('sample_yan_1_a'), _piece('sample_diy_a')]),
    );
    // The test's image service has no picture at all.
    final portraits = find.byType(AutochessPiecePortrait);
    expect(portraits, findsNWidgets(2));
    for (final (index, letter) in const ['쿠', '?'].indexed) {
      expect(tester.getSize(portraits.at(index)), const Size(48, 48));
      expect(
        find.descendant(of: portraits.at(index), matching: find.text(letter)),
        findsOneWidget,
      );
    }
  });

  testWidgets('an operator with forms shows the picture of the form',
      (tester) async {
    await open(tester, deck: _deck([_piece('sample_mani_a')]));
    expect(
      tester.widget<RdPortrait>(find.byType(RdPortrait)).charId,
      'char_1037_amiya3',
    );
  });

  for (final size in const [_phone, _pc]) {
    testWidgets('the help says what is ours at ${size.width}', (tester) async {
      await open(tester, size: size);
      await tap(tester, 'autochess-deck-help');
      expect(
        find.text(_text('help.slots', {'slots': 2})),
        findsOneWidget,
      );
      expect(
        find.text(_text('help.saved', {'decks': 30})),
        findsOneWidget,
      );
      for (final topic in [
        'build',
        'count',
        'harmony',
        'damazti',
        'effects',
      ]) {
        expect(find.text(_text('help.$topic')), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('a deck is saved, renamed, opened and deleted at ${size.width}',
        (tester) async {
      await open(tester, size: size, deck: _deck([_piece('sample_yan_1_a')]));
      await tap(tester, 'autochess-decks');
      expect(find.text(_text('saved.empty')), findsOneWidget);
      await tester.enterText(key('autochess-deck-name'), '  첫 덱 ');
      await tester.pumpAndSettle();
      await tap(tester, 'autochess-deck-save');
      expect(key('autochess-saved-첫 덱'), findsOneWidget);
      expect(find.text(_text('saved.replace')), findsOneWidget);
      expect(find.text('1/30'), findsOneWidget);
      await letMessagePass(tester);

      await tap(tester, 'autochess-saved-menu-첫 덱');
      await tap(tester, 'sim-menu-rename');
      await tester.enterText(find.byKey(const Key('sim-text')), '염국 덱');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sim-text-confirm')));
      await tester.pumpAndSettle();
      expect(key('autochess-saved-염국 덱'), findsOneWidget);
      expect(key('autochess-saved-첫 덱'), findsNothing);
      await letMessagePass(tester);
      await close(tester);

      // Another deck is built, then the saved one comes back.
      await tap(tester, 'autochess-add');
      await tap(tester, 'autochess-pick-sample_yan_2_a');
      await close(tester);
      expect(current(tester).pieces, hasLength(2));
      await tap(tester, 'autochess-decks');
      await tester.tap(find.text('염국 덱'));
      await tester.pumpAndSettle();
      // The one being built is not saved.
      expect(find.text(_text('replace.ask', {'count': 1})), findsOneWidget);
      await tester.tap(find.text(_text('shared.keep')));
      await tester.pumpAndSettle();
      expect(current(tester).pieces, hasLength(2));

      await tap(tester, 'autochess-decks');
      await tester.tap(find.text('염국 덱'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_text('shared.replace')));
      await tester.pumpAndSettle();
      expect(current(tester).pieces.single.pieceId, 'sample_yan_1_a');
      await letMessagePass(tester);

      await tap(tester, 'autochess-decks');
      await tap(tester, 'autochess-saved-menu-염국 덱');
      await tap(tester, 'sim-menu-delete');
      await tester.tap(find.text('삭제').last);
      await tester.pumpAndSettle();
      expect(find.text(_text('saved.empty')), findsOneWidget);
      expect(repository.data.toolState['autochess'], isNull);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a saved deck gives way to another without a question',
      (tester) async {
    final first = _deck([_piece('sample_yan_1_a')]);
    final second = _deck([_piece('sample_yan_2_a')]);
    await UserDataService(repository).writeToolState(
      autochessDecksToolId,
      autochessDecksToJson([
        for (final (name, deck) in [('하나', first), ('둘', second)])
          AutochessSavedDeck(
            seasonId: _season,
            name: name,
            savedAt: 1,
            code: encodeAutochessDeck(deck),
          ),
      ]),
    );
    await open(tester, deck: first);
    await tap(tester, 'autochess-decks');
    await tester.tap(find.text('둘'));
    await tester.pumpAndSettle();
    expect(find.text(_text('replace.ask', {'count': 1})), findsNothing);
    expect(current(tester).pieces.single.pieceId, 'sample_yan_2_a');
    await letMessagePass(tester);
  });

  testWidgets('no more than thirty decks over all seasons', (tester) async {
    final code = encodeAutochessDeck(
      _deck([_piece('sample_yan_1_a')], season: 'act1autochess'),
    );
    await UserDataService(repository).writeToolState(
      autochessDecksToolId,
      autochessDecksToJson([
        for (var i = 0; i < autochessMaxDecks; i++)
          AutochessSavedDeck(
            seasonId: 'act1autochess',
            name: '덱 $i',
            savedAt: 1,
            code: code,
          ),
      ]),
    );
    await open(tester, deck: _deck([_piece('sample_yan_1_a')]));
    await tap(tester, 'autochess-decks');
    // They are listed with their own season.
    expect(find.text(_text('saved.empty')), findsOneWidget);
    expect(
      find.text(_text('saved.otherSeasons', {'count': 30})),
      findsOneWidget,
    );
    await tester.enterText(key('autochess-deck-name'), '하나 더');
    await tester.pumpAndSettle();
    await tap(tester, 'autochess-deck-save');
    expect(
      inside('autochess-deck-save-error', _text('saved.full', {'max': 30})),
      findsOneWidget,
    );
  });

  testWidgets('the link and the code open the same deck', (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final deck = _deck(
      [
        _piece('sample_yan_1_a', golden: true, items: [sampleHammer]),
        _piece('sample_yan_2_a', onBoard: false),
      ],
      band: 'sample_band_yan',
    );
    await open(tester, deck: deck);
    await tap(tester, 'autochess-decks');
    await tap(tester, 'autochess-copy-link');
    await letMessagePass(tester);
    await tap(tester, 'autochess-copy-code');
    await letMessagePass(tester);
    final code = encodeAutochessDeck(deck);
    expect(copied, ['${autochessDeckLink(_season, code)}', code]);
    await close(tester);
    await tester.pumpWidget(const SizedBox());

    for (final text in copied) {
      await open(tester);
      await tap(tester, 'autochess-decks');
      await tester.enterText(key('autochess-paste'), text);
      await tap(tester, 'autochess-paste-open');
      expect(encodeAutochessDeck(current(tester)), code);
      expect(find.text('염국의 벗'), findsOneWidget);
      await letMessagePass(tester);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a pasted deck that cannot be opened says why', (tester) async {
    await open(tester, unreleased: false);
    await tap(tester, 'autochess-decks');
    for (final (text, problem) in [
      ('안녕하세요', 'code.malformed'),
      (
        encodeAutochessDeck(
          _deck([_piece('sample_yan_1_a')], season: 'act9autochess'),
        ),
        'code.season',
      ),
      // One the region will have, while unreleased content is off.
      (
        encodeAutochessDeck(
          _deck([_piece('sample_yan_1_a')], season: 'act3autochess'),
        ),
        'code.season',
      ),
    ]) {
      await tester.enterText(key('autochess-paste'), text);
      await tester.pumpAndSettle();
      expect(key('autochess-paste-error'), findsNothing);
      await tap(tester, 'autochess-paste-open');
      expect(inside('autochess-paste-error', _text(problem)), findsOneWidget);
    }
    expect(current(tester).pieces, isEmpty);
  });

  testWidgets('a pasted deck of another season opens there', (tester) async {
    packs.put(
      RegionCode.kr,
      autochessPack,
      AutochessData(
        season: AutochessSeason(
          info: autochessSampleIndex.seasons.last,
          rules: autochessSampleSeason.rules,
          modes: autochessSampleSeason.modes,
          pieces: autochessSampleSeason.pieces,
          bonds: autochessSampleSeason.bonds,
          items: autochessSampleSeason.items,
          bands: autochessSampleSeason.bands,
        ),
      ),
      shard: 'act1autochess',
    );
    await open(tester);
    await tap(tester, 'autochess-decks');
    await tester.enterText(
      key('autochess-paste'),
      encodeAutochessDeck(
        _deck([_piece('sample_yan_1_a')], season: 'act1autochess'),
      ),
    );
    await tap(tester, 'autochess-paste-open');
    expect(
      Uri.parse(toolLocation(tester)).path,
      autochessDeckPath('act1autochess'),
    );
    expect(current(tester, 'act1autochess').pieces, hasLength(1));
    expect(inside('autochess-deck-piece-0', '쿠오라'), findsOneWidget);
    // The deck of this season is left alone.
    expect(current(tester).pieces, isEmpty);
  });

  testWidgets('a link never replaces a deck without asking', (tester) async {
    await open(tester, deck: _deck([_piece('sample_yan_1_a')]));
    final other = encodeAutochessDeck(
      _deck([_piece('sample_yan_2_a'), _piece('sample_yan_3_a')]),
    );
    toolRouter(tester).go(autochessDeckPath(_season, code: other));
    await tester.pumpAndSettle();
    expect(current(tester).pieces, hasLength(1));
    expect(
      inside('autochess-shared', _text('shared', {'count': 2})),
      findsOneWidget,
    );
    await tap(tester, 'autochess-shared-keep');
    expect(key('autochess-shared'), findsNothing);
    expect(current(tester).pieces, hasLength(1));

    toolRouter(tester).go(autochessDeckPath(_season));
    await tester.pumpAndSettle();
    toolRouter(tester).go(autochessDeckPath(_season, code: other));
    await tester.pumpAndSettle();
    await tap(tester, 'autochess-shared-open');
    expect(encodeAutochessDeck(current(tester)), other);
  });

  testWidgets('a broken link and one of another season say so', (tester) async {
    await open(tester, code: 'd1.broken');
    expect(
      inside('autochess-code-problem', _text('code.malformed')),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());

    await open(
      tester,
      code: encodeAutochessDeck(
        _deck([_piece('sample_yan_1_a')], season: 'act1autochess'),
      ),
    );
    expect(
      inside('autochess-code-problem', '위수 협의: 맹약 · 2026.04'),
      findsOneWidget,
    );
    expect(current(tester).pieces, isEmpty);
  });

  testWidgets('a link of a season the region does not have is not empty',
      (tester) async {
    await open(
      tester,
      season: 'act9autochess',
      code: encodeAutochessDeck(
        _deck([_piece('sample_yan_1_a')], season: 'act9autochess'),
      ),
    );
    // The tool's own notice, with the way to a season that is there.
    expect(find.text('이 서버에 없는 시즌입니다.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('what the season does not have is left out and counted',
      (tester) async {
    await open(
      tester,
      deck: _deck([
        _piece('sample_yan_1_a', items: ['no_such_item']),
        _piece('no_such_piece'),
      ]),
    );
    expect(current(tester).pieces, hasLength(1));
    expect(
      inside('autochess-dropped', _text('dropped', {'count': 2})),
      findsOneWidget,
    );
  });
}
