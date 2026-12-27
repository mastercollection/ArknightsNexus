import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/packs/stories.dart';
import 'package:arknight_nexus/services/normalizers/packs/stories_pack.dart';

const _root = 'test/support/fixtures/packs/stories/kr';

/// The KR tables of 2026-12, trimmed to the fields the pack reads: twelve
/// sets with one to five episodes each and four storylines. The storyline
/// `ssLine_1` has a set (`act18d0`) whose stories were left out.
Map<String, Map<String, Object?>> storiesFixtureTables() => {
      for (final name in storiesPack.tables)
        name: jsonDecode(File('$_root/$name').readAsStringSync())
            as Map<String, Object?>,
    };

PackInput storiesFixtureInput([Map<String, Map<String, Object?>>? tables]) =>
    PackInput(
      region: RegionCode.kr,
      version: DataVersion.parse(
        'Stream://torappu-data/v068/rel68.0\n'
        'Change:100033 on 2026/12/09\n'
        'VersionControl:68.2.0\n',
      ),
      tables: tables ?? storiesFixtureTables(),
    );

/// The `stories` pack of the fixture, through its own encoding as the app
/// gets it.
StoriesData storiesFixtureData() {
  final data = storiesPack.normalize(storiesFixtureInput())['']!;
  return storiesPack.decode(
    jsonDecode(jsonEncode(storiesPack.encode(data))) as Map<String, Object?>,
  );
}
