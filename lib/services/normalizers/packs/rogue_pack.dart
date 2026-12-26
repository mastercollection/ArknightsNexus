import '../../../core/errors/app_failure.dart';
import '../../../domain/packs/pack_spec.dart';
import '../../../domain/packs/rogue.dart';
import '../../../domain/packs/rogue_events.dart';
import '../../../domain/packs/rogue_guide.dart';
import '../../../raw_models/rogue_topic_table.dart';
import 'rogue/rogue_events_normalizer.dart';
import 'rogue/rogue_guide_normalizer.dart';
import 'rogue/rogue_theme.dart';

/// The themes of a region; see [RogueIndex].
const roguePack = RoguePackSpec();

/// The guide of each theme, one shard per theme id.
const rogueGuidePack = RogueGuidePackSpec();

/// The encounters of each theme, one shard per theme id. They are most of
/// the text, and only their own pages read them.
const rogueEventsPack = RogueEventsPackSpec();

const _topicTable = 'roguelike_topic_table.json';

final class RoguePackSpec extends PackSpec<RogueIndex> {
  const RoguePackSpec();

  @override
  String get id => 'rogue';

  @override
  int get formatVersion => 1;

  @override
  List<String> get tables => const [_topicTable];

  @override
  Map<String, RogueIndex> normalize(PackInput input) {
    final topics = <RogueTopic>[];
    for (final (topic, theme) in _themesOf(input)) {
      final events = normalizeRogueEvents(theme);
      final guide = normalizeRogueGuide(theme, events);
      topics.add(
        RogueTopic(
          id: topic.id,
          name: topic.name,
          line: topic.line,
          startAt: topic.startTime,
          counts: RogueCounts(
            operations: guide.operations.length,
            relics: guide.relics.length,
            // The versions of an encounter share its title.
            events: {for (final event in events.events) event.title}.length,
            squads: guide.squads.length,
            endings: guide.endings.length,
          ),
        ),
      );
    }
    topics.sort((a, b) => b.startAt.compareTo(a.startAt));
    return {'': RogueIndex(topics: topics)};
  }

  @override
  Map<String, Object?> encode(RogueIndex data) => data.toJson();

  @override
  RogueIndex decode(Map<String, Object?> json) => RogueIndex.fromJson(json);
}

final class RogueGuidePackSpec extends PackSpec<RogueGuide> {
  const RogueGuidePackSpec();

  @override
  String get id => 'rogue_guide';

  @override
  int get formatVersion => 1;

  @override
  List<String> get tables => const [_topicTable];

  @override
  Map<String, RogueGuide> normalize(PackInput input) => {
        for (final (topic, theme) in _themesOf(input))
          topic.id: normalizeRogueGuide(theme, normalizeRogueEvents(theme)),
      };

  @override
  Map<String, Object?> encode(RogueGuide data) => data.toJson();

  @override
  RogueGuide decode(Map<String, Object?> json) => RogueGuide.fromJson(json);
}

final class RogueEventsPackSpec extends PackSpec<RogueEvents> {
  const RogueEventsPackSpec();

  @override
  String get id => 'rogue_events';

  @override
  int get formatVersion => 1;

  @override
  List<String> get tables => const [_topicTable];

  @override
  Map<String, RogueEvents> normalize(PackInput input) => {
        for (final (topic, theme) in _themesOf(input))
          topic.id: normalizeRogueEvents(theme),
      };

  @override
  Map<String, Object?> encode(RogueEvents data) => data.toJson();

  @override
  RogueEvents decode(Map<String, Object?> json) => RogueEvents.fromJson(json);
}

/// Every theme that has its details, in the table's order. A theme the table
/// only announces has nothing to guide through.
List<(RawRogueTopic, RogueTheme)> _themesOf(PackInput input) {
  final json = input.tables[_topicTable];
  if (json == null) {
    throw const ParseFailure('Missing table', source: _topicTable);
  }
  final table = RawRogueTable.fromJson(json);
  if (table.topics.isEmpty || table.details.isEmpty) {
    throw const ParseFailure('No themes', source: _topicTable);
  }
  return [
    for (final topic in table.topics)
      if (topic.id.isNotEmpty)
        if (table.details[topic.id] case final detail?)
          (topic, RogueTheme(detail)),
  ];
}
