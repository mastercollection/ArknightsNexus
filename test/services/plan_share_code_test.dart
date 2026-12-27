import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/services/plan_cost_service.dart';
import 'package:arknight_nexus/services/plan_form_modules.dart';
import 'package:arknight_nexus/services/plan_share_code.dart';
import 'package:arknight_nexus/services/share_code.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/plan/plan_fixture.dart';
import '../features/plan/plan_forms_fixture.dart';

const _service = DartPlanCostService();

String _codeOf(Object? json) => encodeShareCode(
      kind: 'p',
      version: 1,
      payload: utf8.encode(jsonEncode(json)),
    );

Matcher _throwsCode(ShareCodeError error) => throwsA(
      isA<ShareCodeException>().having((e) => e.error, 'error', error),
    );

/// The 100 operators of the CN tables with the most modules, at targets a
/// seeded [Random] picked.
List<PlanShareEntry> _bigPlan() {
  final json = jsonDecode(
    File('test/features/plan/fixtures/plan_share_ids_cn.json')
        .readAsStringSync(),
  ) as Map<String, Object?>;
  final random = Random(7);
  return [
    for (final row in json['operators']! as List<Object?>)
      if (row case [final String id, final int skills, final List modules])
        PlanShareEntry(
          operatorId: id,
          elite: 2,
          level: 1 + random.nextInt(90),
          skillLevel: 7,
          masteries: [for (var i = 0; i < skills; i++) random.nextInt(4)],
          modules: {
            for (final module in modules)
              module as String: 1 + random.nextInt(3),
          },
        ),
  ];
}

