import 'dart:math';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/gacha.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/events/events_format.dart';
import 'package:arknight_nexus/features/gacha/gacha_providers.dart';
import 'package:arknight_nexus/features/gacha/gacha_screen.dart';
import 'package:arknight_nexus/features/gacha/gacha_tool.dart';
import 'package:arknight_nexus/features/gacha/gacha_widgets.dart';
import 'package:arknight_nexus/features/gacha_planner/gacha_planner_tool.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/gacha_engine.dart';
import 'package:arknight_nexus/services/normalizers/packs/gacha_pack.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_image_export_service.dart';
import '../../support/fake_pack_service.dart';
import '../../support/fixtures/packs/gacha/gacha_fixture.dart';
import '../../support/tool_test_support.dart';
import '../home/home_test_support.dart';

const _phone = Size(390, 844);
const _pc = Size(1440, 900);
const _sizes = {'phone': _phone, 'PC': _pc};

const _i18n = NexusI18n(RegionCode.kr);

/// Five KR banners of the fixture are open then, two are announced.
final _now = DateTime.utc(2026, 12, 26, 13);

final _data = gachaFixtureData();

/// The fixture's operators as the operator list has them; those CN alone
/// has are unreleased.
final List<OperatorSummary> _operators = () {
  final own = gachaFixtureTables('kr')['character_table.json']!;
  final ahead = gachaFixtureTables('cn')['character_table.json']!;
  return [
    for (final MapEntry(:key, :value) in {...ahead, ...own}.entries)
      if (value case final Map<String, Object?> json)
        if (key.startsWith('char_'))
          OperatorSummary(
            id: key,
            name: json['name']! as String,
            rarity: int.parse((json['rarity']! as String).split('_').last),
            profession: 'Guard',
            branch: '',
            thumbnailHue: 0,
            unreleasedSource: own.containsKey(key) ? null : 'cn',
          ),
  ];
}();

Future<HomeMemoryUserDataRepository> _pump(
  WidgetTester tester,
  Size size, {
  String? location,
  UserData userData = const UserData(),
  List<Override> overrides = const [],
  bool withPack = true,
  List<NexusTool> tools = const [],
}) async {
  final repository = HomeMemoryUserDataRepository(userData);
  final packs = FakePackService();
  for (final region in RegionCode.values) {
    if (withPack) {
      packs.put(region, gachaPack, _data);
    } else {
      packs.fail(region, 'gacha', PackUnavailableReason.network);
    }
  }
  await pumpTool(
    tester,
    tool: gachaTool,
    size: size,
    location: location,
    otherTools: [fakeTool('other'), ...tools],
    overrides: [
      packServiceProvider.overrideWithValue(packs),
      operatorServiceProvider.overrideWithValue(
        HomeFakeOperatorService(summaries: _operators),
      ),
      userDataRepositoryProvider.overrideWithValue(repository),
      userDataServiceProvider.overrideWithValue(UserDataService(repository)),
      gachaClockProvider.overrideWithValue(() => _now),
      gachaRandomProvider.overrideWithValue(() => Random(11)),
      gachaItemNamesOfProvider.overrideWith(
        (ref, _) async => {'LIMITED_TKT_GACHA_10_7301': '봉인된 서약 헤드헌팅 허가증'},
      ),
      ...overrides,
    ],
  );
  return repository;
}

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(GachaScreen)));

GachaPlay _play(WidgetTester tester) =>
    _container(tester).read(gachaPlayProvider);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(Key(key));

Finder _within(Finder of, Finder matching) =>
    find.descendant(of: of, matching: matching);

String _name(String id) =>
    _operators.firstWhere((operator) => operator.id == id).name;

/// The five numbers of the status line.
List<String> _stats(WidgetTester tester) => [
      for (final stat in tester.widgetList<GachaStat>(
        _within(_key('gacha-status'), find.byType(GachaStat)),
      ))
        stat.value,
    ];

