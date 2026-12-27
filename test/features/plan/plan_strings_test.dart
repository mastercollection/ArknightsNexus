import 'dart:io';

import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/i18n/nexus_messages.g.dart';
import 'package:arknight_nexus/i18n/nexus_messages_extra.dart';
import 'package:flutter_test/flutter_test.dart';

/// The generated messages have some `planPage.*` keys for kr and en only,
/// and a key without a value falls back to English without a word.
void main() {
  test('the plan pages use no text that a region lacks', () {
    final key = RegExp(r"'((?:planPage|rd\.plan)\.[\w.]+)'");
    final used = {
      for (final file in [
        ...Directory('lib/features/plan').listSync(),
        File('lib/features/home/home_plan_summary.dart'),
      ])
        if (file is File)
          for (final match in key.allMatches(file.readAsStringSync()))
            match.group(1)!,
    };
    expect(used, contains('planPage.summary.shortageOnly'));

    final maps = [nexusMessages, ...nexusExtraMessages];
    expect(
      [
        for (final region in RegionCode.values)
          for (final name in used)
            if (!maps.any(
              (map) => map[region.value]?.containsKey(name) ?? false,
            ))
              '${region.value}: $name',
      ],
      isEmpty,
    );
  });
}
