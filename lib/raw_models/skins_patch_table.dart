import 'raw_helpers.dart';

/// The profession of each further form of an operator (Amiya's `WARRIOR`
/// and `MEDIC`), by form id: `patchChars` of `char_patch_table.json`.
Map<String, String> rawSkinsFormProfessions(Map<String, Object?> json) => {
      for (final MapEntry(:key, :value) in rawMap(json['patchChars']).entries)
        key: rawString(rawMap(value), 'profession'),
    };
