import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/packs/autochess.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../services/autochess_deck_code.dart';
import '../../../services/autochess_deck_rules.dart';
import '../../../services/share_code.dart';
import '../../../ui/nexus_overlays.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../settings/settings_dialogs.dart';
import '../autochess_tool.dart';
import '../battle/autochess_season_view.dart';
import 'deck_bonds.dart';
import 'deck_help.dart';
import 'deck_pieces.dart';
import 'deck_providers.dart';
import 'deck_saved_sheet.dart';

/// Builds a deck of a season: as many pieces as its board and its bench hold,
/// with their equipment and a strategy, and beside it what the bonds make of
/// it.
class AutochessDeckPage extends StatelessWidget {
  const AutochessDeckPage({required this.seasonId, this.code, super.key});

  final String seasonId;

  /// The share code of the address.
  final String? code;

  @override
  Widget build(BuildContext context) => AutochessSeasonView(
        seasonId: seasonId,
        builder: (_, season) => _Deck(season: season, code: code),
      );
}

class _Deck extends ConsumerStatefulWidget {
  const _Deck({required this.season, required this.code});

  final AutochessSeason season;
  final String? code;

  @override
  ConsumerState<_Deck> createState() => _DeckState();
}

class _DeckState extends ConsumerState<_Deck> {
  late AutochessDeckRules _rules = AutochessDeckRules(widget.season);

  /// The deck of the address while the user has not decided on it.
  AutochessDeck? _shared;

  /// Why the code of the address opens nothing.
  String? Function(NexusI18n i18n)? _codeProblem;

  /// How many parts of the deck that was opened the season does not have.
  int _dropped = 0;

  String get _seasonId => widget.season.info.id;

  AutochessDeckController get _controller =>
      ref.read(autochessDeckProvider(_seasonId).notifier);

  @override
  void initState() {
    super.initState();
    _readCode();
  }

