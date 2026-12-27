import 'package:arknight_nexus/features/ra/sand/ra_sand_effects.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/ra_sand/ra_sand_fixture.dart';

void main() {
  test('the same effect in other words is not shown twice', () {
    // Spaces, signs of the full width and colours are no difference.
    for (final (battle, shown) in [
      ('攻撃力+10%', '攻撃力+10％'),
      ('방어력 +8%', '무기한, <@ba.vup>방어력+8%</>'),
      ('', '방어력 +8%'),
    ]) {
      expect(raSandMoreInBattle(battle, shown: [shown]), '');
    }
    final dish = raSandFixtureCatalogue.food('sandbox_1_food_47')!;
    expect(dish.variants.first.inBattle, isNotEmpty);
    expect(
      raSandMoreInBattle(
        dish.variants.first.inBattle,
        shown: [dish.variants.first.usage],
      ),
      '',
    );
  });

  test('a sign and a decimal point are part of the text', () {
    expect(raSandMoreInBattle('SP +0.2', shown: ['SP +02']), 'SP +0.2');
    expect(raSandMoreInBattle('HP -10%', shown: ['HP +10%']), 'HP -10%');
    // A full stop is not.
    expect(raSandMoreInBattle('HP -10%.', shown: ['HP -10%']), '');
  });

  test('the name before an effect is dropped', () {
    expect(
      raSandMoreInBattle('가뭄: 이동 속도 -5%', shown: ['x'], name: '가뭄'),
      '이동 속도 -5%',
    );
    expect(
      raSandMoreInBattle('焦雷：移动速度-5%', shown: ['移动速度-5%'], name: '焦雷'),
      '',
    );
    expect(
      raSandMoreInBattle('가뭄 속도 -5%', shown: ['x'], name: '가뭄'),
      '가뭄 속도 -5%',
    );
  });

  test('where only numbers count, new words alone are nothing', () {
    final thunder =
        raSandFixtureEvents.weathers.firstWhere((it) => it.name == '낙뢰');
    // The three seconds of sight.
    expect(
      raSandMoreInBattle(
        thunder.inBattle,
        shown: [thunder.effect],
        name: thunder.name,
        numbersOnly: true,
      ),
      startsWith('40초마다'),
    );
    final [first, second] = raSandFixtureRegions.challenges;
    for (final (challenge, more) in [(first, false), (second, true)]) {
      expect(challenge.inBattle, isNotEmpty);
      expect(
        raSandMoreInBattle(
          challenge.inBattle,
          shown: [challenge.condition],
          numbersOnly: true,
        ).isNotEmpty,
        more,
        reason: challenge.name,
      );
    }
  });
}
