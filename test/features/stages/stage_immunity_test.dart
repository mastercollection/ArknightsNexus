import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/features/enemies/enemy_section_widgets.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/stages/stage_enemy_view.dart';
import 'package:arknight_nexus/features/stages/stage_providers.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/enemy_service.dart';
import 'package:arknight_nexus/services/stage_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../home/home_test_support.dart';

void main() {
  OperatorSummary operator(
    String id,
    List<String> applied, {
    String? unreleasedSource,
  }) =>
      OperatorSummary(
        id: id,
        name: id,
        rarity: 6,
        profession: 'Caster',
        branch: '',
        teams: const [],
        nations: const [],
        groups: const [],
        baApplied: applied,
        thumbnailHue: 0,
        unreleasedSource: unreleasedSource,
      );

  test('lists the operators that apply the term of each immunity', () {
    final info = StageImmunityInfo.build(
      {'ba.stun': '기절', 'ba.sleep': '수면', 'ba.palsy': '마비'},
      [
        operator('char_stun', ['ba.stun', 'ba.sluggish']),
        operator('char_sleep', ['ba.sleep']),
        operator('char_both', ['ba.sleep', 'ba.stun']),
      ],
    );

    expect(
      info.operators['stun']!.map((o) => o.id),
      ['char_stun', 'char_both'],
    );
    expect(
      info.operators['sleep']!.map((o) => o.id),
      ['char_sleep', 'char_both'],
    );
    expect(info.operators['palsy'], isEmpty);
    // No term name in the data: no operators and the app's own label.
    expect(info.operators.containsKey('silence'), isFalse);

    const i18n = NexusI18n(RegionCode.kr);
    expect(info.label(i18n, 'stun'), '기절');
    expect(info.label(i18n, 'silence'), '침묵');
  });

  test('names what the enemy table marks in every region, and nothing else',
      () {
    const info = StageImmunityInfo();
    for (final region in RegionCode.values) {
      final i18n = NexusI18n(region);
      for (final status in [
        ...enemyStatuses,
        'teleport',
        'groundBound',
        'isolate',
      ]) {
        expect(info.names(i18n, status), isTrue, reason: '$region $status');
      }
      expect(info.names(i18n, 'someFutureField'), isFalse);
    }
  });

  testWidgets('an immunity without a name is not shown by its field name',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: EnemyStatusPanel(
            i18n: NexusI18n(RegionCode.kr),
            immunities: ['stun', 'groundBound', 'someFutureField'],
          ),
        ),
      ),
    );
    expect(find.text('지면 속박'), findsOneWidget);
    expect(find.textContaining('someFutureField'), findsNothing);
    expect(find.textContaining('stages.immune'), findsNothing);
  });

  test('an operator not released yet is listed only while they are wanted',
      () async {
    Future<Iterable<String>> stunners({required bool includeUnreleased}) async {
      final container = ProviderContainer(
        overrides: [
          stageServiceProvider.overrideWithValue(const _Terms()),
          operatorServiceProvider.overrideWithValue(
            HomeFakeOperatorService(
              summaries: [
                operator('char_own', ['ba.stun']),
                operator('char_ahead', ['ba.stun'], unreleasedSource: 'cn'),
              ],
            ),
          ),
          includeUnreleasedProvider.overrideWithValue(includeUnreleased),
        ],
      );
      addTearDown(container.dispose);
      final info = await container
          .read(stageImmunityInfoOfProvider(RegionCode.kr).future);
      return info.operators['stun']!.map((operator) => operator.id);
    }

    expect(
      await stunners(includeUnreleased: true),
      ['char_own', 'char_ahead'],
    );
    expect(await stunners(includeUnreleased: false), ['char_own']);
  });
}

class _Terms implements StageService {
  const _Terms();

  @override
  Future<Map<String, String>> termNames(RegionCode region) async =>
      const {'ba.stun': '기절'};

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
