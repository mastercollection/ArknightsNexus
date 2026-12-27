import 'sim_drawing.dart';

/// The most layouts kept. Our own limit: a tool's stored document holds
/// 32 KiB, and a layout with many labels takes over 1 KiB of it.
const simMaxLayouts = 20;

/// The longest name, in characters.
const simMaxLayoutName = 40;

/// A layout kept under a name. The name is what tells layouts apart.
class SimSavedLayout {
  const SimSavedLayout({
    required this.name,
    required this.savedAt,
    required this.code,
  });

  final String name;

  /// Epoch seconds.
  final int savedAt;

  /// The layout as a link carries it (`SimLayout.encode`).
  final String code;

  static SimSavedLayout? _tryParse(Object? json) {
    if (json is! Map) {
      return null;
    }
    final name = json['name'];
    final time = json['time'];
    final code = json['code'];
    final line = name is String ? simOneLine(name, simMaxLayoutName) : '';
    return line.isEmpty || code is! String || code.isEmpty
        ? null
        : SimSavedLayout(
            name: line,
            savedAt: time is int ? time : 0,
            code: code,
          );
  }

  Map<String, Object> _toJson() => {
        'name': name,
        'time': savedAt,
        'code': code,
      };
}

/// The layouts of a stored document, the last saved first. What is no
/// layout is left out; a code that cannot be read (one of a newer version of
/// the app) stays, so that nothing is lost before its owner deletes it.
List<SimSavedLayout> simLayoutsFromJson(Map<String, Object?>? json) {
  final byName = <String, SimSavedLayout>{};
  if (json?['layouts'] case final List<Object?> entries) {
    for (final entry in entries) {
      if (SimSavedLayout._tryParse(entry) case final layout?) {
        byName.putIfAbsent(layout.name, () => layout);
      }
    }
  }
  return byName.values.toList();
}

Map<String, Object?> simLayoutsToJson(List<SimSavedLayout> layouts) => {
      'layouts': [for (final layout in layouts) layout._toJson()],
    };
