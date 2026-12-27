import 'dart:convert';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/operator_forms.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/services/normalizers/packs/operator_forms_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/operator_forms/operator_forms_fixture.dart';

void main() {
  late OperatorFormsData data;

  setUpAll(() => data = operatorFormsFixtureData());

  test('is one enabled pack of the region itself', () {
    expect(operatorFormsPack.id, 'operator_forms');
    expect(operatorFormsPack.enabled, isTrue);
    for (final region in RegionCode.values) {
      expect(operatorFormsPack.sourceRegions(region), isEmpty);
    }
    final shards = operatorFormsPack.normalize(operatorFormsFixtureInput());
    expect(shards.keys, ['']);

    final json = jsonEncode(operatorFormsPack.encode(shards['']!));
    final decoded = operatorFormsPack.decode(
      jsonDecode(json) as Map<String, Object?>,
    );
    expect(jsonEncode(operatorFormsPack.encode(decoded)), json);
  });

  test("lists Amiya's forms with what unlocks them", () {
    expect(
      [
        for (final form in data.forms)
          (
            form.operator.id,
            form.operator.name,
            form.operator.profession,
            form.operator.branch,
            form.baseId,
            form.unlockStageIds.join(),
          ),
      ],
      [
        (
          'char_1001_amiya2',
          '阿米娅',
          'Guard',
          '术战者',
          'char_002_amiya',
          'main_08-16',
        ),
        (
          'char_1037_amiya3',
          '阿米娅',
          'Medic',
          '咒愈师',
          'char_002_amiya',
          'main_14-20',
        ),
      ],
    );
  });

  test('a form has its own skills, stats and modules', () {
    final guard = data.forms.first.operator;

    expect([for (final skill in guard.skills) skill.name], ['影霄·奔夜', '影霄·绝影']);
    expect(guard.eliteCaps, [50, 70, 80]);
    expect(guard.stats.last.max.hp, 2629);
    expect(guard.stats.last.max.attack, 657);
    // The table lists the modules of all three under char_002_amiya.
    expect(
      [
        for (final module in guard.modules)
          (module.uniEquipId, module.tmplId, module.charId),
      ],
      [
        ('uniequip_001_amiya2', 'char_1001_amiya2', 'char_002_amiya'),
        ('uniequip_002_amiya2', 'char_1001_amiya2', 'char_002_amiya'),
      ],
    );
  });

  test('lists the operators nobody can obtain, no summon and no device', () {
    expect(
      [for (final operator in data.reserve) (operator.id, operator.rarity)],
      [
        ('char_612_accast', 6),
        ('char_611_acnipe', 6),
        ('char_504_rguard', 3),
      ],
    );
    final pith = data.reserve.first;
    expect(pith.name, 'Pith');
    expect(pith.skills, hasLength(3));
    expect(pith.modules.last.attackRange!.id, '3-1');
    // A reserve operator without skills or elite 2.
    expect(data.reserve.last.skills, isEmpty);
    expect(data.reserve.last.eliteCaps, [40, 55]);
  });

  test('texts are cleaned like those of the snapshot', () {
    final input = operatorFormsFixtureInput();
    final before = jsonEncode(input.tables);
    expect(before, contains(r'每次攻击额外攻击1个目标\\n'));

    final reserve = operatorFormsPack.normalize(input)['']!.reserve;

    final skill = reserve[1].skills[1];
    expect(skill.id, 'skchr_acnipe_2');
    expect(skill.levels.first.description, contains('攻击1个目标\n<@ba.rem>'));
    // The tables are the other packs' as well.
    expect(jsonEncode(input.tables), before);
  });

  test('groups the versions of an operator, each under every one', () {
    const chen = ['char_010_chen', 'char_1013_chen2', 'char_1050_chen3'];
    expect(data.versions, {
      'char_502_nblade': ['char_502_nblade', 'char_1029_yato2'],
      'char_1029_yato2': ['char_502_nblade', 'char_1029_yato2'],
      for (final id in chen) id: chen,
    });
    expect(
      data.otherVersionsOf('char_1013_chen2'),
      ['char_010_chen', 'char_1050_chen3'],
    );
    // A group of one is no group.
    expect(data.otherVersionsOf('char_002_amiya'), isEmpty);
    expect(
      (operatorFormsPack.encode(data)['versions']! as List).length,
      2,
      reason: 'a group is written once',
    );
  });

  test('a form the patch table does not describe is left out', () {
    final input = operatorFormsFixtureInput();
    final patch = input.tables['char_patch_table.json']!;
    (patch['patchChars']! as Map).remove('char_1037_amiya3');

    final forms = operatorFormsPack.normalize(input)['']!.forms;

    expect([for (final form in forms) form.operator.id], ['char_1001_amiya2']);
  });

  test('a missing table fails the pack', () {
    final input = operatorFormsFixtureInput();
    expect(
      () => operatorFormsPack.normalize(
        PackInput(
          region: input.region,
          version: input.version,
          tables: {...input.tables}..remove('char_patch_table.json'),
        ),
      ),
      throwsA(isA<ParseFailure>()),
    );
  });

  test('odd JSON gives empty parts', () {
    expect(operatorFormsPack.decode(const {}).toJson(), isEmpty);
    expect(
      operatorFormsPack.decode(const {
        'forms': {},
        'reserve': 'x',
        'versions': [3],
      }).toJson(),
      isEmpty,
    );
  });
}
