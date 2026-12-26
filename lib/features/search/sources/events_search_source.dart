import 'package:flutter/material.dart';

import 'search_source.dart';

/// Events by name. W3-EVENTS2 builds this source.
class EventsSearchSource extends UnavailableSearchSource {
  const EventsSearchSource();

  @override
  String get id => 'events';

  @override
  String get titleKey => 'events.tool.title';

  @override
  IconData get icon => Icons.event_outlined;
}
