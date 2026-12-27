import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/packs/autochess.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../services/autochess_deck_code.dart';
import '../../../services/autochess_deck_rules.dart';
import '../../../services/share_code.dart';
import '../../../ui/nexus_overlays.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../events/events_format.dart';
import '../../settings/settings_dialogs.dart';
import '../../shared/app_prefs.dart';
import '../../sim/sim_dialogs.dart';
import '../../sim/sim_menu.dart';
import '../autochess_page.dart';
import '../autochess_providers.dart';
import '../autochess_shell.dart';
import '../autochess_tool.dart';
import 'deck_providers.dart';

String autochessDeckCodeError(NexusI18n i18n, ShareCodeError error) =>
    i18n.t('autochess_deck.code.${error.name}');

/// The link that opens [deck] in the builder of its season.
Uri autochessDeckLink(String seasonId, String code) => shareCodeLink(
      autochessDeckPath(seasonId),
      autochessDeckParameter,
      code,
    );

/// The saved decks of the season with the ways to save and to share the one
/// that is open, and a field for a deck of others. Completes with the deck
/// to open, of any season the reader can see.
Future<AutochessDeck?> openAutochessDecks(
  BuildContext context, {
  required AutochessDeck current,
}) =>
    showRdSheet<AutochessDeck>(
      context: context,
      maxWidth: 560,
      dialogMaxHeight: 720,
      builder: (_) => _DecksSheet(current: current),
    );

class _DecksSheet extends ConsumerStatefulWidget {
  const _DecksSheet({required this.current});

  final AutochessDeck current;

  @override
  ConsumerState<_DecksSheet> createState() => _DecksSheetState();
}

