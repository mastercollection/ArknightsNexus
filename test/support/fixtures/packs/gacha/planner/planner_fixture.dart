import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/domain/packs/events.dart';

/// Twelve KR events of 2026 and five that only CN had, cut from the `events`
/// pack built of the real tables: the sign-in events with orundum, permits
/// and tickets, the events that opened with a collaboration banner, and
/// their names, dates and kinds. Stages and texts are left out.
EventsData plannerFixtureEvents() => EventsData.fromJson(
      jsonDecode(
        File('test/support/fixtures/packs/gacha/planner/events_kr.json')
            .readAsStringSync(),
      ) as Map<String, Object?>,
    );