void main() {
  final fixture = PlanKrFixture.load();

  test('a target survives the round trip, the current state stays out', () {
    final detail = fixture.operator(PlanKrFixture.exusiai);
    final plan = _service.resolvePlanOperator(
      detail,
      const UserPlanOperator(
        operatorId: PlanKrFixture.exusiai,
        current: UserPlanOperatorState(
          elite: 1,
          level: 37,
          skillLevels: [5, 5, 5],
        ),
        target: UserPlanOperatorState(
          elite: 2,
          level: 60,
          skillLevels: [7, 9, 10],
          modules: [
            UserPlanModule(
              moduleId: 'uniequip_002_angel',
              currentStage: 0,
              targetStage: 2,
            ),
            UserPlanModule(
              moduleId: 'uniequip_003_angel',
              currentStage: 0,
              targetStage: 0,
            ),
          ],
        ),
      ),
    );

    final code =
        encodePlanShareCode([PlanShareEntry.of(_service, detail, plan)]);
    final payload = utf8.decode(
      decodeShareCode(code, kind: 'p', maxVersion: 1).payload,
    );
    expect(
      payload,
      '[["char_103_angel",2,60,7,[0,2,3],{"uniequip_002_angel":2}]]',
    );

    final entry = decodePlanShareCode(code).single;
    final target = entry.targetFor(_service, detail);
    expect((target.elite, target.level), (2, 60));
    expect(target.skillLevels, [7, 9, 10]);
    expect(target.module('uniequip_002_angel')!.targetStage, 2);
    // Left out of the code means stage 0, not the default target.
    expect(target.module('uniequip_003_angel')!.targetStage, 0);
    expect(entry.unknownModulesOf(detail), 0);
  });

  test('a target is cut to what the operator has in the region', () {
    const entry = PlanShareEntry(
      operatorId: PlanKrFixture.popukar,
      elite: 2,
      level: 20,
      skillLevel: 7,
      masteries: [3, 3, 3],
      modules: {'uniequip_002_popka': 3},
    );
    final detail = fixture.operator(PlanKrFixture.popukar);
    final target = entry.targetFor(_service, detail);

    // No Elite 2: the end of Elite 1. No mastery either.
    expect((target.elite, target.level), (1, 55));
    final skills = _service.readSkillState(detail, target);
    expect(skills.level, 7);
    expect(skills.masteries, [0]);
    expect(entry.unknownModulesOf(detail), 1);
  });

  test('an old code gives the modules of the forms to the forms', () {
    final forms = PlanFormsFixture.load();
    const code = PlanShareEntry(
      operatorId: PlanFormsFixture.amiya,
      elite: 2,
      level: 80,
      skillLevel: 7,
      masteries: [3, 0],
      modules: {
        'uniequip_002_amiya': 3,
        'uniequip_002_amiya2': 2,
        'uniequip_002_amiya3': 3,
      },
    );
    final entries = splitFormModules([code], forms.forms.forms);
    expect(
      {for (final entry in entries) entry.operatorId: entry.modules},
      {
        PlanFormsFixture.amiya: {'uniequip_002_amiya': 3},
        PlanFormsFixture.guard: {'uniequip_002_amiya2': 2},
        PlanFormsFixture.medic: {'uniequip_002_amiya3': 3},
      },
    );
    expect(entries.first.elite, 2);
    expect(entries.first.masteries, [3, 0]);
    for (final entry in entries) {
      final detail = forms.detail(entry.operatorId);
      expect(entry.unknownModulesOf(detail), 0);
      final target = entry.targetFor(_service, detail);
      expect(target.module(entry.modules.keys.single)!.targetStage,
          entry.modules.values.single);
    }

    // The code's own entry of a form counts.
    const guard = PlanShareEntry(
      operatorId: PlanFormsFixture.guard,
      elite: 0,
      level: 1,
      modules: {'uniequip_002_amiya2': 1},
    );
    final both = splitFormModules([code, guard], forms.forms.forms);
    expect(
      [for (final entry in both) entry.operatorId],
      [PlanFormsFixture.amiya, PlanFormsFixture.medic, PlanFormsFixture.guard],
    );
    expect(both.last.modules, {'uniequip_002_amiya2': 1});

    // Without the pack that has the forms, a plan keeps them for later.
    final failed = forms.detail(PlanFormsFixture.amiya, failed: true);
    expect(code.unknownModulesOf(failed), 0);
    expect(
      code.targetFor(_service, failed).module('uniequip_002_amiya3'),
      isNotNull,
    );
  });

  test('a form and a module of a region ahead survive the round trip', () {
    final forms = PlanFormsFixture.load();
    UserPlanOperator planOf(PlanOperatorDetail detail) {
      final start = _service.createDefaultPlanOperator(detail);
      return start.copyWith(
        target: start.target.copyWith(
          skillLevels: [8, 7, 7],
          modules: [
            for (final module in start.target.modules)
              if (module.moduleId == PlanFormsFixture.aheadModule)
                UserPlanModule(
                  moduleId: module.moduleId,
                  currentStage: 0,
                  targetStage: 2,
                )
              else
                module,
          ],
        ),
      );
    }

    final details = [
      forms.detail(PlanFormsFixture.guard),
      forms.detail(PlanFormsFixture.shu),
    ];
    final code = encodePlanShareCode([
      for (final detail in details)
        PlanShareEntry.of(_service, detail, planOf(detail)),
    ]);
    final entries = decodePlanShareCode(code);
    for (final (index, detail) in details.indexed) {
      expect(entries[index].operatorId, detail.id);
      expect(entries[index].unknownModulesOf(detail), 0);
      expect(
        entries[index].targetFor(_service, detail).toJson(),
        _service.resolvePlanOperator(detail, planOf(detail)).target.toJson(),
      );
    }

    // Where the data of the region ahead cannot be loaded, the module is
    // kept instead of being taken for an unknown one.
    final failed = forms.detail(PlanFormsFixture.shu, failed: true);
    expect(entries[1].unknownModulesOf(failed), 0);
    final target = entries[1].targetFor(_service, failed);
    expect(target.module(PlanFormsFixture.aheadModule)!.targetStage, 2);
    // And one a plan only keeps goes into a code as well.
    expect(
      PlanShareEntry.of(
        _service,
        failed,
        _service.resolvePlanOperator(failed, planOf(details[1])),
      ).modules,
      containsPair(PlanFormsFixture.aheadModule, 2),
    );
  });

  test('100 operators with every module stay under 4 KB of text', () {
    final entries = _bigPlan();
    expect(entries, hasLength(100));

    final code = encodePlanShareCode(entries);
    expect(code.length, lessThan(4 * 1024));

    final decoded = decodePlanShareCode(code);
    expect(decoded, hasLength(100));
    for (final (index, entry) in entries.indexed) {
      expect(decoded[index].operatorId, entry.operatorId);
      expect(decoded[index].level, entry.level);
      expect(decoded[index].masteries, entry.masteries);
      expect(decoded[index].modules, entry.modules);
    }
  });

  test('the link and what is pasted lead to the code', () {
    final code = encodePlanShareCode(_bigPlan().take(3).toList());
    final link = planShareLink(code);
    expect('$link', contains('/plan?p=$code'));
    expect(findPlanShareCode('  $link\n'), code);
    expect(findPlanShareCode(code), code);
    expect(findPlanShareCode('hello'), isNull);
  });

  test('an operator listed twice counts once', () {
    final entries = decodePlanShareCode(
      _codeOf([
        ['char_103_angel', 1, 10, 4, <int>[]],
        ['char_103_angel', 2, 90, 7, <int>[]],
      ]),
    );
    expect(entries.single.level, 10);
  });

  test('a payload that is not a plan is malformed', () {
    for (final json in <Object?>[
      null,
      <String, Object?>{},
      <Object?>[],
      ['char_103_angel'],
      [
        ['char_103_angel', 2, 60, 7],
      ],
      [
        ['', 2, 60, 7, <int>[]],
      ],
      [
        ['char_103_angel', 3, 60, 7, <int>[]],
      ],
      [
        ['char_103_angel', 2, 0, 7, <int>[]],
      ],
      [
        ['char_103_angel', 2, 91, 7, <int>[]],
      ],
      [
        ['char_103_angel', 2, 60, 8, <int>[]],
      ],
      [
        ['char_103_angel', 2, 60.5, 7, <int>[]],
      ],
      [
        [
          'char_103_angel',
          2,
          60,
          7,
          [4],
        ],
      ],
      [
        [
          'char_103_angel',
          2,
          60,
          7,
          <int>[],
          {'uniequip_002_angel': 4},
        ],
      ],
      [
        ['char_103_angel', 2, 60, 7, <int>[], 'x'],
      ],
    ]) {
      expect(
        () => decodePlanShareCode(_codeOf(json)),
        _throwsCode(ShareCodeError.malformed),
        reason: '$json',
      );
    }
    expect(
      () => decodePlanShareCode(
        encodeShareCode(kind: 'p', version: 1, payload: [0xff, 0xfe]),
      ),
      _throwsCode(ShareCodeError.malformed),
    );
  });

  test('the code of another tool or a newer app is named as such', () {
    expect(
      () => decodePlanShareCode(
        encodeShareCode(kind: 'x', version: 1, payload: utf8.encode('[]')),
      ),
      _throwsCode(ShareCodeError.wrongKind),
    );
    expect(
      () => decodePlanShareCode(
        encodeShareCode(kind: 'p', version: 2, payload: utf8.encode('[]')),
      ),
      _throwsCode(ShareCodeError.newerVersion),
    );
  });
}