class _DecksSheetState extends ConsumerState<_DecksSheet> {
  final _name = TextEditingController();
  final _paste = TextEditingController();
  final _pasteErrorKey = GlobalKey();
  String? _saveError;
  String? _pasteError;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _paste.dispose();
    super.dispose();
  }

  static String? _problem(NexusI18n i18n, AutochessDecksResult result) =>
      result == AutochessDecksResult.done
          ? null
          : i18n.t(
              'autochess_deck.saved.${result.name}',
              {'max': autochessMaxDecks},
            );

  Future<void> _save(NexusI18n i18n) async {
    final name = autochessDeckName(_name.text);
    if (_busy || name.isEmpty) {
      return;
    }
    setState(() => _busy = true);
    final result = await ref
        .read(autochessDecksProvider.notifier)
        .save(name, widget.current);
    if (!mounted) {
      return;
    }
    final problem = _problem(i18n, result);
    setState(() {
      _busy = false;
      _saveError = problem;
    });
    if (problem == null) {
      FocusScope.of(context).unfocus();
      showNexusMessage(
        context,
        i18n.t('autochess_deck.saved.done', {'name': name}),
        type: NexusMessageType.success,
      );
    }
  }

  void _openPasted(NexusI18n i18n) {
    if (_paste.text.trim().isEmpty) {
      return;
    }
    final code = findShareCode(_paste.text, parameter: autochessDeckParameter);
    try {
      if (code == null) {
        throw const ShareCodeException(ShareCodeError.malformed);
      }
      final deck = decodeAutochessDeck(code);
      if (_season(deck.seasonId) == null) {
        _refuse(i18n.t('autochess_deck.code.season'));
        return;
      }
      Navigator.of(context).pop(deck);
    } on ShareCodeException catch (exception) {
      _refuse(autochessDeckCodeError(i18n, exception.error));
    }
  }

  /// The season as the reader sees it; null when the region has none, or
  /// only as unreleased content that is off.
  AutochessSeasonInfo? _season(String seasonId) {
    final index = ref.read(autochessIndexProvider).valueOrNull;
    return index == null
        ? null
        : visibleAutochessSeasons(
            index,
            includeUnreleased: ref.read(includeUnreleasedProvider),
          ).where((season) => season.id == seasonId).firstOrNull;
  }

  void _refuse(String error) {
    setState(() => _pasteError = error);
    // The field is the last thing in the sheet: the message is below it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = _pasteErrorKey.currentContext;
      if (context != null) {
        unawaited(Scrollable.ensureVisible(context, alignment: 1));
      }
    });
  }

  void _rename(NexusI18n i18n, AutochessSavedDeck deck) => unawaited(
        showSimTextDialog(
          context,
          i18n: i18n,
          title: i18n.t('autochess_deck.saved.rename'),
          hint: i18n.t('autochess_deck.saved.name'),
          confirm: i18n.t('autochess_deck.saved.rename'),
          maxLength: autochessMaxDeckName,
          initial: deck.name,
          onSubmit: (name) async => _problem(
            i18n,
            await ref.read(autochessDecksProvider.notifier).rename(deck, name),
          ),
        ),
      );

  Future<void> _delete(NexusI18n i18n, AutochessSavedDeck deck) async {
    final confirmed = await showSettingsConfirm(
      context: context,
      title: i18n.t('autochess_deck.saved.delete'),
      message: i18n.t('autochess_deck.saved.deleteAsk', {'name': deck.name}),
      confirmText: i18n.t('sim.delete'),
      cancelText: i18n.t('sim.cancel'),
    );
    if (!confirmed || !mounted) {
      return;
    }
    final result = await ref.read(autochessDecksProvider.notifier).delete(deck);
    if (_problem(i18n, result) case final problem? when mounted) {
      showNexusMessage(context, problem, type: NexusMessageType.error);
    }
  }

  void _copyLink(NexusI18n i18n, String seasonId, String code) => unawaited(
        copySimText(
          context,
          i18n,
          '${autochessDeckLink(seasonId, code)}',
          done: i18n.t('sim.share.linkCopied'),
        ),
      );

  void _copyCode(NexusI18n i18n, String code) => unawaited(
        copySimText(
          context,
          i18n,
          code,
          done: i18n.t('sim.share.codeCopied'),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final saved = ref.watch(autochessDecksProvider);
    // The paste field needs it when it is used.
    ref.watch(autochessIndexProvider);
    final height = RdSheetFrame.isSheet(context) ? 48.0 : 40.0;
    const gap = SizedBox(height: 22);
    return RdSheetFrame(
      title: i18n.t('autochess_deck.saved'),
      closeLabel: i18n.t('kit.viewer.close'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ..._current(i18n, saved, height),
          gap,
          ..._list(i18n, saved),
          gap,
          ..._others(i18n, height),
        ],
      ),
    );
  }

  List<Widget> _current(
    NexusI18n i18n,
    AutochessDecksState saved,
    double height,
  ) {
    final deck = widget.current;
    final heading = RdHeading(i18n.t('autochess_deck.saved.current'));
    if (deck.isEmpty) {
      return [
        heading,
        const SizedBox(height: 10),
        RdNotice(text: i18n.t('autochess_deck.saved.nothing')),
      ];
    }
    final code = encodeAutochessDeck(deck);
    return [
      heading,
      const SizedBox(height: 10),
      SimTextField(
        key: const Key('autochess-deck-name'),
        controller: _name,
        hint: i18n.t('autochess_deck.saved.name'),
        label: i18n.t('autochess_deck.saved.name'),
        height: height,
        maxLength: autochessMaxDeckName,
        onChanged: (_) => setState(() => _saveError = null),
        onSubmitted: (_) => unawaited(_save(i18n)),
      ),
      const SizedBox(height: 8),
      ValueListenableBuilder(
        valueListenable: _name,
        builder: (_, value, __) {
          final name = autochessDeckName(value.text);
          return RdButton(
            key: const Key('autochess-deck-save'),
            label: i18n.t(
              saved.has(deck.seasonId, name)
                  ? 'autochess_deck.saved.replace'
                  : 'autochess_deck.saved.save',
            ),
            icon: Icons.save_outlined,
            variant: RdButtonVariant.primary,
            height: height,
            expand: true,
            busy: _busy,
            onPressed: name.isEmpty || !saved.loaded
                ? null
                : () => unawaited(_save(i18n)),
          );
        },
      ),
      if (_saveError case final error?) ...[
        const SizedBox(height: 10),
        RdNotice(
          key: const Key('autochess-deck-save-error'),
          text: error,
          tone: RdNoticeTone.danger,
        ),
      ],
      const SizedBox(height: 8),
      Row(
        spacing: 8,
        children: [
          Expanded(
            child: RdButton(
              key: const Key('autochess-copy-link'),
              label: i18n.t('sim.share.copyLink'),
              icon: Icons.link,
              variant: RdButtonVariant.tonal,
              height: height,
              expand: true,
              onPressed: () => _copyLink(i18n, deck.seasonId, code),
            ),
          ),
          Expanded(
            child: RdButton(
              key: const Key('autochess-copy-code'),
              label: i18n.t('sim.share.copyCode'),
              icon: Icons.copy,
              height: height,
              expand: true,
              onPressed: () => _copyCode(i18n, code),
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _list(NexusI18n i18n, AutochessDecksState saved) {
    final decks = saved.of(widget.current.seasonId);
    final others = saved.decks.length - decks.length;
    return [
      Row(
        children: [
          Expanded(child: RdHeading(i18n.t('autochess_deck.saved.list'))),
          Text(
            '${saved.decks.length}/$autochessMaxDecks',
            style: RdText.mono(fontSize: 13, color: RdColors.muted),
          ),
        ],
      ),
      const SizedBox(height: 10),
      if (!saved.loaded)
        RdToolLoading(i18n: i18n, layout: RdStateLayout.left)
      else if (decks.isEmpty)
        Text(i18n.t('autochess_deck.saved.empty'), style: RdText.muted)
      else
        for (final deck in decks)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _DeckRow(
              key: ValueKey('autochess-saved-${deck.name}'),
              i18n: i18n,
              deck: deck,
              onOpen: (content) => Navigator.of(context).pop(content),
              menu: [
                SimMenuItem(
                  name: 'link',
                  icon: Icons.link,
                  label: i18n.t('sim.share.copyLink'),
                  onPressed: () => _copyLink(i18n, deck.seasonId, deck.code),
                ),
                SimMenuItem(
                  name: 'code',
                  icon: Icons.copy,
                  label: i18n.t('sim.share.copyCode'),
                  onPressed: () => _copyCode(i18n, deck.code),
                ),
                SimMenuItem(
                  name: 'rename',
                  icon: Icons.edit_outlined,
                  label: i18n.t('autochess_deck.saved.rename'),
                  onPressed: () => _rename(i18n, deck),
                ),
                SimMenuItem(
                  name: 'delete',
                  icon: Icons.delete_outline,
                  label: i18n.t('sim.delete'),
                  danger: true,
                  onPressed: () => unawaited(_delete(i18n, deck)),
                ),
              ],
            ),
          ),
      if (others > 0)
        Text(
          i18n.t('autochess_deck.saved.otherSeasons', {'count': others}),
          style: RdText.small,
        ),
    ];
  }

  /// The Android app opens no web links, so a link gets into it here.
  List<Widget> _others(NexusI18n i18n, double height) => [
        RdHeading(i18n.t('autochess_deck.paste')),
        const SizedBox(height: 10),
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: SimTextField(
                key: const Key('autochess-paste'),
                controller: _paste,
                hint: i18n.t('sim.share.field'),
                label: i18n.t('autochess_deck.paste'),
                height: height,
                onChanged: (_) => setState(() => _pasteError = null),
                onSubmitted: (_) => _openPasted(i18n),
              ),
            ),
            RdButton(
              key: const Key('autochess-paste-open'),
              label: i18n.t('autochess_deck.open'),
              height: height,
              onPressed: () => _openPasted(i18n),
            ),
          ],
        ),
        if (_pasteError case final error?) ...[
          const SizedBox(height: 10),
          KeyedSubtree(
            key: _pasteErrorKey,
            child: RdNotice(
              key: const Key('autochess-paste-error'),
              text: error,
              tone: RdNoticeTone.danger,
            ),
          ),
        ],
      ];
}

/// The label of a season for a message; its id when it is not listed.
String autochessSeasonName(WidgetRef ref, String seasonId) {
  final season = ref
      .read(autochessIndexProvider)
      .valueOrNull
      ?.seasons
      .where((season) => season.id == seasonId)
      .firstOrNull;
  return season == null ? seasonId : autochessSeasonLabel(season);
}

class _DeckRow extends StatelessWidget {
  const _DeckRow({
    required this.i18n,
    required this.deck,
    required this.onOpen,
    required this.menu,
    super.key,
  });

  final NexusI18n i18n;
  final AutochessSavedDeck deck;
  final ValueChanged<AutochessDeck> onOpen;
  final List<SimMenuItem> menu;

  @override
  Widget build(BuildContext context) {
    AutochessDeck? content;
    String text;
    try {
      content = decodeAutochessDeck(deck.code);
      text = i18n.t(
        'autochess_deck.saved.pieces',
        {'count': content.pieces.length},
      );
    } on ShareCodeException catch (exception) {
      text = autochessDeckCodeError(i18n, exception.error);
    }
    final readable = content;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(RdRadii.control),
      side: const BorderSide(color: RdColors.hairline),
    );
    return Material(
      color: RdColors.surface3,
      shape: shape,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              enabled: readable != null,
              child: InkWell(
                customBorder: shape,
                onTap: readable == null ? null : () => onOpen(readable),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 3,
                    children: [
                      Text(deck.name, style: RdText.sectionTitle),
                      Text(
                        [
                          text,
                          if (deck.savedAt > 0)
                            formatEventDateTime(deck.savedAt),
                        ].join(' · '),
                        style: RdText.small.copyWith(
                          color: readable == null
                              ? RdColors.warningText
                              : RdColors.text2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SimMenuButton(
            key: ValueKey('autochess-saved-menu-${deck.name}'),
            tooltip: i18n.t('sim.more'),
            filled: false,
            items: menu,
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }
}
