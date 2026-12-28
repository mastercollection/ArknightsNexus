import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/stories.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../events/events_format.dart' show formatEventDate;
import '../events/events_providers.dart';
import '../events/events_tool.dart';
import '../gallery/gallery_tool.dart';
import '../shared/region_async.dart';
import '../tools/tool_registry.dart';
import 'cast/story_cast_section.dart';
import 'stories_controller.dart';
import 'stories_format.dart';
import 'stories_providers.dart';
import 'stories_state.dart';
import 'stories_tool.dart';
import 'stories_widgets.dart';
import 'story_links.dart';
import 'story_source.dart';
import 'story_synopsis.dart';

/// `/tools/stories/:setId`: what the game says about a set, its place on the
/// storyline, and its episodes with their synopses.
class StorySetScreen extends ConsumerWidget {
  const StorySetScreen({
    required this.setId,
    super.key,
  });

  static const routeName = 'story-set';

  final String setId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final data = ref.watch(storiesDataProvider).orLoading;
    final operators =
        ref.watch(storyOperatorsProvider).valueOrNull ?? StoryOperators.empty;
    final set = data.valueOrNull?.set(setId);
    return RdToolPage(
      title: set?.name ?? i18n.t(storiesTool.titleKey),
      subtitle: set == null ? null : storySetLabel(i18n, set, operators),
      backTooltip: i18n.t('kit.back'),
      backFallback: storiesTool.path,
      scrollable: false,
      child: data.when(
        skipLoadingOnReload: true,
        loading: () => SingleChildScrollView(
          child: RdToolLoading(i18n: i18n),
        ),
        error: (error, _) => SingleChildScrollView(
          child: ToolFailureView(
            i18n: i18n,
            error: error,
            onRetry: () => ref.invalidate(storiesDataOfProvider),
          ),
        ),
        data: (data) => set == null
            ? StoryMissing(i18n: i18n)
            : _SetView(set: set, data: data, operators: operators, i18n: i18n),
      ),
    );
  }
}

/// A set or an episode another region has, or an old link.
class StoryMissing extends StatelessWidget {
  const StoryMissing({required this.i18n, super.key});

  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: RdStatePanel(
        kind: RdStateKind.empty,
        title: i18n.t('stories.set.missing'),
        message: i18n.t('common.missing.message'),
        action: RdButton(
          label: i18n.t('stories.set.toList'),
          variant: RdButtonVariant.tonal,
          onPressed: () => context.go(storiesTool.path),
        ),
      ),
    );
  }
}

class _SetView extends ConsumerWidget {
  const _SetView({
    required this.set,
    required this.data,
    required this.operators,
    required this.i18n,
  });

  final StorySet set;
  final StoriesData data;
  final StoryOperators operators;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final place = ref.watch(
      storiesControllerProvider
          .select((stories) => stories.state.places[set.id]),
    );
    final about = [
      _About(set: set, place: place, operators: operators, i18n: i18n),
      if (data.placeOf(set.id) case final place?)
        _LineCard(
          place: place,
          data: data,
          operators: operators,
          i18n: i18n,
        ),
      if (StoryCastSection.maybeOf(ref, set) case final cast?) cast,
    ];
    final end = rdPagePadding(context).bottom;
    // Built, and its synopsis downloaded, when it comes into view.
    final episodes = SliverList.separated(
      itemCount: set.episodes.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, index) => _Episode(
        key: ValueKey('stories-episode-${set.episodes[index].id}'),
        set: set,
        episode: set.episodes[index],
        place: place?.episodeId == set.episodes[index].id ? place : null,
        i18n: i18n,
      ),
    );
    if (context.rdLayout != RdLayout.expanded) {
      return CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [...about, const SizedBox(height: 4)],
            ),
          ),
          episodes,
          SliverToBoxAdapter(child: SizedBox(height: end)),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 400,
          child: SingleChildScrollView(
            padding: EdgeInsets.only(bottom: end),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: about,
            ),
          ),
        ),
        const SizedBox(width: 18),
        Expanded(
          child: CustomScrollView(
            slivers: [
              episodes,
              SliverToBoxAdapter(child: SizedBox(height: end)),
            ],
          ),
        ),
      ],
    );
  }
}

class _About extends ConsumerWidget {
  const _About({
    required this.set,
    required this.place,
    required this.operators,
    required this.i18n,
  });

  final StorySet set;
  final StoryPlace? place;
  final StoryOperators operators;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    bool has(String toolId) => ref
        .watch(nexusToolsProvider)
        .any((tool) => tool.id == toolId && tool.available);

