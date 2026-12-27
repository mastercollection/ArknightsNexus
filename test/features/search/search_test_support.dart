import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/region_reference.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/search/search_entry.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../home/home_test_support.dart';

/// `fixtures/search_kr.json`: 13 operators, 21 items, 19 stages and 10
/// enemies cut from the KR snapshot. Texts the search does not read are
/// shortened or empty.
///
/// `罗兰` is not released in KR. Three items share the name
/// '헤드헌팅 데이터 계약', and `TN-1` is one boss stage in three versions.
RegionSnapshot searchFixture() {
  final json = jsonDecode(
    File('test/features/search/fixtures/search_kr.json').readAsStringSync(),
  ) as Map<String, Object?>;
  List<T> rows<T>(String key, T Function(Map<String, Object?> json) parse) => [
        for (final row in json[key]! as List)
          parse(Map<String, Object?>.from(row as Map)),
      ];
  return RegionSnapshot(
    schemaVersionValue: RegionSnapshot.schemaVersion,
    region: RegionCode.kr,
    sourceRevision: 'test',
    sourceVersion: const DataVersion(versionControl: '1.0.0'),
    fetchedAt: DateTime.utc(2026),
    operators: rows('operators', OperatorDetail.fromJson),
    items: rows('items', ItemEntry.fromJson),
    stages: rows('stages', StageSummary.fromJson),
    enemies: rows('enemies', EnemyEntry.fromJson),
    reference: RegionReference(
      races: Map<String, String>.from(json['races']! as Map),
    ),
  );
}

/// The fixture as the region's data, for `pumpTool`, with the real palette
/// switched on.
List<Override> searchOverrides({
  RegionSnapshot? snapshot,
  HomeMemoryUserDataRepository? userData,
}) {
  final data = snapshot ?? searchFixture();
  return [
    searchEnabledProvider.overrideWithValue(true),
    regionSnapshotOfProvider.overrideWith((ref, _) async => data),
    operatorServiceProvider.overrideWithValue(
      HomeFakeOperatorService(
        summaries: [
          for (final operator in data.operators)
            OperatorSummary.fromJson(operator.toJson()),
        ],
      ),
    ),
  ];
}

/// The two windows every screen has to work in.
const searchTestSizes = [
  ('390x844', Size(390, 844)),
  ('1440x900', Size(1440, 900)),
];

/// The ids of the hit rows on screen, as `<source>-<id>`, top to bottom.
List<String> shownHits(WidgetTester tester, {String group = 'hit'}) {
  final prefix = 'search-$group-';
  final rows = find.byWidgetPredicate((widget) {
    final key = widget.key;
    return key is ValueKey<String> && key.value.startsWith(prefix);
  }).evaluate();
  return [
    for (final row in rows)
      (row.widget.key! as ValueKey<String>).value.substring(prefix.length),
  ];
}
