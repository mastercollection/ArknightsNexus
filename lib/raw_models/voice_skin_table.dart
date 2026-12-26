import 'raw_helpers.dart';

/// An art or outfit of `skin_table.json` that comes with voice lines of its
/// own.
class RawVoiceSkin {
  const RawVoiceSkin({
    required this.voiceId,
    this.name = '',
    this.formId = '',
  });

  /// The key of its voice set.
  final String voiceId;

  /// Empty for the operator's own art: only outfits have a name.
  final String name;

  /// The form it is for (`tmplId`); empty for the operator's first one.
  final String formId;

  /// Every one of the table, in its order.
  static List<RawVoiceSkin> table(Map<String, Object?> json) => [
        for (final value in rawMap(json['charSkins']).values)
          if (rawMap(value) case final skin
              when rawString(skin, 'voiceId').isNotEmpty)
            RawVoiceSkin(
              voiceId: rawString(skin, 'voiceId'),
              name: rawString(rawMap(skin['displaySkin']), 'skinName'),
              formId: rawString(skin, 'tmplId'),
            ),
      ];
}
