import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/packs/ra_sand.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../ra_browse.dart';
import 'ra_sand_providers.dart';
import 'ra_sand_widgets.dart';

/// What each class does in the logistics, at the picked level.
class RaSandLogisticsTab extends ConsumerWidget {
  const RaSandLogisticsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final search = ref.watch(raSandSearchProvider)!;
    final logistics = search.catalogue.logistics;
    final level = ref.watch(raSandLogisticsLevelProvider);
    final effects = search.logistics((id) => raSandProfession(i18n, id));
    var levels = 0;
    for (final effect in logistics.effects) {
      if (effect.values.length > levels) {
        levels = effect.values.length;
      }
    }
    final stars = {for (final rank in logistics.ranks) rank.stars}.toList()
      ..sort((a, b) => b.compareTo(a));
    return RaSandTabBody(
      filters: [
        RaChipBar<int>(
          name: 'sand-logistics-level',
          single: true,
          selected: {level},
          // The one that is on stays on.
          onChanged: (picked) {
            if (picked.firstOrNull case final level?) {
              ref.read(raSandLogisticsLevelProvider.notifier).state = level;
            }
          },
          options: [
            for (var level = 1; level <= levels; level++)
              (value: level, label: 'Lv.$level', count: null),
          ],
        ),
      ],
      child: effects.isEmpty
          ? RaSandNothing(i18n: i18n)
          : RaSandList(
              name: 'logistics',
              groups: [
                if (search.isEmpty)
                  RaSandGroup.single(
                    RaSandFacts([
                      if (logistics.baseLevel > 0)
                        (
                          i18n.t('ra_sand.logistics.opens'),
                          i18n.t('ra_sand.tech.base', {
                            'level': logistics.baseLevel,
                          }),
                        ),
                      if (logistics.places > 0)
                        (
                          i18n.t('ra_sand.logistics.places'),
                          '${logistics.places}',
                        ),
                      if (logistics.drinks > 0)
                        (
                          i18n.t('ra_sand.dispatch.drinks'),
                          '${logistics.drinks}',
                        ),
                    ]),
                  ),
                RaSandGroup(
                  count: effects.length,
                  builder: (context, index) => _EffectCard(
                    effect: effects[index],
                    level: level,
                    i18n: i18n,
                  ),
                ),
                if (search.isEmpty && stars.isNotEmpty)
                  RaSandGroup(
                    minWidth: 260,
                    header: RaSandHeader(
                      title: i18n.t('ra_sand.logistics.ranks'),
                      note: i18n.t('ra_sand.logistics.ranksNote'),
                    ),
                    count: stars.length,
                    builder: (context, index) => _RankCard(
                      stars: stars[index],
                      ranks: [
                        for (final rank in logistics.ranks)
                          if (rank.stars == stars[index]) rank,
                      ],
                      i18n: i18n,
                    ),
                  ),
              ],
            ),
    );
  }
}

class _EffectCard extends StatelessWidget {
  const _EffectCard({
    required this.effect,
    required this.level,
    required this.i18n,
  });

  final RaSandLogisticsEffect effect;
  final int level;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final shown = level.clamp(1, effect.values.length);
    return RaSandCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  raSandProfession(i18n, effect.profession),
                  style: RdText.sectionTitle.copyWith(fontSize: 14),
                ),
              ),
              Text.rich(
                TextSpan(
                  children: [
                    for (final (index, value) in effect.values.indexed) ...[
                      if (index > 0) const TextSpan(text: ' / '),
                      TextSpan(
                        text: value,
                        style: index + 1 == shown
                            ? const TextStyle(
                                color: RdColors.accentText,
                                fontWeight: FontWeight.w700,
                              )
                            : null,
                      ),
                    ],
                  ],
                ),
                style: RdText.small,
              ),
            ],
          ),
          const SizedBox(height: 5),
          RaSandText(
            effect.textAt(shown),
            style: RaSandText.body.copyWith(color: RdColors.text),
          ),
          RaSandInBattle(
            effect.inBattle.elementAtOrNull(shown - 1) ?? '',
            shown: [effect.textAt(shown)],
            guessed: true,
          ),
        ],
      ),
    );
  }
}

class _RankCard extends StatelessWidget {
  const _RankCard({
    required this.stars,
    required this.ranks,
    required this.i18n,
  });

  final int stars;
  final List<RaSandLogisticsRank> ranks;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => RaSandCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$stars★', style: RdText.sectionTitle.copyWith(fontSize: 14)),
            const SizedBox(height: 6),
            for (final (index, rank) in ranks.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        i18n.t('ra_sand.logistics.rank', {
                          'elite': rank.elite,
                          'from':
                              index > 0 && ranks[index - 1].elite == rank.elite
                                  ? ranks[index - 1].maxLevel + 1
                                  : 1,
                          'to': rank.maxLevel,
                        }),
                        style: RdText.small,
                      ),
                    ),
                    Text(
                      '${rank.value}',
                      style: RdText.mono(
                        fontSize: 13,
                        color: RdColors.accentText,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
}
