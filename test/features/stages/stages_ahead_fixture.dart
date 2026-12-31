import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/domain/packs/preview.dart';
import 'package:arknight_nexus/domain/stage.dart';

/// `fixtures/stages_ahead_kr.json`: stages CN has and KR lacks, with their
/// events and an item, cut from the packs of KR; `enStages` is what TW lacks
/// and EN has. The rewards and briefings of all but DS-1 are left out.
class StagesAheadFixture {
  StagesAheadFixture._(this._json);

  factory StagesAheadFixture.read() => StagesAheadFixture._(
        jsonDecode(
          File('test/features/stages/fixtures/stages_ahead_kr.json')
              .readAsStringSync(),
        ) as Map<String, Object?>,
      );

  final Map<String, Object?> _json;

  List<T> _rows<T>(String key, T Function(Map<String, Object?> json) parse) => [
        for (final row in _json[key]! as List)
          parse(row as Map<String, Object?>),
      ];

  late final List<StageSummary> stages = _rows('stages', StageSummary.fromJson);
  late final List<StageSummary> enStages =
      _rows('enStages', StageSummary.fromJson);
  late final List<ItemEntry> items = _rows('items', ItemEntry.fromJson);
  late final List<UpcomingEvent> upcoming =
      _rows('upcoming', UpcomingEvent.fromJson);

  /// The `stages` shard.
  late final PreviewData data = PreviewData(
    bySource: {
      'en': const PreviewContent(),
      'cn': PreviewContent(stages: stages),
    },
  );
}