/// The label in [of] has the room it needs in a real font. The test font
/// draws every character as a square, so its own cut says nothing.
void _expectRoom(WidgetTester tester, Finder of, RegionCode region) {
  final text = tester.renderObject<RenderParagraph>(
    _within(of, find.byType(RichText)),
  );
  final label = text.text.toPlainText();
  final needed = label.runes.fold<double>(
        0,
        (sum, rune) => sum + (rune == 0x20 ? 0.3 : (rune < 0x300 ? 0.6 : 1)),
      ) *
      text.text.style!.fontSize!;
  expect(
    text.constraints.maxWidth,
    greaterThanOrEqualTo(needed),
    reason: '"$label" (${region.value})',
  );
}

void main() {
  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    group(name, () {
      testWidgets('opens on an open banner, pulls and starts over',
          (tester) async {
        await _pump(tester, size);

        // The newest open banner with a known rate-up.
        expect(_play(tester).setup.poolId, 'SINGLE_KR_43_0_1');
        final box = _key('gacha-pool');
        expect(_within(box, find.text('확정적 혼돈')), findsOneWidget);
        expect(_within(box, find.text('표준 헤드헌팅')), findsOneWidget);
        expect(find.text(_name('char_4229_aphris')), findsOneWidget);
        expect(find.text('추정'), findsOneWidget);
        expect(_stats(tester), ['0', '0', '0', '0', '2%']);
        expect(_key('gacha-empty'), findsOneWidget);
        expect(find.text('5★ 이상 확정까지 10회'), findsOneWidget);

        await tester.tap(_key('gacha-pull-10'));
        await tester.pumpAndSettle();
        expect(
          _within(_key('gacha-batch'), find.byType(GachaOperatorTile)),
          findsNWidgets(10),
        );
        expect(_stats(tester).first, '10');
        // The first ten had their five-star.
        expect(_key('gacha-until-five'), findsNothing);

        await tester.tap(_key('gacha-pull-300'));
        await tester.pumpAndSettle();
        final play = _play(tester);
        expect(play.pulls, hasLength(310));
        expect(play.batch, hasLength(300));
        expect(_stats(tester), [
          '310',
          '${play.countOf(6)}',
          '${play.countOf(5)}',
          '${play.pullsSinceSix}',
          gachaPercent(play.nextSixChance),
        ]);
        // Of so many only the high ones are shown, the others counted.
        final high = play.batch.where((pull) => pull.rarity >= 5).length;
        expect(
          _within(_key('gacha-batch'), find.byType(GachaOperatorTile)),
          findsNWidgets(high),
        );
        final fours = play.batch.where((pull) => pull.rarity == 4).length;
        expect(
          find.text('4★ ×$fours · 3★ ×${300 - high - fours}'),
          findsOneWidget,
        );

        await _tap(tester, _key('gacha-reset'));
        expect(_play(tester).pulls, isEmpty);
        expect(_play(tester).setup.poolId, 'SINGLE_KR_43_0_1');
        expect(_key('gacha-empty'), findsOneWidget);
        expect(_key('gacha-reset'), findsNothing);
        expectNoErrors(tester);
      });

      testWidgets('the collection counts copies and leads to the operators',
          (tester) async {
        await _pump(tester, size);
        await tester.tap(_key('gacha-pull-100'));
        await tester.pumpAndSettle();

        final sixes = _play(tester).collected(6);
        expect(sixes, isNotEmpty);
        for (final MapEntry(key: id, value: copies) in sixes.entries) {
          expect(
            _within(_key('gacha-copies-$id'), find.text('×$copies')),
            findsOneWidget,
          );
        }
        // Three stars are folded until asked for.
        final three = _play(tester).collected(3).keys.first;
        expect(_key('gacha-copies-$three'), findsNothing);
        await _tap(tester, _key('gacha-group-3'));
        expect(_key('gacha-copies-$three'), findsOneWidget);

        await _tap(tester, _key('gacha-copies-${sixes.keys.first}'));
        expect(toolTopLocation(tester), '/operators/${sixes.keys.first}');
        // The results are still there after the visit.
        toolRouter(tester).pop();
        await tester.pumpAndSettle();
        expect(_play(tester).pulls, hasLength(100));
        expectNoErrors(tester);
      });

      testWidgets('lists the banners by when they are', (tester) async {
        await _pump(tester, size);
        await _tap(tester, _key('gacha-pools'));

        expect(find.text('진행 중 5'), findsOneWidget);
        expect(find.text('예정 2'), findsOneWidget);
        expect(find.text('미실장 8'), findsOneWidget);
        expect(_key('gacha-pool-DOUBLE_KR_43_0_2'), findsOneWidget);
        expect(_key('gacha-pool-LIMITED_79_0_1'), findsNothing);

        await tester.tap(_key('gacha-pools-ahead'));
        await tester.pumpAndSettle();
        expect(find.textContaining('CN 서버의 배너입니다'), findsOneWidget);
        // The next one first, with the CN dates and an estimated month.
        final row = _key('gacha-pool-LIMITED_76_0_1');
        expect(_within(row, find.text('미실장 · CN')), findsOneWidget);
        // In the time zone of the device: 1 August in Korea and China, the day
        // before further west.
        final opens = formatEventDate(
          DateTime.utc(2026, 7, 31, 23).millisecondsSinceEpoch ~/ 1000,
        );
        expect(
          _within(row, find.textContaining('CN 서버 $opens')),
          findsOneWidget,
        );
        expect(
          _within(row, find.text('2027년 1월 예상 (추정)')),
          findsOneWidget,
        );

        // A search goes through every part.
        await tester.enterText(_key('gacha-pools-search'), '켈시');
        await tester.pumpAndSettle();
        await tester.tap(_key('gacha-pool-LIMITED_KR_42_0_1'));
        await tester.pumpAndSettle();
        expect(_play(tester).setup.poolId, 'LIMITED_KR_42_0_1');
        expect(_play(tester).setup.type, GachaBannerType.limited);
        expect(
          find.text('300회 안에 ${_name('char_1052_kalts2')} 확정 (1회)'),
          findsOneWidget,
        );
        expect(
          find.text('전용 허가증: 봉인된 서약 헤드헌팅 허가증'),
          findsOneWidget,
        );
        expect(find.textContaining('무료 헤드헌팅 제공'), findsOneWidget);
        expect(_key('gacha-until-sure'), findsOneWidget);
        expectNoErrors(tester);
      });

      testWidgets('takes rate-ups from the operators of the banner',
          (tester) async {
        await _pump(tester, size, location: gachaPoolPath('SPECIAL_KR_42_0_3'));
        expect(find.text('최대 3명 선택'), findsNWidgets(2));

        await _tap(tester, _key('gacha-slot-6-0'));
        // On the banner's list, and one that is not.
        expect(find.text(_name('char_4133_logos')), findsOneWidget);
        expect(find.text(_name('char_103_angel')), findsNothing);
        await tester.tap(find.text(_name('char_4133_logos')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(_i18n.t('kit.picker.confirm')));
        await tester.pumpAndSettle();

        expect(_play(tester).setup.featured6, ['char_4133_logos']);
        expect(_play(tester).setup.poolId, 'SPECIAL_KR_42_0_3');
        expect(find.text('6★ 중 100%'), findsOneWidget);
        expectNoErrors(tester);
      });

      testWidgets('says that a limited banner misses a rate-up',
          (tester) async {
        await _pump(tester, size, location: gachaPoolPath('LIMITED_79_0_1'));
        final known = _play(tester).setup.featured6.single;
        final note = _key('gacha-missing');
        expect(
          _within(note, find.textContaining('6★ 픽업은 2명이지만 지금 1명만')),
          findsOneWidget,
        );
        expect(_within(note, find.textContaining('(35%)')), findsOneWidget);
        expect(find.text('6★ 중 35%'), findsOneWidget);

        await _tap(tester, _key('gacha-slot-6-1'));
        await tester.enterText(
          _within(find.byType(RdSearchField), find.byType(EditableText)).last,
          _name('char_4133_logos'),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(_name('char_4133_logos')).last);
        await tester.pumpAndSettle();
        await tester.tap(find.text(_i18n.t('kit.picker.confirm')));
        await tester.pumpAndSettle();
        expect(
          _play(tester).setup.featured6,
          unorderedEquals([known, 'char_4133_logos']),
        );
        expect(note, findsNothing);
        expect(find.text('6★ 중 70%'), findsOneWidget);
        expectNoErrors(tester);
      });

      testWidgets('promises no guarantee it cannot apply', (tester) async {
        await _pump(tester, size, location: gachaPoolPath('LINKAGE_KR_9_2_1'));
        expect(_play(tester).setup.featured6, isEmpty);
        expect(find.text('120회 확정은 6★ 픽업을 골라야 적용됩니다.'), findsOneWidget);
        expect(find.textContaining('120회 안에'), findsNothing);
        expect(find.text('데이터에 없음'), findsWidgets);
        expect(find.text('픽업 없음'), findsNothing);
        expect(_key('gacha-until-sure'), findsNothing);

        _container(tester)
            .read(gachaPlayProvider.notifier)
            .setFeatured(6, ['char_456_ash']);
        await tester.pumpAndSettle();
        expect(find.text('120회 안에 픽업 6★ 확정 (1회)'), findsOneWidget);
        expect(_key('gacha-until-sure'), findsOneWidget);
        expectNoErrors(tester);
      });

      testWidgets('saves the results as a picture', (tester) async {
        final export = FakeImageExportService();
        await _pump(
          tester,
          size,
          overrides: [imageExportServiceProvider.overrideWithValue(export)],
        );
        await tester.tap(_key('gacha-pull-10'));
        await tester.pumpAndSettle();
        await _tap(tester, _key('gacha-export'));
        expect(find.text('시뮬레이션 결과이며 실제 헤드헌팅 기록이 아닙니다.'), findsOneWidget);

        await tester.runAsync(() async {
          await tester.tap(_key('gacha-export-save'));
          await tester.pump();
          for (var i = 0; i < 100 && export.saved.isEmpty; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
        });
        await tester.pump();
        expect(export.saved.single.fileName, startsWith('headhunting-2026122'));
        // A PNG, not an empty file.
        expect(export.saved.single.bytes.take(4), [0x89, 0x50, 0x4e, 0x47]);
        expect(find.text('이미지를 저장했습니다.'), findsOneWidget);
        await tester.pumpAndSettle(const Duration(seconds: 4));
        expect(_key('gacha-export-save'), findsNothing);
        expectNoErrors(tester);
      });

      testWidgets('explains its rules with the size of the pools',
          (tester) async {
        await _pump(tester, size);
        await tester.tap(_key('gacha-help'));
        await tester.pumpAndSettle();

        final table = _key('gacha-help-pools');
        for (final kernel in const [false, true]) {
          for (final rarity in const [6, 5]) {
            expect(
              _within(
                table,
                find.text('${_data.poolOf(rarity, kernel: kernel).length}'),
              ),
              findsWidgets,
            );
          }
        }
        expect(find.textContaining('앱이 정한 값입니다'), findsOneWidget);
        expect(find.textContaining('셀러브레이션 헤드헌팅은'), findsOneWidget);
        expectNoErrors(tester);
      });

      testWidgets('says why there is nothing', (tester) async {
        await _pump(tester, size, withPack: false);
        expect(find.byType(ToolFailureView), findsOneWidget);
        expect(_key('gacha-help'), findsNothing);
        expectNoErrors(tester);
      });
    });
  }

  group('a link', () {
    testWidgets('leads to the planner on a banner it has', (tester) async {
      final seconds = _now.millisecondsSinceEpoch ~/ 1000;
      final open = _data.pools.firstWhere((pool) => pool.isOpenAt(seconds));
      final over = _data.pools.firstWhere(
        (pool) => !pool.isUnreleased && pool.endTime < seconds,
      );
      final button = _key('gacha-pool-plan');
      await _pump(tester, _phone, location: gachaPoolPath(open.id));
      expect(_key('gacha-pool'), findsOneWidget);
      expect(button, findsNothing);

      await tester.pumpWidget(const SizedBox());
      await _pump(
        tester,
        _phone,
        location: gachaPoolPath(over.id),
        tools: const [gachaPlannerTool],
      );
      expect(_key('gacha-pool'), findsOneWidget);
      expect(button, findsNothing);

      await tester.pumpWidget(const SizedBox());
      await _pump(
        tester,
        _phone,
        location: gachaPoolPath(open.id),
        tools: const [gachaPlannerTool],
      );
      await _tap(tester, button);
      expect(
        toolRouter(tester)
            .routerDelegate
            .currentConfiguration
            .last
            .matchedLocation,
        '/tools/gacha-planner',
      );
      expect(_key('gp-row-${open.id}'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('opens a banner that is over', (tester) async {
      await _pump(tester, _phone, location: gachaPoolPath('LIMITED_KR_4_3_1'));
      expect(_play(tester).setup.poolId, 'LIMITED_KR_4_3_1');
    });

    testWidgets('opens an unreleased one even when the lists hide them',
        (tester) async {
      await _pump(
        tester,
        _phone,
        location: gachaPoolPath('LIMITED_79_0_1'),
        overrides: [includeUnreleasedProvider.overrideWithValue(false)],
      );
      expect(_play(tester).setup.poolId, 'LIMITED_79_0_1');
      expect(find.text('将雪投火'), findsOneWidget);
      expect(find.text('2027년 4월 예상 (추정)'), findsOneWidget);

      await _tap(tester, _key('gacha-pools'));
      expect(_key('gacha-pools-open'), findsOneWidget);
      expect(_key('gacha-pools-ahead'), findsNothing);
      await tester.enterText(_key('gacha-pools-search'), '将雪');
      await tester.pumpAndSettle();
      expect(_key('gacha-pool-LIMITED_79_0_1'), findsNothing);
    });

    testWidgets('to a banner the region does not have says so', (tester) async {
      await _pump(tester, _phone, location: gachaPoolPath('NOPE'));
      expect(find.textContaining('링크의 배너를'), findsOneWidget);
      expect(_play(tester).setup.poolId, 'SINGLE_KR_43_0_1');

      await _tap(tester, _key('gacha-type-kernel'));
      expect(find.textContaining('링크의 배너를'), findsNothing);
    });

    testWidgets('is followed again after a look at another server',
        (tester) async {
      final packs = FakePackService()
        ..put(RegionCode.kr, gachaPack, _data)
        ..put(
          RegionCode.en,
          gachaPack,
          GachaData(headhunting: _data.headhunting),
        );
      const linked = 'LIMITED_KR_4_3_1';
      Future<void> visit(RegionCode region) async {
        _container(tester).read(regionProvider.notifier).state = region;
        await tester.pumpAndSettle();
      }

      await _pump(
        tester,
        _phone,
        location: gachaPoolPath(linked),
        overrides: [packServiceProvider.overrideWithValue(packs)],
      );
      await visit(RegionCode.en);
      expect(find.textContaining('The linked banner'), findsOneWidget);
      await visit(RegionCode.kr);
      expect(_play(tester).setup.poolId, linked);

      // Another choice ends it.
      await _tap(tester, _key('gacha-type-kernel'));
      await visit(RegionCode.en);
      await visit(RegionCode.kr);
      expect(_play(tester).setup.poolId, isNot(linked));
    });

    testWidgets('of an unknown type is simulated without rate-ups',
        (tester) async {
      await _pump(tester, _phone, location: gachaPoolPath('NORM_79_0_3'));
      expect(find.text('기타 헤드헌팅'), findsOneWidget);
      expect(find.textContaining('이 앱이 모르는 유형입니다'), findsOneWidget);
      expect(_play(tester).setup.featured6, isEmpty);
      await tester.tap(_key('gacha-pull-10'));
      await tester.pumpAndSettle();
      expect(_play(tester).pulls, hasLength(10));
    });
  });

  group('settings', () {
    testWidgets('are written once when the page closes, without the pulls',
        (tester) async {
      final repository = await _pump(tester, _phone);
      await _tap(tester, _key('gacha-type-kernel'));
      await tester.tap(_key('gacha-pull-10'));
      await tester.pumpAndSettle();
      expect((await repository.read()).toolState['gacha'], isNull);

      toolRouter(tester).go('/tools/other');
      await tester.pumpAndSettle();
      expect(
        (await repository.read()).toolState['gacha'],
        {'type': 'kernel'},
      );
    });

    testWidgets('are not written by a visit that changed nothing',
        (tester) async {
      final repository = await _pump(tester, _phone);
      toolRouter(tester).go('/tools/other');
      await tester.pumpAndSettle();
      expect((await repository.read()).toolState['gacha'], isNull);
    });

    testWidgets('of an imported file replace the ones of this session',
        (tester) async {
      final repository = await _pump(tester, _phone);
      await _tap(tester, _key('gacha-type-kernel'));

      Future<void> import(String type) async {
        final container = _container(tester);
        await repository.write(
          UserData(
            toolState: {
              'gacha': {'type': type},
            },
          ),
        );
        container.read(userDataRevisionProvider.notifier).state++;
        container.read(dataRevisionProvider.notifier).state++;
        await tester.pumpAndSettle();
      }

      // With the page open, and after it was closed.
      await import('limited');
      expect(_play(tester).setup.type, GachaBannerType.limited);
      await _tap(tester, _key('gacha-type-kernel'));
      final container = _container(tester);
      toolRouter(tester).go('/tools/other');
      await tester.pumpAndSettle();
      await repository.write(
        const UserData(
          toolState: {
            'gacha': {'type': 'limited'},
          },
        ),
      );
      container.read(userDataRevisionProvider.notifier).state++;
      await tester.pumpAndSettle();
      toolRouter(tester).go(gachaTool.path);
      await tester.pumpAndSettle();
      expect(_play(tester).setup.type, GachaBannerType.limited);

      toolRouter(tester).go('/tools/other');
      await tester.pumpAndSettle();
      expect(
        (await repository.read()).toolState['gacha'],
        {'type': 'limited'},
      );
    });

    testWidgets('come back, without what the region does not know',
        (tester) async {
      await _pump(
        tester,
        _phone,
        userData: const UserData(
          toolState: {
            'gacha': {
              'type': 'kernel',
              'six': ['char_103_angel', 'char_4133_logos', 'gone'],
              'pool': 'A_BANNER_OF_ANOTHER_REGION',
            },
          },
        ),
      );
      final setup = _play(tester).setup;
      expect(setup.type, GachaBannerType.kernel);
      // Logos is no kernel operator.
      expect(setup.featured6, ['char_103_angel']);
      expect(setup.poolId, isNull);
    });
  });

  testWidgets('a set of rate-ups without a banner follows its type',
      (tester) async {
    await _pump(tester, _phone);
    await _tap(tester, _key('gacha-type-limited'));
    expect(_play(tester).setup.poolId, isNull);
    expect(_key('gacha-pool'), findsNothing);

    final view = _container(tester).read(gachaViewProvider).requireValue;
    bool allows(GachaBannerType type, String id) {
      final operator = view.operators[id]!;
      return view.allows(GachaSetup(type: type), operator.rarity, operator);
    }

    expect(allows(GachaBannerType.limited, 'char_1052_kalts2'), isTrue);
    expect(allows(GachaBannerType.standard, 'char_1052_kalts2'), isFalse);
    expect(allows(GachaBannerType.kernel, 'char_103_angel'), isTrue);
    expect(allows(GachaBannerType.standard, 'char_103_angel'), isFalse);
    expect(allows(GachaBannerType.collaboration, 'char_1029_yato2'), isTrue);
    expect(allows(GachaBannerType.collaboration, 'char_4133_logos'), isFalse);
    // Unreleased, and one that recruitment alone gives.
    expect(allows(GachaBannerType.standard, 'char_4152_morphs'), isTrue);
    expect(allows(GachaBannerType.standard, 'char_155_tiger'), isFalse);
  });

  for (final width in const [390.0, 360.0]) {
    testWidgets('fits a phone ${width.toInt()} wide in every language',
        (tester) async {
      for (final region in RegionCode.values) {
        await tester.pumpWidget(const SizedBox.shrink());
        await _pump(
          tester,
          Size(width, 844),
          location: gachaPoolPath('LIMITED_KR_4_3_1'),
          overrides: [regionProvider.overrideWith((ref) => region)],
        );
        for (final count in gachaPullCounts) {
          _expectRoom(tester, _key('gacha-pull-$count'), region);
        }
        await tester.tap(_key('gacha-pull-10'));
        await tester.pumpAndSettle();
        await _tap(tester, _key('gacha-pools'));
        for (final group in GachaPoolGroup.values) {
          _expectRoom(tester, _key('gacha-pools-${group.name}'), region);
        }
        expect(tester.takeException(), isNull, reason: region.value);
      }
    });

    testWidgets('has room for every slot on a phone ${width.toInt()} wide',
        (tester) async {
      await _pump(tester, Size(width, 844));
      for (final type in GachaBannerType.values) {
        await _tap(tester, _key('gacha-type-${type.name}'));
        expect(tester.takeException(), isNull, reason: type.name);
      }
    });
  }
}
