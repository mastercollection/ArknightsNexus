import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/packs/events.dart';
import '../../../domain/packs/operator_extras.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../events/events_providers.dart';
import '../../events/events_widgets.dart' show EventRewardChip;
import '../../stages/stage_legend.dart' show stageTextSpan;
import '../../stages/stage_map_preview.dart';
import '../operator_detail_widgets.dart';
import '../paradox/operator_extras_widgets.dart';
import '../paradox/paradox_map_screen.dart';
import 'operator_files_section.dart';
import 'operator_section.dart';

/// The Paradox Simulation of an operator: briefing, condition, reward and
/// the way to its map. Loads the operator's shard of the `operator_extras`
/// pack when the tab is opened.
const operatorParadoxSection = OperatorSection(
  id: 'paradox',
  titleKey: 'rd.operators.detail2.sections.paradox',
  builder: _build,
  available: true,
);

Widget _build(BuildContext context, OperatorSectionContext section) {
  final i18n = section.i18n;
  return OperatorExtrasLoader(
    operatorId: section.operator.id,
    i18n: i18n,
    emptyKey: 'rd.operators.detail2.paradox.empty',
    builder: (context, extras) => switch (extras.paradox) {
      final paradox? => _ParadoxCard(
          paradox: paradox,
          i18n: i18n,
          compact: section.compact,
          onMap: () => context.push(paradoxMapPath(section.operator.id)),
        ),
      null => null,
    },
  );
}

class _ParadoxCard extends ConsumerWidget {
  const _ParadoxCard({
    required this.paradox,
    required this.i18n,
    required this.compact,
    required this.onMap,
  });

  final OperatorParadox paradox;
  final NexusI18n i18n;
  final bool compact;
  final VoidCallback onMap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final source = paradox.unreleasedSource;
    final lookup =
        ref.watch(eventsLookupProvider).valueOrNull ?? const EventsLookup();
    return RdInset.section(
      key: ValueKey('operator-paradox-${paradox.stageId}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          DetailHeaderWrap(
            children: [
              RdHeading(paradox.name, color: RdColors.heading),
              for (final condition in paradox.unlock)
                ...operatorTextUnlockChips(condition, const {}, i18n),
            ],
          ),
          if (source != null)
            OperatorTextSourceNote(i18n: i18n, source: source),
          if (paradox.description.isNotEmpty)
            Text.rich(
              stageTextSpan(paradox.description, style: detailBodyStyle),
            ),
          // The picture brings its own room: a map without one leaves no gap.
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: StageMapPreview(
                    i18n: i18n,
                    previewId: paradox.stageId,
                    code: paradox.name,
                    margin: const EdgeInsets.only(bottom: 12),
                  ),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  if (paradox.rewards.isNotEmpty)
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          i18n.t('rd.operators.detail2.paradox.rewards'),
                          style: RdText.small,
                        ),
                        for (final reward in paradox.rewards)
                          EventRewardChip(
                            reward: EventReward(
                              type: 'MATERIAL',
                              id: reward.itemId,
                              count: reward.count,
                            ),
                            lookup: lookup,
                            i18n: i18n,
                            dense: true,
                          ),
                      ],
                    ),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: RdButton(
                      key: const ValueKey('operator-paradox-map'),
                      label: i18n.t('rd.operators.detail2.paradox.map'),
                      icon: Icons.map_outlined,
                      variant: RdButtonVariant.tonal,
                      expand: compact,
                      onPressed: onMap,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