    // Some old collections have no event entry; a link to nothing helps no
    // one.
    final events =
        has(eventsTool.id) ? ref.watch(eventsDataProvider).valueOrNull : null;
    final eventId = events == null
        ? null
        : set.unreleasedSource == null
            ? eventOfStorySet(events, set)?.id
            : events.upcomingEvent(set.id)?.id;
    final galleryId = has(galleryTool.id) ? set.galleryId : null;
    final operator = operators.byId[set.operatorId];
    final entry = storyEntryOf(set, place);
    return RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (set.unreleasedSource case final source?)
            StorySourceNote(source: source, i18n: i18n),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              RdPill(
                label: storyChapterLabel(i18n, set) ??
                    i18n.t('stories.tab.${set.kind.name}'),
                color: RdColors.accentSoft,
                textColor: RdColors.accentText,
              ),
              for (final tag in set.tags) RdPill(label: tag),
              if (set.startTime case final time?)
                Text(
                  switch (set.unreleasedSource) {
                    null => i18n.t(
                        'stories.set.firstRun',
                        {'date': formatEventDate(time)},
                      ),
                    final source => i18n.t('stories.set.firstRunIn', {
                        'date': formatEventDate(time),
                        'source': source.toUpperCase(),
                      }),
                  },
                  style: RdText.small,
                ),
              Text(
                i18n.t('stories.episodes', {'count': set.episodes.length}),
                style: RdText.small,
              ),
            ],
          ),
          if (set.description.isNotEmpty)
            Text(
              set.description,
              style: const TextStyle(
                fontSize: 14,
                height: 1.6,
                color: RdColors.text,
              ),
            ),
          if (operator != null)
            Row(
              children: [
                ExcludeSemantics(
                  child: RdPortrait(
                    charId: operator.id,
                    name: operator.name,
                    size: 48,
                    radius: RdRadii.chip,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: StoryLinkRow(
                    key: const Key('stories-set-operator'),
                    label: operator.name,
                    note: i18n.t('stories.speaker.open'),
                    onTap: () => context.push(storyOperatorPath(operator.id)),
                  ),
                ),
              ],
            ),
          if (entry != null)
            RdButton(
              key: const Key('stories-set-read'),
              label: i18n.t('stories.resume.${entry.$2.key}'),
              icon: Icons.menu_book_outlined,
              variant: RdButtonVariant.primary,
              onPressed: () =>
                  context.push(storyEpisodePath(set.id, entry.$1.id)),
            ),
          if (eventId != null || galleryId != null)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (eventId != null)
                  RdButton(
                    key: const Key('stories-set-event'),
                    label: i18n.t('stories.set.event'),
                    icon: eventsTool.icon,
                    onPressed: () => context.push(eventPath(eventId)),
                  ),
                if (galleryId != null)
                  RdButton(
                    key: const Key('stories-set-gallery'),
                    label: i18n.t('stories.set.gallery'),
                    icon: galleryTool.icon,
                    onPressed: () => context.push(galleryGroupPath(galleryId)),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// The place of the set on its storyline and what is around it.
class _LineCard extends StatelessWidget {
  const _LineCard({
    required this.place,
    required this.data,
    required this.operators,
    required this.i18n,
  });

  final StorylinePlace place;
  final StoriesData data;
  final StoryOperators operators;
  final NexusI18n i18n;

  StorySet? _setAt(int index) => index < 0 || index >= place.line.steps.length
      ? null
      : data.set(place.line.steps[index].setId);

  @override
  Widget build(BuildContext context) {
    final (:line, :index) = place;
    final step = line.steps[index];
    final number = data.numberOf(place);
    return RdCard.tile(
      key: const Key('stories-set-line'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Row(
            children: [
              Expanded(child: RdHeading(line.name)),
              if (number != null) ...[
                const SizedBox(width: 8),
                Text(
                  i18n.t(
                    'stories.set.place',
                    {'index': number, 'count': data.countOn(line)},
                  ),
                  style: RdText.muted,
                ),
              ],
            ],
          ),
          if (line.independent)
            Text(i18n.t('stories.lines.independent'), style: RdText.small)
          else
            for (final (key, at) in [
              ('lineBefore', index - 1),
              ('lineAfter', index + 1),
            ])
              if (_setAt(at) case final set?)
                StoryLinkRow(
                  key: ValueKey('stories-set-$key'),
                  caption: i18n.t('stories.set.$key'),
                  label: set.name,
                  note: storySetLabel(i18n, set, operators),
                  badge: StorySourceBadge.inLine(i18n, set.unreleasedSource),
                  onTap: () => context.push(storySetPath(set.id)),
                ),
          if (step.before.isNotEmpty || step.after.isNotEmpty)
            StoryReadLinks(
              data: data,
              step: step,
              operators: operators,
              i18n: i18n,
            ),
          Text(i18n.t('stories.lines.note'), style: RdText.small),
        ],
      ),
    );
  }
}

class _Episode extends StatelessWidget {
  const _Episode({
    required this.set,
    required this.episode,
    required this.place,
    required this.i18n,
    super.key,
  });

  final StorySet set;
  final StoryEpisode episode;

  /// Where the set was left, when that is in this episode.
  final StoryPlace? place;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final place = this.place;
    return StoryTile(
      onTap: () => context.push(storyEpisodePath(set.id, episode.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(storyEpisodeTitle(set, episode), style: RdText.sectionTitle),
              if (episode.tag.isNotEmpty) RdPill(label: episode.tag),
              if (place != null)
                RdPill(
                  label: i18n.t(
                    'stories.episode.${place.finished ? 'finished' : 'current'}',
                  ),
                  color: RdColors.accentSoft,
                  textColor: RdColors.accentText,
                ),
            ],
          ),
          StorySynopsis(path: episode.info, source: set.unreleasedSource),
        ],
      ),
    );
  }
}
