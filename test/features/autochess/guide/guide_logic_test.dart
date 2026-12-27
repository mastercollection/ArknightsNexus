import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/autochess.dart';
import 'package:arknight_nexus/features/autochess/guide/guide_filter.dart';
import 'package:arknight_nexus/features/autochess/guide/guide_labels.dart';
import 'package:arknight_nexus/features/autochess/guide/guide_lookup.dart';
import 'package:arknight_nexus/features/autochess/guide/guide_totals.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/autochess_sample.dart';
import '../../../support/fixtures/packs/autochess/autochess_fixture.dart';

const _i18n = NexusI18n(RegionCode.kr);
const _sample = autochessSampleSeason;

AutochessBond _bond(String id) => _sample.bondById(id)!;

void main() {
  final shards = autochessFixtureShards(RegionCode.kr);
  final season3 = shards[act3]!.season!;

  group('the filter', () {
    final facets = [
      GuideFacet<AutochessPiece>(
        id: 'tier',
        label: 'tier',
        options: const [('1', '1'), ('2', '2'), ('3', '3')],
        valuesOf: (piece) => ['${piece.tier}'],
      ),
      GuideFacet<AutochessPiece>(
        id: 'bond',
        label: 'bond',
        options: const [
          (sampleCoreBond, 'core'),
          (sampleTextStepsBond, 'text'),
        ],
        valuesOf: (piece) => piece.bondIds,
      ),
    ];
    GuideView<AutochessPiece> apply(GuideFilter filter) => applyGuideFilter(
          _sample.operatorPieces,
          facets,
          filter,
          textOf: (piece) => piece.name,
        );

    test('keeps what has one value of each facet', () {
      final view = apply(
        const GuideFilter(
          chosen: {
            'tier': {'1', '2'},
            'bond': {sampleCoreBond},
          },
        ),
      );
      expect(
        [for (final piece in view.entries) piece.id],
        ['sample_yan_1_a', 'sample_yan_2_a', 'sample_yan_3_a'],
      );
    });

    test('counts an option by what the other facets leave', () {
      final view = apply(const GuideFilter().withChosen('tier', {'1'}));
      // Its own choice does not empty the other tiers.
      expect(view.counts['tier']!['2'], greaterThan(0));
      expect(view.counts['bond'], containsPair(sampleCoreBond, 2));
      expect(view.counts['bond'], containsPair(sampleTextStepsBond, 1));
    });

    test('searches the text without case and markup', () {
      expect(
        apply(const GuideFilter(query: ' 멜란사 ')).entries.single.id,
        'sample_vic_1_a',
      );
      final view = applyGuideFilter(
        _sample.items,
        const <GuideFacet<AutochessItem>>[],
        const GuideFilter(query: 'hp +20%'),
        textOf: (item) => item.text,
      );
      expect(view.entries.single.id, samplePlainItem);
    });
  });

  test('the text of a tile is one line without markup', () {
    expect(
      autochessPlainText('<@ba.vup>+15%</>\n<전투 중> <\$ba.sleep>수면</>'),
      '+15% <전투 중> 수면',
    );
  });

  test('a value has the digits it needs', () {
    expect(autochessValue(0.009, percent: true), '0.9%');
    expect(autochessValue(0.00025, percent: true), '0.025%');
    expect(autochessValue(0.285, percent: true), '28.5%');
    expect(autochessValue(5000, percent: false), '5000');
    expect(autochessValue(-0.05, percent: false), '-0.05');
    expect(autochessValue(1.15, percent: false), '1.15');
  });

  group('a skill', () {
    AutochessBand band(String text, List<String> skills) => AutochessBand(
          id: 'band',
          name: '',
          text: text,
          totalHp: 1,
          skills: [
            for (final text in skills)
              AutochessBandSkill(text: text, kind: 'ACTIVE'),
          ],
        );

    test('is left out when the strategy says the same', () {
      expect(
        autochessOwnSkillTexts(
          band('<@a.b>点击使用（消耗1）</>：刷新\n<核心>', ['点击使用：刷新']),
        ),
        isEmpty,
      );
      expect(
        autochessOwnSkillTexts(band('[A] 오퍼', ['[A] 1명 획득'])),
        hasLength(1),
      );
    });

    test('says how often it can be used only where the table does', () {
      String? uses(int uses, String limit) => autochessSkillUses(
            _i18n,
            AutochessBandSkill(
              text: '',
              kind: 'ACTIVE',
              uses: uses,
              limit: limit,
            ),
          );
      expect(uses(2, 'ROUND_RESET'), '라운드당 2회');
      expect(uses(1, 'ALL_LIMIT'), '시뮬레이션당 1회');
      expect(uses(3, 'COOLDOWN'), '3라운드마다 사용 가능');
      expect(uses(0, 'ROUND_RESET'), isNull);
      expect(uses(2, ''), isNull);
    });
  });

  group('a bond', () {
    test('says when it is on', () {
      String condition(String id) => autochessBondCondition(_i18n, _bond(id));
      expect(condition(sampleCoreBond), '전장 · 3명 이상이면 활성화');
      expect(condition(sampleDeckBond), '전장 + 정비 구역 · 2명 이상이면 활성화');
      expect(condition(sampleSoloBond), '전장 · 정확히 1명일 때만 활성화');
      expect(
        condition(sampleGoldenBond),
        '전장 (모든 맹약) · 정예화 2명 이상이면 활성화',
      );
      expect(
        autochessBondCondition(
          _i18n,
          const AutochessBond(
            id: 'x',
            name: '',
            kind: AutochessBondKind.regular,
            counts: [1, 4],
            rule: AutochessBondRule.below,
            text: '',
          ),
        ),
        '전장 · 1명부터 활성화, 4명부터 해제',
      );
      expect(
        autochessBondCondition(
          _i18n,
          const AutochessBond(
            id: 'x',
            name: '',
            kind: AutochessBondKind.regular,
            counts: [],
            rule: AutochessBondRule.other,
            text: '',
          ),
        ),
        '활성화 조건은 본문을 참고하세요',
      );
    });

    test('names its steps by what they count', () {
      String steps(String id) => autochessBondSteps(_i18n, _bond(id));
      expect(steps(sampleCoreBond), '3명 → 6명');
      expect(steps(sampleDeckBond), '중첩 80 → 중첩 150');
      expect(steps(sampleGoldenBond), '정예화 2명 → 정예화 5명');
      // Only the text names them: nothing is claimed here.
      expect(steps(sampleTextStepsBond), isEmpty);
    });

    test('has its operators by tier', () {
      expect(
        _sample.piecesOf(_bond(sampleCoreBond)).map(
              (tier, pieces) => MapEntry(tier, pieces.length),
            ),
        {1: 2, 2: 1, 3: 1, 4: 1, 6: 1},
      );
    });

    test('says which modes lack it', () {
      expect(
        [
          for (final mode in _sample.modesWithout(_bond(sampleDeckBond)))
            mode.id,
        ],
        [sampleShortMode],
      );
    });
  });

  group('modes', () {
    test('of a real season come in the groups its strategies tell apart', () {
      final groups = autochessModeGroups(season3);
      for (final group in groups) {
        expect({for (final mode in group) mode.type}, hasLength(1));
      }
      expect(
        [for (final group in groups) ...group],
        season3.modes,
        reason: 'none is lost and the order stays',
      );
    });

    test('all of a type are named by the type, some by their names', () {
      AutochessMode mode(String id, String name, AutochessModeType type) =>
          AutochessMode(id: id, name: name, type: type);
      final modes = [
        mode('t', '입문', AutochessModeType.local),
        mode('s1', '표준', AutochessModeType.single),
        mode('s2', '험지', AutochessModeType.single),
        mode('s3', '극한', AutochessModeType.single),
        mode('m1', '표준', AutochessModeType.multi),
        mode('m2', '협동', AutochessModeType.multi),
      ];
      final season = AutochessSeason(
        info: _sample.info,
        rules: _sample.rules,
        modes: modes,
      );
      String names(List<int> indexes) => autochessModeNames(
            _i18n,
            season,
            [for (final index in indexes) modes[index]],
          );
      expect(names([1, 2, 3, 4, 5]), '독립 시뮬레이션, 연합 시뮬레이션');
      expect(names([0, 2, 3]), '입문, 험지 – 극한');
      // Both types have a '표준'.
      expect(names([1, 4]), '독립 시뮬레이션 · 표준, 연합 시뮬레이션 · 표준');
    });

    test('an effect loses the dot its language starts it with', () {
      expect(autochessEffectLine('·보상 없음'), '보상 없음');
      expect(autochessEffectLine('・報酬なし'), '報酬なし');
      expect(autochessEffectLine('No reward'), 'No reward');
    });
  });

  test('rewards add up by item, in the order they first come', () {
    const reward = AutochessReward.new;
    final totals = autochessRewardTotals([
      reward(points: 1, itemId: 'a', itemType: 'MATERIAL', count: 2),
      reward(points: 2, itemId: 'b', itemType: 'MATERIAL', count: 1),
      reward(points: 3, itemId: 'a', itemType: 'MATERIAL', count: 5),
    ]);
    expect(
      [for (final total in totals) (total.itemId, total.count)],
      [
        ('a', 7),
        ('b', 1),
      ],
    );
  });

  test('the shop total leaves out what has no limit', () {
    expect(
      autochessShopTotal(const [
        AutochessShopGood(
          itemId: 'a',
          itemType: 'MATERIAL',
          count: 1,
          price: 40,
          stock: 10,
        ),
        AutochessShopGood(
          itemId: 'b',
          itemType: 'MATERIAL',
          count: 1,
          price: 5,
        ),
      ]),
      400,
    );
  });
}
