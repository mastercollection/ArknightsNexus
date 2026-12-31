import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/packs/operator_forms.dart';
import 'package:arknight_nexus/features/search/search_match.dart';
import 'package:arknight_nexus/features/search/sources/search_source.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/services/normalizers/packs/operator_forms_pack.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_pack_service.dart';
import '../../operators/operator_forms_fixture.dart';
import '../search_test_support.dart';

/// The search with a further class for an operator of its data: Texas stands
/// in for Amiya, whom the search fixture does not have.
ProviderContainer _withForms() {
  final guard = formsFixtureData.forms.first.operator;
  final data = OperatorFormsData(
    forms: [OperatorForm(operator: guard, baseId: 'char_102_texas')],
    reserve: formsFixtureData.reserve,
  );
  return searchContainer(
    overrides: [
      packServiceProvider.overrideWithValue(
        FakePackService()..put(RegionCode.kr, operatorFormsPack, data),
      ),
    ],
  );
}

void main() {
  group('operators', () {
    test('by name: the whole name first', () async {
      final found = await searchHits(searchContainer(), 'operators', '텍사스');
      expect(hitIds(found), ['char_102_texas', 'char_1028_texas2']);
      expect(found.first.rank, SearchRank.exact);
      expect(found.first.subtitle, '★5 · 뱅가드 · 척후병');
      expect(found.first.art, SearchArt.operator);
    });

    test('by code name, without marks', () async {
      expect(
        hitIds(await searchHits(searchContainer(), 'operators', 'pozemka')),
        ['char_4055_bgsnow'],
      );
      expect(
        hitIds(await searchHits(searchContainer(), 'operators', "ch'en")).first,
        'char_010_chen',
      );
    });

    test('by code name, typed without the apostrophe', () async {
      final chen = await searchHits(searchContainer(), 'operators', 'chen');
      expect(hitIds(chen), ['char_010_chen', 'char_1013_chen2']);
      expect(chen.first.rank, SearchRank.exact);
      expect(
        hitIds(await searchHits(searchContainer(), 'operators', 'kaltsit')),
        ['char_003_kalts'],
      );
    });

    test('by class, in Korean and in English, and by branch', () async {
      const medics = {
        'char_003_kalts',
        'char_181_flower',
        'char_128_plosis',
        'char_108_silent',
      };
      final korean = await searchHits(searchContainer(), 'operators', '메딕');
      expect(hitIds(korean).toSet(), medics);
      // A branch named like its class is written once.
      expect(
        korean.firstWhere((hit) => hit.id == 'char_003_kalts').subtitle,
        '★6 · 메딕',
      );
      final english = await searchHits(searchContainer(), 'operators', 'medic');
      expect(hitIds(english).toSet(), medics);
      expect(english.map((hit) => hit.subtitle), everyElement(contains('메딕')));
      expect(
        english.map((hit) => hit.subtitle),
        everyElement(isNot(contains('Medic'))),
      );
      expect(
        hitIds(await searchHits(searchContainer(), 'operators', '헤비슈터')),
        ['char_4055_bgsnow', 'char_340_shwaz'],
      );
    });

    test('by skill and talent, which the row then names', () async {
      final skill = await searchHits(searchContainer(), 'operators', '진은참');
      expect(hitIds(skill), ['char_172_svrash']);
      expect(skill.single.subtitle, '★6 · 가드 · 로드 · 진은참');
      final talent = await searchHits(searchContainer(), 'operators', 'mon3tr');
      expect(hitIds(talent), ['char_003_kalts']);
    });

    test('unreleased ones follow the preference', () async {
      final shown = await searchHits(searchContainer(), 'operators', '罗兰');
      expect(shown.single.unreleasedSource, 'cn');
      expect(
        await searchHits(
          searchContainer(
            overrides: [includeUnreleasedProvider.overrideWithValue(false)],
          ),
          'operators',
          '罗兰',
        ),
        isEmpty,
      );
    });

    test('a further class of an operator, by name, class, branch and skill',
        () async {
      const guard = 'char_1001_amiya2';
      final byName = await searchHits(_withForms(), 'operators', 'amiya');
      expect(hitIds(byName), [guard]);
      expect(byName.single.title, '아미야');
      expect(byName.single.subtitle, '★5 · 가드 · 아츠 파이터');
      expect(byName.single.unreleasedSource, isNull);

      expect(
        hitIds(await searchHits(_withForms(), 'operators', '가드')),
        contains(guard),
      );
      expect(
        hitIds(await searchHits(_withForms(), 'operators', '아츠 파이터')),
        [guard],
      );
      expect(
        hitIds(await searchHits(_withForms(), 'operators', '영소·분야')),
        [guard],
      );
      // Without the pack the search still finds everyone else.
      expect(
        await searchHits(searchContainer(), 'operators', 'amiya'),
        isEmpty,
      );
    });

    test('never an operator nobody can obtain', () async {
      final container = _withForms();
      for (final OperatorDetail(:id, :name, :codename)
          in formsFixtureData.reserve) {
        for (final text in [name, codename, id]) {
          expect(
            hitIds(await searchHits(container, 'operators', text)),
            isNot(contains(id)),
            reason: text,
          );
        }
      }
    });
  });
}
