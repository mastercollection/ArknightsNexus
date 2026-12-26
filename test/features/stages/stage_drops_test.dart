import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/stages/stage_drops.dart';
import 'package:flutter_test/flutter_test.dart';

import 'stage_lists_fixture.dart';

void main() {
  final fixture = StageListsFixture.read();

  Map<StageDropGroup, List<StageDrop>> dropsOf(
    String stageId, {
    bool withMatrix = true,
    int minSamples = 100,
  }) =>
      stageDrops(
        fixture.stage(stageId),
        fixture.table(withMatrix: withMatrix),
        minSamples: minSamples,
      );

  List<String> ids(List<StageDrop>? drops) =>
      [for (final drop in drops ?? const <StageDrop>[]) drop.id];

  test('1-7 has its rewards in the order first clear, regular, extra', () {
    final drops = dropsOf('main_01-07');

    expect(drops.keys, [
      StageDropGroup.first,
      StageDropGroup.regular,
      StageDropGroup.extra,
    ]);
    // The operator of the first clear, then the originium of three stars.
    expect(ids(drops[StageDropGroup.first]), ['char_278_orchid', '4002']);
    expect(ids(drops[StageDropGroup.regular]), ['30012']);
    expect(ids(drops[StageDropGroup.extra]), [
      '30011',
      '30021',
      '30031',
      '30041',
      '30051',
      '30061',
      '3003',
      '2001',
    ]);
  });

  test('a drop carries the rate, the sanity per item and the rank', () {
    final drop = dropsOf('main_01-07')[StageDropGroup.regular]!.single;

    expect(drop.row!.quantity, 4250551);
    expect(drop.row!.samples, 3413318);
    expect(drop.row!.dropRate, closeTo(1.2453, 0.0001));
    // 6 sanity over the rate.
    expect(drop.row!.sanityPerItem, closeTo(4.818, 0.001));
    expect(drop.rank, 1);
    expect(drop.hasSources, isTrue);
  });

  test('a stage is ranked among those with enough reported clears', () {
    // 90 clears: measured, not ranked with the default minimum.
    final few = dropsOf('sub_02-05');
    final cube = few.values
        .expand((drops) => drops)
        .singleWhere((drop) => drop.id == '30012');
    expect(cube.row!.samples, 90);
    expect(cube.rank, isNull);
    expect(cube.rankedStages, greaterThan(0));

    final all = dropsOf('sub_02-05', minSamples: 0)
        .values
        .expand((drops) => drops)
        .singleWhere((drop) => drop.id == '30012');
    expect(all.rank, all.rankedStages);
    expect(all.rankedStages, greaterThan(cube.rankedStages));
  });

  test('without the matrix only the reward list is left', () {
    final drops = dropsOf('main_01-07', withMatrix: false);

    expect(drops.keys, [
      StageDropGroup.first,
      StageDropGroup.regular,
      StageDropGroup.extra,
    ]);
    final drop = drops[StageDropGroup.regular]!.single;
    expect(drop.row, isNull);
    expect(drop.rank, isNull);
    expect(drop.reward!.occPercent, 'ALWAYS');
    // The same without any farming data.
    expect(
      stageDrops(fixture.stage('main_01-07'), null, minSamples: 100).keys,
      drops.keys,
    );
  });

  test('an event stage takes what was measured in its permanent copy', () {
    final measured = [
      for (final drops in dropsOf('act16d5_08').values)
        for (final drop in drops)
          if (drop.row != null) drop,
    ];

    expect(measured, isNotEmpty);
    expect(measured.every((drop) => drop.row!.permanentCopy), isTrue);
    expect(
      measured.map((drop) => drop.row!.stage.stageId).toSet(),
      {'act16d5_08'},
    );
    // The event's own list has the alloy only; the two rocks are extra
    // drops of the record (`retro_table`), whose list the app does not have.
    // The most frequent one comes first.
    final drops = dropsOf('act16d5_08');
    expect(ids(drops[StageDropGroup.regular]), contains('31023'));
    expect(ids(drops[StageDropGroup.record]), ['30011', '30012']);
    expect(drops[StageDropGroup.extra], isNull);
  });

  test('an unlisted drop of the stage itself is no drop of a record', () {
    final stage = _with(fixture.stage('main_01-07'), [
      for (final reward in fixture.stage('main_01-07').rewards)
        if (reward.dropType == 'NORMAL') reward,
    ]);
    final drops = stageDrops(stage, fixture.table(), minSamples: 100);

    expect(drops.keys, [StageDropGroup.regular, StageDropGroup.extra]);
    expect(ids(drops[StageDropGroup.extra]), contains('30011'));
    expect(
      drops[StageDropGroup.extra]!.every(
        (drop) => drop.reward == null && drop.row != null,
      ),
      isTrue,
    );
  });

  test('a first-clear reward shows no rate of the regular drop', () {
    final item = fixture.stage('main_01-07').rewards.firstWhere(
          (reward) => reward.dropType == 'NORMAL',
        );
    final stage = _with(fixture.stage('main_01-07'), [
      StageReward(
        type: item.type,
        id: item.id,
        dropType: 'COMPLETE',
        occPercent: 'ALWAYS',
      ),
      item,
      StageReward(
        type: item.type,
        id: item.id,
        dropType: 'ADDITIONAL',
        occPercent: 'SOMETIMES',
      ),
    ]);
    final drops = stageDrops(stage, fixture.table(), minSamples: 100);

    expect(drops[StageDropGroup.first]!.single.row, isNull);
    expect(drops[StageDropGroup.regular]!.single.row, isNotNull);
    // One measured rate for both: not repeated.
    final extra =
        drops[StageDropGroup.extra]!.singleWhere((drop) => drop.id == item.id);
    expect(extra.row, isNull);
  });

  test('drop types this app does not know are extra drops', () {
    expect(StageDropGroup.of('ONCE'), StageDropGroup.first);
    expect(StageDropGroup.of('COMPLETE'), StageDropGroup.first);
    expect(StageDropGroup.of('SPECIAL'), StageDropGroup.special);
    expect(StageDropGroup.of('CONDITION_DROP'), StageDropGroup.special);
    expect(StageDropGroup.of('SOMETHING_NEW'), StageDropGroup.extra);
  });

  test('a stage without rewards has no groups', () {
    expect(dropsOf('lt_05_01'), isEmpty);
    expect(dropsOf('camp_01'), isEmpty);
  });
}

StageSummary _with(StageSummary stage, List<StageReward> rewards) =>
    StageSummary.fromJson({
      ...stage.toJson(),
      'rewards': [for (final reward in rewards) reward.toJson()],
    });
