import 'package:arknight_nexus/services/dps/dps_curve.dart';
import 'package:arknight_nexus/services/dps/dps_engine.dart';
import 'package:arknight_nexus/services/dps/dps_loadout.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dps_fixtures.dart';

void main() {
  final exusiai = dpsOperators['char_103_angel']!;
  final chen = dpsOperators['char_010_chen']!;
  final shooting = dpsProfile(
    exusiai,
    DpsLoadout.full(exusiai, id: 1),
    skillIndex: 0,
  )!;

  test('a curve has the numbers of the table along DEF and RES', () {
    const enemy = DpsEnemy(defense: 5000, resistance: 20, count: 2);
    for (final (axis, points) in [
      (DpsAxis.defense, 121),
      (DpsAxis.resistance, 101),
    ]) {
      final curve =
          dpsCurve(shooting, enemy, axis: axis, metric: DpsMetric.average);
      expect(curve, hasLength(points));
      for (final (index, value) in curve.indexed) {
        expect(
          value,
          shooting.against(axis.set(enemy, index * axis.step)).average,
        );
      }
    }
  });

  test('physical damage falls to the minimum along DEF, not along RES', () {
    const enemy = DpsEnemy();
    final alongDef = dpsCurve(
      shooting,
      enemy,
      axis: DpsAxis.defense,
      metric: DpsMetric.skill,
    );
    final alongRes = dpsCurve(
      shooting,
      enemy,
      axis: DpsAxis.resistance,
      metric: DpsMetric.skill,
    );
    // 5% of the damage without DEF.
    expect(alongDef.last, closeTo(alongDef.first * 0.05, 1e-6));
    expect(alongRes.toSet(), hasLength(1));
  });

  test('a skill without the number has no curve', () {
    final instant = dpsProfile(
      chen,
      DpsLoadout.full(chen, id: 1),
      skillIndex: 0,
    )!;
    expect(
      dpsCurve(
        instant,
        const DpsEnemy(),
        axis: DpsAxis.defense,
        metric: DpsMetric.skill,
      ),
      isEmpty,
    );
  });

  test('grid lines are round and few', () {
    expect(dpsGridStep(2700), 1000);
    expect(dpsGridStep(1000), 200);
    expect(dpsGridStep(43), 10);
    expect(dpsGridStep(0.9), closeTo(0.2, 1e-12));
    expect(dpsGridStep(0), 1);
    for (var top = 1.0; top < 1e7; top *= 1.37) {
      expect(top / dpsGridStep(top), lessThanOrEqualTo(5 + 1e-6));
    }
  });
}
