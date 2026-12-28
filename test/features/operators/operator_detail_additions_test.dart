import 'dart:convert';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/app/theme.dart';
import 'package:arknight_nexus/data_sources/image_source.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/region_reference.dart';
import 'package:arknight_nexus/domain/sync_status.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/operators/operator_detail_panels.dart';
import 'package:arknight_nexus/features/operators/operator_detail_screen.dart';
import 'package:arknight_nexus/features/operators/operator_detail_view_model.dart';
import 'package:arknight_nexus/features/operators/operators_common.dart';
import 'package:arknight_nexus/features/operators/sections/operator_base_skills_section.dart';
import 'package:arknight_nexus/features/operators/sections/operator_related_block.dart';
import 'package:arknight_nexus/features/operators/sections/operator_sections.dart';
import 'package:arknight_nexus/features/shared/operator_obtain.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/features/tools/tool_registry.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/i18n/nexus_messages.g.dart';
import 'package:arknight_nexus/i18n/nexus_messages_extra.dart';
import 'package:arknight_nexus/repositories/user_data_repository.dart';
import 'package:arknight_nexus/services/image_cache_service.dart';
import 'package:arknight_nexus/services/operator_service.dart';
import 'package:arknight_nexus/services/operator_stats.dart';
import 'package:arknight_nexus/services/region_readiness.dart';
import 'package:arknight_nexus/services/region_sync_service.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_rich_text.dart';
import 'package:arknight_nexus/ui/redesign/rd_scroll_strip.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/fake_pack_service.dart';
import '../../support/noop_app_logger.dart';
import '../../support/tool_test_support.dart';

const _i18n = NexusI18n(RegionCode.kr);

String _t(String key, [Map<String, Object?> params = const {}]) =>
    _i18n.t('rd.operators.detail2.$key', params);

/// Schwarz from the KR tables (see [_schwarzJson]).
final _schwarz = OperatorDetail.fromJson(
  Map<String, Object?>.from(jsonDecode(_schwarzJson) as Map),
);

/// The six Heavyshooters, the three Shaper Casters (one of them not released
/// in KR) and Exusiai, as the KR list has them.
final _summaries = [
  for (final entry in jsonDecode(_summariesJson) as List)
    OperatorSummary.fromJson(Map<String, Object?>.from(entry as Map)),
];

const _schwarzId = 'char_340_shwaz';
const _provenceId = 'char_145_prove';
const _arcX = 'uniequip_002_shwaz';

OperatorRange get _normalRange => _schwarz.stats.last.range!;

OperatorRange _skillRange(int level) =>
    _schwarz.skills.single.levels[level - 1].range!;

/// The cells of [matrix] row by row: `o` the operator, `#` in range, `+`
/// added, `-` removed, `.` out of range.
List<String> _picture(RangeMatrix matrix) => [
      for (final row in matrix.rows)
        [
          for (final cell in row)
            cell.isOrigin
                ? 'o'
                : switch (cell.change) {
                    RangeCellChange.added => '+',
                    RangeCellChange.removed => '-',
                    RangeCellChange.none => cell.isActive ? '#' : '.',
                  },
        ].join(),
    ];

