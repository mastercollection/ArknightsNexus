import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/domain/penguin_matrix.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/services/farming_service.dart';

/// `fixtures/stage_lists_kr.json`: stages of every category with the events,
/// items and measured drops that belong to them, cut from the KR tables.
/// `fixtures/stage_records_kr.json` ([StageListsFixture.records]) is the
/// same of event stages whose permanent record is open, with what the
/// record costs and gives.
class StageListsFixture {
  StageListsFixture._({
    required this.stages,
    required this.events,
    required this.items,
    required this.matrix,
  });

  factory StageListsFixture.read() =>
      StageListsFixture._from('stage_lists_kr.json');

  factory StageListsFixture.records() =>
      StageListsFixture._from('stage_records_kr.json');

  factory StageListsFixture._from(String file) {
    final json = jsonDecode(
      File('test/features/stages/fixtures/$file').readAsStringSync(),
    ) as Map<String, Object?>;
    List<Map<String, Object?>> list(String key) =>
        (json[key]! as List).cast<Map<String, Object?>>();
    return StageListsFixture._(
      stages: [
        for (final stage in list('stages')) StageSummary.fromJson(stage),
      ],
      events: EventsData.fromJson(json['events']! as Map<String, Object?>),
      items: [
        for (final item in list('items'))
          ItemEntry.fromJson({
            'description': '',
            'usage': '',
            'obtainApproach': '',
            ...item,
          }),
      ],
      matrix: PenguinMatrix.fromApiBody(
        jsonEncode({'matrix': json['matrix']}),
        server: PenguinServer.kr,
        fetchedAt: now,
      ),
    );
  }

  /// A moment at which the drop periods of the matrix run: the winter of
  /// 2026, before the record of act43side opens.
  static final now = DateTime.utc(2026, 12, 26, 3);
  static final nowSeconds = now.millisecondsSinceEpoch ~/ 1000;

  final List<StageSummary> stages;
  final EventsData events;
  final List<ItemEntry> items;
  final PenguinMatrix matrix;

  StageSummary stage(String stageId) =>
      stages.singleWhere((stage) => stage.stageId == stageId);

  FarmingTable table({bool withMatrix = true, EventsData? events}) =>
      FarmingTable(
        region: RegionCode.kr,
        items: items,
        stages: stages,
        matrix: withMatrix ? matrix : null,
        events: events ?? this.events,
        now: now,
      );
}
