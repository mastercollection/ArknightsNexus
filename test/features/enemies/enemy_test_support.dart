import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/packs/preview.dart';
import 'package:arknight_nexus/domain/region_reference.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/services/enemy_service.dart';
import 'package:arknight_nexus/services/normalizers/packs/preview_pack.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../home/home_test_support.dart';

/// `fixtures/enemies_kr.json`: 26 real enemies cut from the KR snapshot,
/// with the race names, the grade rows and the battle terms they use.
///
/// 23 of them are in the archive. Two are there for their size:
/// `enemy_1587_ubbplwq` has raw values of over 80 characters and
/// `enemy_9018_actrpa` an HP of 2,500,000. `enemy_10082_mpweak` is hidden there,
/// `enemy_7502_rslm` and `enemy_1324_wdsdw` have no place in it.
class EnemyFixture {
  EnemyFixture._(this.enemies, this.reference, this.terms, this.termNames);

  factory EnemyFixture.load() {
    final json = jsonDecode(
      File('test/features/enemies/fixtures/enemies_kr.json').readAsStringSync(),
    ) as Map<String, Object?>;
    return EnemyFixture._(
      [
        for (final enemy in json['enemies']! as List)
          EnemyEntry.fromJson(Map<String, Object?>.from(enemy as Map)),
      ],
      RegionReference.fromJson(json['reference']),
      Map<String, String>.from(json['terms']! as Map),
      Map<String, String>.from(json['termNames']! as Map),
    );
  }

  final List<EnemyEntry> enemies;
  final RegionReference reference;
  final Map<String, String> terms;
  final Map<String, String> termNames;

  EnemyCodex get codex => EnemyCodex.build(enemies, reference);

  EnemyEntry enemy(String id) =>
      enemies.firstWhere((enemy) => enemy.enemyId == id);

  /// A snapshot with nothing but the fixture's blocks. The fixture is older
  /// than the mark of an enemy that does not count: [notCounted] sets it.
  RegionSnapshot snapshot({
    RegionCode region = RegionCode.kr,
    Set<String> notCounted = const {},
  }) {
    return RegionSnapshot(
      schemaVersionValue: RegionSnapshot.schemaVersion,
      region: region,
      sourceRevision: 'test',
      sourceVersion: const DataVersion(versionControl: '1.0.0'),
      fetchedAt: DateTime.utc(2026),
      enemies: [
        for (final enemy in enemies)
          notCounted.contains(enemy.enemyId)
              ? EnemyEntry.fromJson({...enemy.toJson(), 'notCounted': true})
              : enemy,
      ],
      reference: reference,
      terms: terms,
      termNames: termNames,
    );
  }
}

/// `fixtures/enemies_ahead_tw.json`: 11 real enemies cut from the `preview`
/// pack of TW, the one region with two ahead of it. Four are from EN and
/// seven from CN.
///
/// The archives list eight of them. `enemy_2156_shsmok` and
/// `enemy_19001_akshep` have no place there and `enemy_2157_shadvr_1` is
/// hidden. `enemy_2142_shsggd` and `enemy_10231_agpack` do not count towards
/// the enemies of a stage, and `enemy_1602_blksnk` has a reinforced level and
/// a linked enemy.
PreviewData loadEnemiesAhead() => PreviewData.fromJson(
      jsonDecode(
        File('test/features/enemies/fixtures/enemies_ahead_tw.json')
            .readAsStringSync(),
      ) as Map<String, Object?>,
    );

/// A [FakePackService] whose `preview` pack is on its way until [release].
class HeldPreviewPackService extends FakePackService {
  final _released = Completer<void>();

  void release() => _released.complete();

  @override
  Future<T> load<T>(
    RegionCode region,
    PackSpec<T> spec, {
    String shard = '',
  }) async {
    if (spec.id == previewPack.id) {
      await _released.future;
    }
    return super.load(region, spec, shard: shard);
  }
}

/// The ids of [enemies], for comparing lists.
List<String> enemyIds(Iterable<EnemyEntry> enemies) =>
    [for (final enemy in enemies) enemy.enemyId];

/// An operator that applies the battle terms [applied].
///
/// With [unreleasedSource] it is one the region has not released, named by
/// that region.
OperatorSummary applyingOperator(
  String id,
  String name,
  List<String> applied, {
  String? unreleasedSource,
}) {
  return OperatorSummary(
    id: id,
    name: name,
    rarity: 6,
    profession: 'Caster',
    branch: '',
    baApplied: applied,
    thumbnailHue: 0,
    unreleasedSource: unreleasedSource,
  );
}

/// What the enemy screens need on top of `pumpTool`'s defaults: the
/// fixture as the region's snapshot, and [operators] as its operators.
List<Override> enemyOverrides(
  EnemyFixture fixture, {
  List<OperatorSummary> operators = const [],
}) =>
    [
      regionSnapshotOfProvider
          .overrideWith((ref, _) async => fixture.snapshot()),
      operatorServiceProvider.overrideWithValue(
        HomeFakeOperatorService(summaries: operators),
      ),
    ];

/// The two windows every screen has to work in.
const enemyTestSizes = [
  ('390x844', Size(390, 844)),
  ('1440x900', Size(1440, 900)),
];

/// Taps the middle of [text] inside a rich text: a battle term is a span,
/// not a widget of its own. [occurrence] picks among the places the page
/// shows the text, top first.
Future<void> tapTextSpan(
  WidgetTester tester,
  String text, {
  int occurrence = 0,
}) async {
  final match =
      find.textRange.ofSubstring(text).evaluate().elementAt(occurrence);
  final boxes = match.renderObject.getBoxesForSelection(
    TextSelection(
      baseOffset: match.textRange.start,
      extentOffset: match.textRange.end,
    ),
  );
  await tester.tapAt(
    match.renderObject.localToGlobal(boxes.first.toRect().center),
  );
  await tester.pumpAndSettle();
}
