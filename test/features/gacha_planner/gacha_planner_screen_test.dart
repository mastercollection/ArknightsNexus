import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/account_profile.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/gacha/gacha_providers.dart';
import 'package:arknight_nexus/features/gacha/gacha_tool.dart';
import 'package:arknight_nexus/features/gacha_planner/gacha_planner_controller.dart';
import 'package:arknight_nexus/features/gacha_planner/gacha_planner_tool.dart';
import 'package:arknight_nexus/features/gacha_planner/gacha_planner_widgets.dart';
import 'package:arknight_nexus/features/operators/operators_common.dart'
    show UnreleasedBadge;
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/normalizers/packs/events_pack.dart';
import 'package:arknight_nexus/services/gacha_planner_service.dart'
    show GachaRowPlan, gachaDayOfSeconds;
import 'package:arknight_nexus/services/normalizers/packs/gacha_pack.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/fixtures/packs/gacha/gacha_fixture.dart';
import '../../support/fixtures/packs/gacha/planner/planner_fixture.dart';
import '../../support/tool_test_support.dart';
import '../home/home_test_support.dart';

const _phone = Size(390, 844);
const _pc = Size(1440, 900);
const _sizes = {'phone': _phone, 'PC': _pc};

/// Five KR banners of the fixture are open then, two are announced.
final _now = DateTime.utc(2026, 12, 26, 13);

final _data = gachaFixtureData();
final _events = plannerFixtureEvents();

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

const _single = 'SINGLE_KR_43_0_1';
const _limited = 'LIMITED_79_0_1';

Map<String, Object?> _stored(
  Map<String, Object?> plan, {
  String region = 'kr',
}) =>
    {
      'regions': {region: plan},
    };

/// Income off, 6,000 orundum as of today: ten pulls everywhere.
Map<String, Object?> _tenPulls([Map<String, Object?> more = const {}]) => {
      'holdings': {
        'orundum': {'count': 6000, 'day': _today},
      },
      'income': {
        'on': {
          'daily': false,
          'weekly': false,
          'annihilation': false,
          'monthlyPermits': false,
        },
      },
      ...more,
    };

final _today = () {
  final local = _now.toLocal();
  return DateTime.utc(local.year, local.month, local.day)
          .millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;
}();

AccountProfile _account({String region = 'kr', int daysAgo = 3}) =>
    AccountProfile(
      region: region,
      uid: '1',
      nickName: 'Doctor',
      nickNumber: '1',
      level: 100,
      syncedAt: _now.subtract(Duration(days: daysAgo)),
      orundum: 12000,
      originium: 40,
    );

Future<UserDataService> _pump(
  WidgetTester tester,
  Size size, {
  String? pool,
  Map<String, Object?>? stored,
  AccountProfile? account,
  RegionCode region = RegionCode.kr,
  FakePackService? packs,
  List<NexusTool>? otherTools,
  List<Override> overrides = const [],
}) async {
  final repository = HomeMemoryUserDataRepository(UserData(account: account));
  final service = UserDataService(repository);
  if (stored != null) {
    await service.writeToolState(gachaPlannerTool.id, stored);
  }
  final fake = packs ?? FakePackService();
  if (packs == null) {
    fake
      ..put(region, gachaPack, _data)
      ..put(region, eventsPack, _events);
  }
  await pumpTool(
    tester,
    tool: gachaPlannerTool,
    size: size,
    location: pool == null ? null : gachaPlannerPoolPath(pool),
    otherTools: otherTools ?? [gachaTool],
    overrides: [
      regionProvider.overrideWith((ref) => region),
      packServiceProvider.overrideWithValue(fake),
      operatorServiceProvider.overrideWithValue(
        HomeFakeOperatorService(summaries: _operators),
      ),
      userDataRepositoryProvider.overrideWithValue(repository),
      userDataServiceProvider.overrideWithValue(service),
      gachaClockProvider.overrideWithValue(() => _now),
      ...overrides,
    ],
  );
  return service;
}

Finder _key(String key) => find.byKey(Key(key));

Finder _within(String key, Finder matching) =>
    find.descendant(of: _key(key), matching: matching);

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String key, int value) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.enterText(_within(key, find.byType(TextField)), '$value');
  await tester.pumpAndSettle();
}

String _available(WidgetTester tester, String id) =>
    tester.widget<Text>(_key('gp-available-$id')).textSpan!.toPlainText();

/// The plan of KR as it is stored.
Future<Map<String, Object?>?> _saved(
  WidgetTester tester,
  UserDataService service,
) async {
  await tester.pump(const Duration(seconds: 1));
  final state = await service.readToolState(gachaPlannerTool.id);
  final regions = state?['regions'] as Map?;
  return (regions?['kr'] as Map?)?.cast<String, Object?>();
}

