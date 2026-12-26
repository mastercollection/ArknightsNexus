import 'package:arknight_nexus/domain/operator_facets.dart';
import 'package:arknight_nexus/services/dps/branch_rules.dart';
import 'package:arknight_nexus/services/dps/dps_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('dpsDamageOf', () {
    double damage(
      DpsDamage type, {
      double defense = 0,
      double resistance = 0,
      double share = 0,
      double fixed = 0,
      double res = 0,
    }) =>
        dpsDamageOf(
          1000,
          type,
          defense: defense,
          resistance: resistance,
          ignoredDefenseShare: share,
          ignoredDefense: fixed,
          ignoredResistance: res,
        );

    test('takes DEF off physical and RES off Arts damage', () {
      expect(damage(DpsDamage.physical, defense: 400), 600);
      expect(damage(DpsDamage.physical, defense: 400, resistance: 90), 600);
      expect(damage(DpsDamage.arts, resistance: 30), closeTo(700, 1e-9));
      expect(damage(DpsDamage.arts, defense: 999), 1000);
      expect(damage(DpsDamage.trueDamage, defense: 999, resistance: 90), 1000);
    });

    test('leaves at least 5% of the attack', () {
      expect(damage(DpsDamage.physical, defense: 5000), 50);
      expect(damage(DpsDamage.arts, resistance: 100), 50);
    });

    test('ignores a share of the DEF first, then a fixed part', () {
      expect(damage(DpsDamage.physical, defense: 400, share: 0.5), 800);
      expect(
        damage(DpsDamage.physical, defense: 400, share: 0.5, fixed: 70),
        870,
      );
      // Never below 0: more ignored than there is adds nothing.
      expect(damage(DpsDamage.physical, defense: 50, fixed: 70), 1000);
      expect(damage(DpsDamage.arts, resistance: 5, res: 10), 1000);
    });
  });

  test('numbers read their keys and are null without them', () {
    const values = {'a': 2.0, 'b': 0.5};
    expect(const DpsKey('a').of(values), 2);
    expect(const DpsKey('c').of(values), isNull);
    expect(const DpsScaled(DpsKey('a'), factor: 3, plus: 1).of(values), 7);
    expect(const DpsOver(DpsText(12), DpsKey('b')).of(values), 24);
    expect(const DpsOver(DpsText(12), DpsKey('c')).of(values), isNull);
    expect(DpsFormula(const ['a', 'c'], (v) => v[0]).of(values), isNull);
  });

  test('a branch deals damage by its kind, a phalanx caster always', () {
    bool deals(String branch, String kind) => dpsBranchDealsDamage(
          OperatorFacets(subProfessionId: branch, damageKind: kind),
        );
    expect(deals('fastshot', 'PHYSICAL'), isTrue);
    expect(deals('corecaster', 'MAGICAL'), isTrue);
    expect(deals('physician', 'HEAL'), isFalse);
    // The table says NONE for both; the bard's trait, "does not attack",
    // holds during its skills too.
    expect(deals('phalanx', 'NONE'), isTrue);
    expect(deals('bard', 'NONE'), isFalse);
  });
}
