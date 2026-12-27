import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/packs/autochess.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../events/events_format.dart';
import '../../events/events_providers.dart';
import '../../operators/operators_common.dart';
import 'guide_page.dart';
import 'guide_widgets.dart';
import 'info_modes.dart';
import 'info_rewards.dart';
import 'own_choice_sheet.dart';

/// Dates, rules, modes and rewards of a season.
class AutochessInfoPage extends ConsumerWidget {
  const AutochessInfoPage({required this.seasonId, super.key});

  final String seasonId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return GuideSeason(
      seasonId: seasonId,
      builder: (season, {required isLinkUnknown}) => SingleChildScrollView(
        padding: EdgeInsets.only(bottom: guideListEnd(context)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SeasonCard(season: season),
            const SizedBox(height: 14),
            if (season.modes.isNotEmpty) ...[
              InfoModes(season: season),
              const SizedBox(height: 14),
            ],
            if (season.shop.isNotEmpty || season.shopPrizes.isNotEmpty) ...[
              InfoShop(season: season),
              const SizedBox(height: 14),
            ],
            if (season.rewards.isNotEmpty) ...[
              InfoRewards(season: season),
              const SizedBox(height: 14),
            ],
            if (season.choices.isNotEmpty) ...[
              _Choices(choices: season.choices, i18n: i18n),
              const SizedBox(height: 14),
            ],
            if (season.tips.isNotEmpty)
              GuideFold(
                title: i18n.t('autochess.info.tips'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final tip in season.tips) GuideBullet(tip),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SeasonCard extends ConsumerWidget {
  const _SeasonCard({required this.season});

  final AutochessSeason season;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final info = season.info;
    final rules = season.rules;
    final now = ref.watch(eventsClockProvider)().millisecondsSinceEpoch ~/ 1000;
    final endTime = info.endTime;
    final source = info.unreleasedSource;
    final status = info.isRunningAt(now)
        ? 'running'
        : now < info.startTime
            ? 'upcoming'
            : 'ended';
    return RdCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // The dates of a season to come are those of another region.
              if (source == null)
                RdPill(
                  label: i18n.t('autochess.status.$status'),
                  color: status == 'running'
                      ? RdColors.accentSoft
                      : RdColors.surface3,
                  textColor: status == 'running'
                      ? RdColors.accentHover
                      : RdColors.text2,
                )
              else
                UnreleasedBadge(label: unreleasedLabel(i18n, source)),
              Text(
                endTime == null
                    ? i18n.t(
                        'events.dates.permanent',
                        {'date': formatEventDate(info.startTime)},
                      )
                    : formatEventDateTimeRange(info.startTime, endTime),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: RdColors.text,
                ),
              ),
            ],
          ),
          if (source != null) ...[
            const SizedBox(height: 8),
            GuideNote(
              i18n.t(
                'autochess.info.ahead',
                {'region': source.toUpperCase()},
              ),
            ),
          ],
          const SizedBox(height: 14),
          RdAutoGrid(
            minTileWidth: 150,
            gap: 8,
            children: [
              GuideFact(
                label: i18n.t('autochess.rule.deck'),
                value: '${rules.maxDeck}',
              ),
              GuideFact(
                label: i18n.t('autochess.rule.board'),
                value: '${rules.maxBoard}',
              ),
              GuideFact(
                label: i18n.t('autochess.rule.refresh'),
                value: i18n.t('autochess.funds', {'count': rules.refreshPrice}),
              ),
              if (rules.maxEquipment case final max?)
                GuideFact(
                  label: i18n.t('autochess.rule.equipment'),
                  value: '$max',
                ),
              if (rules.diyLimits.isNotEmpty)
                GuideFact(
                  label: i18n.t('autochess.piece.kind.diy'),
                  value: ownChoiceLimits(i18n, season, separator: '\n'),
                ),
            ],
          ),
          if (rules.piecePrices.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(i18n.t('autochess.rule.prices'), style: RdText.small),
            const SizedBox(height: 6),
            Wrap(
              spacing: 14,
              runSpacing: 8,
              children: [
                for (final tier in rules.piecePrices.keys.toList()..sort())
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      GuideTierBadge(tier: tier, i18n: i18n),
                      const SizedBox(width: 6),
                      Text(
                        '${rules.piecePrices[tier]}',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: RdColors.text,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Choices extends StatelessWidget {
  const _Choices({required this.choices, required this.i18n});

  final List<AutochessChoice> choices;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    // Two kinds of one choice read the same.
    final byText = {
      for (final choice in choices) (choice.name, choice.text): choice,
    };
    return RdCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RdHeading(i18n.t('autochess.info.choices')),
          const SizedBox(height: 10),
          RdAutoGrid(
            minTileWidth: 260,
            gap: 8,
            children: [
              for (final choice in byText.values)
                RdInset(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        choice.name,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: RdColors.text,
                        ),
                      ),
                      if (choice.text != choice.name) ...[
                        const SizedBox(height: 4),
                        GuideText(choice.text, style: GuideText.smallStyle),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
