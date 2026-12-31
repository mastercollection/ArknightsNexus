import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/account_profile.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/packs/preview.dart';
import 'package:arknight_nexus/domain/recruit_data.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/operators/operators_common.dart';
import 'package:arknight_nexus/features/recruit/recruit_providers.dart';
import 'package:arknight_nexus/features/recruit/recruit_screen.dart';
import 'package:arknight_nexus/features/recruit/recruit_tool.dart';
import 'package:arknight_nexus/features/recruit/recruit_widgets.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/normalizers/packs/preview_pack.dart';
import 'package:arknight_nexus/services/recruit_engine.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/tool_test_support.dart';
import '../home/home_test_support.dart';
import 'recruit_fixture.dart';

const _phone = Size(390, 844);
const _pc = Size(1440, 900);
const _sizes = {'phone': _phone, 'PC': _pc};

const _medic = 4;
const _supporter = 5;
const _specialist = 7;
const _vanguard = 8;
const _melee = 9;
const _ranged = 10;
const _topOperator = 11;
const _crowdControl = 12;
const _seniorOperator = 14;
const _healing = 15;
const _support = 16;
const _starter = 17;
const _robot = 28;

Future<void> _pump(
  WidgetTester tester,
  Size size, {
  String? location,
  RecruitData data = recruitFixture,
  UserData userData = const UserData(),
  FakePackService? packs,
  List<Override> overrides = const [],
}) {
  final repository = HomeMemoryUserDataRepository(userData);
  return pumpTool(
    tester,
    tool: recruitTool,
    size: size,
    location: location,
    overrides: [
      recruitDataOfProvider.overrideWith((ref, _) async => data),
      packServiceProvider.overrideWithValue(packs ?? FakePackService()),
      operatorServiceProvider.overrideWithValue(
        HomeFakeOperatorService(summaries: recruitFixtureOperators),
      ),
      userDataRepositoryProvider.overrideWithValue(repository),
      userDataServiceProvider.overrideWithValue(UserDataService(repository)),
      ...overrides,
    ],
  );
}

/// The operators the CN server is ahead with, for every region.
FakePackService _ahead() {
  final packs = FakePackService();
  for (final region in RegionCode.values) {
    packs.put(
      region,
      previewPack,
      const PreviewData(
        bySource: {'cn': PreviewContent(recruitAdded: recruitComingFixture)},
      ),
      shard: PreviewShard.recruit,
    );
  }
  return packs;
}

final _coming = find.byKey(const Key('recruit-coming'));

Finder _within(Finder of, Finder matching) =>
    find.descendant(of: of, matching: matching);

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(RecruitScreen)));

List<int> _selected(WidgetTester tester) =>
    _container(tester).read(recruitSelectionProvider).tagIds;

Finder _tag(int id) => find.byKey(Key('recruit-tag-$id'));

/// The guarantee label of a result card.
Finder _badge(Finder card) => find.descendant(
      of: card,
      matching: find.byType(RecruitGuaranteeBadge),
    );

Finder _card(List<int> tagIds) =>
    find.byKey(ValueKey('recruit-result-${tagIds.join('-')}'));

/// Taps a widget of the page's list after bringing it into view.
Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Scrolls the results until [finder] is built and in view.
Future<void> _reveal(WidgetTester tester, Finder finder) async {
  final list = find.byType(ListView).last;
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable:
        find.descendant(of: list, matching: find.byType(Scrollable)).first,
  );
  await tester.pumpAndSettle();
}

/// The calculator's quick input.
Finder _field() => find.descendant(
      of: find.byKey(const Key('recruit-input')),
      matching: find.byType(EditableText),
    );

String _typed(WidgetTester tester) =>
    tester.widget<EditableText>(_field()).controller.text;

String _counter(WidgetTester tester) => tester
    .widget<Text>(
      find.descendant(
        of: find.byKey(const Key('recruit-count')),
        matching: find.byType(Text),
      ),
    )
    .data!;

