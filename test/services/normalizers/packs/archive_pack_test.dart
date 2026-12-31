import 'dart:convert';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/archive.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/services/normalizers/packs/archive_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/archive/archive_fixture.dart';

void main() {
  late Map<String, OperatorArchiveShard> shards;

  setUpAll(() {
    shards = archiveFixtureShards();
  });

  OperatorArchive archive(String id) =>
      shards[operatorPackShardOf(id)]!.operators[id]!;

  group('the shard of an operator', () {
    test('is the number in the id modulo 16', () {
      expect(operatorPackShardOf('char_4080_lin'), 'b00');
      expect(operatorPackShardOf('char_002_amiya'), 'b02');
      expect(operatorPackShardOf('char_340_shwaz'), 'b04');
      expect(operatorPackShardOf('char_1023_ghost2'), 'b15');
      expect(operatorPackShardOf('no_number'), 'b00');
    });

    test('has a file for every name, also without an operator', () {
      expect(shards.keys, operatorPackShards);
      expect(shards.keys.first, 'b00');
      expect(shards.keys.last, 'b15');
      expect(shards.keys.every(isValidPackShard), isTrue);
      expect(shards['b15']!.operators, isEmpty);
      for (final MapEntry(:key, :value) in shards.entries) {
        for (final id in value.operators.keys) {
          expect(operatorPackShardOf(id), key);
        }
      }
    });
  });

  group('the archive spec', () {
    test('is enabled and reads the regions ahead', () {
      expect(archivePack.id, 'archive');
      expect(archivePack.enabled, isTrue);
      expect(archivePack.sourceRegions(RegionCode.cn), isEmpty);
      expect(
        archivePack.sourceRegions(RegionCode.kr),
        [RegionCode.en, RegionCode.cn],
      );
    });

    test('survives its own encoding', () {
      for (final shard in shards.values) {
        final json = jsonEncode(archivePack.encode(shard));
        final decoded =
            archivePack.decode(jsonDecode(json) as Map<String, Object?>);
        expect(jsonEncode(archivePack.encode(decoded)), json);
      }
    });

    test('fails on a missing table and on one without operators', () {
      final input = archiveFixtureInput();
      PackInput without(Map<String, Map<String, Object?>> tables) => PackInput(
            region: input.region,
            version: input.version,
            tables: tables,
          );
      for (final name in archivePack.tables) {
        expect(
          () => archivePack.normalize(
            without({...input.tables}..remove(name)),
          ),
          throwsA(isA<ParseFailure>()),
          reason: name,
        );
      }
      expect(
        () => archivePack.normalize(
          without({...input.tables, 'handbook_info_table.json': const {}}),
        ),
        throwsA(isA<ParseFailure>()),
      );
    });
  });

  group('the files of an operator', () {
    test('have contract, token and every section in order', () {
      final schwarz = archive('char_340_shwaz');
      expect(schwarz.unreleasedSource, isNull);
      expect(schwarz.contractUsage, startsWith('로도스 아일랜드 오퍼레이터 슈바르츠는'));
      expect(schwarz.contractDescription, startsWith('될 수 있으면'));
      expect(schwarz.tokenName, '슈바르츠의 증표');
      expect(schwarz.tokenDescription, startsWith('석궁.'));
      expect(
        [for (final section in schwarz.sections) section.title],
        [
          '기본정보',
          '종합검진',
          '프로필',
          '임상 진단 분석',
          '파일 자료 1',
          '파일 자료 2',
          '파일 자료 3',
          '파일 자료 4',
          '승진 기록',
        ],
      );
      expect(
        [for (final section in schwarz.sections) section.unlock.toCode()],
        [
          null,
          null,
          null,
          'trust:25',
          'trust:50',
          'trust:100',
          'trust:150',
          'trust:200',
          'elite:2:1',
        ],
      );
      expect(
        [for (final section in schwarz.sections.take(3)) section.kind],
        [
          ArchiveSectionKind.basic,
          ArchiveSectionKind.exam,
          ArchiveSectionKind.text,
        ],
      );
      // The indentation of a paragraph stays.
      expect(schwarz.sections[2].text, startsWith('    과거 시에스타'));
    });

    test('name the forms of Amiya', () {
      final amiya = archive('char_002_amiya');
      expect(amiya.forms, {
        'char_1001_amiya2': 'Guard',
        'char_1037_amiya3': 'Medic',
      });
      expect(amiya.sections, hasLength(11));
      expect(amiya.sections[0].formId, isNull);
      expect(
        amiya.sections[4].unlock,
        const OperatorTextUnlock.form('char_1001_amiya2'),
      );
      // The medic's own basic information and exam are laid out like the
      // first ones; the record both forms share belongs to neither.
      expect(amiya.sections[5].formId, 'char_1037_amiya3');
      expect(amiya.sections[5].kind, ArchiveSectionKind.basic);
      expect(amiya.sections[6].kind, ArchiveSectionKind.exam);
      expect(amiya.sections[9].formId, isNull);
      expect(amiya.sections[10].kind, ArchiveSectionKind.text);
    });

    test('take the folder of a free operator as the token', () {
      expect(archive('char_427_vigil').tokenName, '비질의 서류철');
      expect(archive('char_4019_ncdeer').tokenDescription, isEmpty);
    });

    test('leave out the placeholder contract of a reserve operator', () {
      final reserve = archive('char_513_apionr');
      expect(reserve.contractUsage, isEmpty);
      expect(reserve.contractDescription, isEmpty);
      expect(reserve.sections, isNotEmpty);
    });

    test('leave out characters that are no operators', () {
      expect(
        shards.values.expand((shard) => shard.operators.keys),
        isNot(contains(startsWith('npc_'))),
      );
    });

    test('keep the module stories by module', () {
      final modules = archive('char_340_shwaz').modules;
      expect(
        modules.keys,
        ['uniequip_001_shwaz', 'uniequip_002_shwaz', 'uniequip_003_shwaz'],
      );
      expect(modules['uniequip_001_shwaz'], contains('오퍼레이터 슈바르츠는'));
      // A module of a form is the operator's.
      expect(
        archive('char_002_amiya').modules,
        contains('uniequip_002_amiya3'),
      );
      // A temporary operator has modules but no files.
      expect(archive('char_617_sharp2').modules, hasLength(1));
    });

    test('of an unreleased operator come from the region ahead', () {
      final renature = archive(archiveUnreleasedId);
      expect(renature.unreleasedSource, 'cn');
      expect(renature.tokenName, '初旬的信物');
      expect(renature.sections.first.title, '基础档案');
      // What KR has is never replaced.
      expect(archive('char_340_shwaz').unreleasedSource, isNull);
    });
  });

  group('labelled rows', () {
    test('are read from KR brackets, a paragraph going to its label', () {
      final rows = archiveRowsOf(archive('char_340_shwaz').sections.first.text);
      expect(rows, hasLength(8));
      expect(rows.first, (label: '코드네임', value: '슈바르츠'));
      expect(rows[3], (label: '출신지', value: '림 빌리턴'));
      expect(rows[5], (label: '종족', value: '필라인'));
      expect(rows.last.label, '광석병 감염 상황');
      expect(rows.last.value, startsWith('체표면에'));
    });

    test('are read from CN brackets', () {
      final rows = archiveRowsOf(archive(archiveUnreleasedId).sections[1].text);
      expect(rows, hasLength(6));
      expect(rows.first, (label: '物理强度', value: '普通'));
    });

    test('tolerate a stray backtick and text above the first label', () {
      // Popukar's basic information in the EN table starts so.
      expect(
        archiveRowsOf('`[Code Name] Popukar\n[Gender] Female \n'),
        [
          (label: 'Code Name', value: 'Popukar'),
          (label: 'Gender', value: 'Female'),
        ],
      );
      expect(
        archiveRowsOf('Note\n\n[Race] Feline'),
        [(label: '', value: 'Note'), (label: 'Race', value: 'Feline')],
      );
    });

    test('are none in running text', () {
      expect(archiveRowsOf('A text with [brackets] inside.'), isEmpty);
      expect(archiveRowsOf(''), isEmpty);
    });
  });

  group('unlock rules', () {
    test('are read tolerantly', () {
      OperatorTextUnlock of(String type, [List<String> params = const []]) =>
          OperatorTextUnlock.ofTable(type, params);
      expect(of('DIRECT'), OperatorTextUnlock.direct);
      expect(of('FAVOR', ['40']), const OperatorTextUnlock.trust(40));
      expect(of('AWAKE', ['1', '1']), const OperatorTextUnlock.promotion(1, 1));
      expect(of('AWAKE'), OperatorTextUnlock.other);
      expect(of('FAVOR', ['x']), OperatorTextUnlock.other);
      expect(of('SOMETHING_NEW', ['1']), OperatorTextUnlock.other);
    });

    test('survive their code', () {
      for (final unlock in const [
        OperatorTextUnlock.direct,
        OperatorTextUnlock.trust(150),
        OperatorTextUnlock.promotion(2, 60),
        OperatorTextUnlock.form('char_1001_amiya2'),
        OperatorTextUnlock.other,
      ]) {
        expect(OperatorTextUnlock.fromCode(unlock.toCode()), unlock);
      }
    });
  });
}
