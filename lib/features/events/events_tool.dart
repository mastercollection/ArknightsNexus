import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../tools/nexus_tool.dart';

const eventsTool = NexusTool(
  id: 'events',
  slug: 'events',
  group: NexusToolGroup.reference,
  icon: Icons.event_outlined,
  routes: eventsRoutes,
  order: 20,
);

/// Routes under `/tools/events`, written with absolute paths like the routes
/// in `router.dart`. The stub has none.
List<RouteBase> eventsRoutes(NexusPageBuilder page) => const [];

/// Detail page of one event.
String eventPath(String eventId) =>
    '/tools/events/${Uri.encodeComponent(eventId)}';