void main() {
  test('the tool is on and keeps its lookup link', () {
    expect(recruitTool.available, isTrue);
    expect(recruitTool.path, '/tools/recruit');
    expect(
      recruitLookupPath('char_144_red'),
      '/tools/recruit?operator=char_144_red',
    );
  });

  test('only a region that is behind has coming operators', () async {
    for (final region in RegionCode.values) {
      final container = ProviderContainer(
        overrides: [
          recruitDataOfProvider.overrideWith((ref, _) async => recruitFixture),
          packServiceProvider.overrideWithValue(_ahead()),
          includeUnreleasedProvider.overrideWithValue(true),
          operatorServiceProvider.overrideWithValue(
            HomeFakeOperatorService(summaries: recruitFixtureOperators),
          ),
          regionProvider.overrideWith((ref) => region),
        ],
      );
      addTearDown(container.dispose);
      container.listen(recruitViewProvider, (_, __) {});
      await pumpEventQueue();
      final view = container.read(recruitViewProvider).requireValue;
      expect(
        view.coming.keys,
        region == RegionCode.cn
            ? isEmpty
            : [for (final entry in recruitComingFixture) entry.operatorId],
        reason: region.value,
      );
      expect(view.before, isNull);
      expect(view.engine.data.pool, hasLength(recruitFixture.pool.length));
    }
  });

  group('selection', () {
    ProviderContainer container() {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      return container;
    }

    test('takes at most five tags, each once', () {
      final box = container();
      final notifier = box.read(recruitSelectionProvider.notifier);
      for (final tagId in [1, 2, 2, 3, 4, 5]) {
        notifier.select(tagId);
      }
      expect(box.read(recruitSelectionProvider).tagIds, [1, 2, 3, 4, 5]);
      expect(box.read(recruitSelectionProvider).isFull, isTrue);
      expect(notifier.select(6), isFalse);
      expect(notifier.toggle(6), isFalse);
      expect(box.read(recruitSelectionProvider).tagIds, [1, 2, 3, 4, 5]);

      expect(notifier.toggle(3), isTrue);
      expect(box.read(recruitSelectionProvider).tagIds, [1, 2, 4, 5]);
      expect(notifier.toggle(6), isTrue);
      expect(box.read(recruitSelectionProvider).tagIds, [1, 2, 4, 5, 6]);
    });

    test('replace and clear keep the switches', () {
      final box = container();
      final notifier = box.read(recruitSelectionProvider.notifier)
        ..setHideLow(true)
        ..setWithComing(true)
        ..replace([9, 9, 12, 1, 2, 3, 4]);
      expect(box.read(recruitSelectionProvider).tagIds, [9, 12, 1, 2, 3]);
      notifier.clear();
      expect(box.read(recruitSelectionProvider).tagIds, isEmpty);
      expect(box.read(recruitSelectionProvider).hideLow, isTrue);
      expect(box.read(recruitSelectionProvider).withComing, isTrue);
      notifier.setWithComing(false);
      expect(box.read(recruitSelectionProvider).hideLow, isTrue);
    });
  });

  test('times read as hours and minutes', () {
    expect(recruitTime(540), '9:00');
    expect(recruitTime(230), '3:50');
    expect(recruitTime(10), '0:10');
  });

  for (final MapEntry(key: label, value: size) in _sizes.entries) {
    group('on a $label', () {
      testWidgets('shows every tag in four groups and no result yet',
          (tester) async {
        await _pump(tester, size);

        for (final tag in recruitFixture.tags) {
          expect(_tag(tag.id), findsOneWidget, reason: tag.name);
        }
        for (final group in ['등급', '위치', '직군', '특성']) {
          expect(find.text(group), findsOneWidget);
        }
        expect(_counter(tester), '0/5');
        await _reveal(tester, find.text('태그를 선택하세요'));
        expect(find.text('태그를 선택하세요'), findsOneWidget);
        expect(find.byKey(const Key('recruit-summary')), findsNothing);
        expectNoErrors(tester);
      });

      testWidgets('lists the combinations of the marked tags, best first',
          (tester) async {
        await _pump(tester, size);
        await _tap(tester, _tag(_specialist));
        await _tap(tester, _tag(_robot));

        expect(_selected(tester), [_specialist, _robot]);
        expect(_counter(tester), '2/5');
        expect(find.text('조합 3개'), findsOneWidget);

        // Specialists at the longest time: 그라벨, 로프 (4★), 레드 (5★).
        await _reveal(tester, _card([_specialist]));
        final specialists = _card([_specialist]);
        expect(
          find.descendant(of: _badge(specialists), matching: find.text('4★+')),
          findsOneWidget,
        );
        for (final name in ['레드', '그라벨', '로프']) {
          expect(
            find.descendant(of: specialists, matching: find.text(name)),
            findsOneWidget,
          );
        }
        expect(
          find.descendant(of: specialists, matching: find.text('THRM-EX')),
          findsNothing,
        );
        expect(
          find.descendant(
            of: specialists,
            matching: find.textContaining('모집 시간'),
          ),
          findsNothing,
        );

        // The robots come only at the short time, which the card says.
        await _reveal(tester, _card([_specialist, _robot]));
        final robotSpecialist = _card([_specialist, _robot]);
        expect(
          find.descendant(
            of: _badge(robotSpecialist),
            matching: find.text('1★'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: robotSpecialist,
            matching: find.text('모집 시간 3:50 이하'),
          ),
          findsOneWidget,
        );
        expect(
          tester.getTopLeft(_card([_specialist])).dy,
          lessThan(tester.getTopLeft(robotSpecialist).dy),
        );

        await _reveal(tester, _card([_robot]));
        expect(
          find.descendant(of: _card([_robot]), matching: find.text('후보 4명')),
          findsOneWidget,
        );
        expectNoErrors(tester);
      });

      testWidgets('refuses a sixth tag and clears', (tester) async {
        await _pump(tester, size);
        for (final tagId in [1, 2, 3, 4, 5]) {
          await _tap(tester, _tag(tagId));
        }
        expect(_counter(tester), '5/5');
        expect(find.text('태그는 5개까지 선택할 수 있습니다.'), findsOneWidget);

        await _tap(tester, _tag(6));
        expect(_selected(tester), [1, 2, 3, 4, 5]);

        await _tap(tester, _tag(5));
        await _tap(tester, _tag(6));
        expect(_selected(tester), [1, 2, 3, 4, 6]);

        await _tap(tester, find.byKey(const Key('recruit-clear')));
        expect(_selected(tester), isEmpty);
        expect(_counter(tester), '0/5');
        expectNoErrors(tester);
      });

      testWidgets('hides the results below four stars on request',
          (tester) async {
        await _pump(tester, size);
        await _tap(tester, _tag(_specialist));
        await _tap(tester, _tag(_robot));
        await _tap(tester, find.byKey(const Key('recruit-hide-low')));

        expect(_container(tester).read(recruitSelectionProvider).hideLow, true);
        expect(find.text('조합 1개'), findsOneWidget);
        await _reveal(tester, find.byKey(const Key('recruit-hidden')));
        expect(find.text('4★ 미만 조합 2개를 숨겼습니다.'), findsOneWidget);
        expect(_card([_specialist]), findsOneWidget);
        expect(_card([_robot]), findsNothing);
        expect(_card([_specialist, _robot]), findsNothing);

        // Only low results: the list says why it is empty.
        await _tap(tester, _tag(_specialist));
        expect(find.text('4★ 이상이 확정되는 조합이 없습니다'), findsOneWidget);

        await _tap(tester, find.byKey(const Key('recruit-hide-low')));
        await _reveal(tester, _card([_robot]));
        expect(_card([_robot]), findsOneWidget);
        expectNoErrors(tester);
      });

      testWidgets('typing the start of tag names marks them', (tester) async {
        await _pump(tester, size);
        final field = find.descendant(
          of: find.byKey(const Key('recruit-input')),
          matching: find.byType(EditableText),
        );

        await tester.enterText(field, '로 신');
        await tester.pumpAndSettle();
        expect(_selected(tester), [_robot, _starter]);

        // Taking a word away clears its tag; a tapped tag stays.
        await _tap(tester, _tag(_melee));
        await tester.enterText(field, '로');
        await tester.pumpAndSettle();
        expect(_selected(tester), [_robot, _melee]);

        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(tester.widget<EditableText>(field).controller.text, isEmpty);
        expect(_selected(tester), [_robot, _melee]);
        expectNoErrors(tester);
      });

      testWidgets('the typed text goes when its tag is taken away elsewhere',
          (tester) async {
        await _pump(tester, size);
        await tester.enterText(_field(), '로');
        await tester.pumpAndSettle();
        expect(_selected(tester), [_robot]);

        // Another tag by a tap leaves the text alone.
        await _tap(tester, _tag(_melee));
        expect(_typed(tester), '로');

        // The chip of the typed tag: the text would name a tag that is not
        // marked.
        await _tap(tester, _tag(_robot));
        expect(_selected(tester), [_melee]);
        expect(_typed(tester), isEmpty);

        // A list's row replaces the selection.
        await tester.enterText(_field(), '로');
        await tester.pumpAndSettle();
        expect(_selected(tester), [_melee, _robot]);
        final row = RecruitEngine(recruitFixture).guaranteed(4).first;
        await _tap(tester, find.byKey(const Key('recruit-open-guaranteed')));
        await tester.tap(
          find.byKey(Key('recruit-guaranteed-row-${row.tagIds.join('-')}')),
        );
        await tester.pumpAndSettle();
        expect(_selected(tester), row.tagIds);
        expect(_typed(tester), isEmpty);

        // What is typed next is read afresh: Robot is marked again.
        await tester.enterText(_field(), '로 신');
        await tester.pumpAndSettle();
        expect(_selected(tester), [...row.tagIds, _robot, _starter]);
        expectNoErrors(tester);
      });

      testWidgets('a candidate opens the operator and the tags are kept',
          (tester) async {
        await _pump(tester, size);
        await _tap(tester, _tag(_specialist));
        await _reveal(tester, _card([_specialist]));
        await _tap(
          tester,
          find.descendant(
            of: _card([_specialist]),
            matching: find.text('레드'),
          ),
        );
        expect(
          toolRouter(tester)
              .routerDelegate
              .currentConfiguration
              .last
              .matchedLocation,
          '/operators/char_144_red',
        );

        toolRouter(tester).go('/');
        await tester.pumpAndSettle();
        toolRouter(tester).go(recruitTool.path);
        await tester.pumpAndSettle();
        expect(_selected(tester), [_specialist]);
        expect(_counter(tester), '1/5');
        expectNoErrors(tester);
      });

      testWidgets('marks what the imported account owns and the favourites',
          (tester) async {
        await _pump(
          tester,
          size,
          userData: UserData(
            favorites: const ['char_144_red'],
            account: AccountProfile(
              region: 'kr',
              uid: '1',
              nickName: 'Doctor',
              nickNumber: '0001',
              level: 120,
              syncedAt: DateTime(2026),
              operators: const [
                AccountOperator(
                  operatorId: 'char_144_red',
                  elite: 2,
                  level: 60,
                  potential: 2,
                ),
              ],
            ),
          ),
        );
        await _tap(tester, _tag(_specialist));
        await _reveal(tester, _card([_specialist]));

        final card = _card([_specialist]);
        expect(
          find.descendant(of: card, matching: find.textContaining('잠재 3')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: card, matching: find.textContaining('미보유')),
          findsNWidgets(2),
        );
        expect(
          find.descendant(of: card, matching: find.byIcon(Icons.star)),
          findsOneWidget,
        );
        expectNoErrors(tester);
      });

      testWidgets('without an account says nothing about ownership',
          (tester) async {
        await _pump(tester, size);
        await _tap(tester, _tag(_specialist));
        await _reveal(tester, _card([_specialist]));

        expect(find.textContaining('미보유'), findsNothing);
        expect(find.textContaining('잠재'), findsNothing);
        expectNoErrors(tester);
      });

      testWidgets('the rules sheet reads the time bands from the data',
          (tester) async {
        await _pump(tester, size);
        await tester.tap(find.byKey(const Key('recruit-rules')));
        await tester.pumpAndSettle();

        expect(find.text('공개모집 규칙'), findsOneWidget);
        for (final time in ['0:10 ~ 3:50', '4:00 ~ 7:30', '7:40 ~ 9:00']) {
          expect(find.text(time), findsOneWidget);
        }
        expect(
          find.text('고급 특별 채용: 모집 시간 9:00에서 6★ 확정'),
          findsOneWidget,
        );
        expect(find.text('특별 채용: 모집 시간 9:00에서 5★ 확정'), findsOneWidget);
        expect(find.text('모집 시간 7:30 이하'), findsOneWidget);
        expect(find.text('모집 시간 3:50 이하'), findsWidgets);
        expectNoErrors(tester);
      });

      testWidgets('the guaranteed list marks a combination in the calculator',
          (tester) async {
        final engine = RecruitEngine(recruitFixture);
        final fourStar = engine.guaranteed(4);
        final fiveStar = engine.guaranteed(5);
        expect(fourStar, isNotEmpty);
        expect(fiveStar, isNotEmpty);

        await _pump(tester, size);
        await _tap(tester, find.byKey(const Key('recruit-open-guaranteed')));
        expect(find.text('확정 조합 목록'), findsOneWidget);
        expect(find.text('4★ 이상 · ${fourStar.length}'), findsOneWidget);
        expect(find.text('5★ 이상 · ${fiveStar.length}'), findsOneWidget);
        expect(
          find.byKey(
            Key('recruit-guaranteed-row-${fourStar.first.tagIds.join('-')}'),
          ),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('recruit-guaranteed-5')));
        await tester.pumpAndSettle();
        final row = find.byKey(
          Key('recruit-guaranteed-row-${fiveStar.first.tagIds.join('-')}'),
        );
        expect(row, findsOneWidget);
        await tester.tap(row);
        await tester.pumpAndSettle();

        expect(find.text('확정 조합 목록'), findsNothing);
        expect(_selected(tester), fiveStar.first.tagIds);
        expectNoErrors(tester);
      });

      testWidgets('the lookup finds an operator and its combinations',
          (tester) async {
        await _pump(tester, size);
        await _tap(tester, find.byKey(const Key('recruit-open-lookup')));
        expect(
          find.text('공개모집에 나오는 오퍼레이터 ${recruitFixture.pool.length}명'),
          findsOneWidget,
        );

        // The sheet's field is above the calculator's.
        await tester.enterText(find.byType(EditableText).last, '엑시');
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('recruit-lookup-char_144_red')),
          findsNothing,
        );
        await tester
            .tap(find.byKey(const Key('recruit-lookup-char_103_angel')));
        await tester.pumpAndSettle();

        expect(find.text('고급 특별 채용 태그가 있어야만 나옵니다.'), findsOneWidget);
        final results =
            RecruitEngine(recruitFixture).combinationsFor('char_103_angel');
        expect(
          results.every((result) => result.tagIds.contains(_topOperator)),
          isTrue,
        );
        final row = find.byKey(
          Key('recruit-lookup-row-${results.first.tagIds.join('-')}'),
        );
        await tester.ensureVisible(row);
        await tester.tap(row);
        await tester.pumpAndSettle();

        expect(find.text('다른 오퍼레이터'), findsNothing); // the sheet closed
        expect(_selected(tester), results.first.tagIds);
        expectNoErrors(tester);
      });

      testWidgets('an operator link opens the lookup for that operator',
          (tester) async {
        await _pump(
          tester,
          size,
          location: recruitLookupPath('char_285_medic2'),
        );

        expect(find.text('Lancet-2'), findsOneWidget);
        expect(
          find.text('모집 시간을 3:50 이하로 맞춰야 나옵니다.'),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('recruit-lookup-row-4-28')),
          findsOneWidget,
        );
        expectNoErrors(tester);
      });

      testWidgets('a second operator link opens that operator', (tester) async {
        await _pump(
          tester,
          size,
          location: recruitLookupPath('char_285_medic2'),
        );
        expect(find.text('Lancet-2'), findsOneWidget);

        // System back closes the sheet and stays on the calculator.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Lancet-2'), findsNothing);
        expect(find.byType(RecruitScreen), findsOneWidget);

        toolRouter(tester).go(recruitLookupPath('char_144_red'));
        await tester.pumpAndSettle();
        expect(find.text('레드'), findsOneWidget);
        expect(
          find.byKey(const Key('recruit-lookup-row-7-12')),
          findsOneWidget,
        );
        expectNoErrors(tester);
      });

      testWidgets('a lookup row of a robot takes its time to the calculator',
          (tester) async {
        await _pump(
          tester,
          size,
          location: recruitLookupPath('char_285_medic2'),
        );
        expect(
          find.text(
            '이 오퍼레이터가 나올 수 있는 조합입니다. 후보가 적은 순서입니다. '
            '조합을 누르면 계산기에서 그 태그와 모집 시간이 선택됩니다.',
          ),
          findsOneWidget,
        );

        // Medic at nine hours is Ansel, Perfumer and Ptilopsis; the row is
        // about 3:50 or less, where Lancet-2 is one of three.
        final row = find.byKey(const Key('recruit-lookup-row-$_medic'));
        await tester.ensureVisible(row);
        expect(
          find.descendant(of: row, matching: find.text('후보 3명 중 1명')),
          findsOneWidget,
        );
        await tester.tap(row);
        await tester.pumpAndSettle();

        final selection = _container(tester).read(recruitSelectionProvider);
        expect(selection.tagIds, [_medic]);
        expect(selection.maxMinutes, 230);
        final time = find.byKey(const Key('recruit-time'));
        expect(
          find.descendant(of: time, matching: find.text('모집 시간 3:50 이하')),
          findsOneWidget,
        );
        expect(
          find.text(
            '모집 시간 3:50 이하 기준입니다. '
            '시간 표시가 없는 조합은 9:00에서도 같습니다.',
          ),
          findsOneWidget,
        );
        await _reveal(tester, _card([_medic]));
        var card = _card([_medic]);
        expect(
          find.descendant(of: _badge(card), matching: find.text('1★+')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: card, matching: find.text('후보 3명')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: card, matching: find.text('Lancet-2')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: card, matching: find.text('프틸롭시스')),
          findsNothing,
        );
        expect(
          find.descendant(of: card, matching: find.text('모집 시간 3:50 이하')),
          findsOneWidget,
        );

        // The pill goes back to the longest recruitment.
        await _tap(tester, time);
        expect(
          _container(tester).read(recruitSelectionProvider).maxMinutes,
          isNull,
        );
        expect(time, findsNothing);
        await _reveal(tester, _card([_medic]));
        card = _card([_medic]);
        expect(
          find.descendant(of: _badge(card), matching: find.text('3★+')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: card, matching: find.text('Lancet-2')),
          findsNothing,
        );
        expect(
          find.descendant(of: card, matching: find.textContaining('모집 시간')),
          findsNothing,
        );
        expectNoErrors(tester);
      });

      testWidgets('the calculator shows every lookup row as the row said',
          (tester) async {
        final engine = RecruitEngine(recruitFixture);
        for (final operatorId in ['char_285_medic2', 'char_502_nblade']) {
          for (final row in engine.combinationsFor(operatorId)) {
            await _pump(
              tester,
              size,
              location: recruitLookupPath(operatorId),
            );
            final finder = find.byKey(
              Key('recruit-lookup-row-${row.tagIds.join('-')}'),
            );
            await tester.ensureVisible(finder);
            await tester.tap(finder);
            await tester.pumpAndSettle();

            final reason = '$operatorId ${row.tagIds}';
            expect(_selected(tester), row.tagIds, reason: reason);
            await _reveal(tester, _card(row.tagIds));
            // Low rarities come last and may wait behind "show more": the
            // count and the guarantee say whether it is the row's result.
            expect(
              find.descendant(
                of: _card(row.tagIds),
                matching: find.text('후보 ${row.candidates.length}명'),
              ),
              findsOneWidget,
              reason: reason,
            );
            expect(
              find.descendant(
                of: _badge(_card(row.tagIds)),
                matching: find.text(
                  '${row.guaranteedRarity}★${row.singleRarity ? '' : '+'}',
                ),
              ),
              findsOneWidget,
              reason: reason,
            );
            // Leave the page and its session state for the next row.
            await tester.pumpWidget(const SizedBox());
          }
        }
      });

      testWidgets('a row that a shorter time changes says its times',
          (tester) async {
        await _pump(
          tester,
          size,
          location: recruitLookupPath('char_502_nblade'),
        );
        expect(
          find.text('모집 시간을 7:30 이하로 맞춰야 나옵니다.'),
          findsOneWidget,
        );

        // Vanguard: four candidates between 4:00 and 7:30, three below.
        final vanguard = find.byKey(const Key('recruit-lookup-row-$_vanguard'));
        expect(
          find.descendant(
            of: vanguard,
            matching: find.text('모집 시간 4:00 ~ 7:30'),
          ),
          findsOneWidget,
        );
        // With Starter it is Yato at any time the note allows.
        final starter = find.byKey(
          const Key('recruit-lookup-row-$_vanguard-$_starter'),
        );
        expect(
          find.descendant(of: starter, matching: find.textContaining('모집 시간')),
          findsNothing,
        );

        await tester.ensureVisible(vanguard);
        await tester.tap(vanguard);
        await tester.pumpAndSettle();
        expect(
          _container(tester).read(recruitSelectionProvider).maxMinutes,
          450,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('recruit-time')),
            matching: find.text('모집 시간 4:00 ~ 7:30'),
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            '모집 시간 4:00 ~ 7:30 기준입니다. '
            '시간 표시가 없는 조합은 9:00에서도 같습니다.',
          ),
          findsOneWidget,
        );
        await _reveal(tester, _card([_vanguard]));
        expect(
          find.descendant(
            of: _card([_vanguard]),
            matching: find.text('모집 시간 4:00 ~ 7:30'),
          ),
          findsOneWidget,
        );

        // Clearing the tags also goes back to the longest recruitment.
        await _tap(tester, find.byKey(const Key('recruit-clear')));
        expect(_selected(tester), isEmpty);
        expect(find.byKey(const Key('recruit-time')), findsNothing);
        expectNoErrors(tester);
      });

      testWidgets('a link to an operator recruitment does not return says so',
          (tester) async {
        await _pump(
          tester,
          size,
          location: recruitLookupPath('char_002_amiya'),
        );

        expect(find.text('공개모집에 나오지 않는 오퍼레이터입니다'), findsOneWidget);
        expectNoErrors(tester);
      });

      testWidgets('the watch list covers the favourites recruitment returns',
          (tester) async {
        await _pump(
          tester,
          size,
          userData: const UserData(
            favorites: ['char_144_red', 'char_002_amiya'],
          ),
        );
        await _tap(tester, find.byKey(const Key('recruit-open-watch')));

        expect(find.text('즐겨찾기 오퍼레이터의 태그'), findsOneWidget);
        expect(
          find.byKey(const Key('recruit-watch-char_144_red')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('recruit-watch-char_002_amiya')),
          findsNothing,
        );

        final all = find.descendant(
          of: find.byKey(const Key('recruit-watch-char_144_red')),
          matching: find.textContaining('모두 보기'),
        );
        expect(all, findsOneWidget);
        await tester.tap(all);
        await tester.pumpAndSettle();
        expect(find.text('즐겨찾기 오퍼레이터의 태그'), findsNothing);
        expect(find.text('다른 오퍼레이터'), findsOneWidget);
        expectNoErrors(tester);
      });

      testWidgets('the watch list asks for favourites when there are none',
          (tester) async {
        await _pump(tester, size);
        await _tap(tester, find.byKey(const Key('recruit-open-watch')));

        expect(find.text('즐겨찾기한 오퍼레이터가 없습니다'), findsOneWidget);
        expectNoErrors(tester);
      });

      testWidgets('says what is wrong when the region has no recruitment data',
          (tester) async {
        await _pump(
          tester,
          size,
          data: const RecruitData(problem: 'gacha_table: no recruitment pool'),
        );

        expect(find.text('이 서버의 공개모집 데이터가 없습니다'), findsOneWidget);
        expect(find.text('gacha_table: no recruitment pool'), findsOneWidget);
        expect(find.byKey(const Key('recruit-rules')), findsNothing);
        expect(_tag(_robot), findsNothing);
        expectNoErrors(tester);
      });

      testWidgets('warns and names no time when the time table is missing',
          (tester) async {
        const warning = '공개모집 데이터 일부를 읽지 못했습니다. 결과가 실제와 다를 수 있습니다.';
        await _pump(
          tester,
          size,
          data: RecruitData(
            tags: recruitFixture.tags,
            pool: recruitFixture.pool,
            specialTagRarities: recruitFixture.specialTagRarities,
            problem: 'no recruitRarityTable',
          ),
        );
        await _tap(tester, _tag(_specialist));
        await _tap(tester, _tag(_robot));

        expect(find.text(warning), findsOneWidget);
        // Every rarity is in the one band left: the robot counts as a
        // specialist, and nothing says which timer to set.
        expect(find.text('조합 3개'), findsOneWidget);
        await _reveal(tester, _card([_specialist]));
        expect(
          find.descendant(
            of: _card([_specialist]),
            matching: find.text('THRM-EX'),
          ),
          findsOneWidget,
        );
        expect(find.textContaining('모집 시간'), findsNothing);

        await tester.tap(find.byKey(const Key('recruit-rules')));
        await tester.pumpAndSettle();
        expect(find.text(warning), findsNWidgets(2));
        expect(find.text('고급 특별 채용: 6★ 확정'), findsOneWidget);
        expect(find.text('모집 시간별 등급'), findsNothing);
        expect(find.textContaining('모집 시간'), findsNothing);
        expectNoErrors(tester);
      });

      testWidgets('counts the coming operators on request and marks changes',
          (tester) async {
        await _pump(tester, size, packs: _ahead());
        await _tap(tester, _tag(_medic));
        await _tap(tester, _tag(_seniorOperator));
        await _tap(tester, _tag(_healing));
        await _tap(tester, _tag(_ranged));
        await _reveal(tester, _coming);
        expect(_within(_coming, find.text('추가 예정 오퍼레이터 5명 포함')), findsOne);
        // Off by default: the region's own results, unmarked.
        final senior = _card([_medic, _seniorOperator]);
        await _reveal(tester, senior);
        expect(_within(senior, find.text('멀베리')), findsNothing);
        expect(find.byType(RecruitChangeNote), findsNothing);
        expect(find.byType(UnreleasedBadge), findsNothing);
        expect(find.byKey(const Key('recruit-coming-note')), findsNothing);

        await tester.scrollUntilVisible(
          _coming,
          -200,
          scrollable: _within(
            find.byType(ListView).last,
            find.byType(Scrollable),
          ).first,
        );
        await _tap(tester, _coming);
        expect(find.byKey(const Key('recruit-coming-note')), findsOneWidget);
        await _reveal(tester, senior);
        final added = find.ancestor(
          of: _within(senior, find.text('멀베리')),
          matching: find.byType(RecruitCandidateChip),
        );
        expect(_within(added, find.text('추가 예정 · CN')), findsOneWidget);
        expect(
          _within(senior, find.textContaining('5★ 확정, 후보 1명')),
          findsOneWidget,
        );
        expect(_within(senior, find.byType(UnreleasedBadge)), findsOneWidget);
        // The medics below keep their guarantee and get one more.
        final medics = _card([_medic]);
        await _reveal(tester, medics);
        expect(
          _within(medics, find.textContaining('3★ 이상 확정, 후보 3명')),
          findsOneWidget,
        );
        expectNoErrors(tester);
      });

      testWidgets('the switch is still on after a visit to an operator',
          (tester) async {
        await _pump(tester, size, packs: _ahead());
        await _tap(tester, _tag(_supporter));
        await _tap(tester, _tag(_melee));
        await _tap(tester, _tag(_robot));
        expect(find.text('조합 5개'), findsOneWidget);
        await _tap(tester, _coming);
        // Nobody answered to both: Roberta is a melee supporter.
        expect(find.text('조합 6개'), findsOneWidget);
        await _reveal(tester, _card([_robot]));
        expect(
          _within(_card([_robot]), find.byType(RecruitChangeNote)),
          findsNothing,
        );
        final both = _card([_supporter, _melee]);
        await tester.scrollUntilVisible(
          both,
          -200,
          scrollable: _within(
            find.byType(ListView).last,
            find.byType(Scrollable),
          ).first,
        );
        expect(
          _within(both, find.textContaining('지금은 나오는 오퍼레이터가 없습니다')),
          findsOneWidget,
        );
        await _tap(tester, _within(both, find.text('로베르타')));
        expect(find.byType(RecruitScreen), findsNothing);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(
          _container(tester).read(recruitSelectionProvider).withComing,
          isTrue,
        );
        expect(both, findsOneWidget);
        expectNoErrors(tester);
      });

      testWidgets('the guaranteed list marks what the coming operators change',
          (tester) async {
        final before = RecruitEngine(recruitFixture);
        final after =
            RecruitEngine(recruitFixture.withAdded(recruitComingFixture));
        await _pump(tester, size, packs: _ahead());
        await _tap(tester, find.byKey(const Key('recruit-open-guaranteed')));
        final sheet = find.byType(RdSheetFrame);
        expect(
          _within(
            sheet,
            find.text('4★ 이상 · ${before.guaranteed(4).length}'),
          ),
          findsOneWidget,
        );
        await _tap(tester, _within(sheet, _coming));
        expect(
          _within(sheet, find.text('4★ 이상 · ${after.guaranteed(4).length}')),
          findsOneWidget,
        );
        final row = find.byKey(
          const Key('recruit-guaranteed-row-$_supporter-$_melee'),
        );
        expect(_within(row, find.byType(RecruitChangeNote)), findsOneWidget);
        expect(
          _within(sheet, find.byType(RecruitChangeNote)),
          findsNWidgets(
            [
              for (final result in after.guaranteed(4))
                if (after.changeSince(before, result) != null) result,
            ].length,
          ),
        );
        expect(
          find.byKey(const Key('recruit-guaranteed-lost')),
          findsNothing,
        );
        expectNoErrors(tester);
      });

      testWidgets('says which combinations lose their guarantee',
          (tester) async {
        // A made-up four-star with the tag only five-stars have here.
        final packs = FakePackService()
          ..put(
            RegionCode.kr,
            previewPack,
            const PreviewData(
              bySource: {
                'cn': PreviewContent(
                  recruitAdded: [
                    RecruitPoolEntry(
                      operatorId: 'char_484_robrta',
                      rarity: 4,
                      tagIds: [_crowdControl],
                    ),
                  ],
                ),
              },
            ),
            shard: PreviewShard.recruit,
          );
        await _pump(tester, size, packs: packs);
        await _tap(tester, find.byKey(const Key('recruit-open-guaranteed')));
        await _tap(tester, find.byKey(const Key('recruit-guaranteed-5')));
        await _tap(
          tester,
          _within(find.byType(RdSheetFrame), _coming),
        );
        final lost = find.byKey(const Key('recruit-guaranteed-lost'));
        expect(
          _within(lost, find.text('추가되면 5★ 이상이 확정되지 않는 조합 · 1')),
          findsOneWidget,
        );
        expect(
          _within(lost, find.textContaining('지금은 5★ 확정, 후보 3명')),
          findsOneWidget,
        );
        expect(_within(_badge(lost), find.text('4★+')), findsOneWidget);
        expectNoErrors(tester);
      });

      testWidgets('the lookup finds a coming operator with the switch',
          (tester) async {
        await _pump(
          tester,
          size,
          location: recruitLookupPath('char_437_mizuki'),
          packs: _ahead(),
        );
        final sheet = find.byType(RdSheetFrame);
        expect(find.text('아직 공개모집에 나오지 않는 오퍼레이터입니다'), findsOneWidget);
        expect(_within(sheet, find.text('추가 예정 · CN')), findsOneWidget);
        await _tap(tester, _within(sheet, _coming));
        expect(find.text('고급 특별 채용 태그가 있어야만 나옵니다.'), findsOneWidget);
        // The badge says it once: every row would be a change.
        expect(find.byType(RecruitChangeNote), findsNothing);

        await _tap(tester, find.text('다른 오퍼레이터'));
        expect(
          find.text('공개모집에 나오는 오퍼레이터 ${recruitFixture.pool.length}명'),
          findsOneWidget,
        );
        expect(
          _within(sheet, find.byType(UnreleasedBadge)),
          findsNWidgets(recruitComingFixture.length),
        );
        // For an operator of the region the rows say what changes.
        await _tap(
          tester,
          find.byKey(const Key('recruit-lookup-char_128_plosis')),
        );
        expect(
          _within(
            find.byKey(
              const Key('recruit-lookup-row-$_medic-$_seniorOperator'),
            ),
            find.byType(RecruitChangeNote),
          ),
          findsOneWidget,
        );
        expectNoErrors(tester);
      });

      testWidgets('a coming favourite is watched with the switch',
          (tester) async {
        await _pump(
          tester,
          size,
          packs: _ahead(),
          userData: const UserData(favorites: ['char_479_sleach']),
        );
        await _tap(tester, find.byKey(const Key('recruit-open-watch')));
        expect(find.text('공개모집에 나오는 즐겨찾기가 없습니다'), findsOneWidget);
        await _tap(tester, _within(find.byType(RdSheetFrame), _coming));
        final watched = find.byKey(const Key('recruit-watch-char_479_sleach'));
        expect(_within(watched, find.byType(UnreleasedBadge)), findsOneWidget);
        expect(_within(watched, find.byType(RecruitChangeNote)), findsNothing);
        expectNoErrors(tester);
      });

      testWidgets('shows no switch without coming operators', (tester) async {
        // Not published, a failure, nothing new, and the preference off.
        final cases = <(FakePackService, List<Override>)>[
          (FakePackService(), []),
          (
            FakePackService()
              ..fail(
                RegionCode.kr,
                previewPack.id,
                PackUnavailableReason.network,
              ),
            []
          ),
          (
            FakePackService()
              ..put(
                RegionCode.kr,
                previewPack,
                const PreviewData(bySource: {'cn': PreviewContent()}),
                shard: PreviewShard.recruit,
              ),
            []
          ),
          (_ahead(), [includeUnreleasedProvider.overrideWithValue(false)]),
        ];
        for (final (packs, overrides) in cases) {
          await tester.pumpWidget(const SizedBox());
          await _pump(tester, size, packs: packs, overrides: overrides);
          // On from before: nothing is counted that cannot be switched off.
          _container(tester)
              .read(recruitSelectionProvider.notifier)
              .setWithComing(true);
          await _tap(tester, _tag(_supporter));
          await _tap(tester, _tag(_melee));
          expect(find.text('조합 2개'), findsOneWidget);
          expect(_coming, findsNothing);
          expectNoErrors(tester);
        }
      });

      testWidgets('an operator the region lacks keeps its unreleased badge',
          (tester) async {
        await _pump(
          tester,
          size,
          location: recruitLookupPath('char_437_mizuki'),
          packs: _ahead(),
          overrides: [
            operatorServiceProvider.overrideWithValue(
              HomeFakeOperatorService(
                summaries: const [
                  OperatorSummary(
                    id: 'char_437_mizuki',
                    name: '水月',
                    rarity: 6,
                    profession: 'Specialist',
                    branch: '',
                    thumbnailHue: 0,
                    unreleasedSource: 'cn',
                  ),
                ],
              ),
            ),
          ],
        );
        expect(find.text('水月'), findsOneWidget);
        expect(find.text('미실장 · CN'), findsOneWidget);
        expectNoErrors(tester);
      });

      testWidgets('shows the failure when the data cannot be read',
          (tester) async {
        await _pump(
          tester,
          size,
          overrides: [
            recruitDataOfProvider.overrideWith(
              (ref, _) async => throw StateError('snapshot unreadable'),
            ),
          ],
        );

        expect(find.textContaining('snapshot unreadable'), findsWidgets);
        expect(_tag(_robot), findsNothing);
        expectNoErrors(tester);
      });
    });
  }

  // The longest labels are the English and the Japanese ones.
  for (final region in RegionCode.values) {
    testWidgets('on a phone every list link is in view (${region.value})',
        (tester) async {
      final i18n = NexusI18n(region);
      await _pump(
        tester,
        _phone,
        overrides: [regionProvider.overrideWith((ref) => region)],
      );

      const screen = Rect.fromLTWH(0, 0, 390, 844);
      for (final id in ['guaranteed', 'lookup', 'watch']) {
        final link = find.byKey(Key('recruit-open-$id'));
        final rect = tester.getRect(link);
        expect(
          screen.contains(rect.topLeft) && screen.contains(rect.bottomRight),
          isTrue,
          reason: '$id at $rect',
        );
        expect(
          find.descendant(
            of: link,
            matching: find.text(i18n.t('recruit.$id.short')),
          ),
          findsOneWidget,
        );
        // No scrolling first: the link takes the tap where it is.
        await tester.tap(link);
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(RdSheetFrame),
            matching: find.text(i18n.t('recruit.$id.title')),
          ),
          findsOneWidget,
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
      expectNoErrors(tester);
    });
  }

  for (final region in RegionCode.values) {
    if (region == RegionCode.cn) {
      continue;
    }
    testWidgets('the coming operators fit a phone 360 wide (${region.value})',
        (tester) async {
      await _pump(
        tester,
        const Size(360, 760),
        packs: _ahead(),
        userData: const UserData(
          favorites: ['char_479_sleach', 'char_144_red'],
        ),
        overrides: [regionProvider.overrideWith((ref) => region)],
      );
      for (final tagId in [_supporter, _melee, _support, 1]) {
        await _tap(tester, _tag(tagId));
      }
      await _tap(tester, _coming);
      await _reveal(tester, _card([_supporter, _melee]));
      for (final id in ['guaranteed', 'lookup', 'watch']) {
        await tester.scrollUntilVisible(
          find.byKey(Key('recruit-open-$id')),
          -300,
          scrollable: find.byType(Scrollable).first,
        );
        await _tap(tester, find.byKey(Key('recruit-open-$id')));
        expect(find.textContaining('recruit.'), findsNothing);
        expectNoErrors(tester);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
      expectNoErrors(tester);
    });
  }

  testWidgets('on a phone the summary jumps to the results', (tester) async {
    await _pump(tester, _phone);
    await _tap(tester, _tag(_specialist));
    await _tap(tester, _tag(_robot));

    final summary = find.byKey(const Key('recruit-summary'));
    expect(
      find.descendant(
        of: summary,
        matching: find.text('조합 3개 · 최고 4★ 이상 확정'),
      ),
      findsOneWidget,
    );
    // The picker takes most of the screen: the results start low on it.
    final heading = find.text('조합 3개');
    final before = tester.getTopLeft(heading).dy;
    await _tap(tester, summary);
    expect(tester.getTopLeft(heading).dy, lessThan(before - 100));
    expectNoErrors(tester);
  });
}