void main() {
  group('range comparison', () {
    test('marks the cells a skill adds and the ones it leaves out', () {
      // Final Tactics at mastery 3: the 3x3 block becomes a line of five.
      final matrix = buildRangeDiffMatrix(_normalRange, _skillRange(10))!;
      expect(_picture(matrix), ['---..', 'o##++', '---..']);
      expect(matrix.addedCount, 2);
      expect(matrix.removedCount, 6);
      expect(matrix.columnCount, 5);
      expect(matrix.id, '4-1');

      // Below level 8 the line is four cells long.
      final early = buildRangeDiffMatrix(_normalRange, _skillRange(1))!;
      expect(_picture(early), ['---.', 'o##+', '---.']);
      expect(early.addedCount, 1);
      expect(early.removedCount, 6);
    });

    test('a removed cell is not active', () {
      final matrix = buildRangeDiffMatrix(_normalRange, _skillRange(10))!;
      final removed = matrix.rows.first.first;
      expect(removed.change, RangeCellChange.removed);
      expect(removed.isActive, isFalse);
    });

    test('the same range has nothing marked', () {
      final matrix = buildRangeDiffMatrix(_normalRange, _normalRange)!;
      expect(_picture(matrix), ['###', 'o##', '###']);
      expect(matrix.addedCount, 0);
      expect(matrix.removedCount, 0);
      expect(sameRangeCells(_normalRange, _normalRange), isTrue);
      expect(sameRangeCells(_normalRange, _skillRange(10)), isFalse);
      // The range of Elite 1 has the same cells under the same id.
      expect(
        sameRangeCells(_schwarz.stats[1].range!, _schwarz.stats[2].range!),
        isTrue,
      );
    });

    test('without a normal range it is the plain skill range', () {
      final matrix = buildRangeDiffMatrix(null, _skillRange(10))!;
      expect(_picture(matrix), ['o####']);
      expect(buildRangeDiffMatrix(_normalRange, null), isNull);
    });

    test('the plain matrix marks nothing', () {
      expect(_picture(buildRangeMatrix(_schwarz.stats.first.range)!), [
        '##.',
        'o##',
        '##.',
      ]);
    });

    test('compares with the range of the last elite, or of the one asked', () {
      final (elite, range) = normalRangeFor(_schwarz)!;
      expect(elite, 2);
      expect(range.id, '3-6');
      expect(normalRangeFor(_schwarz, elite: 0)!.$2.id, '2-3');
      expect(normalRangeFor(_schwarz, elite: 5), isNull);

      const bare = OperatorDetail(
        id: 'x',
        name: 'x',
        codename: 'x',
        rarity: 1,
        profession: 'Token',
        branch: '',
        thumbnailHue: 0,
        quote: '',
        archetypeDescription: '',
      );
      expect(normalRangeFor(bare), isNull);
    });
  });

  group('stat cards with bonuses', () {
    Map<String, StatCardItem> cards(
      StatBonusSelection bonus, {
      int level = 90,
    }) =>
        {
          for (final card
              in buildStatCards(_schwarz, 2, level, _i18n, bonus: bonus))
            card.key: card,
        };

    test('without a bonus they are the level stats, with no delta', () {
      final plain = cards(const StatBonusSelection());
      expect(plain['hp']!.value, '1833');
      expect(plain['atk']!.value, '840');
      expect(plain['cost']!.value, '20');
      expect(plain['attack_interval']!.value, _i18n.secondsValue('1.6'));
      expect(plain.values.every((card) => card.delta == null), isTrue);
      expect(plain.containsKey(attackSpeedStatKey), isFalse);
    });

    test('add trust, the potential ranks and the module stage', () {
      final full = cards(
        const StatBonusSelection(
          trust: true,
          potentialRank: 6,
          moduleId: _arcX,
          moduleStage: 3,
        ),
      );
      expect(full['hp']!.value, '2003');
      expect(full['hp']!.delta, '+170');
      // 840 + 100 (trust) + 30 (potential 4) + 75 (module).
      expect(full['atk']!.value, '1045');
      expect(full['atk']!.delta, '+205');
      expect(full['def']!.delta, isNull);
      expect(full['cost']!.value, '18');
      expect(full['cost']!.delta, '-2');
      // 70 - 4 (potential 3) - 25 (module).
      expect(full['respawn_time']!.value, _i18n.secondsValue(41));
      expect(full['respawn_time']!.delta, '-29');
    });

    test('a module the level cannot equip yet adds nothing', () {
      const selection = StatBonusSelection(moduleId: _arcX, moduleStage: 3);
      // The module opens at Elite 2 level 60.
      expect(selectedStatModule(_schwarz, selection, 2, 59), isNull);
      expect(cards(selection, level: 59)['atk']!.delta, isNull);
      expect(selectedStatModule(_schwarz, selection, 2, 60), isNotNull);
      expect(cards(selection, level: 60)['atk']!.delta, '+75');
      expect(
        selectedEffectiveStats(_schwarz, 1, 80, selection)!.bonus.isEmpty,
        isTrue,
      );
    });

    test('the selection changes one choice at a time', () {
      const start = StatBonusSelection();
      expect(start.isEmpty, isTrue);
      final picked = start
          .withTrust(true)
          .withPotentialRank(4)
          .withModule(_arcX, stage: 2);
      expect(picked.trust, isTrue);
      expect(picked.potentialRank, 4);
      expect(picked.moduleId, _arcX);
      expect(picked.moduleStage, 2);
      expect(picked.isEmpty, isFalse);
      final off = picked.withModule(null);
      expect(off.moduleId, isNull);
      expect(off.potentialRank, 4);
    });

    test('a bonus is described stat by stat', () {
      expect(
        describeStatBonus(
          operatorModuleBonus(_schwarz, _arcX, 1),
          _i18n,
          attackSpeedLabel: 'ASPD',
        ),
        [
          '${_i18n.statLabel('hp')} +130',
          '${_i18n.statLabel('atk')} +55',
          '${_i18n.statLabel('respawn_time')} -25',
        ],
      );
      expect(
        describeStatBonus(
          const OperatorStatBonus(attackSpeed: 6),
          _i18n,
          attackSpeedLabel: 'ASPD',
        ),
        ['ASPD +6'],
      );
      expect(
        describeStatBonus(
          OperatorStatBonus.none,
          _i18n,
          attackSpeedLabel: 'ASPD',
        ),
        isEmpty,
      );
    });

    test('the attack interval keeps the decimals the table has', () {
      expect(formatAttackInterval(1.6), '1.6');
      expect(formatAttackInterval(1), '1.0');
      expect(formatAttackInterval(2.85), '2.85');
      expect(formatAttackInterval(0.78), '0.78');
    });
  });

  group('helpers', () {
    test('the full portrait is the Elite 2 art first, then the first art', () {
      expect(
        operatorPortraitCardIds(_schwarz),
        ['char_340_shwaz_2', 'char_340_shwaz_1'],
      );
      // No Elite 2, no second art.
      final threeStar = OperatorDetail.fromJson({
        ..._schwarz.toJson(),
        'eliteCaps': [40, 55],
      });
      expect(operatorPortraitCardIds(threeStar), ['char_340_shwaz_1']);
    });

    test('a base skill colour is read from its hex text', () {
      expect(baseSkillColor('#21cdcb'), const Color(0xFF21CDCB));
      expect(baseSkillColor(' #7D0022 '), const Color(0xFF7D0022));
      expect(baseSkillColor(''), isNull);
      expect(baseSkillColor('#fff'), isNull);
      expect(baseSkillColor('red'), isNull);
    });

    testWidgets('a chip label wider than its place wraps inside the chip',
        (tester) async {
      // Magallan's first summon on an English phone.
      await tester.pumpWidget(
        MaterialApp(
          theme: NexusTheme.dark(),
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 200,
                child: Wrap(
                  children: [
                    OpChip.text('S1 · with High-Efficiency Freezing Module'),
                    OpChip.text('S2'),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final chips = find.byType(OpChip);
      expect(tester.getSize(chips.first).width, lessThanOrEqualTo(200));
      // A short label keeps its own width.
      expect(tester.getSize(chips.last).width, lessThan(60));
    });

    test('related operators share the branch id, best and newest first', () {
      expect(
        [
          for (final other in relatedOperators(_schwarz, _summaries))
            other.name,
        ],
        ['염호룡 오키드', '파죰카', '멜라나이트', '프로방스', '애시드드롭'],
      );
    });

    test('related operators leave out the unreleased when asked to', () {
      final necrass = OperatorDetail.fromJson({
        ..._schwarz.toJson(),
        'id': 'char_450_necras',
        'facets': {'subProfessionId': 'soulcaster'},
      });
      expect(
        [for (final other in relatedOperators(necrass, _summaries)) other.id],
        ['char_4152_morphs', 'char_4164_tecno'],
      );
      expect(
        [
          for (final other in relatedOperators(
            necrass,
            _summaries,
            includeUnreleased: false,
          ))
            other.id,
        ],
        ['char_4164_tecno'],
      );
    });

    test('an operator without a branch id has no related operators', () {
      final bare = OperatorDetail.fromJson({
        ..._schwarz.toJson(),
        'facets': <String, Object?>{},
      });
      expect(relatedOperators(bare, _summaries), isEmpty);
    });
  });

  group('page', () {
    late _MemoryUserDataRepository userData;
    late _ArtImageCacheService images;

    setUp(() {
      userData = _MemoryUserDataRepository();
      images = _ArtImageCacheService();
    });

    /// The detail page (below the master-detail width) or, from 1000 px, the
    /// workspace with the operator in its pane.
    Future<void> pumpDetail(
      WidgetTester tester, {
      Size size = const Size(390, 844),
      List<Override> overrides = const [],
      List<Map<String, Object?>>? baseSkills,
      Map<String, String> terms = const {},
      String? branchId,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final router = GoRouter(
        initialLocation: '/operators/$_schwarzId',
        routes: [
          GoRoute(
            path: '/operators',
            builder: (context, state) => const Scaffold(body: Text('LIST')),
          ),
          GoRoute(
            path: '/operators/:operatorId',
            builder: (context, state) => OperatorDetailScreen(
              operatorId: state.pathParameters['operatorId']!,
            ),
          ),
          GoRoute(
            path: '/stages/:stageId',
            builder: (context, state) => Scaffold(
              body: Text('STAGE ${state.pathParameters['stageId']}'),
            ),
          ),
          GoRoute(
            path: '/tools/recruit',
            builder: (context, state) => Scaffold(
              body: Text('RECRUIT ${state.uri.queryParameters['operator']}'),
            ),
          ),
          for (final tool in const ['dps', 'modules'])
            GoRoute(
              path: '/tools/$tool',
              builder: (context, state) => Scaffold(
                body: Text(
                  '${tool.toUpperCase()} '
                  '${state.uri.queryParameters['operator']}',
                ),
              ),
            ),
        ],
      );
      final sync = _FakeRegionSyncService(terms);
      // A test may pump the page again with other overrides.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            operatorServiceProvider.overrideWithValue(
              EnsuringOperatorService(
                _FakeOperatorService(
                  baseSkills: baseSkills,
                  branchId: branchId,
                ),
                RegionReadiness(sync, NoopAppLogger()),
              ),
            ),
            regionSyncServiceProvider.overrideWithValue(sync),
            packServiceProvider.overrideWithValue(FakePackService()),
            userDataServiceProvider
                .overrideWithValue(UserDataService(userData)),
            imageCacheServiceProvider.overrideWithValue(images),
            regionReferenceOfProvider.overrideWith(
              (ref, _) async => const RegionReference(
                rooms: {'DORMITORY': '숙소', 'TRAINING': '훈련실'},
              ),
            ),
            // Only the page's own tabs, whatever the app has turned on.
            operatorSectionsProvider
                .overrideWithValue(const [operatorBaseSkillsSection]),
            ...overrides,
          ],
          child: MaterialApp.router(
            theme: NexusTheme.dark(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Finder tab(String label) => find.descendant(
          of: find.byKey(const ValueKey('detail-tabs')),
          matching: find.text(label),
        );

    Future<void> openTab(WidgetTester tester, String label) async {
      // To the middle: a chevron covers the ends of a scrolling strip.
      await Scrollable.ensureVisible(
        tester.element(tab(label)),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(tab(label));
      await tester.pumpAndSettle();
    }

    Future<void> tapVisible(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    String statValue(WidgetTester tester, String key) => tester
        .widget<Text>(
          find
              .descendant(
                of: find.byKey(ValueKey('stat-$key')),
                matching: find.byType(Text),
              )
              .at(1),
        )
        .data!;

    testWidgets('hero: code name, position, how it is obtained',
        (tester) async {
      await pumpDetail(tester);

      expect(find.byKey(const Key('operator-detail-codename')), findsOneWidget);
      expect(find.text('Schwarz'), findsOneWidget);
      expect(find.text('헤비슈터'), findsOneWidget);
      expect(find.text(_t('position.RANGED')), findsOneWidget);
      expect(_t('position.RANGED'), '원거리');
      // Nation and group, by the names the snapshot gives.
      expect(find.text('컬럼비아'), findsOneWidget);
      expect(find.text('시에스타'), findsOneWidget);

      final obtain = find.byKey(const Key('operator-detail-obtain'));
      expect(
        find.descendant(of: obtain, matching: find.text('인재 채용')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: obtain, matching: find.text(_t('obtain.recruit'))),
        findsOneWidget,
      );
      expect(
        find.descendant(of: obtain, matching: find.text(_t('obtain.kernel'))),
        findsOneWidget,
      );
      expect(find.byKey(const Key('operator-detail-limited')), findsNothing);
    });

    testWidgets('hero: what the headhunting data knows about the operator',
        (tester) async {
      await pumpDetail(
        tester,
        overrides: [
          nexusToolsProvider.overrideWithValue([fakeTool('recruit')]),
          operatorObtainFlagsProvider.overrideWithValue(
            const OperatorObtainFlags(
              recruitOnly: {_schwarzId},
              limited: {_schwarzId},
            ),
          ),
        ],
      );

      final badge = find.byKey(const Key('operator-detail-recruit'));
      expect(
        find.descendant(of: badge, matching: find.text('공개모집 전용')),
        findsOneWidget,
      );
      expect(find.text(_t('obtain.recruit')), findsNothing);
      expect(find.byKey(const Key('operator-detail-limited')), findsOneWidget);
      // Still the way to the calculator.
      await tester.tap(badge);
      await tester.pumpAndSettle();
      expect(find.text('RECRUIT $_schwarzId'), findsOneWidget);
    });

    testWidgets('the recruitment badge is a link only once the tool exists',
        (tester) async {
      // No such tool: a plain badge.
      await pumpDetail(
        tester,
        overrides: [nexusToolsProvider.overrideWithValue(const [])],
      );
      await tester.tap(find.byKey(const Key('operator-detail-recruit')));
      await tester.pumpAndSettle();
      expect(find.textContaining('RECRUIT'), findsNothing);
      expect(find.byTooltip(_t('obtain.recruitOpen')), findsNothing);

      await pumpDetail(
        tester,
        overrides: [
          nexusToolsProvider.overrideWithValue([fakeTool('recruit')]),
        ],
      );
      expect(find.byTooltip(_t('obtain.recruitOpen')), findsOneWidget);
      await tester.tap(find.byKey(const Key('operator-detail-recruit')));
      await tester.pumpAndSettle();
      expect(find.text('RECRUIT $_schwarzId'), findsOneWidget);
    });

    testWidgets('a tap on the portrait opens the Elite 2 art', (tester) async {
      images.ready.addAll({'char_340_shwaz_2', 'char_340_shwaz_1'});
      await pumpDetail(tester);

      expect(find.byTooltip(_t('portrait.open')), findsOneWidget);
      await tester.tap(find.byKey(const Key('operator-detail-portrait')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('rd-image-viewer-close')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('rd-image-viewer-missing')),
        findsNothing,
      );
      // The first art is not asked for when the Elite 2 art is there.
      expect(images.cardIds.toSet(), {'char_340_shwaz_2'});

      await tester.tap(find.byKey(const ValueKey('rd-image-viewer-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('rd-image-viewer-close')), findsNothing);
    });

    testWidgets('without the Elite 2 art the portrait opens the first art',
        (tester) async {
      images.ready.add('char_340_shwaz_1');
      await pumpDetail(tester);

      await tester.tap(find.byKey(const Key('operator-detail-portrait')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('rd-image-viewer-close')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('rd-image-viewer-missing')),
        findsNothing,
      );
      expect(images.cardIds.first, 'char_340_shwaz_2');
      expect(images.cardIds.last, 'char_340_shwaz_1');
    });

    testWidgets('an operator without art says so instead of an empty viewer',
        (tester) async {
      await pumpDetail(tester);

      await tester.tap(find.byKey(const Key('operator-detail-portrait')));
      await tester.pump();
      await tester.pump();
      expect(find.text(_t('portrait.missing')), findsOneWidget);
      expect(find.byKey(const ValueKey('rd-image-viewer-close')), findsNothing);
      expect(images.cardIds, ['char_340_shwaz_2', 'char_340_shwaz_1']);
      // The message leaves by itself.
      await tester.pumpAndSettle(const Duration(seconds: 4));
      expect(find.text(_t('portrait.missing')), findsNothing);
    });

    testWidgets('base skills tab: room, unlock, name and marked-up text',
        (tester) async {
      await pumpDetail(tester);
      expect(_t('sections.base'), '인프라');
      await openTab(tester, _t('sections.base'));

      final first = find.byKey(const ValueKey('base-skill-0'));
      final second = find.byKey(const ValueKey('base-skill-1'));
      expect(
        find.descendant(of: first, matching: find.text('차 우리기')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: first, matching: find.text('숙소')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: first, matching: find.text('Lv.1')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: first,
          matching: find.image(const AssetImage('assets/icons/elite/0.webp')),
        ),
        findsOneWidget,
      );
      // The second skill opens at Elite 2.
      expect(
        find.descendant(of: second, matching: find.text('검은 화살')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: second, matching: find.text('훈련실')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: second,
          matching: find.image(const AssetImage('assets/icons/elite/2.webp')),
        ),
        findsOneWidget,
      );

      // The `cc` tags are gone from the text and colour their words.
      expect(find.textContaining('<@cc', findRichText: true), findsNothing);
      final body = find.descendant(
        of: second,
        matching: find.textContaining('스킬 훈련 속도 +60%', findRichText: true),
      );
      expect(body, findsOneWidget);
      // `visitChildren` skips the spans without a text of their own, and
      // the highlight is one of those.
      final marked = <TextSpan>[];
      void collect(InlineSpan span) {
        if (span is! TextSpan) {
          return;
        }
        if (span.toPlainText() == '+60%') {
          marked.add(span);
        }
        span.children?.forEach(collect);
      }

      collect(tester.widget<RichText>(body).text);
      expect(
        marked.map((span) => span.style?.color),
        contains(rdHighlightColor('@cc.vup')),
      );
      expect(
        marked.map((span) => span.style?.fontWeight),
        contains(FontWeight.w600),
      );
    });

    testWidgets('a term in a base skill opens the term sheet', (tester) async {
      // Jieyun's first base skill and its term, from the KR tables.
      await pumpDetail(
        tester,
        baseSkills: [
          {
            'buffId': 'manu_prod_spd_bd[200]',
            'name': '숲을 따라',
            'description': r'제조소에 배치 시, <$cc.bd_C><@cc.rem>주술 결정</></> '
                '<@cc.vup>1</>점당 생산력 <@cc.vup>+1%</>',
            'roomType': 'MANUFACTURE',
            'color': '#ffd800',
          },
        ],
        terms: {'cc.bd_C': '해당 인프라 스킬을 보유한 오퍼레이터\n지에윈'},
      );
      await openTab(tester, _t('sections.base'));
      expect(find.textContaining(r'<$cc', findRichText: true), findsNothing);

      final body = find.textContaining('주술 결정', findRichText: true);
      final paragraph = tester.renderObject<RenderParagraph>(body);
      final text = paragraph.text.toPlainText();
      final box = paragraph
          .getBoxesForSelection(
            TextSelection(
              baseOffset: text.indexOf('주술'),
              extentOffset: text.indexOf('주술') + 2,
            ),
          )
          .first;
      await tester.tapAt(
        paragraph.localToGlobal(box.toRect().center),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('term-drawer')), findsOneWidget);
      expect(
        find.textContaining('해당 인프라 스킬을 보유한 오퍼레이터', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('a room the table does not name keeps its id', (tester) async {
      await pumpDetail(
        tester,
        overrides: [
          regionReferenceOfProvider.overrideWith(
            (ref, _) async => const RegionReference(),
          ),
        ],
      );
      await openTab(tester, _t('sections.base'));
      expect(find.text('DORMITORY'), findsOneWidget);
    });

    testWidgets('stats tab adds trust, potential and module to the numbers',
        (tester) async {
      await pumpDetail(tester);

      // Elite 2 level 1.
      await tapVisible(
        tester,
        find.descendant(
          of: find.byKey(const ValueKey('stats-elite')),
          matching: find.image(const AssetImage('assets/icons/elite/2.webp')),
        ),
      );
      expect(statValue(tester, 'atk'), '646');
      expect(find.byKey(const ValueKey('stat-atk-delta')), findsNothing);

      // Trust says what it adds before it is on.
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('stats-bonus-trust-added')))
            .data,
        '${_i18n.statLabel('atk')} +100',
      );
      await tapVisible(tester, find.byKey(const ValueKey('stats-bonus-trust')));
      expect(statValue(tester, 'atk'), '746');
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('stat-atk-delta'))).data,
        '+100',
      );

      // Potential 6: cost -2, redeploy -4, attack +30.
      await tapVisible(
        tester,
        find.descendant(
          of: find.byKey(const ValueKey('stats-bonus-potential')),
          matching: find.text('6'),
        ),
      );
      expect(statValue(tester, 'atk'), '776');
      expect(statValue(tester, 'cost'), '18');
      expect(statValue(tester, 'respawn_time'), _i18n.secondsValue(66));

      // The module opens at level 60: picked at level 1 it adds nothing and
      // says why.
      await tapVisible(
        tester,
        find.byKey(const ValueKey('stats-bonus-module-$_arcX')),
      );
      expect(
        find.text(_t('bonus.moduleLocked', {'elite': 2, 'level': 60})),
        findsOneWidget,
      );
      expect(statValue(tester, 'atk'), '776');
      expect(statValue(tester, 'hp'), '1393');

      // At the level cap the last stage is in.
      await tester.ensureVisible(find.byKey(const ValueKey('stats-level')));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Slider).first, const Offset(2000, 0));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('stats-bonus-module-locked')),
        findsNothing,
      );
      expect(statValue(tester, 'hp'), '2003');
      expect(statValue(tester, 'atk'), '1045');
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('stat-atk-delta'))).data,
        '+205',
      );
      expect(statValue(tester, 'respawn_time'), _i18n.secondsValue(41));

      // Stage 1 of the module, then no module.
      await tapVisible(
        tester,
        find.descendant(
          of: find.byKey(const ValueKey('stats-bonus-module-stage')),
          matching: find.textContaining('1'),
        ),
      );
      expect(statValue(tester, 'atk'), '1025');
      await tapVisible(
        tester,
        find.byKey(const ValueKey('stats-bonus-module-none')),
      );
      expect(statValue(tester, 'atk'), '970');
      expect(statValue(tester, 'hp'), '1833');

      // The caveat is on the page.
      expect(find.text(_t('bonus.note')), findsOneWidget);
    });

    testWidgets('a summon has no bonus controls', (tester) async {
      await pumpDetail(tester);
      expect(find.byKey(const ValueKey('stats-bonus')), findsOneWidget);
      // The original module has no stat stage: only the two real ones.
      expect(
        find.byKey(const ValueKey('stats-bonus-module-uniequip_001_shwaz')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('stats-bonus-module-uniequip_003_shwaz')),
        findsOneWidget,
      );
    });

    testWidgets('module card lists the unlock missions and links the stage',
        (tester) async {
      await pumpDetail(tester);
      await openTab(tester, _i18n.t('operatorDetail.sections.modules'));

      // The original module has no mission.
      expect(find.byKey(const ValueKey('module-missions')), findsNothing);
      await tapVisible(tester, find.text('ARC-X'));

      expect(find.text(_t('missions.title')), findsOneWidget);
      expect(
        find.textContaining("전투당 '최후의 전술' 스킬 최소 2회 사용"),
        findsOneWidget,
      );
      expect(find.textContaining('록브레이커 최소 2명 섬멸'), findsOneWidget);
      // Only the mission cleared in one stage has a link, named by the code.
      expect(
        find.byKey(
          const ValueKey('module-mission-stage-uniequip_002_shwaz_1'),
        ),
        findsNothing,
      );
      final link = find.byKey(
        const ValueKey('module-mission-stage-uniequip_002_shwaz_2'),
      );
      expect(
        find.descendant(
          of: link,
          matching: find.text(_t('missions.stageCode', {'code': 'OF-7'})),
        ),
        findsOneWidget,
      );
      await tapVisible(tester, link);
      expect(find.text('STAGE a003_07'), findsOneWidget);
    });

    testWidgets('skills show the normal range next to the skill range',
        (tester) async {
      await pumpDetail(tester);
      await openTab(tester, _i18n.t('operatorDetail.sections.skills'));

      final normal = find.byKey(const ValueKey('skill-range-normal'));
      final skill = find.byKey(const ValueKey('skill-range-skill'));
      expect(find.text(_t('range.normal')), findsOneWidget);
      expect(
        find.descendant(
          of: normal,
          matching: find.byKey(const ValueKey('range-3-6')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: skill,
          matching: find.byKey(const ValueKey('range-3-2')),
        ),
        findsOneWidget,
      );
      // Level 1: one cell more in front, the six beside it gone.
      expect(find.text(_t('range.added', {'count': 1})), findsOneWidget);
      expect(find.text(_t('range.removed', {'count': 6})), findsOneWidget);
      expect(
        find.descendant(of: skill, matching: find.text('+')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: skill, matching: find.text('−')),
        findsNWidgets(6),
      );
      expect(
        find.descendant(of: normal, matching: find.text('+')),
        findsNothing,
      );

      // Mastery 3 reaches one cell further.
      await tester.ensureVisible(find.byKey(const ValueKey('skill-level')));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Slider).last, const Offset(2000, 0));
      await tester.pumpAndSettle();
      expect(find.text(_t('range.added', {'count': 2})), findsOneWidget);
      expect(
        find.descendant(
          of: skill,
          matching: find.byKey(const ValueKey('range-4-1')),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('skill-range-same')), findsNothing);
    });

    testWidgets('a skill range equal to the normal range is drawn once',
        (tester) async {
      // Schwarz with the line of four as her own range, like an operator
      // whose skill keeps the range it names.
      final json = _schwarz.toJson();
      final stats = [
        for (final entry in json['stats']! as List)
          Map<String, Object?>.from(entry as Map),
      ];
      stats.last['range'] = _skillRange(1).toJson();
      final operator = OperatorDetail.fromJson({...json, 'stats': stats});
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: NexusTheme.dark(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: OperatorSkillsPanel(
                operator: operator,
                i18n: _i18n,
                selectedSkill: operator.skills.single,
                selectedLevel: 1,
                skillIcons: const {},
                onSkillSelected: (_) {},
                onLevelChanged: (_) {},
                onTermTap: (_, __) {},
                compact: true,
              ),
            ),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('skill-range-same')), findsOneWidget);
      expect(find.text(_t('range.same')), findsOneWidget);
      expect(find.byKey(const ValueKey('range-3-2')), findsOneWidget);
      expect(find.byKey(const ValueKey('skill-range-normal')), findsNothing);
      expect(find.byKey(const ValueKey('skill-range-added')), findsNothing);
      expect(find.byKey(const ValueKey('skill-range-removed')), findsNothing);
      final grid = find.byKey(const ValueKey('skill-range-skill'));
      expect(
        find.descendant(of: grid, matching: find.text('+')),
        findsNothing,
      );
      expect(
        find.descendant(of: grid, matching: find.text('−')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('related block links the operators of the branch',
        (tester) async {
      await pumpDetail(tester);

      final block = find.byKey(const ValueKey('operator-related'));
      await tester.scrollUntilVisible(
        block,
        300,
        scrollable: find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(
        find.descendant(of: block, matching: find.text(_t('related.title'))),
        findsOneWidget,
      );
      expect(
        find.descendant(of: block, matching: find.text('헤비슈터')),
        findsOneWidget,
      );
      // The five other Heavyshooters; not Schwarz, not another branch.
      for (final name in ['염호룡 오키드', '파죰카', '멜라나이트', '프로방스', '애시드드롭']) {
        expect(
          find.descendant(of: block, matching: find.text(name)),
          findsOneWidget,
          reason: name,
        );
      }
      expect(
        find.descendant(of: block, matching: find.text('슈바르츠')),
        findsNothing,
      );
      expect(
        find.descendant(of: block, matching: find.text('엑시아')),
        findsNothing,
      );

      // A link opens that operator; back returns to this one.
      await tapVisible(
        tester,
        find.byKey(const ValueKey('operator-related-$_provenceId')),
      );
      expect(find.text('프로방스'), findsWidgets);
      expect(find.byKey(const Key('operator-detail-codename')), findsOneWidget);
      expect(find.text('Provence'), findsOneWidget);
      await tester.tap(find.byTooltip(_i18n.t('common.back')));
      await tester.pumpAndSettle();
      // Her page is still scrolled to the block; the bar names her.
      expect(find.text('슈바르츠'), findsOneWidget);
      expect(find.text('프로방스'), findsOneWidget);
      expect(find.text('Provence'), findsNothing);
    });

    testWidgets('the related block follows the unreleased preference',
        (tester) async {
      userData.data = const UserData(
        prefs: UserPrefs(includeUnreleased: false),
      );
      await pumpDetail(tester);
      // No Heavyshooter is unreleased in KR: all five stay.
      expect(
        find.byKey(
          const ValueKey('operator-related-$_provenceId'),
          skipOffstage: false,
        ),
        findsOneWidget,
      );
    });

    testWidgets('on PC a related link selects the operator in the pane',
        (tester) async {
      await pumpDetail(tester, size: const Size(1440, 900));

      final link = find.byKey(const ValueKey('operator-related-$_provenceId'));
      await tester.scrollUntilVisible(
        link,
        300,
        scrollable: find
            .descendant(
              of: find.byType(CustomScrollView).last,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tapVisible(tester, link);
      expect(find.text('Provence'), findsOneWidget);
      expect(find.text('Schwarz'), findsNothing);
    });

    testWidgets(
        'registry sections: only the available ones that apply, '
        'built when their tab opens', (tester) async {
      var builds = 0;
      Widget build(BuildContext context, OperatorSectionContext section) {
        builds += 1;
        return Text('SECTION ${section.operator.name} ${section.compact}');
      }

      await pumpDetail(
        tester,
        overrides: [
          operatorSectionsProvider.overrideWithValue([
            OperatorSection(
              id: 'shown',
              titleKey: 'test.section.shown',
              available: true,
              builder: build,
            ),
            OperatorSection(
              id: 'stub',
              titleKey: 'test.section.stub',
              builder: build,
            ),
            OperatorSection(
              id: 'other',
              titleKey: 'test.section.other',
              available: true,
              appliesTo: (operator) => operator.rarity < 6,
              builder: build,
            ),
          ]),
        ],
      );

      // A key without a string shows as the key.
      expect(tab('test.section.shown'), findsOneWidget);
      expect(tab('test.section.stub'), findsNothing);
      expect(tab('test.section.other'), findsNothing);
      // The base skills tab is a registry section too: gone with the list.
      expect(tab(_t('sections.base')), findsNothing);
      expect(builds, 0);

      await openTab(tester, 'test.section.shown');
      expect(builds, greaterThan(0));
      expect(find.text('SECTION 슈바르츠 true'), findsOneWidget);
      expect(find.byKey(const ValueKey('stat-hp')), findsNothing);

      // Back to one of the page's own tabs.
      await openTab(tester, _i18n.t('operatorDetail.sections.stats'));
      expect(find.text('SECTION 슈바르츠 true'), findsNothing);
      expect(find.byKey(const ValueKey('stat-hp')), findsOneWidget);
    });

    test('every available section has a title in all five locales', () {
      final missing = [
        for (final section in operatorSections)
          if (section.available)
            for (final locale in const ['kr', 'cn', 'jp', 'tw', 'en'])
              if (!(nexusMessages[locale]?.containsKey(section.titleKey) ??
                      false) &&
                  !nexusExtraMessages.any(
                    (extra) =>
                        extra[locale]?.containsKey(section.titleKey) ?? false,
                  ))
                '$locale: ${section.titleKey}',
      ];
      expect(missing, isEmpty);
    });

    testWidgets('tabs share the width while they fit, else the strip scrolls',
        (tester) async {
      // Six tabs fit a phone.
      await pumpDetail(tester);
      expect(find.byKey(const ValueKey('detail-tabs-scroll')), findsNothing);

      OperatorSection extra(String id) => OperatorSection(
            id: id,
            titleKey: 'Section $id',
            available: true,
            builder: (context, section) => Text('BODY $id'),
          );
      final many = [
        operatorSectionsProvider.overrideWithValue([
          operatorBaseSkillsSection,
          for (final id in ['a', 'b', 'c', 'd', 'e']) extra(id),
        ]),
      ];
      // Eleven do not: the strip scrolls and the last tab is reachable.
      await pumpDetail(tester, overrides: many);
      expect(find.byKey(const ValueKey('detail-tabs-scroll')), findsOneWidget);
      await openTab(tester, 'Section e');
      expect(find.text('BODY e'), findsOneWidget);
      expect(tester.takeException(), isNull);
      // The tab is whole inside the page after the tap.
      final rect = tester.getRect(find.byKey(const ValueKey('detail-tab-e')));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(390));

      // Six with a label wider than its share still fit, each as wide as
      // its own label.
      await pumpDetail(
        tester,
        overrides: [
          operatorSectionsProvider.overrideWithValue([
            const OperatorSection(
              id: 'long',
              titleKey: 'Potentials',
              available: true,
              builder: _emptySection,
            ),
          ]),
        ],
      );
      expect(find.byKey(const ValueKey('detail-tabs-scroll')), findsNothing);
      expect(
        tester.getSize(find.text('Potentials')).width,
        greaterThan(390 / 6),
      );
      expect(
        tester.getRect(find.byKey(const ValueKey('detail-tab-long'))).right,
        lessThanOrEqualTo(390 - 16),
      );

      // The PC pane is 400 px wide at least: six fit, eleven scroll.
      await pumpDetail(tester, size: const Size(1440, 900));
      expect(find.byKey(const ValueKey('detail-tabs-scroll')), findsNothing);
      await pumpDetail(tester, size: const Size(1440, 900), overrides: many);
      await openTab(tester, 'Section e');
      expect(find.text('BODY e'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a strip that goes on says so and scrolls on a click',
        (tester) async {
      Finder chevron({required bool end}) =>
          find.byKey(RdScrollStrip.chevronKey(end: end));
      await pumpDetail(tester);
      expect(chevron(end: true), findsNothing);

      await pumpDetail(
        tester,
        overrides: [
          operatorSectionsProvider.overrideWithValue([
            operatorBaseSkillsSection,
            for (final id in ['a', 'b', 'c'])
              OperatorSection(
                id: id,
                titleKey: 'Section $id',
                available: true,
                builder: _emptySection,
              ),
          ]),
        ],
      );
      expect(chevron(end: true), findsOneWidget);
      expect(chevron(end: false), findsNothing);
      final last = find.byKey(const ValueKey('detail-tab-c'));
      expect(tester.getRect(last).right, greaterThan(390));

      for (var taps = 0;
          taps < 5 && chevron(end: true).evaluate().isNotEmpty;
          taps++) {
        await tester.tap(chevron(end: true));
        await tester.pumpAndSettle();
      }
      expect(tester.getRect(last).right, lessThanOrEqualTo(390));
      expect(chevron(end: true), findsNothing);
      expect(chevron(end: false), findsOneWidget);
    });

    testWidgets('links the DPS calculator for an operator who deals damage',
        (tester) async {
      final button = find.byKey(const Key('operator-detail-dps'));
      await pumpDetail(
        tester,
        overrides: [nexusToolsProvider.overrideWithValue(const [])],
      );
      expect(button, findsNothing);

      await pumpDetail(
        tester,
        overrides: [
          nexusToolsProvider.overrideWithValue([fakeTool('dps')]),
        ],
      );
      await tapVisible(tester, button);
      expect(find.text('DPS $_schwarzId'), findsOneWidget);
    });

    testWidgets('and for one who heals, but not for one it cannot count',
        (tester) async {
      final button = find.byKey(const Key('operator-detail-dps'));
      for (final (branch, matcher) in [
        ('physician', findsOneWidget),
        ('no_such_branch', findsNothing),
      ]) {
        await pumpDetail(
          tester,
          branchId: branch,
          overrides: [
            nexusToolsProvider.overrideWithValue([fakeTool('dps')]),
          ],
        );
        expect(button, matcher, reason: branch);
      }
    });

    testWidgets('the missions of a module lead to the mission planner',
        (tester) async {
      final button = find.byKey(const ValueKey('module-missions-tool'));
      final modules = _i18n.t('operatorDetail.sections.modules');
      await pumpDetail(
        tester,
        overrides: [nexusToolsProvider.overrideWithValue(const [])],
      );
      await openTab(tester, modules);
      await tapVisible(tester, find.text('ARC-X'));
      expect(find.byKey(const ValueKey('module-missions')), findsOneWidget);
      expect(button, findsNothing);

      await pumpDetail(
        tester,
        overrides: [
          nexusToolsProvider.overrideWithValue([fakeTool('modules')]),
        ],
      );
      await openTab(tester, modules);
      await tapVisible(tester, find.text('ARC-X'));
      await tapVisible(tester, button);
      expect(find.text('MODULES $_schwarzId'), findsOneWidget);
    });

    testWidgets('every tab lays out on a phone and on PC', (tester) async {
      for (final size in const [Size(390, 844), Size(1440, 900)]) {
        await pumpDetail(tester, size: size);
        expect(tester.takeException(), isNull, reason: '$size hero');
        for (final label in [
          _i18n.t('operatorDetail.sections.stats'),
          _i18n.t('operatorDetail.sections.abilities'),
          _i18n.t('operatorDetail.sections.potentials'),
          _i18n.t('operatorDetail.sections.modules'),
          _i18n.t('operatorDetail.sections.skills'),
          _t('sections.base'),
        ]) {
          await openTab(tester, label);
          expect(tester.takeException(), isNull, reason: '$size $label');
        }

        // The widest states: every bonus on, a module with missions.
        await openTab(tester, _i18n.t('operatorDetail.sections.stats'));
        await tapVisible(
          tester,
          find.byKey(const ValueKey('stats-bonus-trust')),
        );
        await tapVisible(
          tester,
          find.byKey(const ValueKey('stats-bonus-module-$_arcX')),
        );
        expect(tester.takeException(), isNull, reason: '$size bonuses');
        await openTab(tester, _i18n.t('operatorDetail.sections.modules'));
        await tapVisible(tester, find.text('ARC-X'));
        expect(tester.takeException(), isNull, reason: '$size missions');
      }
    });
  });
}

Widget _emptySection(BuildContext context, OperatorSectionContext section) =>
    const SizedBox.shrink();

/// Reports the full portraits in [ready] as downloaded and every other
/// image as missing, and notes the portraits asked for.
class _ArtImageCacheService implements ImageCacheService {
  final ready = <String>{};
  final cardIds = <String>[];

  @override
  Future<ResolvedImage> resolve(ImageRequest request) async {
    if (request.kind != CachedImageKind.portraitCard) {
      return const ResolvedImage.missing();
    }
    cardIds.add(request.id);
    return ready.contains(request.id)
        ? ResolvedImage.bytes(_onePixelPng)
        : const ResolvedImage.missing();
  }

  @override
  Future<void> prefetch(List<ImageRequest> requests) async {}
}

/// A transparent 1x1 PNG.
final _onePixelPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

class _FakeOperatorService implements OperatorService {
  _FakeOperatorService({this.baseSkills, this.branchId});

  /// Given to Schwarz in place of her own base skills.
  final List<Map<String, Object?>>? baseSkills;

  /// The same for her branch.
  final String? branchId;

  @override
  Future<OperatorDetail?> getOperatorDetail(
    RegionCode region,
    String operatorId,
  ) async {
    return switch (operatorId) {
      _schwarzId => baseSkills == null && branchId == null
          ? _schwarz
          : OperatorDetail.fromJson({
              ..._schwarz.toJson(),
              if (baseSkills != null) 'baseSkills': baseSkills,
              if (branchId != null) 'facets': {'subProfessionId': branchId},
            }),
      // Schwarz's data under Provence's name is enough to open her page.
      _provenceId => OperatorDetail.fromJson({
          ..._schwarz.toJson(),
          'id': _provenceId,
          'name': '프로방스',
          'codename': 'Provence',
          'rarity': 5,
        }),
      _ => null,
    };
  }

  @override
  Future<List<OperatorSummary>> listOperators(OperatorQuery query) async =>
      _summaries;
}

class _FakeRegionSyncService implements RegionSyncService {
  _FakeRegionSyncService([this.terms = const {}]);

  final Map<String, String> terms;

  @override
  Future<SyncResult> ensureRegionFresh(RegionCode region) async {
    return SyncResult(
      region: region,
      sourceRevision: 'main',
      sourceVersion: 'test',
      updatedAt: '2026-05-17T00:00:00Z',
      operatorCount: _summaries.length,
      status: 'ready',
    );
  }

  @override
  Future<RegionSyncStatus?> getRegionSyncStatus(RegionCode region) async =>
      null;

  /// The codes of the two stages Schwarz's module missions name.
  @override
  Future<Map<String, String>> getRegionStageCodes(RegionCode region) async =>
      const {'a003_07': 'OF-7', 'main_02-01': '2-1'};

  @override
  Future<Map<String, String>> getRegionTerms(RegionCode region) async => terms;

  @override
  Stream<SyncStatus> syncRegion(RegionCode region) async* {}
}

class _MemoryUserDataRepository implements UserDataRepository {
  UserData data = const UserData();

  @override
  Future<void> backup() async {}

  @override
  Future<UserData> read() async => data;

  @override
  Future<void> write(UserData data) async {
    this.data = data;
  }
}

/// Schwarz (`char_340_shwaz`) from the KR tables, cut down by hand: one
/// talent entry, her third skill only, module stages without their trait and
/// talent parts, and no upgrade costs.
const _schwarzJson = r'''
{
  "id":"char_340_shwaz","name":"슈바르츠","codename":"Schwarz","rarity":6,"profession":"Sniper","branch":"헤비슈터","teams":[],"nations":["컬럼비아"],"groups":["시에스타"],"baTags":[],"thumbnailHue":232,"releaseOrder":105,"quote":"될 수 있으면 담이 작은 오퍼레이터는 그녀와 함께 임무에 출격시키지 않도록 하자.","tags":["딜러"],"archetypeDescription":"고정밀 근거리 사격 가능","eliteCaps":[50,80,90],
  "facets":{"position":"RANGED","subProfessionId":"closerange","nationId":"columbia","groupId":"siesta","damageKind":"PHYSICAL","moduleTypes":["X","Y"],"maxHp":1833,"maxAtk":840,"maxDef":225,"maxCost":20,"obtainApproach":"인재 채용","recruitable":true,"kernel":true},
  "trustBonus":{"atk":100},
  "stats":[
    {"level":1,"min":{"hp":781,"attack":357,"defense":86,"resistance":0,"redeployTime":70,"dpCost":16,"block":1,"attackInterval":1.6},"max":{"hp":1086,"attack":490,"defense":123,"resistance":0,"redeployTime":70,"dpCost":16,"block":1,"attackInterval":1.6},"range":{"id":"2-3","grids":[{"row":1,"col":0},{"row":1,"col":1},{"row":0,"col":0},{"row":0,"col":1},{"row":0,"col":2},{"row":-1,"col":0},{"row":-1,"col":1}]}},
    {"level":2,"min":{"hp":1086,"attack":490,"defense":123,"resistance":0,"redeployTime":70,"dpCost":18,"block":1,"attackInterval":1.6},"max":{"hp":1393,"attack":646,"defense":164,"resistance":0,"redeployTime":70,"dpCost":18,"block":1,"attackInterval":1.6},"range":{"id":"3-6","grids":[{"row":1,"col":0},{"row":1,"col":1},{"row":1,"col":2},{"row":0,"col":0},{"row":0,"col":1},{"row":0,"col":2},{"row":-1,"col":0},{"row":-1,"col":1},{"row":-1,"col":2}]}},
    {"level":3,"min":{"hp":1393,"attack":646,"defense":164,"resistance":0,"redeployTime":70,"dpCost":20,"block":1,"attackInterval":1.6},"max":{"hp":1833,"attack":840,"defense":225,"resistance":0,"redeployTime":70,"dpCost":20,"block":1,"attackInterval":1.6},"range":{"id":"3-6","grids":[{"row":1,"col":0},{"row":1,"col":1},{"row":1,"col":2},{"row":0,"col":0},{"row":0,"col":1},{"row":0,"col":2},{"row":-1,"col":0},{"row":-1,"col":1},{"row":-1,"col":2}]}}
  ],
  "talents":[
    {"groupKey":"1","name":"예리한 화살","description":"공격 시 20% 확률로 해당 공격의 공격력이 130%로 증가","elite":0,"level":1,"requiredPotentialRank":0}
  ],
  "potentials":[
    {"rank":2,"description":"배치 코스트 -1","modifiers":[{"attribute":"COST","value":-1.0}]},
    {"rank":3,"description":"재배치 시간 -4초","modifiers":[{"attribute":"RESPAWN_TIME","value":-4.0}]},
    {"rank":4,"description":"공격력 +30","modifiers":[{"attribute":"ATK","value":30.0}]},
    {"rank":5,"description":"배치 코스트 -1","modifiers":[{"attribute":"COST","value":-1.0}]},
    {"rank":6,"description":"제2재능 강화"}
  ],
  "baseSkills":[
    {"buffId":"dorm_rec_single_P[000]","name":"차 우리기","description":"숙소에 배치 시, 해당 숙소 내 자신을 제외한 컨디션이 가득 차지 않은 임의 오퍼레이터의 시간당 컨디션 회복 <@cc.vup>+0.55</> (동종 효과 중 가장 높은 수치만 적용), 대상이 <@cc.kw>실론</>일 경우 추가로 <@cc.vup>+0.45</>","roomType":"DORMITORY","color":"#21cdcb"},
    {"buffId":"train_spd&profession[140]","name":"검은 화살","description":"훈련실에 배치 시, <@cc.kw>스나이퍼</> 오퍼레이터의 스킬 훈련 속도 <@cc.vup>+60%</>","roomType":"TRAINING","unlockElite":2,"color":"#7d0022"}
  ],
  "modules":[
    {"uniEquipId":"uniequip_001_shwaz","uniEquipName":"슈바르츠의 배지","uniEquipIcon":"original","typeIcon":"original","unlockEvolvePhase":"PHASE_0","charId":"char_340_shwaz","unlockLevel":0,"missionList":[],"unlockFavorPercents":null,"isSpecialEquip":false,"uniEquipDesc":"","battlePhases":[]},
    {"uniEquipId":"uniequip_002_shwaz","uniEquipName":"커스텀 석궁 부품 세트","uniEquipIcon":"uniequip_002_shwaz","typeIcon":"arc-x","unlockEvolvePhase":"PHASE_2","charId":"char_340_shwaz","unlockLevel":60,"missionList":["uniequip_002_shwaz_1","uniequip_002_shwaz_2"],"unlockFavorPercents":{"2":50,"3":100},"isSpecialEquip":false,"uniEquipDesc":"","battlePhases":[{"equipLevel":1,"attributeBlackboard":[{"key":"max_hp","value":130.0},{"key":"atk","value":55.0},{"key":"respawn_time","value":-25.0}]},{"equipLevel":2,"attributeBlackboard":[{"key":"max_hp","value":150.0},{"key":"atk","value":65.0},{"key":"respawn_time","value":-25.0}]},{"equipLevel":3,"attributeBlackboard":[{"key":"max_hp","value":170.0},{"key":"atk","value":75.0},{"key":"respawn_time","value":-25.0}]}],"missions":[{"id":"uniequip_002_shwaz_1","description":"전투 5회 완료, 비지원 슈바르츠 편성 및 출전 필수, 전투당 '최후의 전술' 스킬 최소 2회 사용","template":"EquipmentSkillCastBattle","params":["5","skchr_shwaz_3","2","char_340_shwaz"]},{"id":"uniequip_002_shwaz_2","description":"파란 불꽃의 마음 OF-7 스테이지를 3★ 평가로 클리어, 비지원 슈바르츠 편성 및 출전 필수, 슈바르츠로 록브레이커 최소 2명 섬멸","template":"EquipmentEventStageMore","params":["3","a003_07","char_340_shwaz","DEATHDETAIL,char_340_shwaz,enemy_1048_hirman","2"],"jumpStageId":"a003_07"}]},
    {"uniEquipId":"uniequip_003_shwaz","uniEquipName":"오래된 면도칼","uniEquipIcon":"uniequip_003_shwaz","typeIcon":"arc-y","unlockEvolvePhase":"PHASE_2","charId":"char_340_shwaz","unlockLevel":60,"missionList":["uniequip_003_shwaz_1","uniequip_003_shwaz_2"],"unlockFavorPercents":{"2":50,"3":100},"isSpecialEquip":false,"uniEquipDesc":"","battlePhases":[{"equipLevel":1,"attributeBlackboard":[{"key":"atk","value":80.0},{"key":"def","value":10.0}]},{"equipLevel":2,"attributeBlackboard":[{"key":"atk","value":100.0},{"key":"def","value":13.0}]},{"equipLevel":3,"attributeBlackboard":[{"key":"atk","value":120.0},{"key":"def","value":16.0}]}],"missions":[{"id":"uniequip_003_shwaz_1","description":"비지원 슈바르츠로 정예 또는 리더 적 누적 섬멸 수 10 달성","template":"EquipmentEventTotal","params":["char_340_shwaz","DEATHDETAIL,char_340_shwaz,BOSS,ELITE","10"]},{"id":"uniequip_003_shwaz_2","description":"메인 스토리 2-1 스테이지를 3★ 평가로 클리어, 비지원 슈바르츠 편성 및 출전 필수, 나머지는 스나이퍼 오퍼레이터만 편성 가능","template":"EquipmentSquadPro","params":["3","main_02-01","char_340_shwaz","13,SNIPER"],"jumpStageId":"main_02-01"}]}
  ],
  "skills":[
    {"id":"skchr_shwaz_3","name":"최후의 전술","recoveryType":"auto_recovery","activationType":"manual_trigger","description":"공격 범위가 전방 <@ba.rem>3칸</>으로 변경, 공격 딜레이 <@ba.vdown>소폭 증가</>, 공격력 <@ba.vup>+{atk:0%}</>, 재능 발동 확률이 <@ba.vup>{talent@prob:0%}</>로 증가","unlockElite":2,"unlockLevel":1,"levels":[
      {"level":1,"spCost":35,"initialSp":5,"duration":15,"description":"공격 범위가 전방 <@ba.rem>3칸</>으로 변경, 공격 딜레이 <@ba.vdown>소폭 증가</>, 공격력 <@ba.vup>+{atk:0%}</>, 재능 발동 확률이 <@ba.vup>{talent@prob:0%}</>로 증가","blackboard":[{"key":"atk","value":1.0},{"key":"base_attack_time","value":0.4},{"key":"talent@prob","value":1.0}],"range":{"id":"3-2","grids":[{"row":0,"col":0},{"row":0,"col":1},{"row":0,"col":2},{"row":0,"col":3}]}},
      {"level":2,"spCost":34,"initialSp":5,"duration":16,"description":"공격 범위가 전방 <@ba.rem>3칸</>으로 변경, 공격 딜레이 <@ba.vdown>소폭 증가</>, 공격력 <@ba.vup>+{atk:0%}</>, 재능 발동 확률이 <@ba.vup>{talent@prob:0%}</>로 증가","blackboard":[{"key":"atk","value":1.05},{"key":"base_attack_time","value":0.4},{"key":"talent@prob","value":1.0}],"range":{"id":"3-2","grids":[{"row":0,"col":0},{"row":0,"col":1},{"row":0,"col":2},{"row":0,"col":3}]}},
      {"level":3,"spCost":33,"initialSp":5,"duration":17,"description":"공격 범위가 전방 <@ba.rem>3칸</>으로 변경, 공격 딜레이 <@ba.vdown>소폭 증가</>, 공격력 <@ba.vup>+{atk:0%}</>, 재능 발동 확률이 <@ba.vup>{talent@prob:0%}</>로 증가","blackboard":[{"key":"atk","value":1.1},{"key":"base_attack_time","value":0.4},{"key":"talent@prob","value":1.0}],"range":{"id":"3-2","grids":[{"row":0,"col":0},{"row":0,"col":1},{"row":0,"col":2},{"row":0,"col":3}]}},
      {"level":4,"spCost":32,"initialSp":7,"duration":18,"description":"공격 범위가 전방 <@ba.rem>3칸</>으로 변경, 공격 딜레이 <@ba.vdown>소폭 증가</>, 공격력 <@ba.vup>+{atk:0%}</>, 재능 발동 확률이 <@ba.vup>{talent@prob:0%}</>로 증가","blackboard":[{"key":"atk","value":1.2},{"key":"base_attack_time","value":0.4},{"key":"talent@prob","value":1.0}],"range":{"id":"3-2","grids":[{"row":0,"col":0},{"row":0,"col":1},{"row":0,"col":2},{"row":0,"col":3}]}},
      {"level":5,"spCost":31,"initialSp":7,"duration":19,"description":"공격 범위가 전방 <@ba.rem>3칸</>으로 변경, 공격 딜레이 <@ba.vdown>소폭 증가</>, 공격력 <@ba.vup>+{atk:0%}</>, 재능 발동 확률이 <@ba.vup>{talent@prob:0%}</>로 증가","blackboard":[{"key":"atk","value":1.25},{"key":"base_attack_time","value":0.4},{"key":"talent@prob","value":1.0}],"range":{"id":"3-2","grids":[{"row":0,"col":0},{"row":0,"col":1},{"row":0,"col":2},{"row":0,"col":3}]}},
      {"level":6,"spCost":30,"initialSp":7,"duration":20,"description":"공격 범위가 전방 <@ba.rem>3칸</>으로 변경, 공격 딜레이 <@ba.vdown>소폭 증가</>, 공격력 <@ba.vup>+{atk:0%}</>, 재능 발동 확률이 <@ba.vup>{talent@prob:0%}</>로 증가","blackboard":[{"key":"atk","value":1.3},{"key":"base_attack_time","value":0.4},{"key":"talent@prob","value":1.0}],"range":{"id":"3-2","grids":[{"row":0,"col":0},{"row":0,"col":1},{"row":0,"col":2},{"row":0,"col":3}]}},
      {"level":7,"spCost":29,"initialSp":9,"duration":21,"description":"공격 범위가 전방 <@ba.rem>3칸</>으로 변경, 공격 딜레이 <@ba.vdown>소폭 증가</>, 공격력 <@ba.vup>+{atk:0%}</>, 재능 발동 확률이 <@ba.vup>{talent@prob:0%}</>로 증가","blackboard":[{"key":"atk","value":1.4},{"key":"base_attack_time","value":0.4},{"key":"talent@prob","value":1.0}],"range":{"id":"3-2","grids":[{"row":0,"col":0},{"row":0,"col":1},{"row":0,"col":2},{"row":0,"col":3}]}},
      {"level":8,"spCost":28,"initialSp":10,"duration":22,"description":"공격 범위가 전방 <@ba.rem>4칸</>으로 변경, 공격 딜레이 <@ba.vdown>소폭 증가</>, 공격력 <@ba.vup>+{atk:0%}</>, 재능 발동 확률이 <@ba.vup>{talent@prob:0%}</>로 증가","blackboard":[{"key":"atk","value":1.5},{"key":"base_attack_time","value":0.4},{"key":"talent@prob","value":1.0}],"range":{"id":"4-1","grids":[{"row":0,"col":0},{"row":0,"col":1},{"row":0,"col":2},{"row":0,"col":3},{"row":0,"col":4}]}},
      {"level":9,"spCost":27,"initialSp":11,"duration":23,"description":"공격 범위가 전방 <@ba.rem>4칸</>으로 변경, 공격 딜레이 <@ba.vdown>소폭 증가</>, 공격력 <@ba.vup>+{atk:0%}</>, 재능 발동 확률이 <@ba.vup>{talent@prob:0%}</>로 증가","blackboard":[{"key":"atk","value":1.6},{"key":"base_attack_time","value":0.4},{"key":"talent@prob","value":1.0}],"range":{"id":"4-1","grids":[{"row":0,"col":0},{"row":0,"col":1},{"row":0,"col":2},{"row":0,"col":3},{"row":0,"col":4}]}},
      {"level":10,"spCost":25,"initialSp":12,"duration":25,"description":"공격 범위가 전방 <@ba.rem>4칸</>으로 변경, 공격 딜레이 <@ba.vdown>소폭 증가</>, 공격력 <@ba.vup>+{atk:0%}</>, 재능 발동 확률이 <@ba.vup>{talent@prob:0%}</>로 증가","blackboard":[{"key":"atk","value":1.8},{"key":"base_attack_time","value":0.4},{"key":"talent@prob","value":1.0}],"range":{"id":"4-1","grids":[{"row":0,"col":0},{"row":0,"col":1},{"row":0,"col":2},{"row":0,"col":3},{"row":0,"col":4}]}}
    ]}
  ]
}
''';

/// Ten rows of the KR operator list, with the fields the related block reads.
const _summariesJson = r'''
[
  {"id":"char_1048_orchd2","name":"염호룡 오키드","codename":"Violet Mizutsune Orchid","rarity":6,"profession":"Sniper","branch":"헤비슈터","thumbnailHue":307,"releaseOrder":426,"facets":{"position":"RANGED","subProfessionId":"closerange"}},
  {"id":"char_4006_melnte","name":"멜라나이트","codename":"Melanite","rarity":5,"profession":"Sniper","branch":"헤비슈터","thumbnailHue":11,"releaseOrder":289,"facets":{"position":"RANGED","subProfessionId":"closerange"}},
  {"id":"char_4055_bgsnow","name":"파죰카","codename":"Позёмка","rarity":6,"profession":"Sniper","branch":"헤비슈터","thumbnailHue":26,"releaseOrder":249,"facets":{"position":"RANGED","subProfessionId":"closerange"}},
  {"id":"char_366_acdrop","name":"애시드드롭","codename":"Aciddrop","rarity":4,"profession":"Sniper","branch":"헤비슈터","thumbnailHue":316,"releaseOrder":159,"facets":{"position":"RANGED","subProfessionId":"closerange"}},
  {"id":"char_340_shwaz","name":"슈바르츠","codename":"Schwarz","rarity":6,"profession":"Sniper","branch":"헤비슈터","thumbnailHue":232,"releaseOrder":105,"facets":{"position":"RANGED","subProfessionId":"closerange"}},
  {"id":"char_145_prove","name":"프로방스","codename":"Provence","rarity":5,"profession":"Sniper","branch":"헤비슈터","thumbnailHue":234,"releaseOrder":55,"facets":{"position":"RANGED","subProfessionId":"closerange"}},
  {"id":"char_4152_morphs","name":"莫菲丝","codename":"Morpheus","rarity":6,"profession":"Caster","branch":"셰이퍼 캐스터","thumbnailHue":33,"releaseOrder":449,"unreleasedSource":"cn","facets":{"position":"RANGED","subProfessionId":"soulcaster"}},
  {"id":"char_450_necras","name":"네크라스","codename":"Necrass","rarity":6,"profession":"Caster","branch":"셰이퍼 캐스터","thumbnailHue":313,"releaseOrder":371,"facets":{"position":"RANGED","subProfessionId":"soulcaster"}},
  {"id":"char_4164_tecno","name":"테크노","codename":"Tecno","rarity":5,"profession":"Caster","branch":"셰이퍼 캐스터","thumbnailHue":268,"releaseOrder":362,"facets":{"position":"RANGED","subProfessionId":"soulcaster"}},
  {"id":"char_103_angel","name":"엑시아","codename":"Exusiai","rarity":6,"profession":"Sniper","branch":"명사수","thumbnailHue":191,"releaseOrder":40,"facets":{"position":"RANGED","subProfessionId":"fastshot"}}
]
''';
