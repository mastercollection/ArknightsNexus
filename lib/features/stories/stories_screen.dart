import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/stories.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/chapter_label.dart';
import '../shared/region_async.dart';
import 'stories_controller.dart';
import 'stories_filter.dart';
import 'stories_format.dart';
import 'stories_providers.dart';
import 'stories_tool.dart';
import 'stories_widgets.dart';
import 'storylines_view.dart';

/// `/tools/stories`: the story archive by kind of set, the game's storylines,
/// and a search over sets and episodes.
class StoriesScreen extends ConsumerStatefulWidget {
  const StoriesScreen({super.key});

  static const routeName = 'stories';

  @override
  ConsumerState<StoriesScreen> createState() => _StoriesScreenState();
}

class _StoriesScreenState extends ConsumerState<StoriesScreen> {
  final _query = TextEditingController();

  /// Null for the storylines.
  StoryKind? _tab = StoryKind.main;

  /// The opened storylines; null until the reader opens or closes one, with
  /// the first one open.
  Set<String>? _lines;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final data = ref.watch(storiesDataProvider).orLoading;
    final searching = _query.text.trim().isNotEmpty;
    return RdToolPage(
      title: i18n.t(storiesTool.titleKey),
      backTooltip: i18n.t('kit.back'),
      scrollable: false,
      headerBottom: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          RdSearchField(
            key: const Key('stories-search'),
            controller: _query,
            hintText: i18n.t('stories.search.hint'),
            onChanged: (_) => setState(() {}),
          ),
          // A search goes through all of them.
          if (!searching) ...[
            const SizedBox(height: 10),
            _Tabs(
              data: data.valueOrNull,
              selected: _tab,
              i18n: i18n,
              onSelected: (tab) => setState(() => _tab = tab),
            ),
          ],
        ],
      ),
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
        data: (data) => _list(data, i18n, searching: searching),
      ),
    );
  }

  Widget _list(StoriesData data, NexusI18n i18n, {required bool searching}) {
    final operators =
        ref.watch(storyOperatorsProvider).valueOrNull ?? StoryOperators.empty;
    final List<Widget> slivers;
    if (searching) {
      slivers = _results(data, operators, i18n);
    } else {
      slivers = [
        SliverToBoxAdapter(child: _Resume(data: data, operators: operators)),
        ..._tabSlivers(data, operators, i18n),
      ];
    }
    return CustomScrollView(
      key: PageStorageKey('stories-${searching ? 'search' : _tab?.name}'),
      slivers: [
        ...slivers,
        SliverToBoxAdapter(
          child: SizedBox(height: rdPagePadding(context).bottom),
        ),
      ],
    );
  }

  List<Widget> _tabSlivers(
    StoriesData data,
    StoryOperators operators,
    NexusI18n i18n,
  ) {
    final tab = _tab;
    if (tab == null ? data.storylines.isEmpty : data.ofKind(tab).isEmpty) {
      return [_empty(i18n.t('stories.empty'))];
    }
    if (tab == null) {
      final open = _lines ?? {data.storylines.first.id};
      return [
        StorylinesSliver(
          data: data,
          operators: operators,
          i18n: i18n,
          open: open,
          onToggle: (id) => setState(() {
            _lines =
                open.contains(id) ? ({...open}..remove(id)) : {...open, id};
          }),
        ),
      ];
    }
    return [
      _cards(
        data,
        [
          for (final set in storySetsOf(data, tab, operators))
            (set: set, episodes: const []),
        ],
        operators,
        i18n,
      ),
    ];
  }

  List<Widget> _results(
    StoriesData data,
    StoryOperators operators,
    NexusI18n i18n,
  ) {
    final slivers = <Widget>[];
    for (final kind in StoryKind.values) {
      final found = searchStories(
        storySetsOf(data, kind, operators),
        _query.text,
        operators,
        chapterNames: (chapter) => chapterNames(i18n, chapter),
      );
      if (found.isEmpty) {
        continue;
      }
      slivers
        ..add(
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.only(
                top: slivers.isEmpty ? 0 : 24,
                bottom: 10,
              ),
              child: RdHeading(i18n.t('stories.tab.${kind.name}')),
            ),
          ),
        )
        ..add(_cards(data, found, operators, i18n));
    }
    return slivers.isEmpty ? [_empty(i18n.t('stories.search.none'))] : slivers;
  }

  Widget _cards(
    StoriesData data,
    List<StoryMatch> matches,
    StoryOperators operators,
    NexusI18n i18n,
  ) {
    return StorySliverGrid(
      count: matches.length,
      itemBuilder: (_, index) {
        final (:set, :episodes) = matches[index];
        return StorySetCard(
          key: ValueKey('stories-set-${set.id}'),
          set: set,
          found: episodes,
          operators: operators,
          lineName: set.kind == StoryKind.main
              ? null
              : data.placeOf(set.id)?.line.name,
          i18n: i18n,
        );
      },
    );
  }

  Widget _empty(String title) => SliverToBoxAdapter(
        child: RdStatePanel(kind: RdStateKind.empty, title: title),
      );
}

class _Tabs extends StatelessWidget {
  const _Tabs({
    required this.data,
    required this.selected,
    required this.i18n,
    required this.onSelected,
  });

  final StoriesData? data;
  final StoryKind? selected;
  final NexusI18n i18n;
  final ValueChanged<StoryKind?> onSelected;

  @override
  Widget build(BuildContext context) {
    final data = this.data;
    return RdScrollStrip(
      background: RdColors.surface1,
      scrollKey: const Key('stories-tabs'),
      child: Row(
        spacing: 6,
        children: [
          for (final tab in [...StoryKind.values, null])
            RdChip(
              key: ValueKey('stories-tab-${tab?.name ?? 'lines'}'),
              label: i18n.t('stories.tab.${tab?.name ?? 'lines'}'),
              selected: tab == selected,
              height: 40,
              trailing: data == null
                  ? null
                  : Text(
                      '${tab == null ? data.storylines.length : data.ofKind(tab).length}',
                      style: RdText.small,
                    ),
              onPressed: () => onSelected(tab),
            ),
        ],
      ),
    );
  }
}

/// The set read last, with the way back into it.
class _Resume extends ConsumerWidget {
  const _Resume({required this.data, required this.operators});

  final StoriesData data;
  final StoryOperators operators;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final places = ref.watch(
      storiesControllerProvider.select((stories) => stories.state.places),
    );
    // Another region may have been read further.
    final set = [
      for (final id in places.keys)
        if (data.set(id) case final set?) set,
    ].lastOrNull;
    final entry = set == null ? null : storyEntryOf(set, places[set.id]);
    if (set == null || entry == null || entry.$2 == StoryEntry.start) {
      return const SizedBox.shrink();
    }
    final (episode, how) = entry;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: StoryTile(
        key: const Key('stories-resume'),
        color: RdColors.accentSoft,
        onTap: () => context.push(storyEpisodePath(set.id, episode.id)),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 3,
                children: [
                  Text(
                    '${i18n.t('stories.resume.last')} · ${set.name}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: RdColors.accentText,
                    ),
                  ),
                  Text(
                    [
                      storyEpisodeTitle(set, episode),
                      if (episode.tag.isNotEmpty) episode.tag,
                    ].join(' · '),
                    style: RdText.sectionTitle,
                  ),
                  Text(
                    i18n.t('stories.resume.${how.key}'),
                    style: const TextStyle(fontSize: 13, color: RdColors.link),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: RdColors.link),
          ],
        ),
      ),
    );
  }
}
