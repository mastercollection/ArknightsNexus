import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/raw_models/building_data.dart';
import 'package:arknight_nexus/services/normalizers/base_skill_normalizer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const normalizer = BaseSkillNormalizer();

  test('lists base skills slot by slot, then by promotion', () async {
    final skills = normalizer.normalize(
      RawBuildingData.fromJson(
        jsonDecode(
          await File('test/support/fixtures/raw/building_data.json')
              .readAsString(),
        ) as Map<String, Object?>,
      ),
    );

    // Bravo has no slots, so no entry.
    expect(skills.keys, ['char_002_amiya']);
    expect(skills['char_002_amiya']!.map((skill) => skill.toJson()), [
      {
        'buffId': 'control_tra_spd[000]',
        'name': 'Cooperation',
        'description': 'Order efficiency <@cc.vup>+7%</>',
        'roomType': 'CONTROL',
        'color': '#005752',
      },
      {
        'buffId': 'control_tra_spd[010]',
        'name': 'Cooperation II',
        'description':
            'Order efficiency <@cc.vup>+10%</> (<\$cc.bd_a1>Perception</>)',
        'roomType': 'CONTROL',
        'unlockElite': 2,
        'color': '#005752',
      },
      // `buff_missing` after it is not in `buffs` and is left out.
      {
        'buffId': 'dorm_rec_all[010]',
        'name': 'Comfort',
        'description': 'Morale recovery <@cc.vup>+0.15</>',
        'roomType': 'DORMITORY',
        'unlockElite': 1,
        'unlockLevel': 30,
        'color': '#21cdcb',
      },
    ]);
  });

  test('gives nothing for a table without base skills', () {
    expect(normalizer.normalize(const RawBuildingData()), isEmpty);
    expect(
      normalizer.normalize(
        RawBuildingData.fromJson(const {
          'chars': {
            'char_x': {
              'buffChar': [
                {
                  'buffData': [
                    {'buffId': 'unknown', 'cond': null},
                  ],
                },
                {'buffData': null},
                'broken',
              ],
            },
          },
          'buffs': 3,
        }),
      ),
      isEmpty,
    );
  });
}
