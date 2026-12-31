import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/packs/voice.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../services/operator_archive_service.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../operator_detail_widgets.dart';
import 'operator_files_section.dart';
import 'operator_section.dart';

/// The voice of an operator: who speaks it and every line as text. Loads the
/// operator's shard of the `voice` pack when the tab is opened.
const operatorVoiceSection = OperatorSection(
  id: 'voice',
  titleKey: 'rd.operators.detail2.sections.voice',
  builder: _build,
  available: true,
);

Widget _build(BuildContext context, OperatorSectionContext section) {
  final id = section.sharedId;
  final content = Consumer(
    builder: (context, ref, _) {
      final i18n = section.i18n;
      return ref.watch(operatorVoicesProvider(id)).when(
            skipLoadingOnRefresh: false,
            loading: () => RdToolLoading(i18n: i18n),
            error: (error, _) => ToolFailureView(
              i18n: i18n,
              error: error,
              onRetry: () => ref.invalidate(operatorVoicesProvider(id)),
            ),
            data: (data) => data == null || data.voices.sets.isEmpty
                ? RdStatePanel(
                    kind: RdStateKind.empty,
                    title: i18n.t('rd.operators.detail2.voice.empty'),
                  )
                : OperatorVoicePanel(
                    key: ValueKey('voice-$id'),
                    operatorName: section.operator.name,
                    voices: data.voices,
                    languages: data.languages,
                    i18n: i18n,
                  ),
          );
    },
  );
  return withSharedNote(section, content);
}

/// The voice actors, the standard lines, then one folding card per other set
/// (a form, outfits, a dialect).
class OperatorVoicePanel extends StatefulWidget {
  const OperatorVoicePanel({
    required this.operatorName,
    required this.voices,
    required this.languages,
    required this.i18n,
    super.key,
  });

  final String operatorName;
  final OperatorVoices voices;
  final Map<String, String> languages;
  final NexusI18n i18n;

  @override
  State<OperatorVoicePanel> createState() => _OperatorVoicePanelState();
}

class _OperatorVoicePanelState extends State<OperatorVoicePanel> {
  /// Keys of the open cards.
  final _open = <String>{};

  String _t(String key, [Map<String, Object?> params = const {}]) =>
      widget.i18n.t('rd.operators.detail2.voice.$key', params);

  String _language(String id) => widget.languages[id] ?? id;

  /// Everyone who speaks the operator's own lines, in the languages' order:
  /// the standard cast and the dialects.
  List<VoiceActor> _cast() {
    final order = widget.languages.keys.toList();
    int place(VoiceActor actor) {
      final index = order.indexOf(actor.language);
      return index < 0 ? order.length : index;
    }

    return [
      for (final set in widget.voices.sets)
        if (set.kind == VoiceSetKind.standard ||
            set.kind == VoiceSetKind.language)
          ...set.actors,
    ]..sort((a, b) => place(a).compareTo(place(b)));
  }

  (String title, String? kind) _label(VoiceSet set) {
    final i18n = widget.i18n;
    final profession = widget.voices.forms[set.formId];
    final form = profession == null
        ? null
        : '${widget.operatorName} · ${i18n.profession(profession)}';
    switch (set.kind) {
      case VoiceSetKind.standard:
        return (_t('lines'), null);
      case VoiceSetKind.form:
        return (form ?? _t('other'), _t('kind.form'));
      case VoiceSetKind.outfit:
        return (
          [if (set.eliteArt) _t('eliteArt'), ...set.outfits].join(' · '),
          form == null ? _t('kind.outfit') : '${_t('kind.outfit')} · $form',
        );
      case VoiceSetKind.language:
        return (
          [for (final actor in set.actors) _language(actor.language)]
              .join(' · '),
          _t('kind.language'),
        );
      case VoiceSetKind.other:
        return (_t('other'), null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final voices = widget.voices;
    final source = voices.unreleasedSource;
    final cast = _cast();
    final standard = [
      for (final set in voices.sets)
        if (set.kind == VoiceSetKind.standard) set,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        if (source != null) OperatorTextSourceNote(i18n: i18n, source: source),
        if (cast.isNotEmpty)
          RdInset.section(
            key: const ValueKey('voice-cast'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                RdHeading(
                  _t('cast'),
                  fontSize: 14,
                  color: RdColors.heading,
                ),
                _CastGrid(actors: cast, languageName: _language),
              ],
            ),
          ),
        for (final set in standard)
          RdInset.section(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                RdHeading(
                  _t('lines'),
                  fontSize: 14,
                  color: RdColors.heading,
                ),
                _VoiceLines(set: set, voices: voices, i18n: i18n),
              ],
            ),
          ),
        for (final set in voices.sets)
          if (set.kind != VoiceSetKind.standard) _setCard(set, cast),
      ],
    );
  }

  Widget _setCard(VoiceSet set, List<VoiceActor> cast) {
    final (title, kind) = _label(set);
    // Only what the cast card above does not say already.
    final ownActors = [
      for (final actor in set.actors)
        if (!cast.any(actor.sameAs)) actor,
    ];
    return OperatorTextFold(
      key: ValueKey('voice-set-${set.key}'),
      title: title,
      chips: [if (kind != null) DetailChip.text(kind)],
      open: _open.contains(set.key),
      onToggle: () => setState(() {
        if (!_open.remove(set.key)) {
          _open.add(set.key);
        }
      }),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (ownActors.isNotEmpty)
            _CastGrid(actors: ownActors, languageName: _language),
          if (set.sameLines)
            Text(_t('same'), style: RdText.muted)
          else
            _VoiceLines(set: set, voices: widget.voices, i18n: widget.i18n),
        ],
      ),
    );
  }
}

