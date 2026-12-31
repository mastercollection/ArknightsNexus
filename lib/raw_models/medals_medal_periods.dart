import 'raw_helpers.dart';

/// `expireTimes` of the medals in `medal_table.json`, by medal id: the times
/// in which a medal can **not** be earned. (The name says when it is expired:
/// for 1,015 of the 1,055 event medals of CN one of them starts when the
/// event stops handing out its rewards, and the next event run starts when
/// one ends.) The rest of a medal is in `medal_table.dart`.
Map<String, List<RawMedalClosure>> rawMedalClosures(Map<String, Object?> json) {
  return {
    for (final medal in rawListOf(json['medalList'], (medal) => medal))
      rawString(medal, 'medalId'):
          rawListOf(medal['expireTimes'], RawMedalClosure.fromJson),
  };
}

class RawMedalClosure {
  const RawMedalClosure({this.start = -1, this.end = -1});

  /// Seconds since 1970; -1 for no such bound.
  final int start;
  final int end;

  factory RawMedalClosure.fromJson(Map<String, Object?> json) {
    return RawMedalClosure(
      start: rawInt(json, 'start', defaultValue: -1),
      end: rawInt(json, 'end', defaultValue: -1),
    );
  }
}
