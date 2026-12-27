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
import 'story_source.dart';
import 'storylines_view.dart';

/// `/tools/stories`: the story archive by kind of set, the game's storylines,
/// and a search over sets and episodes.
class StoriesScreen extends ConsumerStatefulWidget {
  const StoriesScreen({super.key});

  static const routeName = 'stories';

  @override
  ConsumerState<StoriesScreen> createState() => _StoriesScreenState();
}

/// What the page lists.
enum _Tab {
  main(StoryKind.main),
  event(StoryKind.event),
  mini(StoryKind.mini),
  record(StoryKind.record),

  /// The storylines.
  lines(),

  /// What only the regions ahead have.
  ahead();

  const _Tab([this.kind]);

  final StoryKind? kind;

  /// The number in the chip: how many of them the region has, and for
  /// [ahead] how many it lacks.
  int countOf(StoriesData data) => switch (this) {
        lines => data.storylines.length,
        ahead => data.ahead.length,
        _ => data.ofKind(kind!).length,
      };
}

class _StoriesScreenState extends ConsumerState<StoriesScreen> {
  final _query = TextEditingController();

  _Tab _selected = _Tab.main;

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
    final tabs = [
      for (final tab in _Tab.values)
        // Another region or the setting can take the last one away.
        if (tab != _Tab.ahead || (data.valueOrNull?.ahead.isNotEmpty ?? false))
          tab,
    ];
    final tab = tabs.contains(_selected) ? _selected : _Tab.main;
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
              tabs: tabs,
              selected: tab,
              i18n: i18n,
              onSelected: (tab) => setState(() => _selected = tab),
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
        data: (data) => _list(data, i18n, tab: searching ? null : tab),
      ),
    );
  }

  /// The list of [tab], or what the search finds when that is null.
  Widget _list(StoriesData data, NexusI18n i18n, {required _Tab? tab}) {
    final operators =
        ref.watch(storyOperatorsProvider).valueOrNull ?? StoryOperators.empty;
    final List<Widget> slivers;
    if (tab == null) {
      slivers = _results(data, operators, i18n);
    } else {
      slivers = [
        SliverToBoxAdapter(child: _Resume(data: data, operators: operators)),
        ..._tabSlivers(tab, data, operators, i18n),
      ];
    }
    return CustomScrollView(
      key: PageStorageKey('stories-${tab?.name ?? 'search'}'),
      slivers: [
        ...slivers,
        SliverToBoxAdapter(
          child: SizedBox(height: rdPagePadding(context).bottom),
        ),
      ],
    );
  }

  List<Widget> _tabSlivers(
    _Tab tab,
    StoriesData data,
    StoryOperators operators,
    NexusI18n i18n,
  ) {
    if (tab.countOf(data) == 0) {
      return [_empty(i18n.t('stories.empty'))];
    }
    if (tab == _Tab.ahead) {
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: RdNotice(text: i18n.t('stories.ahead.note')),
          ),
        ),
        ..._byKind(
            i18n,
            data,
            operators,
            (kind) => [
                  for (final set in data.ahead)
                    if (set.kind == kind)
                      (
                        set: set,
                        episodes: const [],
                      ),
                ]),
      ];
    }
    final kind = tab.kind;
    if (kind == null) {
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
          for (final set in storySetsOf(data, kind, operators))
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
    final slivers = _byKind(
      i18n,
      data,
      operators,
      (kind) => searchStories(
        [
          ...storySetsOf(data, kind, operators),
          for (final set in data.ahead)
            if (set.kind == kind) set,
        ],
        _query.text,
        operators,
        chapterNames: (chapter) => chapterNames(i18n, chapter),
      ),
    );
    return slivers.isEmpty ? [_empty(i18n.t('stories.search.none'))] : slivers;
  }

  /// The sets of every kind that has some, under its name.
  List<Widget> _byKind(
    NexusI18n i18n,
    StoriesData data,
    StoryOperators operators,
    List<StoryMatch> Function(StoryKind kind) setsOf,
  ) {
    final slivers = <Widget>[];
    for (final kind in StoryKind.values) {
      final sets = setsOf(kind);
      if (sets.isEmpty) {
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
        ..add(_cards(data, sets, operators, i18n));
    }
    return slivers;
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
    required this.tabs,
    required this.selected,
    required this.i18n,
    required this.onSelected,
  });

  final StoriesData? data;
  final List<_Tab> tabs;
  final _Tab selected;
  final NexusI18n i18n;
  final ValueChanged<_Tab> onSelected;

  @override
  Widget build(BuildContext context) {
    final data = this.data;
    return RdScrollStrip(
      background: RdColors.surface1,
      scrollKey: const Key('stories-tabs'),
      child: Row(
        spacing: 6,
        children: [
          for (final tab in tabs)
            RdChip(
              key: ValueKey('stories-tab-${tab.name}'),
              label: i18n.t('stories.tab.${tab.name}'),
              selected: tab == selected,
              height: 40,
              trailing: data == null
                  ? null
                  : Text('${tab.countOf(data)}', style: RdText.small),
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
                  if (StorySourceBadge.inLine(i18n, set.unreleasedSource)
                      case final badge?)
                    badge,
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
