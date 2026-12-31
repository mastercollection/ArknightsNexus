import 'dart:convert';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/archive.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/packs/voice.dart';
import 'package:arknight_nexus/services/normalizers/packs/voice_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/voice/voice_fixture.dart';

void main() {
  late Map<String, OperatorVoiceShard> shards;

  setUpAll(() {
    shards = voiceFixtureShards();
  });

  OperatorVoices voices(String id) =>
      shards[operatorPackShardOf(id)]!.operators[id]!;

  VoiceSet set(String id, String key) =>
      voices(id).sets.singleWhere((set) => set.key == key);

  List<Object?> actors(VoiceSet set) =>
      [for (final actor in set.actors) actor.toJson()];

  group('the voice spec', () {
    test('is enabled and has the shards of the archive', () {
      expect(voicePack.id, 'voice');
      expect(voicePack.enabled, isTrue);
      expect(shards.keys, operatorPackShards);
      expect(voicePack.sourceRegions(RegionCode.en), [RegionCode.cn]);
    });

    test('survives its own encoding, titles written once', () {
      for (final shard in shards.values) {
        final json = voicePack.encode(shard);
        final titles = json['titles']! as List;
        expect(titles.toSet(), hasLength(titles.length));
        final text = jsonEncode(json);
        final decoded =
            voicePack.decode(jsonDecode(text) as Map<String, Object?>);
        expect(jsonEncode(voicePack.encode(decoded)), text);
      }
    });

    test('fails on a missing table and on one without lines', () {
      final input = voiceFixtureInput();
      PackInput without(Map<String, Map<String, Object?>> tables) => PackInput(
            region: input.region,
            version: input.version,
            tables: tables,
          );
      for (final name in voicePack.tables) {
        expect(
          () => voicePack.normalize(without({...input.tables}..remove(name))),
          throwsA(isA<ParseFailure>()),
          reason: name,
        );
      }
      expect(
        () => voicePack.normalize(
          without({...input.tables, 'charword_table.json': const {}}),
        ),
        throwsA(isA<ParseFailure>()),
      );
    });
  });

  test('the lines are in the order of their numbers', () {
    // The fixture has the first line of the table last.
    final amiya = voices('char_002_amiya').sets.first;
    expect(amiya.kind, VoiceSetKind.standard);
    expect(
      [for (final line in amiya.lines) line.title],
      ['어시스턴트 임명', '대화 1', '1차 정예화 후 대화', '신뢰도 상승 후 대화 1'],
    );
    expect(
      [for (final line in amiya.lines) line.unlock],
      const [
        OperatorTextUnlock.direct,
        OperatorTextUnlock.direct,
        OperatorTextUnlock.promotion(1, 1),
        OperatorTextUnlock.trust(40),
      ],
    );
  });

  test('a form and an outfit of the form are sets of their own', () {
    final amiya = voices('char_002_amiya');
    expect(
      [for (final set in amiya.sets) (set.key, set.kind, set.formId)],
      [
        ('char_002_amiya', VoiceSetKind.standard, null),
        ('char_1001_amiya2', VoiceSetKind.form, 'char_1001_amiya2'),
        ('char_1037_amiya3', VoiceSetKind.form, 'char_1037_amiya3'),
        ('char_1001_amiya2_sale#16', VoiceSetKind.outfit, 'char_1001_amiya2'),
      ],
    );
    expect(amiya.sets.last.outfits, ['천만 개의 우주 속에서']);
    expect(amiya.forms['char_1037_amiya3'], 'Medic');
  });

  test('a dialect has its own cast and leaves the standard one', () {
    final standard = set('char_2023_ling', 'char_2023_ling');
    expect(
      [for (final actor in standard.actors) actor.language],
      ['CN_MANDARIN', 'JP', 'KR', 'EN'],
    );
    final dialect = set('char_2023_ling', 'char_2023_ling_CN_TOPOLECT');
    expect(dialect.kind, VoiceSetKind.language);
    expect(actors(dialect), [
      ['CN_TOPOLECT', 'Shan'],
    ]);
    final outfit = set('char_2023_ling', 'char_2023_ling_nian#12');
    expect(outfit.kind, VoiceSetKind.outfit);
    expect(outfit.outfits, ['웅장한 서적']);
    expect(outfit.eliteArt, isFalse);
    expect(outfit.sameLines, isFalse);
    expect(outfit.lines, hasLength(4));
  });

  test('a set with the words of the standard one does not repeat them', () {
    final italian = set('char_427_vigil', 'char_427_vigil_ITA');
    expect(italian.sameLines, isTrue);
    expect(italian.lines, isEmpty);

    final unarmored = set('char_311_mudrok', 'char_311_mudrok#1');
    expect(unarmored.kind, VoiceSetKind.outfit);
    expect(unarmored.eliteArt, isTrue);
    expect(unarmored.outfits, ['고요한 자정 DN06', '러블', '옵시디언']);
    expect(unarmored.sameLines, isTrue);
  });

  test('the lines without a title are a last set of their own', () {
    final kaltsit = voices('char_1052_kalts2');
    expect(
      [for (final set in kaltsit.sets) (set.key, set.kind)],
      [
        ('char_1052_kalts2', VoiceSetKind.standard),
        ('char_1052_kalts2_EX', VoiceSetKind.other),
      ],
    );
    expect(kaltsit.sets.first.lines, hasLength(2));
    final extra = kaltsit.sets.last;
    expect(
      [for (final line in extra.lines) line.text.substring(0, 6)],
      ['너는 이 이', '이 우주는 ', '현자들이나 '],
    );
    for (final line in extra.lines) {
      expect(line.title, isEmpty);
      expect(line.unlock, OperatorTextUnlock.direct);
    }
    expect(actors(extra), actors(kaltsit.sets.first));
  });

  test('an unreleased operator speaks the language of its source', () {
    final renature = voices(voiceUnreleasedId);
    expect(renature.unreleasedSource, 'cn');
    expect(renature.sets.first.lines.first.title, '任命助理');
    expect(voices('char_340_shwaz').unreleasedSource, isNull);
  });

  test('the languages have the names of the region, Spanish by name', () {
    final languages = shards['b00']!.languages;
    expect(languages.keys.first, 'CN_MANDARIN');
    expect(languages['ITA'], '이탈리아어');
    // `11` in the KR table, `SPA` in the CN one.
    expect(languages['SPA'], '스페인어');
    expect(languages, isNot(contains('11')));
  });
}