  @override
  void didUpdateWidget(_Deck oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.season, widget.season)) {
      _rules = AutochessDeckRules(widget.season);
    }
    if (oldWidget.code != widget.code) {
      _readCode();
    }
  }

  void _readCode() {
    _shared = null;
    _codeProblem = null;
    final code = widget.code;
    if (code == null || code.isEmpty) {
      return;
    }
    try {
      final deck = decodeAutochessDeck(code);
      if (deck.seasonId != _seasonId) {
        _codeProblem = (i18n) => i18n.t(
              'autochess_deck.code.otherSeason',
              {'season': autochessSeasonName(ref, deck.seasonId)},
            );
        return;
      }
      final own = ref.read(autochessDeckProvider(_seasonId));
      if (own.isEmpty) {
        // Not while the page is being built.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _open(deck);
          }
        });
      } else if (encodeAutochessDeck(own) != encodeAutochessDeck(deck)) {
        _shared = deck;
      }
    } on ShareCodeException catch (exception) {
      _codeProblem = (i18n) => autochessDeckCodeError(i18n, exception.error);
    }
  }

  /// Puts [deck] in the place of the one that is open.
  void _open(AutochessDeck deck) {
    final (fitted, dropped) = _rules.fit(deck);
    _controller.set(fitted);
    setState(() {
      _shared = null;
      _dropped = dropped;
    });
  }

  Future<void> _decks(AutochessDeck deck) async {
    final picked = await openAutochessDecks(context, current: deck);
    if (picked == null || !mounted) {
      return;
    }
    if (picked.seasonId != _seasonId) {
      context.replace(
        autochessDeckPath(picked.seasonId, code: encodeAutochessDeck(picked)),
      );
      return;
    }
    if (!_kept(picked)) {
      final i18n = ref.read(i18nProvider);
      final confirmed = await showSettingsConfirm(
        context: context,
        title: i18n.t('autochess_deck.replace'),
        message: i18n.t('autochess_deck.replace.ask', {
          'count': picked.pieces.length,
        }),
        confirmText: i18n.t('autochess_deck.shared.replace'),
        cancelText: i18n.t('autochess_deck.shared.keep'),
      );
      if (!confirmed || !mounted) {
        return;
      }
    }
    _open(picked);
    showNexusMessage(
      context,
      ref.read(i18nProvider).t('autochess_deck.opened'),
      type: NexusMessageType.success,
    );
  }

  /// Whether opening [next] loses nothing: the deck that is open is empty,
  /// saved, or the same.
  bool _kept(AutochessDeck next) {
    final open = ref.read(autochessDeckProvider(_seasonId));
    if (open.isEmpty) {
      return true;
    }
    final code = encodeAutochessDeck(open);
    return code == encodeAutochessDeck(next) ||
        ref
            .read(autochessDecksProvider)
            .of(_seasonId)
            .any((saved) => saved.code == code);
  }

  Future<void> _clear(NexusI18n i18n) async {
    final confirmed = await showSettingsConfirm(
      context: context,
      title: i18n.t('autochess_deck.clear'),
      message: i18n.t('autochess_deck.clear.ask'),
      confirmText: i18n.t('autochess_deck.clear'),
      cancelText: i18n.t('sim.cancel'),
    );
    if (confirmed && mounted) {
      _controller.clear();
      setState(() => _dropped = 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final deck = watchAutochessDeck(ref, _rules);
    final wide = context.rdLayout == RdLayout.expanded;
    final build = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 24,
      children: [
        AutochessDeckPlace(i18n: i18n, rules: _rules, deck: deck, board: true),
        AutochessDeckPlace(i18n: i18n, rules: _rules, deck: deck, board: false),
        AutochessDeckBand(i18n: i18n, rules: _rules, deck: deck),
      ],
    );
    final result = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 24,
      children: [
        AutochessDeckBonds(i18n: i18n, rules: _rules, deck: deck),
        AutochessDeckTiers(i18n: i18n, rules: _rules, deck: deck),
      ],
    );
    return SingleChildScrollView(
      padding: EdgeInsets.only(bottom: autochessPageEnd(context)),
      child: Align(
        alignment: AlignmentDirectional.topStart,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1280),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              _tools(i18n, deck),
              ..._notices(i18n),
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 28,
                  children: [
                    Expanded(flex: 3, child: build),
                    Expanded(flex: 2, child: result),
                  ],
                )
              else ...[
                build,
                const SizedBox.shrink(),
                result,
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _tools(NexusI18n i18n, AutochessDeck deck) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              RdButton(
                key: const ValueKey('autochess-add'),
                label: i18n.t('autochess_deck.piece.add'),
                icon: Icons.add,
                variant: RdButtonVariant.primary,
                onPressed: () =>
                    unawaited(openAutochessPiecePicker(context, _rules)),
              ),
              RdButton(
                key: const ValueKey('autochess-decks'),
                label: i18n.t('autochess_deck.saved'),
                icon: Icons.folder_outlined,
                onPressed: () => unawaited(_decks(deck)),
              ),
              if (!deck.isEmpty)
                RdIconButton(
                  key: const ValueKey('autochess-clear'),
                  icon: Icons.delete_outline,
                  tooltip: i18n.t('autochess_deck.clear'),
                  onPressed: () => unawaited(_clear(i18n)),
                ),
            ],
          ),
          Row(
            spacing: 8,
            children: [
              Flexible(
                child: Text(
                  autochessDeckPlaces(i18n, _rules, deck),
                  key: const ValueKey('autochess-deck-places'),
                  style: RdText.secondary,
                ),
              ),
              RdIconButton(
                key: const ValueKey('autochess-deck-help'),
                icon: Icons.help_outline,
                tooltip: i18n.t('autochess_deck.help'),
                filled: false,
                onPressed: () => openAutochessDeckHelp(context, i18n),
              ),
            ],
          ),
        ],
      );

  List<Widget> _notices(NexusI18n i18n) => [
        if (_codeProblem?.call(i18n) case final problem?)
          RdNotice(
            key: const ValueKey('autochess-code-problem'),
            text: problem,
            tone: RdNoticeTone.danger,
          ),
        if (_shared case final shared?)
          RdCard(
            key: const ValueKey('autochess-shared'),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: [
                Text(
                  i18n.t('autochess_deck.shared', {
                    'count': shared.pieces.length,
                  }),
                  style: RdText.secondary,
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    RdButton(
                      key: const ValueKey('autochess-shared-open'),
                      label: i18n.t('autochess_deck.shared.replace'),
                      variant: RdButtonVariant.primary,
                      onPressed: () => _open(shared),
                    ),
                    RdButton(
                      key: const ValueKey('autochess-shared-keep'),
                      label: i18n.t('autochess_deck.shared.keep'),
                      onPressed: () => setState(() => _shared = null),
                    ),
                  ],
                ),
              ],
            ),
          ),
        if (_dropped > 0)
          RdNotice(
            key: const ValueKey('autochess-dropped'),
            text: i18n.t('autochess_deck.dropped', {'count': _dropped}),
            tone: RdNoticeTone.warn,
          ),
      ];
}