void main() {
  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    group(name, () {
      testWidgets('pulls spent on a banner are missing on the next ones',
          (tester) async {
        final service = await _pump(tester, size, stored: _stored(_tenPulls()));
        expect(_available(tester, _single), '가능한 횟수 10회');
        expect(_available(tester, 'DOUBLE_KR_43_0_4'), '가능한 횟수 10회');
        expect(find.text('계획 요약'), findsOneWidget);
        expect(
          _within('gp-summary', find.byType(GachaPlannerFigure)),
          findsNothing,
        );

        await _enter(tester, 'gp-spend-$_single', 4);
        // 1 - the chance of none in four pulls of 1%.
        expect(_within('gp-odds-$_single', find.text('3.9%')), findsOneWidget);
        expect(_within('gp-left-$_single', find.text('6회')), findsOneWidget);
        expect(_available(tester, 'DOUBLE_KR_43_0_4'), '가능한 횟수 6회');
        expect(_within('gp-summary', find.text('2,400')), findsOneWidget);

        await _tap(tester, 'gp-spend-$_single-more');
        expect(
          _within('gp-missing-$_single', find.textContaining('4회')),
          findsOneWidget,
        );
        await _tap(tester, 'gp-all-$_single');
        expect(_key('gp-missing-$_single'), findsNothing);
        expect(_available(tester, 'DOUBLE_KR_43_0_4'), '가능한 횟수 0회');
        expect(
          (await _saved(tester, service))!['rows'],
          {
            _single: {'pulls': 10},
          },
        );
        expectNoErrors(tester);
      });

      testWidgets('starts from the account and from own numbers after a change',
          (tester) async {
        final service = await _pump(tester, size, account: _account());
        expect(_within('gp-have-orundum', find.text('12000')), findsOneWidget);
        expect(_within('gp-have-prime', find.text('40')), findsOneWidget);
        expect(tester.widget<Text>(_key('gp-have-pulls')).data, '20회');
        expect(find.textContaining('계정에서 불러온'), findsOneWidget);
        // Three days of 100 orundum are no pull yet.
        expect(_available(tester, _single), '가능한 횟수 20회');
        expect(_key('gp-use-account'), findsNothing);
        expect(await _saved(tester, service), isNull);

        await _enter(tester, 'gp-have-permits', 5);
        await _tap(tester, 'gp-convert');
        // 12,000 and 40 × 180 are 32 pulls.
        expect(tester.widget<Text>(_key('gp-have-pulls')).data, '37회');
        final saved = (await _saved(tester, service))!;
        // The rest stays the account's, as of its day.
        expect(saved['holdings'], {
          'permits': {'count': 5, 'day': _today},
        });
        expect(
          _within('gp-holding-permits', find.textContaining('에 입력')),
          findsOneWidget,
        );
        expect(
          _within('gp-holding-orundum', find.textContaining('에 입력')),
          findsNothing,
        );
        expect(_key('gp-use-account'), findsNothing);
        expect(saved['prime'], true);

        await _enter(tester, 'gp-have-orundum', 0);
        await _tap(tester, 'gp-use-account');
        // The account knows nothing of permits: they stay.
        expect(tester.widget<Text>(_key('gp-have-pulls')).data, '37회');
        expect((await _saved(tester, service))!['holdings'], saved['holdings']);
        expectNoErrors(tester);
      });

      testWidgets('entering permits keeps the income since the account synced',
          (tester) async {
        await _pump(tester, size, account: _account(daysAgo: 30));
        // 12,000 + 30 × 100 + 4 × 2,300 orundum are 40, the sign-in is 1.
        expect(_available(tester, _single), '가능한 횟수 41회');
        await _enter(tester, 'gp-have-permits', 10);
        // The sign-in of the month is in the number entered today.
        expect(_available(tester, _single), '가능한 횟수 50회');
        await _tap(tester, 'gp-have-kernel-more');
        expect(_available(tester, _single), '가능한 횟수 50회');
        expectNoErrors(tester);
      });

      testWidgets('a celebration banner has a target and a pity count',
          (tester) async {
        const id = 'ATTAIN_80_0_6';
        final only = _data.pool(id)!.only6;
        final service = await _pump(
          tester,
          size,
          pool: id,
          stored: _stored(
            _tenPulls({
              'rows': {
                id: {'pulls': 1},
              },
            }),
          ),
        );
        expect(_key('gp-rateups-$id'), findsNothing);
        expect(
          _within(
            'gp-odds-open-$id',
            find.textContaining('대상 6★ ${only.length}명 중 특정 1명'),
          ),
          findsOneWidget,
        );
        await _enter(tester, 'gp-pity-$id', 98);
        // The one pull is a six-star, any of the list.
        expect(
          _within(
            'gp-odds-open-$id',
            find.text(gachaPlannerPercent(1 / only.length)),
          ),
          findsOneWidget,
        );
        await _tap(tester, 'gp-target-$id');
        final target =
            _operators.firstWhere((entry) => only.contains(entry.id));
        await tester.tap(find.text(target.name).last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('완료'));
        await tester.pumpAndSettle();
        expect(
          _within('gp-odds-open-$id', find.textContaining(target.name)),
          findsOneWidget,
        );
        final rows = (await _saved(tester, service))!['rows']! as Map;
        expect((rows[id] as Map)['targets'], [target.id]);
        expectNoErrors(tester);
      });

      testWidgets('pulls really made take the place of the plan',
          (tester) async {
        const second = 'DOUBLE_KR_43_0_4';
        final service = await _pump(
          tester,
          size,
          pool: _single,
          stored: _stored(
            _tenPulls({
              'holdings': {
                'orundum': {'count': 24000, 'day': _today - 1},
              },
              'rows': {
                _single: {'pulls': 30},
              },
            }),
          ),
        );
        final target = _data.pool(_single)!.featured6.first;
        expect(_available(tester, second), '가능한 횟수 10회');
        expect(_key('gp-came-$_single-$target'), findsNothing);

        await _tap(tester, 'gp-record-add-$_single');
        await _enter(tester, 'gp-record-pulls', 20);
        await _tap(tester, 'gp-record-save');
        // 20 of the 40 pulls are gone, 10 are still planned.
        expect(_available(tester, _single), '가능한 횟수 20회');
        expect(_available(tester, second), '가능한 횟수 10회');
        expect(
          _within('gp-recorded-$_single', find.text('20회')),
          findsOneWidget,
        );
        expect(
          _within('gp-paid-$_single', find.text('12,000')),
          findsOneWidget,
        );
        expect(
          _within('gp-odds-open-$_single', find.textContaining('앞으로 10회')),
          findsOneWidget,
        );
        expect(_within('gp-pity-$_single', find.text('20')), findsOneWidget);

        // Got it: nothing more is planned, but the count is wrong now.
        await _tap(tester, 'gp-came-$_single-$target');
        expect(_available(tester, second), '가능한 횟수 20회');
        expect(
          _within('gp-odds-open-$_single', find.text('획득')),
          findsOneWidget,
        );
        expect(_key('gp-pity-check-$_single'), findsOneWidget);
        await _tap(tester, 'gp-sixday-$_single');
        expect(find.byType(DatePickerDialog), findsOneWidget);
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        expect(_key('gp-pity-check-$_single'), findsNothing);
        expect(_within('gp-pity-$_single', find.text('0')), findsOneWidget);
        expect(
          _within(
            'gp-sixday-$_single',
            find.text('마지막 6★: ${gachaPlannerDate(_today)}'),
          ),
          findsOneWidget,
        );
        // Four more after it on the same day.
        await _enter(tester, 'gp-pity-$_single', 4);
        final saved = (await _saved(tester, service))!;
        expect(saved['pity'], {
          'standard': [4, _today + 1, 1],
        });
        expect(saved['rows'], {
          _single: {
            'made': '$_today:20',
            'came': [target],
          },
        });

        // The orundum as it is now has the pulls in it.
        await _enter(tester, 'gp-have-orundum', 12000);
        expect(
          _within('gp-records-$_single', find.text('보유 자원에 이미 반영됨')),
          findsOneWidget,
        );
        expect(_available(tester, _single), '가능한 횟수 20회');

        await _tap(tester, 'gp-record-$_single-0');
        await _tap(tester, 'gp-record-paid');
        await _tap(tester, 'gp-record-save');
        expect(_available(tester, _single), '가능한 횟수 0회');
        await _tap(tester, 'gp-record-remove-$_single-0');
        expect(_key('gp-came-$_single-$target'), findsNothing);
        expect(_available(tester, _single), '가능한 횟수 20회');
        expectNoErrors(tester);
      });

      testWidgets('income can be switched, changed and estimated',
          (tester) async {
        final service = await _pump(tester, size);
        if (size == _phone) {
          expect(_key('gp-on-daily'), findsNothing);
          await _tap(tester, 'gp-income-toggle');
        }
        String month() => tester.widget<Text>(_key('gp-income-month')).data!;
        // 30 × 100 + 4 × (500 + 1,800)
        expect(month(), '30일 동안 약 합성옥 12,200 · 헤드헌팅 허가증 1');
        expect(find.textContaining('게임 테이블의 최대치'), findsOneWidget);
        await _tap(tester, 'gp-on-monthlyCard');
        await _tap(tester, 'gp-on-weekly');
        await _enter(tester, 'gp-amount-annihilation', 1000);
        await _enter(tester, 'gp-other', 2);
        await _enter(tester, 'gp-event-story', 5);
        expect(
          month(),
          '30일 동안 약 합성옥 13,000 · 헤드헌팅 허가증 1 · 그 밖의 횟수 2',
        );
        expect(find.textContaining('게임 테이블 값 1,800'), findsOneWidget);
        expect((await _saved(tester, service))!['income'], {
          'on': {'monthlyCard': true, 'weekly': false},
          'amounts': {'annihilation': 1000},
          'other': 2,
          'events': {'story': 5},
        });
        expectNoErrors(tester);
      });

      testWidgets('a link opens its banner with the numbers behind it',
          (tester) async {
        await _pump(
          tester,
          size,
          pool: _limited,
          stored: _stored(_tenPulls()),
        );
        // In view, below the header.
        final top = tester.getTopLeft(_key('gp-row-$_limited')).dy;
        expect(top, inInclusiveRange(0, size.height / 2));
        expect(_available(tester, _limited), '가능한 횟수 24회');
        expect(find.textContaining('하루 1회씩'), findsOneWidget);
        expect(
          _within('gp-row-$_limited', find.textContaining('(추정)')),
          findsOneWidget,
        );
        expect(
          _within('gp-row-$_limited', find.textContaining('300회째에')),
          findsOneWidget,
        );
        await _enter(tester, 'gp-free-$_limited', 0);
        await _enter(tester, 'gp-tickets-$_limited', 20);
        expect(_available(tester, _limited), '가능한 횟수 30회');

        await _tap(tester, 'gp-simulate-$_limited');
        expect(toolTopLocation(tester), '/tools/gacha');
        expectNoErrors(tester);
      });

      testWidgets('a banner of the user is added, changed and removed',
          (tester) async {
        final service = await _pump(tester, size, stored: _stored(_tenPulls()));
        await _tap(tester, 'gp-custom-add');
        await tester.enterText(_key('gp-custom-name'), '내 배너');
        await _tap(tester, 'gp-custom-date');
        expect(find.byType(DatePickerDialog), findsOneWidget);
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        await _tap(tester, 'gp-custom-type');
        await tester.tap(find.text('콜라보 한정 헤드헌팅').last);
        await tester.pumpAndSettle();
        await _tap(tester, 'gp-custom-save');

        const id = 'custom:1';
        expect(_within('gp-row-$id', find.text('내 배너')), findsOneWidget);
        expect(_within('gp-row-$id', find.text('직접 추가')), findsOneWidget);
        await _enter(tester, 'gp-spend-$id', 120);
        // Nobody knows how many rate-ups it has until the user says so.
        expect(
          _within('gp-odds-$id', find.textContaining('인원을 고르면')),
          findsOneWidget,
        );
        expect((await _saved(tester, service))!['custom'], [
          {'id': id, 'name': '내 배너', 'day': _today + 30, 'type': 'LINKAGE'},
        ]);

        await _tap(tester, 'gp-toggle-$id');
        expect(_key('gp-simulate-$id'), findsNothing);
        await tester.ensureVisible(_key('gp-rateups-$id'));
        await tester.pumpAndSettle();
        await tester.tap(_within('gp-rateups-$id', find.text('1')));
        await tester.pumpAndSettle();
        // The newest collaboration banner gives its operator at 120.
        expect(_within('gp-odds-open-$id', find.text('100%')), findsOneWidget);
        await _tap(tester, 'gp-edit-$id');
        await tester.enterText(_key('gp-custom-name'), '');
        await _tap(tester, 'gp-custom-save');
        expect(_within('gp-row-$id', find.text('내 배너')), findsNothing);
        await _tap(tester, 'gp-remove-$id');
        expect(_key('gp-row-$id'), findsNothing);
        final saved = (await _saved(tester, service))!;
        expect(saved['custom'], isNull);
        expect(saved['rows'], isNull);
        expectNoErrors(tester);
      });

      for (final region in RegionCode.values) {
        testWidgets('reads whole in ${region.value}', (tester) async {
          await _pump(
            tester,
            size,
            region: region,
            pool: _single,
            account: _account(region: region.value, daysAgo: 40),
            stored: _stored(
              {
                'prime': true,
                'income': {
                  'on': {'monthlyCard': true},
                  'other': 3,
                  'events': {'story': 4, 'mini': 1, 'collaboration': 9},
                },
                'rows': {
                  _single: {
                    'pulls': 90,
                    'made': '${_today - 50}:30 $_today:120:0',
                    'came': [''],
                  },
                  'DOUBLE_KR_43_0_4': {'pulls': 5},
                  _limited: {'pulls': 200},
                  'LIMITED_KR_42_0_1': {'pulls': 1},
                  'LIMITED_KR_4_3_1': {
                    'made': '${_today - 20}:40',
                  },
                },
                'pity': {
                  'standard': [0, _today - 50, 1],
                },
              },
              region: region.value,
            ),
          );
          for (final id in [
            'CLASSIC_DOUBLE_KR_42_0_5',
            'DOUBLE_KR_43_0_4',
            'NORM_79_0_3',
            _limited,
          ]) {
            await _tap(tester, 'gp-toggle-$id');
          }
          expect(_key('gp-pity-carried-DOUBLE_KR_43_0_4'), findsOneWidget);
          await _tap(tester, 'gp-gone-LIMITED_KR_4_3_1');
          if (size == _phone) {
            await _tap(tester, 'gp-income-toggle');
          }
          expect(find.textContaining('gacha_planner.'), findsNothing);
          expect(find.textContaining('{'), findsNothing);
          expectNoErrors(tester);
          await _tap(tester, 'gp-record-$_single-0');
          expect(find.textContaining('gacha_planner.'), findsNothing);
          expectNoErrors(tester);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          await _tap(tester, 'gp-help');
          expect(find.textContaining('gacha_planner.'), findsNothing);
          expect(find.textContaining('{'), findsNothing);
          expect(find.textContaining('34.6'), findsOneWidget);
          expect(find.textContaining('150'), findsWidgets);
          expectNoErrors(tester);
        });
      }
    });
  }

  testWidgets('fits a phone 360 wide in every language', (tester) async {
    for (final region in RegionCode.values) {
      await tester.pumpWidget(const SizedBox.shrink());
      await _pump(
        tester,
        const Size(360, 780),
        region: region,
        pool: _limited,
        stored: _stored(
          {
            'holdings': {
              for (final id in ['orundum', 'permits', 'kernel', 'prime'])
                id: {'count': 9999999, 'day': _today},
            },
            'rows': {
              _limited: {'pulls': 3000},
              _single: {
                'pulls': 3000,
                'made': '${_today - 1}:3000:1',
                'came': [''],
              },
              'LIMITED_KR_42_0_1': {
                'made': '${_today - 30}:3000',
              },
            },
            'pity': {
              'standard': [0, _today - 20, 1],
            },
          },
          region: region.value,
        ),
      );
      await _tap(tester, 'gp-income-toggle');
      await _tap(tester, 'gp-toggle-$_single');
      await _tap(tester, 'gp-gone-LIMITED_KR_42_0_1');
      await _tap(tester, 'gp-record-$_single-0');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await _tap(tester, 'gp-custom-add');
      expect(tester.takeException(), isNull, reason: region.value);
    }
  });

  testWidgets('the pulls since the last six-star go on to the next banner',
      (tester) async {
    final service = await _pump(tester, _phone, stored: _stored(_tenPulls()));
    await _tap(tester, 'gp-toggle-$_single');
    await _enter(tester, 'gp-pity-$_single', 98);
    // One pull makes the six-star certain, half of them are the rate-up.
    await _enter(tester, 'gp-spend-$_single', 1);
    expect(
      _within('gp-odds-open-$_single', find.text('50.0%')),
      findsOneWidget,
    );
    await _tap(tester, 'gp-toggle-DOUBLE_KR_43_0_4');
    expect(_key('gp-pity-DOUBLE_KR_43_0_4'), findsNothing);
    // The six-star was certain: the next banner starts from none since.
    expect(
      _within('gp-row-DOUBLE_KR_43_0_4', find.textContaining('평균 0.0회')),
      findsOneWidget,
    );
    expect((await _saved(tester, service))!['pity'], {
      'standard': [98, _today],
    });

    await _enter(tester, 'gp-pity-$_single', 40);
    await _enter(tester, 'gp-spend-$_single', 30);
    expect(
      _within('gp-row-DOUBLE_KR_43_0_4', find.textContaining('평균 12.5회')),
      findsOneWidget,
    );
  });

  testWidgets('a record that cannot be true with the six-star says so',
      (tester) async {
    await _pump(
      tester,
      _phone,
      pool: _single,
      stored: _stored(
        _tenPulls({
          'rows': {
            _single: {
              'made': '${_today - 1}:120',
            },
          },
        }),
      ),
    );
    final check = _within('gp-pity-check-$_single', find.byType(Text));
    expect(tester.widget<Text>(check).data, contains('120회'));
    await _enter(tester, 'gp-pity-$_single', 12);
    expect(check, findsNothing);
    final target = _data.pool(_single)!.featured6.first;
    await _tap(tester, 'gp-came-$_single-$target');
    expect(check, findsNothing);
  });

  testWidgets('a target that came with a banner that is over asks for the day',
      (tester) async {
    const over = 'SINGLE_KR_38_0_7';
    const other = 'DOUBLE_KR_43_0_4';
    final end = gachaDayOfSeconds(_data.pool(over)!.endTime);
    final service = await _pump(
      tester,
      _phone,
      stored: _stored(
        _tenPulls({
          'rows': {
            over: {
              'made': '$end:70',
              'came': ['a'],
            },
            _single: {'pulls': 10},
          },
        }),
      ),
    );
    Finder check(String id) => _key('gp-pity-check-$id');
    expect(check('gone-standard'), findsOneWidget);
    // Closed, the row with odds says it; one without does not.
    expect(check(_single), findsOneWidget);
    expect(check(other), findsNothing);
    await _tap(tester, 'gp-toggle-$_single');
    await _tap(tester, 'gp-toggle-$other');
    expect(check(_single), findsOneWidget);
    expect(check(other), findsOneWidget);
    expect(
      _within('gp-pity-check-$_single', find.textContaining('70회')),
      findsOneWidget,
    );

    // Clearing the banner does not hide it.
    await _tap(tester, 'gp-gone-clear');
    expect(_key('gp-gone'), findsNothing);
    expect(check(_single), findsOneWidget);
    expect(check(other), findsOneWidget);
    expect((await _saved(tester, service))!['pity'], {
      'standard': [70, 0, 0, 70],
    });

    // The day can be entered on a row that only goes on from the others.
    await _tap(tester, 'gp-sixday-$other');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(check(_single), findsNothing);
    expect(check(other), findsNothing);
    expect(_within('gp-pity-$_single', find.text('0')), findsOneWidget);
  });

  testWidgets('the day of the six-star can be entered with the ended banners',
      (tester) async {
    const over = 'SINGLE_KR_38_0_7';
    await _pump(
      tester,
      _phone,
      stored: _stored(
        _tenPulls({
          'rows': {
            over: {
              'made': '${_today - 40}:70',
              'came': ['a'],
            },
          },
        }),
      ),
    );
    await _tap(tester, 'gp-sixday-gone-standard');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(_key('gp-pity-check-gone-standard'), findsNothing);
    expect(_key('gp-gone'), findsOneWidget);
  });

  testWidgets('permits corrected after a record are not charged to orundum',
      (tester) async {
    final service = await _pump(
      tester,
      _phone,
      stored: _stored(
        _tenPulls({
          'holdings': {
            'orundum': {'count': 6000, 'day': _today},
            'permits': {'count': 4, 'day': _today},
          },
          'rows': {
            _single: {
              'made': '$_today:10',
            },
          },
        }),
      ),
    );
    expect(_available(tester, _single), '가능한 횟수 4회');
    expect(
      tester.widget<Text>(_key('gp-charged')).data,
      contains('합성옥 3,600 · 헤드헌팅 허가증 4'),
    );
    await _enter(tester, 'gp-have-permits', 0);
    expect(_available(tester, _single), '가능한 횟수 4회');
    expect(
      tester.widget<Text>(_key('gp-charged')).data,
      contains('합성옥 3,600.'),
    );
    await _tap(tester, 'gp-toggle-$_single');
    expect(find.text('이 가운데 6회분만 보유 자원에서 뺌'), findsOneWidget);
    // More of the same day's pulls keep what is settled.
    await _tap(tester, 'gp-record-$_single-0');
    await _enter(tester, 'gp-record-pulls', 11);
    await _tap(tester, 'gp-record-save');
    expect(_available(tester, _single), '가능한 횟수 3회');
    await _enter(tester, 'gp-have-orundum', 1800);
    expect(_available(tester, _single), '가능한 횟수 3회');
    expect(_key('gp-charged'), findsNothing);
    expect(find.text('보유 자원에 이미 반영됨'), findsOneWidget);
    expect((await _saved(tester, service))!['rows'], {
      _single: {
        'made': '$_today:11:2:1:4:0:7',
      },
    });
  });

  testWidgets('removing an own banner says which pulls still are charged',
      (tester) async {
    const own = 'custom:1';
    await _pump(
      tester,
      _phone,
      stored: _stored(
        _tenPulls({
          'custom': [
            {'id': own, 'day': _today - 1, 'type': 'LIMITED', 'name': 'x'},
          ],
          'rows': {
            own: {
              'made': '$_today:8',
            },
          },
        }),
      ),
    );
    await _tap(tester, 'gp-toggle-$own');
    expect(
      tester.widget<Text>(_key('gp-unpaid-$own')).data,
      contains('8회'),
    );
    await _enter(tester, 'gp-have-orundum', 1200);
    expect(_key('gp-unpaid-$own'), findsNothing);
    await _tap(tester, 'gp-remove-$own');
    expect(_available(tester, _single), '가능한 횟수 2회');
  });

  testWidgets('a target that came keeps its tick when others are chosen',
      (tester) async {
    final target = _data.pool(_single)!.featured6.first;
    await _pump(
      tester,
      _phone,
      pool: _single,
      stored: _stored(
        _tenPulls({
          'rows': {
            _single: {
              'made': '$_today:8',
              'came': ['char_other'],
            },
          },
        }),
      ),
    );
    expect(_key('gp-came-$_single-$target'), findsOneWidget);
    expect(_key('gp-pity-check-$_single'), findsOneWidget);
    await _tap(tester, 'gp-came-$_single-char_other');
    expect(_key('gp-came-$_single-char_other'), findsNothing);
    expect(_key('gp-pity-check-$_single'), findsNothing);
  });

  testWidgets('a change that does not fit the document is refused',
      (tester) async {
    Map<String, Object?> plan(int banners) => {
          'rows': {
            for (var index = 0; index < banners; index++)
              'CLASSIC_DOUBLE_KR_${index}_0_1': {
                'pulls': 100,
                'made': '${_today - 200 + index}:100:1',
                'came': ['char_1035_wisdel', 'char_1012_skadi2'],
              },
          },
        };
    final service = await _pump(
      tester,
      _phone,
      stored: {
        'regions': {
          for (final region in RegionCode.values) region.value: plan(25),
        },
      },
    );
    final controller = ProviderScope.containerOf(
      tester.element(_key('gp-summary')),
    ).read(gachaPlannerProvider.notifier);
    expect(_key('gp-full'), findsNothing);
    var accepted = 0;
    while (accepted < 500) {
      controller.change(
        RegionCode.kr,
        (plan) => plan.withRow(
          'LIMITED_KR_${accepted}_0_1',
          const GachaRowPlan(pulls: 100, targets: ['char_1035_wisdel']),
        ),
      );
      await tester.pump();
      if (_key('gp-full').evaluate().isNotEmpty) {
        break;
      }
      accepted++;
    }
    expect(accepted, inInclusiveRange(1, 499));
    // What was accepted is stored, and less is always taken.
    await tester.pump(const Duration(seconds: 1));
    final rows = (await _saved(tester, service))!['rows']! as Map;
    expect(rows, contains('LIMITED_KR_${accepted - 1}_0_1'));
    expect(rows, isNot(contains('LIMITED_KR_${accepted}_0_1')));
    await tester.pumpAndSettle();
    await _tap(tester, 'gp-gone-clear');
    expect(_key('gp-full'), findsNothing);
    expect((await _saved(tester, service))?['rows'], isNull);
  });

  testWidgets('the pulls of a banner that is over are recorded and kept',
      (tester) async {
    const over = 'SINGLE_KR_38_0_7';
    final service = await _pump(
      tester,
      _phone,
      stored: _stored(
        _tenPulls({
          'rows': {
            over: {'pulls': 8},
          },
        }),
      ),
    );
    expect(_within('gp-gone', find.text('계획 8회')), findsOneWidget);
    await _tap(tester, 'gp-gone-$over');
    await _tap(tester, 'gp-record-add-$over');
    // The banner's last day is the latest there is, long before the day the
    // orundum was entered.
    final end = gachaDayOfSeconds(_data.pool(over)!.endTime);
    expect(find.text(gachaPlannerDate(end)), findsOneWidget);
    await _tap(tester, 'gp-record-save');
    expect(
      _within('gp-gone', find.text('보유 자원에 이미 반영됨')),
      findsOneWidget,
    );
    expect(_available(tester, _single), '가능한 횟수 10회');
    expect((await _saved(tester, service))!['rows'], {
      over: {
        'made': '$end:10',
      },
    });

    await _tap(tester, 'gp-toggle-$_single');
    expect(_within('gp-pity-$_single', find.text('10')), findsOneWidget);
    await _tap(tester, 'gp-gone-clear');
    expect(_key('gp-gone'), findsNothing);
    expect(_within('gp-pity-$_single', find.text('10')), findsOneWidget);
    expect((await _saved(tester, service))!['rows'], isNull);
  });

  testWidgets('the 150-pull rule is named as ours and can be turned off',
      (tester) async {
    await _pump(
      tester,
      _pc,
      pool: _single,
      stored: _stored(
        _tenPulls({
          'rows': {
            _single: {'pulls': 300},
          },
        }),
      ),
    );
    expect(find.textContaining('이 앱이 정한 횟수'), findsOneWidget);
    expect(_within('gp-odds-open-$_single', find.text('100%')), findsOneWidget);
    await _tap(tester, 'gp-selection-$_single');
    expect(
      _within('gp-odds-open-$_single', find.text('99.4%')),
      findsOneWidget,
    );
  });

  testWidgets('a type the app does not know has no odds and says why',
      (tester) async {
    await _pump(tester, _pc, pool: 'NORM_79_0_3');
    expect(find.textContaining('모르는 유형의 배너라'), findsOneWidget);
    expect(_key('gp-target-NORM_79_0_3'), findsNothing);
  });

  testWidgets('targets are chosen among the rate-ups', (tester) async {
    const id = 'DOUBLE_KR_43_0_4';
    final service = await _pump(
      tester,
      _pc,
      pool: id,
      stored: _stored(_tenPulls()),
    );
    await _tap(tester, 'gp-target-$id');
    final rateUps = _data.pool(id)!.featured6;
    final candidates = rateUps.length == 2
        ? rateUps
        : [
            for (final operator in _operators)
              if (operator.rarity == 6 &&
                  _data.headhunting[6]!.contains(operator.id) &&
                  !_data.kernelIds.contains(operator.id))
                operator.id,
          ];
    for (final target in candidates.take(2)) {
      final name = _operators.firstWhere((entry) => entry.id == target).name;
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('완료'));
    await tester.pumpAndSettle();
    final rows = (await _saved(tester, service))!['rows']! as Map;
    expect((rows[id] as Map)['targets'], candidates.take(2).toList());
    await _tap(tester, 'gp-target-remove-${candidates.first}');
    expect(_key('gp-target-remove-${candidates.first}'), findsNothing);
    expect(_key('gp-target-remove-${candidates[1]}'), findsOneWidget);
  });

  testWidgets('sign-in events before a banner are listed and can be left out',
      (tester) async {
    const id = 'CLASSIC_DOUBLE_KR_42_0_5';
    await _pump(
      tester,
      _phone,
      stored: _stored(
        _tenPulls({
          'holdings': {
            'orundum': {'count': 0, 'day': _today - 45},
          },
        }),
      ),
    );
    await _tap(tester, 'gp-toggle-$id');
    expect(find.text('사냥의 나날 (출석 보상)'), findsOneWidget);
    expect(find.text('기준일 이후의 수입'), findsOneWidget);
    // 600 of one event and 200 of the other.
    expect(_available(tester, id), '가능한 횟수 1회');
    await _tap(tester, 'gp-signin-$id');
    expect(_available(tester, id), '가능한 횟수 0회');
    expect(find.text('사냥의 나날 (출석 보상)'), findsOneWidget);
  });

  testWidgets('an estimate for an unreleased event says that it is one',
      (tester) async {
    // Estimated for the middle of a month, so the same month in every time
    // zone: a banner that opens at the turn of the year is not.
    const id = 'LINKAGE_77_0_1';
    await _pump(
      tester,
      _phone,
      pool: id,
      stored: _stored(
        _tenPulls({
          'income': {
            'events': {'story': 4, 'mini': 4, 'collaboration': 4},
          },
        }),
      ),
    );
    final income = 'gp-income-$id';
    final ahead = _within(income, find.byType(UnreleasedBadge));
    expect(ahead, findsWidgets);
    expect(
      _within(income, find.textContaining('예상 (추정)')),
      findsNWidgets(ahead.evaluate().length),
    );
  });

  testWidgets('without a name the odds are those of one rate-up',
      (tester) async {
    await _pump(
      tester,
      _pc,
      pool: 'DOUBLE_KR_43_0_4',
      stored: _stored(_tenPulls()),
    );
    expect(_data.pool('DOUBLE_KR_43_0_4')!.featured6, isEmpty);
    expect(find.textContaining('특정 픽업 6★ 1명 · 10회'), findsOneWidget);
    // A quarter of the six-stars in ten pulls.
    expect(
      _within('gp-odds-open-DOUBLE_KR_43_0_4', find.text('4.9%')),
      findsOneWidget,
    );
  });

  testWidgets('filters by plan and by kind', (tester) async {
    await _pump(
      tester,
      _pc,
      stored: _stored(
        _tenPulls({
          'rows': {
            _single: {'pulls': 5},
          },
        }),
      ),
    );
    await _tap(tester, 'gp-filter-planned');
    expect(_key('gp-row-$_single'), findsOneWidget);
    expect(_key('gp-row-$_limited'), findsNothing);
    await _tap(tester, 'gp-filter-limited');
    expect(_key('gp-row-$_single'), findsNothing);
    expect(_key('gp-row-$_limited'), findsOneWidget);
  });

  testWidgets('a banner that ended with a plan can be cleared', (tester) async {
    final service = await _pump(
      tester,
      _phone,
      stored: _stored({
        'rows': {
          'LIMITED_KR_42_0_1': {'pulls': 100},
        },
      }),
    );
    final name = _data.pool('LIMITED_KR_42_0_1')!.name;
    expect(_within('gp-gone', find.textContaining(name)), findsOneWidget);
    await _tap(tester, 'gp-gone-clear');
    expect(_key('gp-gone'), findsNothing);
    expect(await _saved(tester, service), isNull);
  });

  testWidgets('hides unreleased banners and says so to a link', (tester) async {
    await _pump(
      tester,
      _phone,
      pool: _limited,
      overrides: [includeUnreleasedProvider.overrideWithValue(false)],
    );
    expect(_key('gp-row-$_limited'), findsNothing);
    expect(_key('gp-row-$_single'), findsOneWidget);
    expect(find.textContaining('링크의 배너가'), findsOneWidget);
  });

  testWidgets('has no way to a simulator the app does not have',
      (tester) async {
    await _pump(tester, _phone, pool: _single, otherTools: []);
    expect(_key('gp-row-$_single'), findsOneWidget);
    expect(_key('gp-simulate-$_single'), findsNothing);
  });

  testWidgets('works without the events and says what is missing',
      (tester) async {
    await _pump(
      tester,
      _phone,
      packs: FakePackService()
        ..put(RegionCode.kr, gachaPack, _data)
        ..fail(RegionCode.kr, 'events', PackUnavailableReason.network),
    );
    expect(find.textContaining('이벤트 데이터를 불러오지 못해'), findsOneWidget);
    expect(_key('gp-row-$_single'), findsOneWidget);
  });

  testWidgets('shows a failed pack inside the tool and reads it again',
      (tester) async {
    final packs = FakePackService()..put(RegionCode.kr, eventsPack, _events);
    await _pump(tester, _phone, packs: packs);
    expect(find.byType(ToolFailureView), findsOneWidget);
    expect(find.text('헤드헌팅 플래너'), findsOneWidget);
    packs.put(RegionCode.kr, gachaPack, _data);
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(_key('gp-row-$_single'), findsOneWidget);
  });

  test('a chance never reads certain or impossible when it is not', () {
    expect(gachaPlannerPercent(1), '100%');
    expect(gachaPlannerPercent(0.9999), '>99.9%');
    expect(gachaPlannerPercent(0.795), '79.5%');
    expect(gachaPlannerPercent(0.0001), '<0.1%');
    expect(gachaPlannerPercent(0), '0.0%');
  });
}
