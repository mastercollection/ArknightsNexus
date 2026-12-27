import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/operator.dart';
import '../../domain/packs/crisis.dart';
import '../../domain/rich_text_segment.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/rich_description.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../events/events_format.dart';
import '../operators/operators_common.dart';
import 'crisis_providers.dart';
import 'crisis_tool.dart';

/// What a page shows while there is no stage: the pack loads, could not be
/// loaded, or does not have the stage of the address.
class CrisisDataState extends ConsumerWidget {
  const CrisisDataState({required this.data, super.key});

  final AsyncValue<CrisisData> data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return data.when(
      skipLoadingOnReload: true,
      loading: () => RdToolLoading(i18n: i18n),
      error: (error, _) => ToolFailureView(
        i18n: i18n,
        error: error,
        onRetry: () =>
            ref.invalidate(crisisDataOfProvider(ref.read(regionProvider))),
      ),
      data: (_) => RdStatePanel(
        kind: RdStateKind.empty,
        title: i18n.t('crisis.missing.title'),
        message: i18n.t('crisis.missing.message'),
        action: RdButton(
          label: i18n.t('crisis.missing.action'),
          variant: RdButtonVariant.tonal,
          onPressed: () => context.go(crisisTool.path),
        ),
      ),
    );
  }
}

/// Where the texts of [season] come from: the unreleased badge, a plain note
/// that they are another region's, or nothing.
class CrisisSeasonLabel extends StatelessWidget {
  const CrisisSeasonLabel({
    required this.season,
    required this.i18n,
    super.key,
  });

  final HologramSeason season;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final source = season.source;
    if (source == null) {
      return const SizedBox.shrink();
    }
    final params = {'source': source.toUpperCase()};
    return season.unreleased
        ? UnreleasedBadge(
            label: unreleasedLabel(i18n, source),
            tooltip: i18n.t('crisis.unreleased.note', params),
          )
        : Tooltip(
            message: i18n.t('crisis.source.note', params),
            child: RdPill(label: i18n.t('crisis.source', params)),
          );
  }
}

/// `2025-08-28`, with the region it is from when that is not the reader's.
String crisisSeasonDate(HologramSeason season) {
  final date = formatEventDate(season.start);
  final source = season.source;
  return source == null ? date : '${source.toUpperCase()} $date';
}

/// A text of the matrix: with its numbers filled in, what makes a battle
/// harder in red and the rest that is marked in the highlight colour, as in
/// the game.
class CrisisText extends StatelessWidget {
  const CrisisText(this.text, {this.values = const {}, this.style, super.key});

  final String text;

  /// By the name of the placeholder, in lower case.
  final Map<String, double> values;
  final TextStyle? style;

  static const _defaultStyle = TextStyle(
    fontSize: 14,
    height: 1.5,
    color: RdColors.text2,
  );

  @override
  Widget build(BuildContext context) => RichTextContent(
        segments: crisisSegments(text, values),
        style: style ?? _defaultStyle,
      );
}

final _placeholder = RegExp(r'\{([^{}]+)\}');

/// [text] as segments. A placeholder [values] lacks is left out: the text
/// then says less, but shows no braces.
List<RichTextSegment> crisisSegments(
  String text, [
  Map<String, double> values = const {},
]) {
  final blackboard = [
    for (final MapEntry(:key, :value) in values.entries)
      OperatorBlackboardEntry(key: key, value: value),
  ];
  final known = text.replaceAllMapped(
    _placeholder,
    (match) =>
        resolveBlackboardToken(match[1]!, blackboard) == null ? '' : match[0]!,
  );
  return _coloured(
    parseRichMarkup(
      known,
      blackboard: blackboard,
      highlightFamilies: const {'ba', 'recalrune', 'lv'},
      colors: true,
    ),
  );
}

List<RichTextSegment> _coloured(List<RichTextSegment> segments) => [
      for (final segment in segments)
        segment is RichHighlightRun
            ? RichHighlightRun(
                _coloured(segment.children),
                tag: segment.tag,
                color: (segment.tag ?? '').endsWith('recalrune.nag')
                    ? RdColors.danger.toARGB32()
                    : segment.color,
              )
            : segment,
    ];

/// The score of a contract on a square, as the game's cards show it.
class CrisisScoreMark extends StatelessWidget {
  const CrisisScoreMark({required this.score, this.on = false, super.key});

  final int score;
  final bool on;

  @override
  Widget build(BuildContext context) => Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? RdColors.accent : RdColors.white5,
          borderRadius: BorderRadius.circular(RdRadii.chip),
        ),
        child: Text(
          '$score',
          style: RdText.mono(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: on ? RdColors.onAccent : RdColors.text2,
          ),
        ),
      );
}

/// Explains the contracts, the estimate and what is left out.
class CrisisHelpButton extends StatelessWidget {
  const CrisisHelpButton({required this.i18n, super.key});

  final NexusI18n i18n;

  static const _topics = ['contracts', 'score', 'estimate', 'enemies', 'text'];

  @override
  Widget build(BuildContext context) => RdIconButton(
        key: const Key('crisis-help'),
        icon: Icons.help_outline,
        tooltip: i18n.t('crisis.help'),
        onPressed: () => unawaited(
          showRdSheet<void>(
            context: context,
            builder: (_) => RdSheetFrame(
              title: i18n.t('crisis.help'),
              closeLabel: i18n.t('kit.viewer.close'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final topic in _topics) ...[
                    Text(
                      i18n.t('crisis.help.$topic.title'),
                      style: RdText.sectionTitle,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      i18n.t('crisis.help.$topic'),
                      style: RdText.secondary.copyWith(height: 1.5),
                    ),
                    if (topic != _topics.last) const SizedBox(height: 16),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
}
