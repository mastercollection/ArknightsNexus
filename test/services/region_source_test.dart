import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/arknights_data_source.dart';
import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/services/normalizers/game_text.dart';
import 'package:arknight_nexus/services/region_source.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_http_client.dart';

void main() {
  test('gameText writes line breaks and drops the italics', () {
    expect(gameText(r'one\ntwo'), 'one\ntwo');
    expect(gameText('one\r\ntwo\r\n'), 'one\ntwo\n');
    expect(gameText('an <i>aoidos</i>'), 'an aoidos');
    expect(
      gameText(r'<@ba.kw>a</>\n<$ba.stun>b</> <Altar>'),
      '<@ba.kw>a</>\n<\$ba.stun>b</> <Altar>',
    );
  });

  test('cleanGameTable cleans a copy and shares what is clean', () {
    // The first text is how CN's table writes a break.
    final table = <String, Object?>{
      'a': {
        'text': r'敌人进入禁区时增加雪崩预警值\n在禁区内部署干员时增加',
        'list': ['one\r\n', 2, null, true],
      },
      'b': {
        'text': 'clean',
        'list': [1.5],
      },
    };
    final before = jsonEncode(table);

    final cleaned = cleanGameTable(table);

    expect(cleaned, decodeGameTable(before));
    expect(cleaned['a'], {
      'text': '敌人进入禁区时增加雪崩预警值\n在禁区内部署干员时增加',
      'list': ['one\n', 2, null, true],
    });
    expect(jsonEncode(table), before);
    expect(cleaned['b'], same(table['b']));
    expect(cleanGameTable({'b': table['b']})['b'], same(table['b']));
  });

  test('the texts of a snapshot read as the game means them', () async {
    final tables = <String, Map<String, Object?>>{
      for (final file in ArknightsDataSource.requiredTableFiles)
        file: jsonDecode(
          await File('test/support/fixtures/raw/$file').readAsString(),
        ) as Map<String, Object?>,
    };
    Map<String, Object?> map(Object? value) => value! as Map<String, Object?>;
    map(tables[ArknightsDataSource.characterTableFile]!['char_002_amiya'])[
        'description'] = r'Hits <@ba.kw>all</>\nDodges';
    map(
      map(tables[ArknightsDataSource.itemTableFile]!['items'])['30012'],
    )['description'] = 'A <i>very</i> hard rock';
    final enemies = map(
      tables[ArknightsDataSource.enemyHandbookTableFile]!['enemyData'],
    );
    final enemy = map(enemies['enemy_1007_slime_2']);
    enemy['name'] = 'Slug\r\n';
    enemy['description'] = 'One\r\nTwo\r\n';
    enemy['abilityList'] = [
      {'text': '\u00a0Appears', 'textFormat': 'NORMAL'},
    ];

    final normalized =
        await RegionSource(httpClient: FakeHttpClient()).normalizeInBackground(
      RegionCode.kr,
      const DataVersion(versionControl: 'test'),
      DownloadedTables(
        bodies: tables.map((file, json) => MapEntry(file, jsonEncode(json))),
        revisions: const {},
      ),
    );
    final snapshot = normalized.snapshot;

    final amiya = snapshot.operators
        .singleWhere((operator) => operator.id == 'char_002_amiya');
    expect(amiya.archetypeDescription, 'Hits <@ba.kw>all</>\nDodges');
    expect(
      snapshot.items.singleWhere((item) => item.itemId == '30012').description,
      'A very hard rock',
    );
    final slug = snapshot.enemies
        .singleWhere((enemy) => enemy.enemyId == 'enemy_1007_slime_2');
    expect(slug.name, 'Slug');
    expect(slug.description, 'One\nTwo');
    expect(slug.abilities, ['Appears']);
    expect(slug.abilityLines.single.text, 'Appears');
  });
}
