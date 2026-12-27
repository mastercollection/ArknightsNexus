import 'package:arknight_nexus/services/rogue_scaling.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the first floor changes nothing in either reading', () {
    for (final percent in [0, 5, 20]) {
      expect(rogueLinearFactor(percent, 1), 1);
      expect(rogueCompoundFactor(percent, 1), 1);
      expect(RogueEstimate.factorOf(percent, 1).isUnchanged, isTrue);
    }
    // Nor does a floor before it.
    expect(rogueLinearFactor(20, 0), 1);
    expect(rogueCompoundFactor(20, 0), 1);
  });

  test('added up, every floor adds the same', () {
    expect(rogueLinearFactor(20, 2), closeTo(1.2, 1e-9));
    expect(rogueLinearFactor(20, 3), closeTo(1.4, 1e-9));
    expect(rogueLinearFactor(20, 6), closeTo(2, 1e-9));
  });

  test('multiplied, every floor adds to the last one', () {
    expect(rogueCompoundFactor(20, 2), closeTo(1.2, 1e-9));
    expect(rogueCompoundFactor(20, 3), closeTo(1.44, 1e-9));
    expect(rogueCompoundFactor(20, 6), closeTo(2.48832, 1e-9));
  });

  test('an estimate runs from the first to the second, in whole numbers', () {
    expect(RogueEstimate.factorOf(20, 2).of(1005), (1206, 1206));
    expect(RogueEstimate.factorOf(20, 6).of(1005), (2010, 2501));
    for (var floor = rogueFirstFloor; floor <= rogueFloorsOfARun; floor++) {
      final estimate = RogueEstimate.factorOf(7, floor);
      expect(estimate.low, lessThanOrEqualTo(estimate.high + 1e-12));
    }
  });

  test('no growth leaves every floor as it is', () {
    expect(RogueEstimate.factorOf(0, 5).isUnchanged, isTrue);
  });
}
