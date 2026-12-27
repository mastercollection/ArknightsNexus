import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../data_sources/image_source.dart';
import '../../../domain/packs/ra_sand.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../../widgets/cached_image.dart';
import '../../events/events_format.dart';
import '../../shared/number_format.dart';
import 'ra_sand_links.dart';
import 'ra_sand_providers.dart';
import 'ra_sand_routes.dart';
import 'ra_sand_search.dart';
import 'ra_sand_widgets.dart';

/// The monthly challenges with their rules, enemies and rewards.
class RaSandChallengesTab extends ConsumerWidget {
  const RaSandChallengesTab({required this.regions, super.key});

  final RaSandRegions regions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final search = ref.watch(raSandSearchProvider)!;
    final shown = search.challenges(regions);
    if (shown.isEmpty) {
      return RaSandNothing(i18n: i18n);
    }
    // The weathers are of another part; until it is there they have no name.
    final weathers = {
      for (final weather
          in ref.watch(raSandEventsProvider).valueOrNull?.weathers ??
              const <RaSandWeather>[])
        weather.id: weather,
    };
    final coins = regions.challengeCoins;
    final places = {
      for (final challenge in regions.challenges)
        if (challenge.placeId.isNotEmpty) challenge.placeId,
    };
    return RaSandList(
      name: 'challenges',
      groups: [
        if (search.isEmpty)
          RaSandGroup.single(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (regions.challengeText.isNotEmpty)
                  RaSandText(regions.challengeText),
                if (places.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    i18n.t('ra_sand.challenge.placeNote', {
                      'place': places.join(', '),
                    }),
                    style: RdText.small.copyWith(height: 1.45),
                  ),
                ],
              ],
            ),
          ),
        RaSandGroup(
          minWidth: 380,
          count: shown.length,
          builder: (context, index) => _ChallengeCard(
            challenge: shown[index],
            raid: raSandRaidOf(regions, shown[index]),
            weather: weathers[shown[index].weatherId],
            coins: coins,
            names: search.names,
            onWeather: () {
              // What found the challenge need not find its weather.
              ref.read(raSandQueryProvider.notifier).state = '';
              context.replace(raSandPath(RaSandTab.weather));
            },
            i18n: i18n,
          ),
        ),
      ],
    );
  }
}

/// An end this far off means that there is none.
final _never = DateTime.utc(2100).millisecondsSinceEpoch ~/ 1000;

/// The days of a challenge, in the device's time zone.
String raSandChallengeDates(NexusI18n i18n, RaSandChallenge challenge) =>
    challenge.end >= _never
        ? i18n.t('events.dates.permanent', {
            'date': formatEventDate(challenge.start),
          })
        : formatEventDateRange(challenge.start, challenge.end);

class _ChallengeCard extends StatelessWidget {
  const _ChallengeCard({
    required this.challenge,
    required this.raid,
    required this.weather,
    required this.coins,
    required this.names,
    required this.onWeather,
    required this.i18n,
  });

  final RaSandChallenge challenge;
  final RaSandRaid? raid;
  final RaSandWeather? weather;
  final RaSandCount? coins;
  final RaSandNames names;
  final VoidCallback onWeather;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final raid = this.raid;
    final weather = this.weather;
    return RaSandCard(
      key: ValueKey('ra-sand-challenge-${challenge.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            challenge.name,
            style: RdText.sectionTitle.copyWith(fontSize: 14),
          ),
          const SizedBox(height: 2),
          Text(raSandChallengeDates(i18n, challenge), style: RdText.small),
          const SizedBox(height: 6),
          RaSandText(
            challenge.condition,
            style: RaSandText.body.copyWith(color: RdColors.text),
          ),
          RaSandInBattle(
            challenge.inBattle,
            shown: [challenge.condition],
            guessed: true,
          ),
          if (challenge.text.isNotEmpty) ...[
            const SizedBox(height: 6),
            RaSandText(challenge.text, style: RaSandText.story),
          ],
          if (weather != null)
            RaSandBlock(
              label: i18n.t('ra_sand.challenge.weather'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RaSandLinkChip(
                    key: ValueKey('ra-sand-weather-of-${challenge.id}'),
                    label: weather.name,
                    onTap: onWeather,
                  ),
                  const SizedBox(height: 4),
                  RaSandText(
                    weather.effect,
                    style: RaSandText.body.copyWith(fontSize: 12.5),
                  ),
                ],
              ),
            ),
          if (raid != null)
            RaSandBlock(
              label: '${i18n.t('ra_sand.tab.enemies')} · '
                  '${i18n.t('ra_sand.raid.total', {'count': raid.total})}',
              child: RaSandChips(
                children: [
                  for (final MapEntry(key: id, value: count)
                      in raid.enemies.entries)
                    RaSandEnemyChip(enemyId: id, trailing: '×$count'),
                ],
              ),
            ),
          RaSandBlock(
            label: i18n.t('ra_sand.raid.rewards'),
            child: RaSandChips(
              children: [
                for (final reward in [
                  ...challenge.rewards,
                  if (coins case final coins?) coins,
                ])
                  RaSandLinkChip(
                    key: ValueKey(
                      'ra-sand-reward-${challenge.id}-${reward.itemId}',
                    ),
                    label: names.gameItem(reward.itemId),
                    leading: _RewardIcon(
                      iconId:
                          names.items[reward.itemId]?.iconId ?? reward.itemId,
                    ),
                    trailing: '×${formatPlanNumber(reward.count)}',
                    onTap: names.items.containsKey(reward.itemId)
                        ? () => context.push(
                              '/items/${Uri.encodeComponent(reward.itemId)}',
                            )
                        : null,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The picture of a reward. Not the kit's item tile: what that shows while it
/// loads cannot be measured, and the cards of a row are made equally high.
class _RewardIcon extends StatelessWidget {
  const _RewardIcon({required this.iconId});

  final String iconId;

  static const _size = 26.0;

  static const _none = SizedBox.square(
    dimension: _size,
    child: Icon(
      Icons.inventory_2_outlined,
      size: _size * 0.6,
      color: RdColors.muted,
    ),
  );

  @override
  Widget build(BuildContext context) => CachedImage(
        kind: CachedImageKind.itemIcon,
        id: iconId,
        size: _size,
        shape: BoxShape.rectangle,
        borderRadius: BorderRadius.zero,
        fit: BoxFit.contain,
        loading: const SizedBox.square(dimension: _size),
        placeholder: _none,
      );
}
