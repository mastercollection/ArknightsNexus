import 'dart:math' as math;

/// How enemies of an Integrated Strategies run get stronger from floor to
/// floor.
///
/// The game says "every time a new floor is entered, ATK and HP of all
/// enemies +N%" and nothing else: not whether the percentages add up or
/// multiply, nor whether entering the first floor counts. So nothing here is
/// a value of the game, but a range between the two readings, under our own
/// assumption that the first floor leaves enemies as they are. Show it as an
/// estimate, with the game's text beside it.

/// The first floor of a run, which is taken to change nothing.
const rogueFirstFloor = 1;

/// The floors a run can pass: five, and a last one some endings add. The
/// table numbers more floors than that, but those stand in for each other.
const rogueFloorsOfARun = 6;

/// The factor on the [floor]th floor of a run when the percentages add up:
/// `1 + N% * (floor - 1)`.
double rogueLinearFactor(int percent, int floor) =>
    1 + percent / 100 * _steps(floor);

/// The factor when every floor multiplies: `(1 + N%) ^ (floor - 1)`.
double rogueCompoundFactor(int percent, int floor) =>
    math.pow(1 + percent / 100, _steps(floor)).toDouble();

int _steps(int floor) => math.max(0, floor - rogueFirstFloor);

/// Between adding up ([low]) and multiplying ([high]).
final class RogueEstimate {
  const RogueEstimate(this.low, this.high);

  /// The factors of [percent] on the [floor]th floor.
  factory RogueEstimate.factorOf(int percent, int floor) => RogueEstimate(
        rogueLinearFactor(percent, floor),
        rogueCompoundFactor(percent, floor),
      );

  final double low;
  final double high;

  /// Whether both readings leave a stat as it is.
  bool get isUnchanged => low == 1 && high == 1;

  /// [base] at both ends, as whole numbers like the game shows stats.
  (int, int) of(num base) => ((base * low).round(), (base * high).round());
}