/// One tile per language with the names of its voice actors.
class _CastGrid extends StatelessWidget {
  const _CastGrid({required this.actors, required this.languageName});

  final List<VoiceActor> actors;
  final String Function(String id) languageName;

  @override
  Widget build(BuildContext context) {
    return RdAutoGrid(
      minTileWidth: 140,
      gap: 8,
      equalHeight: true,
      children: [
        for (final actor in actors)
          RdInset(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Text(
                  languageName(actor.language),
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.35,
                    color: RdColors.secondary2,
                  ),
                ),
                Text(
                  actor.names.join(', '),
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.4,
                    fontWeight: FontWeight.w600,
                    color: RdColors.text,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// How many lines a set shows before it is expanded.
const voiceLinePreview = 12;

/// The lines of a set: the first [voiceLinePreview], and a button for the
/// rest.
class _VoiceLines extends StatefulWidget {
  const _VoiceLines({
    required this.set,
    required this.voices,
    required this.i18n,
  });

  final VoiceSet set;
  final OperatorVoices voices;
  final NexusI18n i18n;

  @override
  State<_VoiceLines> createState() => _VoiceLinesState();
}

class _VoiceLinesState extends State<_VoiceLines> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final lines = widget.set.lines;
    // A button for one more line would take more room than the line.
    final folds = lines.length > voiceLinePreview + 1;
    final shown = folds && !_all ? lines.take(voiceLinePreview) : lines;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, line) in shown.indexed)
          Container(
            key: ValueKey('voice-line-${widget.set.key}-$index'),
            padding: EdgeInsets.only(top: index == 0 ? 0 : 10, bottom: 10),
            decoration: index == 0
                ? null
                : const BoxDecoration(
                    border: Border(top: BorderSide(color: RdColors.hairline)),
                  ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 4,
              children: [
                // The lines of `VoiceSetKind.other` have no title.
                if (line.title.isNotEmpty)
                  DetailHeaderWrap(
                    children: [
                      Text(
                        line.title,
                        style: const TextStyle(
                          fontSize: 13,
                          height: 1.5,
                          fontWeight: FontWeight.w600,
                          color: RdColors.accentHover,
                        ),
                      ),
                      ...operatorTextUnlockChips(
                        line.unlock,
                        widget.voices.forms,
                        i18n,
                      ),
                    ],
                  ),
                OperatorGameText(
                  line.text,
                  source: widget.voices.unreleasedSource,
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.6,
                    color: RdColors.body,
                  ),
                ),
              ],
            ),
          ),
        if (folds)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: RdButton(
              key: ValueKey('voice-expand-${widget.set.key}'),
              label: _all
                  ? i18n.t('rd.operators.detail2.voice.showLess')
                  : i18n.t(
                      'rd.operators.detail2.voice.showAll',
                      {'count': lines.length},
                    ),
              expand: true,
              onPressed: () => setState(() => _all = !_all),
            ),
          ),
      ],
    );
  }
}
