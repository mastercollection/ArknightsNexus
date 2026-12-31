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
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/enemies/enemies_tool.dart';
import 'package:arknight_nexus/features/search/search_entry.dart';
import 'package:arknight_nexus/features/search/search_match.dart';
import 'package:arknight_nexus/features/search/sources/search_source.dart';
import 'package:arknight_nexus/features/search/sources/search_sources.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/features/tools/tool_registry.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/noop_app_logger.dart';
import '../../support/tool_test_support.dart';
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

/// The app's providers over [searchOverrides], with the enemy pages switched
/// on unless [tools] says otherwise. Packs a test does not [overrides] in are
/// not published.
ProviderContainer searchContainer({
  RegionSnapshot? snapshot,
  List<Override> overrides = const [],
  List<NexusTool>? tools,
  UserData userData = const UserData(),
  RegionCode region = RegionCode.kr,
}) {
  final container = ProviderContainer(
    overrides: [
      regionProvider.overrideWith((ref) => region),
      appLoggerProvider.overrideWithValue(NoopAppLogger()),
      packServiceProvider.overrideWithValue(FakePackService()),
      userDataServiceProvider.overrideWithValue(
        UserDataService(HomeMemoryUserDataRepository(userData)),
      ),
      nexusToolsProvider.overrideWithValue(
        tools ?? [fakeTool(enemiesTool.id)],
      ),
      ...searchOverrides(snapshot: snapshot ?? _fixture),
      ...overrides,
    ],
  );
  addTearDown(container.dispose);
  return container;
}

final _fixture = searchFixture();

/// What the source [sourceId] finds for [text], in its order.
Future<List<SearchHit>> searchHits(
  ProviderContainer container,
  String sourceId,
  String text,
) async {
  final provider = searchResultsProvider(
    (sourceId: sourceId, needle: searchFold(text)),
  );
  final subscription = container.listen(provider, (_, __) {});
  addTearDown(subscription.close);
  // What a source reads on the side (skill names, zone names) may arrive
  // after its first answer.
  var result = await container.read(provider.future);
  for (var turn = 0; turn < 5; turn++) {
    await Future<void>.delayed(Duration.zero);
    result = await container.read(provider.future);
  }
  return result;
}

List<String> hitIds(List<SearchHit> hits) => [for (final hit in hits) hit.id];
