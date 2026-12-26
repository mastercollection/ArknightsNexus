import 'raw_helpers.dart';

/// The parts of `charword_table.json` the voice pack reads.
class RawVoiceTable {
  const RawVoiceTable({
    this.lines = const [],
    this.extraLines = const [],
    this.casts = const {},
    this.languages = const {},
  });

  final List<RawVoiceLine> lines;

  /// `charExtraWords`: lines outside the voice records, which have neither a
  /// title nor a number nor an unlock rule.
  final List<RawVoiceLine> extraLines;

  /// `voiceLangDict`: who speaks, by operator id or, for the sets of outfits
  /// and forms, by the set's own key.
  final Map<String, List<RawVoiceCast>> casts;

  /// `voiceLangTypeDict`: language id to name, in the table's order.
  final Map<String, String> languages;

  factory RawVoiceTable.fromJson(Map<String, Object?> json) {
    return RawVoiceTable(
      lines: [
        for (final value in rawMap(json['charWords']).values)
          RawVoiceLine.fromJson(rawMap(value)),
      ],
      extraLines: [
        for (final value in rawMap(json['charExtraWords']).values)
          RawVoiceLine.fromJson(rawMap(value)),
      ],
      casts: rawMapOf(json['voiceLangDict'], (entry) {
        return [
          for (final MapEntry(:key, :value) in rawMap(entry['dict']).entries)
            RawVoiceCast(
              language: _languageId(key),
              wordKey: rawString(rawMap(value), 'wordkey'),
              names: [
                for (final name in rawStringList(rawMap(value)['cvName']))
                  if (name.trim().isNotEmpty) name.trim(),
              ],
            ),
        ];
      }),
      languages: {
        for (final MapEntry(:key, :value)
            in rawMap(json['voiceLangTypeDict']).entries)
          _languageId(key): rawString(rawMap(value), 'name'),
      },
    );
  }
}

/// KR, EN and JP list Spanish under the number of its enum value, CN and TW
/// under its name.
String _languageId(String key) => key == '11' ? 'SPA' : key;

/// One entry of `charWords` or `charExtraWords`.
class RawVoiceLine {
  const RawVoiceLine({
    this.charId = '',
    this.wordKey = '',
    this.index = 0,
    this.title = '',
    this.text = '',
    this.unlockType = '',
    this.unlockParams = const [],
  });

  final String charId;

  /// The set the line is in: the operator's id for the standard one.
  final String wordKey;
  final int index;
  final String title;
  final String text;

  /// `DIRECT`, `AWAKE` or `FAVOR`.
  final String unlockType;
  final List<String> unlockParams;

  factory RawVoiceLine.fromJson(Map<String, Object?> json) {
    return RawVoiceLine(
      charId: rawString(json, 'charId'),
      wordKey: rawString(json, 'wordKey'),
      index: rawInt(json, 'voiceIndex'),
      title: rawString(json, 'voiceTitle'),
      text: rawString(json, 'voiceText'),
      unlockType: rawString(json, 'unlockType'),
      unlockParams: [
        for (final param in rawListOf(json['unlockParam'], (json) => json))
          (param['valueStr'] ?? param['valueInt'] ?? '').toString(),
      ],
    );
  }
}

/// Who speaks one language, and the set those recordings belong to.
class RawVoiceCast {
  const RawVoiceCast({
    required this.language,
    required this.wordKey,
    required this.names,
  });

  final String language;
  final String wordKey;
  final List<String> names;
}
