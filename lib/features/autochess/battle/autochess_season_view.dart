import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/packs/autochess.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../services/rich_description.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../shared/region_async.dart';
import '../autochess_providers.dart';

/// The space a page of the tool keeps below its last row: the shell gives it
/// all the height that is left.
double autochessPageEnd(BuildContext context) =>
    context.rdLayout == RdLayout.compact ? 24 : 48;

/// Loads a season and builds a page of it.
class AutochessSeasonView extends ConsumerWidget {
  const AutochessSeasonView({
    required this.seasonId,
    required this.builder,
    super.key,
  });

  final String seasonId;
  final Widget Function(BuildContext context, AutochessSeason season) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    Widget top(Widget child) => SingleChildScrollView(
          child: Align(alignment: Alignment.topCenter, child: child),
        );
    return ref.watch(autochessSeasonProvider(seasonId)).orLoading.when(
          skipLoadingOnReload: true,
          loading: () => top(RdToolLoading(i18n: i18n)),
          error: (error, _) => top(
            ToolFailureView(
              i18n: i18n,
              error: error,
              onRetry: () => ref.invalidate(autochessSeasonOfProvider),
            ),
          ),
          data: (season) => season == null
              ? top(
                  RdStatePanel(
                    kind: RdStateKind.empty,
                    title: i18n.t('kit.pack.notPublished'),
                  ),
                )
              : builder(context, season),
        );
  }
}

/// A game text of the mode with its highlights.
class AutochessText extends StatelessWidget {
  const AutochessText(this.text, {this.style, super.key});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => RichTextContent(
        segments: parseRichMarkup(
          text,
          colors: true,
          highlightFamilies: const {'ba', 'autochess'},
        ),
        style: style ?? RdText.secondary.copyWith(fontSize: 13, height: 1.5),
      );
}

/// A mode in a list: its code, its name, for how many players it is and the
/// game's mark for how hard it is. The modes for one and for several players
/// have the same names.
String autochessModeLabel(NexusI18n i18n, AutochessMode mode) => [
      if (mode.code.isNotEmpty) mode.code,
      mode.name,
      if (mode.type == AutochessModeType.single ||
          mode.type == AutochessModeType.multi)
        i18n.t('autochess_deck.mode.${mode.type.name}'),
      if (mode.difficultyText.isNotEmpty && mode.difficultyText != '0')
        mode.difficultyText,
    ].join(' · ');
