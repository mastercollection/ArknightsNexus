import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/errors/app_failure.dart';
import '../../../services/autochess_deck_code.dart';
import '../../../services/autochess_deck_rules.dart';

/// The deck being built for a season. It stays while the app runs, whatever
/// page or region is open; saving is up to the user.
final autochessDeckProvider =
    NotifierProvider.family<AutochessDeckController, AutochessDeck, String>(
  AutochessDeckController.new,
);

class AutochessDeckController extends FamilyNotifier<AutochessDeck, String> {
  @override
  AutochessDeck build(String arg) => AutochessDeck(seasonId: arg);

  void set(AutochessDeck deck) => state = deck;

  void clear() => state = AutochessDeck(seasonId: arg);
}

/// The tool state document of the saved decks.
const autochessDecksToolId = 'autochess';

/// Fixed in tests.
final autochessClockProvider =
    Provider<DateTime Function()>((ref) => DateTime.now);

@immutable
class AutochessDecksState {
  const AutochessDecksState({this.loaded = false, this.decks = const []});

  final bool loaded;

  /// Those of every season, the last saved first.
  final List<AutochessSavedDeck> decks;

  List<AutochessSavedDeck> of(String seasonId) => [
        for (final deck in decks)
          if (deck.seasonId == seasonId) deck,
      ];

  bool has(String seasonId, String name) =>
      decks.any((deck) => deck.seasonId == seasonId && deck.name == name);
}

/// How a change of the saved decks ended.
enum AutochessDecksResult {
  done,

  /// There are [autochessMaxDecks] already.
  full,

  /// Another deck of the season has the name.
  nameTaken,

  /// It could not be stored.
  failed,
}

final autochessDecksProvider =
    NotifierProvider<AutochessDecks, AutochessDecksState>(AutochessDecks.new);

/// The decks saved under a name. A change is stored at once and shown only
/// when that worked, so the user learns of a refusal where it happens.
class AutochessDecks extends Notifier<AutochessDecksState> {
  int _loadToken = 0;

  /// The change under way: the next one starts from its result.
  Future<void> _last = Future.value();

  @override
  AutochessDecksState build() {
    // An import of user data replaces what is stored, and the app in another
    // browser tab writes to it too.
    ref.listen(userDataRevisionProvider, (_, __) => unawaited(_load()));
    final elsewhere = ref
        .read(userDataServiceProvider)
        .writtenElsewhere
        .listen((_) => unawaited(_load()));
    ref.onDispose(elsewhere.cancel);
    unawaited(_load());
    return const AutochessDecksState();
  }

  Future<void> _load() async {
    final token = ++_loadToken;
    final decks = await _read();
    if (decks != null && token == _loadToken) {
      state = AutochessDecksState(loaded: true, decks: decks);
    }
  }

  /// The stored decks; null when they cannot be read.
  Future<List<AutochessSavedDeck>?> _read() async {
    try {
      return autochessDecksFromJson(
        await ref
            .read(userDataServiceProvider)
            .readToolState(autochessDecksToolId),
      );
    } catch (error, stackTrace) {
      _warn('load', error, stackTrace);
      return null;
    }
  }

  /// Keeps [deck] under [name], in place of the one of its season that has
  /// the name.
  Future<AutochessDecksResult> save(String name, AutochessDeck deck) =>
      _change((decks) {
        final line = autochessDeckName(name);
        final others = [
          for (final saved in decks)
            if (saved.seasonId != deck.seasonId || saved.name != line) saved,
        ];
        if (others.length >= autochessMaxDecks) {
          return (null, AutochessDecksResult.full);
        }
        return (
          [
            AutochessSavedDeck(
              seasonId: deck.seasonId,
              name: line,
              savedAt:
                  ref.read(autochessClockProvider)().millisecondsSinceEpoch ~/
                      1000,
              code: encodeAutochessDeck(deck),
            ),
            ...others,
          ],
          AutochessDecksResult.done,
        );
      });

  Future<AutochessDecksResult> rename(AutochessSavedDeck deck, String to) =>
      _change((decks) {
        final line = autochessDeckName(to);
        if (line != deck.name &&
            decks.any(
              (other) => other.seasonId == deck.seasonId && other.name == line,
            )) {
          return (null, AutochessDecksResult.nameTaken);
        }
        return (
          [
            for (final other in decks)
              _same(other, deck) ? other.renamed(line) : other,
          ],
          AutochessDecksResult.done,
        );
      });

  Future<AutochessDecksResult> delete(AutochessSavedDeck deck) => _change(
        (decks) => (
          [
            for (final other in decks)
              if (!_same(other, deck)) other,
          ],
          AutochessDecksResult.done,
        ),
      );

  static bool _same(AutochessSavedDeck a, AutochessSavedDeck b) =>
      a.seasonId == b.seasonId && a.name == b.name;

  /// Stores what [change] makes of the decks; null changes nothing.
  Future<AutochessDecksResult> _change(
    (List<AutochessSavedDeck>?, AutochessDecksResult) Function(
      List<AutochessSavedDeck> decks,
    ) change,
  ) {
    final result = _last.then((_) async {
      // Read again each time: the whole list is written, and another browser
      // tab may have saved a deck that this one does not show.
      final stored = await _read();
      if (stored == null) {
        // Writing now would replace decks that could not be read.
        return AutochessDecksResult.failed;
      }
      final (decks, result) = change(stored);
      if (decks != null) {
        try {
          await ref.read(userDataServiceProvider).writeToolState(
                autochessDecksToolId,
                decks.isEmpty ? null : autochessDecksToJson(decks),
              );
        } on InvalidInputFailure {
          return AutochessDecksResult.full;
        } catch (error, stackTrace) {
          _warn('save', error, stackTrace);
          return AutochessDecksResult.failed;
        }
      }
      // What a load began before this has read is older.
      _loadToken++;
      state = AutochessDecksState(loaded: true, decks: decks ?? stored);
      return result;
    });
    _last = result.then((_) {});
    return result;
  }

  void _warn(String what, Object error, StackTrace stackTrace) => ref
      .read(appLoggerProvider)
      .warning('Stronghold Protocol decks $what failed', error, stackTrace);
}
