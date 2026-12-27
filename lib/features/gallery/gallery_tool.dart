import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';
import 'gallery_group_screen.dart';
import 'gallery_screen.dart';

const galleryTool = NexusTool(
  id: 'gallery',
  slug: 'gallery',
  group: NexusToolGroup.reference,
  icon: Icons.photo_library_outlined,
  available: true,
  routes: galleryRoutes,
  order: 50,
);

/// Routes under `/tools/gallery`, written with absolute paths like the routes
/// in `router.dart`.
List<RouteBase> galleryRoutes(NexusPageBuilder page) => [
      GoRoute(
        path: '/tools/gallery',
        name: GalleryScreen.routeName,
        pageBuilder: (context, state) => page(state, const GalleryScreen()),
      ),
      GoRoute(
        path: '/tools/gallery/:groupId',
        name: GalleryGroupScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          GalleryGroupScreen(groupId: state.pathParameters['groupId']!),
        ),
      ),
    ];

/// The illustrations of one group.
String galleryGroupPath(String groupId) =>
    '/tools/gallery/${Uri.encodeComponent(groupId)}';
