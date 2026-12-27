import 'package:arknight_nexus/features/ra/sand/ra_sand_effects.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/ra_sand/ra_sand_fixture.dart';

void main() {
  test('the same effect in other words is not shown twice', () {
    for (final (battle, shown) in [
      ('', '방어력 +8%'),
      ('攻撃力+10%', '攻撃力+10％'),
      ('방어력 +8%', '무기한, <@ba.vup>방어력+8%</>'),
      ('작전 시 스테이지 HP +2', '작전 시 추가로 스테이지 HP +2'),
      ('戦闘時の耐久値さらに+2', '戦闘時の耐久値+2'),
      (
        'All friendly Operators take 10% less Elemental Injury',
        'All Allied Operators take 10% less Elemental Injury',
      ),
    ]) {
      expect(raSandMoreInBattle(battle, shown: [shown]), '', reason: battle);
    }
    for (final variant
        in raSandFixtureCatalogue.food('sandbox_1_food_47')!.variants) {
      expect(raSandMoreInBattle(variant.inBattle, shown: [variant.usage]), '');
    }
  });

  test('that an item is used up is no news', () {
    expect(
      raSandMoreInBattle(
        '패시브, 요리를 섭취한 오퍼레이터를 배치할 때마다 모든 아군 유닛의 공격력 +10% '
        '(휴대 시 작전당 자동으로 1개 소모)',
        shown: [
          '요리를 섭취한 오퍼레이터를 배치할 때마다 모든 아군 유닛의 공격력 +10%\n'
              '(휴대 시 자동 소모, 패시브 발동)',
        ],
      ),
      '',
    );
    // A remark before the end of the text counts.
    expect(
      raSandMoreInBattle('周囲（距離1.5）の敵にダメージを与える', shown: ['周囲の敵にダメージを与える']),
      isNotEmpty,
    );
  });

  test('how long an effect lasts may stand beside its text', () {
    for (final (battle, shown) in [
      ('파묻힌 금속 상자의 위치 표시 (3일간 지속)', ['파묻힌 금속 상자 위치 표시', '3일']),
      (
        'Indicates location of Bushes, lasts for 3 days',
        ['Indicates location of Bushes', '3 days'],
      ),
    ]) {
      expect(raSandMoreInBattle(battle, shown: shown), '', reason: battle);
    }
  });

  test('a number the page lacks is more', () {
    expect(raSandMoreInBattle('SP +0.2', shown: ['SP +2']), 'SP +0.2');
    final [first, second] = raSandFixtureRegions.challenges;
    for (final (challenge, more) in [(first, false), (second, true)]) {
      expect(challenge.inBattle, isNotEmpty);
      expect(
        raSandMoreInBattle(
          challenge.inBattle,
          shown: [challenge.condition],
        ).isNotEmpty,
        more,
        reason: challenge.name,
      );
    }
  });

  test('the name before an effect is dropped', () {
    expect(
      raSandMoreInBattle('가뭄: 이동 속도 -5%', shown: ['x'], name: '가뭄'),
      '이동 속도 -5%',
    );
    expect(
      raSandMoreInBattle('焦雷：移动速度-5%', shown: ['x'], name: '焦雷'),
      '移动速度-5%',
    );
    expect(
      raSandMoreInBattle('가뭄 속도 -5%', shown: ['x'], name: '가뭄'),
      '가뭄 속도 -5%',
    );
  });

  test('the id of a range is neither a number nor shown', () {
    final thunder =
        raSandFixtureEvents.weathers.firstWhere((it) => it.name == '낙뢰');
    expect(thunder.inBattle, contains('x-6'));
    // The three seconds of sight are what it adds.
    expect(
      raSandMoreInBattle(
        thunder.inBattle,
        shown: [thunder.effect],
        name: thunder.name,
      ),
      allOf(
        startsWith('40초마다 랜덤 1칸의 범위 내'),
        contains('3초간 시야'),
      ),
    );
    expect(
      raSandMoreInBattle(
        'True damage within an x-6 area and granting visibility for 3s',
        shown: ['True damage within a cross area'],
      ),
      'True damage within an area and granting visibility for 3s',
    );
    // The size it was before says nothing without the one it gets.
    for (final (battle, shown) in [
      (
        '패시브, 운반량이 3배로 변경, 자원 운반 범위가 주위 4칸에서 x-1 범위로 변경',
        '운반량이 3배로 변경, 자원 운반 범위 확대',
      ),
      ('資源の収集範囲が隣接4マスからx-1になる', '資源の収集範囲が拡大する'),
    ]) {
      expect(raSandMoreInBattle(battle, shown: [shown]), '', reason: battle);
    }
  });
}
