import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';
import 'event_detail_screen.dart';
import 'events_screen.dart';

const eventsTool = NexusTool(
  id: 'events',
  slug: 'events',
  group: NexusToolGroup.reference,
  icon: Icons.event_outlined,
  routes: eventsRoutes,
  available: true,
  order: 20,
);

/// Routes under `/tools/events`, written with absolute paths like the routes
/// in `router.dart`.
List<RouteBase> eventsRoutes(NexusPageBuilder page) => [
      GoRoute(
        path: '/tools/events',
        name: EventsScreen.routeName,
        pageBuilder: (context, state) => page(state, const EventsScreen()),
      ),
      GoRoute(
        path: '/tools/events/:eventId',
        name: EventDetailScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          EventDetailScreen(eventId: state.pathParameters['eventId']!),
        ),
      ),
    ];

/// Detail page of one event.
String eventPath(String eventId) =>
    '/tools/events/${Uri.encodeComponent(eventId)}';
