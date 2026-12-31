import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';
import 'stories_screen.dart';
import 'story_reader_screen.dart';
import 'story_set_screen.dart';

const storiesTool = NexusTool(
  id: 'stories',
  slug: 'stories',
  group: NexusToolGroup.reference,
  icon: Icons.menu_book_outlined,
  routes: storiesRoutes,
  available: true,
  order: 40,
);

/// Routes under `/tools/stories`, written with absolute paths like the routes
/// in `router.dart`.
List<RouteBase> storiesRoutes(NexusPageBuilder page) => [
      GoRoute(
        path: '/tools/stories',
        name: StoriesScreen.routeName,
        pageBuilder: (context, state) => page(state, const StoriesScreen()),
      ),
      GoRoute(
        path: '/tools/stories/:setId',
        name: StorySetScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          StorySetScreen(setId: state.pathParameters['setId']!),
        ),
      ),
      GoRoute(
        path: '/tools/stories/:setId/:episodeId',
        name: StoryReaderScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          StoryReaderScreen(
            setId: state.pathParameters['setId']!,
            episodeId: state.pathParameters['episodeId']!,
          ),
        ),
      ),
    ];

/// A set of episodes: a chapter, an event or an operator's story.
String storySetPath(String setId) =>
    '/tools/stories/${Uri.encodeComponent(setId)}';

/// An episode in the reader, by [storyEpisodeIdOf] its script.
String storyEpisodePath(String setId, String episodeId) =>
    '${storySetPath(setId)}/${Uri.encodeComponent(episodeId)}';

/// The id of the episode whose script is [storyTxt]: its last segment
/// (`obt/main/level_main_14-20_beg` gives `level_main_14-20_beg`), which is
/// unique over all episodes.
String storyEpisodeIdOf(String storyTxt) => storyTxt.split('/').last;
