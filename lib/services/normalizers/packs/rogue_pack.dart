import '../../../data_sources/region_code.dart';
import '../../../domain/packs/pack_spec.dart';
import '../../../domain/packs/rogue.dart';
import '../../../domain/packs/rogue_events.dart';
import '../../../domain/packs/rogue_guide.dart';
import 'rogue/rogue_ahead.dart';
import 'rogue/rogue_events_normalizer.dart';
import 'rogue/rogue_guide_normalizer.dart';
import 'rogue/rogue_themes.dart';

/// The themes of a region; see [RogueIndex].
const roguePack = RoguePackSpec();

/// The guide of each theme, one shard per theme id.
const rogueGuidePack = RogueGuidePackSpec();

/// The encounters of each theme, one shard per theme id. They are most of
/// the text, and only their own pages read them.
const rogueEventsPack = RogueEventsPackSpec();

final class RoguePackSpec extends PackSpec<RogueIndex> {
  const RoguePackSpec();

  @override
  String get id => 'rogue';

  @override
  int get formatVersion => 1;

  // 2: growth per floor, pictures and what the regions ahead add.
  // 3: texts without space around them.
  @override
  int get buildRevision => 3;

  @override
  List<String> get tables => const [rogueTopicTable];

  @override
  List<RegionCode> sourceRegions(RegionCode region) => aheadRegionsOf(region);

  @override
  Map<String, RogueIndex> normalize(PackInput input) {
    final topics = <RogueTopic>[];
    for (final (:topic, :theme, :ahead) in rogueThemesOf(input)) {
      final ownEvents = normalizeRogueEvents(theme);
      final own = normalizeRogueGuide(theme, ownEvents);
      final counts = _countsOf(own, ownEvents);
      final added = <String, RogueCounts>{};
      var total = counts;
      for (var i = 0; i < ahead.length; i++) {
        final sources = ahead.sublist(0, i + 1);
        final withSource = _countsOf(
          mergeRogueGuide(own, theme, sources),
          normalizeRogueEvents(theme, ahead: sources),
        );
        if (withSource - total case final more when !more.isEmpty) {
          added[ahead[i].source] = more;
        }
        total = withSource;
      }
      topics.add(
        RogueTopic(
          id: topic.id,
          name: topic.name,
          line: topic.line,
          startAt: topic.startTime,
          counts: counts,
          ahead: added,
        ),
      );
    }
    topics.sort((a, b) => b.startAt.compareTo(a.startAt));
    return {'': RogueIndex(topics: topics)};
  }

  static RogueCounts _countsOf(RogueGuide guide, RogueEvents events) =>
      RogueCounts(
        operations: guide.operations.length,
        relics: guide.relics.length,
        // The versions of an encounter share its title.
        events: {for (final event in events.events) event.title}.length,
        squads: guide.squads.length,
        endings: guide.endings.length,
      );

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

  // 2: growth per floor, pictures and what the regions ahead add.
  // 3: texts without space around them and new levels of known squads.
  @override
  int get buildRevision => 3;

  @override
  List<String> get tables => const [rogueTopicTable];

  @override
  List<RegionCode> sourceRegions(RegionCode region) => aheadRegionsOf(region);

  @override
  Map<String, RogueGuide> normalize(PackInput input) => {
        for (final (:topic, :theme, :ahead) in rogueThemesOf(input))
          topic.id: mergeRogueGuide(
            normalizeRogueGuide(theme, normalizeRogueEvents(theme)),
            theme,
            ahead,
          ),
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

  // 2: growth per floor, pictures and what the regions ahead add.
  // 3: texts without space around them.
  @override
  int get buildRevision => 3;

  @override
  List<String> get tables => const [rogueTopicTable];

  @override
  List<RegionCode> sourceRegions(RegionCode region) => aheadRegionsOf(region);

  @override
  Map<String, RogueEvents> normalize(PackInput input) => {
        for (final (:topic, :theme, :ahead) in rogueThemesOf(input))
          topic.id: normalizeRogueEvents(theme, ahead: ahead),
      };

  @override
  Map<String, Object?> encode(RogueEvents data) => data.toJson();

  @override
  RogueEvents decode(Map<String, Object?> json) => RogueEvents.fromJson(json);
}
