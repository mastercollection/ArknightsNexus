import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../events/events_providers.dart';
import '../events/events_widgets.dart';
import '../shared/number_format.dart';
import 'stage_section.dart';

/// What an Annihilation operation gives at each kill count.
///
/// The ladder is in the `events` pack. While that is missing the card says
/// so and the rest of the page is not affected; an operation the pack does
/// not have gets no card.
class StageAnnihilationCard extends ConsumerWidget {
  const StageAnnihilationCard({
    required this.i18n,
    required this.stageId,
    super.key,
  });

  final NexusI18n i18n;
  final String stageId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(eventsDataProvider);
    final events = data.isReloading ? null : data.valueOrNull;
    if (events == null) {
      if (data.isLoading) {
        return StageSection(
          title: i18n.t('stages.annihilation.rewards'),
          child: const RdPulse(
            child: Column(
              children: [
                RdSkeleton(height: 36),
                SizedBox(height: 8),
                RdSkeleton(height: 36),
                SizedBox(height: 8),
                RdSkeleton(height: 36),
              ],
            ),
          ),
        );
      }
      return StageSection(
        title: i18n.t('stages.annihilation.rewards'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ToolFailureView(
              i18n: i18n,
              error: data.error!,
              layout: RdStateLayout.inline,
            ),
            // The inline layout has no place for an action.
            const SizedBox(height: 12),
            RdButton(
              label: i18n.t('kit.retry'),
              variant: RdButtonVariant.tonal,
              onPressed: () => ref.invalidate(eventsDataProvider),
            ),
          ],
        ),
      );
    }
    final ladder = events.annihilations
            .where((entry) => entry.stageId == stageId)
            .firstOrNull
            ?.ladder ??
        const [];
    if (ladder.isEmpty) {
      return const SizedBox.shrink();
    }
    final lookup =
        ref.watch(eventsLookupProvider).valueOrNull ?? EventsLookup.empty;
    return StageSection(
      title: i18n.t('stages.annihilation.rewards'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(i18n.t('stages.annihilation.rewardsNote'), style: RdText.small),
          const SizedBox(height: 10),
          for (final (index, step) in ladder.indexed)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                border: index == 0
                    ? null
                    : const Border(top: BorderSide(color: RdColors.hairline)),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 84,
                    child: Text(
                      i18n.t(
                        'stages.annihilation.kills',
                        {'count': formatWholeNumber(step.kills)},
                      ),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: RdColors.text,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final reward in step.rewards)
                          EventRewardChip(
                            reward: reward,
                            lookup: lookup,
                            i18n: i18n,
                            dense: true,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
