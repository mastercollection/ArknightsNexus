import '../../../../core/errors/app_failure.dart';
import '../../../../domain/packs/pack_spec.dart';
import '../../../../raw_models/rogue_topic_table.dart';
import 'rogue_theme.dart';

const rogueTopicTable = 'roguelike_topic_table.json';

/// A theme of the region, and the same theme in the regions that are ahead.
typedef RogueThemeInput = ({
  RawRogueTopic topic,
  RogueTheme theme,
  List<RogueAheadTheme> ahead,
});

/// Every theme that has its details, in the table's order. A theme the table
/// only announces has nothing to guide through, and one that only a region
/// ahead has is not the region's.
List<RogueThemeInput> rogueThemesOf(PackInput input) {
  final json = input.tables[rogueTopicTable];
  if (json == null) {
    throw const ParseFailure('Missing table', source: rogueTopicTable);
  }
  final table = RawRogueTable.fromJson(json);
  if (table.topics.isEmpty || table.details.isEmpty) {
    throw const ParseFailure('No themes', source: rogueTopicTable);
  }
  final sources = {
    for (final MapEntry(key: region, value: source) in input.sources.entries)
      if (source.tables[rogueTopicTable] case final json?)
        region.name: RawRogueTable.fromJson(json).details,
  };
  return [
    for (final topic in table.topics)
      if (topic.id.isNotEmpty)
        if (table.details[topic.id] case final detail?)
          (
            topic: topic,
            theme: RogueTheme(detail),
            ahead: [
              for (final MapEntry(key: source, value: details)
                  in sources.entries)
                if (details[topic.id] case final detail?)
                  (source: source, theme: RogueTheme(detail)),
            ],
          ),
  ];
}
