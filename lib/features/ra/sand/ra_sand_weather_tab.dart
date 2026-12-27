import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/packs/ra_sand.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import 'ra_sand_providers.dart';
import 'ra_sand_widgets.dart';

/// The seasons in the order they come, and the weathers by kind.
class RaSandWeatherTab extends ConsumerWidget {
  const RaSandWeatherTab({required this.events, super.key});

  final RaSandEvents events;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final search = ref.watch(raSandSearchProvider)!;
    final seasons = search.seasons(events);
    final weathers = search.weathers(events);
    final types = <String, List<RaSandWeather>>{};
    for (final weather in weathers) {
      (types[weather.typeId] ??= []).add(weather);
    }
    for (final levels in types.values) {
      levels.sort((a, b) => a.level.compareTo(b.level));
    }
    return RaSandList(
      name: 'weather',
      groups: [
        if (search.isEmpty && events.cycle.isNotEmpty)
          RaSandGroup.single(_Cycle(events: events, i18n: i18n)),
        if (seasons.isNotEmpty)
          RaSandGroup(
            header: RaSandHeader(
              title: i18n.t('ra_sand.weather.seasons'),
              count: seasons.length,
            ),
            count: seasons.length,
            builder: (context, index) {
              final season = seasons[index];
              return _TextCard(
                title: season.name,
                effect: season.effect,
                text: season.text,
                color: raSandSeasonColor(season),
              );
            },
          ),
        for (final levels in types.values)
          RaSandGroup(
            header: RaSandHeader(
              title: levels.first.typeName,
              count: levels.length,
            ),
            count: levels.length,
            builder: (context, index) {
              final weather = levels[index];
              return _TextCard(
                title: weather.name,
                pill: weather.level == 0
                    ? null
                    : i18n.t('ra_sand.weather.level', {'level': weather.level}),
                effect: weather.effect,
                inBattle: weather.inBattle,
                text: weather.text,
              );
            },
          ),
      ],
    );
  }
}

Color raSandSeasonColor(RaSandSeason? season) =>
    season?.color == null ? RdColors.text3 : Color(0xFF000000 | season!.color!);

/// `성수기 18일 → 우기 20일 → 건조기 20일 → 성수기 20일`, the last three
/// over and over.
class _Cycle extends StatelessWidget {
  const _Cycle({required this.events, required this.i18n});

  final RaSandEvents events;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    // The run starts in the season the loop ends with.
    final first = events.cycle.last.seasonId;
    final spans = [
      RaSandSeasonSpan(seasonId: first, days: events.firstSeasonDays),
      ...events.cycle,
    ];
    var day = 1;
    return RaSandSection(
      title: i18n.t('ra_sand.weather.cycle'),
      note: i18n.t('ra_sand.weather.cycleNote'),
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final (index, span) in spans.indexed) ...[
              if (index > 0)
                const Icon(
                  Icons.arrow_forward,
                  size: 16,
                  color: RdColors.text3,
                ),
              () {
                final from = day;
                day += span.days;
                return _SpanBox(
                  season: events.seasons
                      .where((season) => season.id == span.seasonId)
                      .firstOrNull,
                  span: span,
                  from: from,
                  i18n: i18n,
                );
              }(),
            ],
            const Icon(Icons.repeat, size: 18, color: RdColors.text3),
          ],
        ),
      ],
    );
  }
}

class _SpanBox extends StatelessWidget {
  const _SpanBox({
    required this.season,
    required this.span,
    required this.from,
    required this.i18n,
  });

  final RaSandSeason? season;
  final RaSandSeasonSpan span;
  final int from;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: RdColors.surface3,
          borderRadius: BorderRadius.circular(RdRadii.control),
          border: Border(
            left: BorderSide(color: raSandSeasonColor(season), width: 3),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${season?.name ?? span.seasonId}  '
              '${raSandDays(i18n, span.days)}',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: RdColors.text,
              ),
            ),
            Text(
              i18n.t('ra_sand.weather.span', {
                'from': from,
                'to': from + span.days - 1,
              }),
              style: RdText.small,
            ),
          ],
        ),
      );
}

class _TextCard extends StatelessWidget {
  const _TextCard({
    required this.title,
    required this.effect,
    required this.text,
    this.inBattle = '',
    this.pill,
    this.color,
  });

  final String title;
  final String? pill;
  final String effect;
  final String inBattle;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => RaSandCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (color case final color?) ...[
                  Container(
                    width: 9,
                    height: 9,
                    decoration:
                        BoxDecoration(color: color, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    title,
                    style: RdText.sectionTitle.copyWith(fontSize: 14),
                  ),
                ),
                if (pill case final pill?) RdPill(label: pill),
              ],
            ),
            const SizedBox(height: 5),
            RaSandText(
              effect,
              style: RaSandText.body.copyWith(color: RdColors.text),
            ),
            RaSandInBattle(inBattle, shown: [effect], name: title),
            if (text.isNotEmpty) ...[
              const SizedBox(height: 5),
              RaSandText(text, style: RaSandText.story),
            ],
          ],
        ),
      );
}
