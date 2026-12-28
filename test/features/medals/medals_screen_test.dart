import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/crisis_history.dart';
import 'package:arknight_nexus/domain/packs/medals.dart';
import 'package:arknight_nexus/features/crisis/crisis_tool.dart';
import 'package:arknight_nexus/features/events/events_tool.dart';
import 'package:arknight_nexus/features/medals/medals_settings.dart';
import 'package:arknight_nexus/features/medals/medals_tool.dart';
import 'package:arknight_nexus/features/medals/medals_widgets.dart';
import 'package:arknight_nexus/features/stories/stories_tool.dart';
import 'package:arknight_nexus/services/normalizers/packs/crisis_history_pack.dart';
import 'package:arknight_nexus/widgets/cached_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_image_cache_service.dart';
import '../../support/text_fit.dart';
import '../../support/tool_test_support.dart';
import 'medals_test_support.dart';

String _t(String key, [Map<String, Object> params = const {}]) =>
    medalsTestI18n.t(key, params);

Finder _tile(String medalId) => find.byKey(ValueKey(medalId));

Finder _inTile(String medalId, String text) =>
    find.descendant(of: _tile(medalId), matching: find.text(text));

String _countText(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('medals-count'))).data!;

Future<void> _search(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pumpAndSettle();
}

/// Taps the chip whose label is [label], in the side column or the sheet.
Future<void> _tapChip(WidgetTester tester, String label) async {
  final chip = find.text(label).first;
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  await tester.tap(chip);
  await tester.pumpAndSettle();
}

void main() {
  for (final (name, size) in [
    ('phone', medalsPhone),
    ('desktop', medalsDesktop),
  ]) {
    group('on a $name', () {
      testWidgets('lists the medals with their conditions', (tester) async {
        await pumpMedals(tester, size: size);
        expect(_inTile('medal_player_lv_01', '노력가의 훈장 I'), findsOneWidget);
        expect(
          _inTile('medal_player_lv_01', '계정 레벨 50 달성'),
          findsOneWidget,
        );
        expect(_countText(tester), startsWith('39개 · 미실장 '));
        expect(find.text('경력 훈장'), findsWidgets);
        expectTextsWhole(tester, _tile('medal_player_lv_01'));
      });

      testWidgets('shows a set with everything it says', (tester) async {
        await pumpMedals(
          tester,
          size: size,
          location: medalGroupPath('medalGroupActivity43side'),
          otherTools: [eventsTool],
        );
        expect(find.text('붉게 물든 벨벳 훈장 세트'), findsOneWidget);
        expect(find.textContaining('랭크우드 촬영장에서'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('medal-event-act43sre')),
          findsOneWidget,
        );
        expect(find.byType(MedalTile), findsNWidgets(11));
        expect(
          _inTile(
            'medal_activity_43side_105',
            _t('medals.grade.advanced'),
          ),
          findsOneWidget,
        );
        // The two differ in their last words only.
        expectTilesWhole(tester);
        final advanced = tester.getRect(_tile('medal_activity_43side_105'));
        final status = tester.getRect(
          _inTile('medal_activity_43side_105', _t('medals.trait.running')),
        );
        expect(advanced.contains(status.bottomRight), isTrue);
        expect(
          _inTile(
            'medal_activity_43side_01',
            _t('medals.condition.set', {'count': 9}),
          ),
          findsOneWidget,
        );
      });

      testWidgets('shows a medal in a sheet, with those it takes',
          (tester) async {
        await pumpMedals(
          tester,
          size: size,
          location: medalPath('medal_activity_43side_01'),
          otherTools: [eventsTool],
        );
        final sheet = find.byKey(
          const ValueKey('medal-picture-medal_activity_43side_01'),
        );
        expect(sheet, findsOneWidget);
        final part =
            find.byKey(const ValueKey('medal-part-medal_activity_43side_10'));
        await tester.ensureVisible(part);
        await tester.pumpAndSettle();
        await tester.tap(part);
        await tester.pumpAndSettle();
        // The same sheet, now with the medal and its advanced version.
        expect(sheet, findsNothing);
        expect(find.textContaining('최대 4회 폭발'), findsOneWidget);
        expect(find.text(_t('medals.advanced')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('medal-part-medal_activity_43side_105')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('medal-back')));
        await tester.pumpAndSettle();
        expect(sheet, findsOneWidget);
      });
    });
  }

  testWidgets('a medal with a text of its own has those it takes as well',
      (tester) async {
    const condition = '협동 경기#1 이벤트 기간 동안, 모든 훈장 획득';
    await pumpMedals(
      tester,
      size: medalsPhone,
      location: medalPath('medal_activity_act1multi_01'),
      packs: medalsFakePacks(
        MedalsData(
          types: const [MedalType(id: 'activityMedal', name: '이벤트 훈장')],
          sets: const [],
          medals: const [
            Medal(
              id: 'medal_activity_act1multi_01',
              name: '협동 선구자 훈장',
              typeId: 'activityMedal',
              condition: condition,
              requiredIds: ['medal_activity_act1multi_10'],
            ),
            Medal(
              id: 'medal_activity_act1multi_10',
              name: '협동 트랜드 훈장 I',
              typeId: 'activityMedal',
              condition: "협동 경기#1 이벤트 기간 동안, 컬렉션 '놀이 친구' 획득",
            ),
          ],
        ),
      ),
    );
    expect(find.widgetWithText(SelectableText, condition), findsOneWidget);
    expect(
      find.byKey(const ValueKey('medal-part-medal_activity_act1multi_10')),
      findsOneWidget,
    );
  });

  group('search and filters', () {
    testWidgets('narrow the list and say how many are left', (tester) async {
      await pumpMedals(tester);
      await _search(tester, '붉게 물든');
      expect(_countText(tester), '39개 중 11개');
      expect(_tile('medal_player_lv_01'), findsNothing);
      expect(_tile('medal_activity_43side_01'), findsOneWidget);

      await _tapChip(tester, _t('medals.grade.advanced'));
      expect(_countText(tester), '39개 중 1개');
      expect(_tile('medal_activity_43side_105'), findsOneWidget);

      await _search(tester, '없는 훈장');
      expect(find.text(_t('medals.empty')), findsOneWidget);
      await tester.tap(find.text(_t('medals.empty.reset')));
      await tester.pumpAndSettle();
      expect(_countText(tester), startsWith('39개 · '));
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
    });

    testWidgets('a phone picks a page of the book in the strip',
        (tester) async {
      await pumpMedals(tester, size: medalsPhone);
      final chip = find.byKey(const ValueKey('medals-type-campMedal'));
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(_countText(tester), '39개 중 2개 · 미실장 1개');
      expect(_tile('medal_camp_rotate_33'), findsOneWidget);
      expect(_tile('medal_player_lv_01'), findsNothing);
    });

    testWidgets('a phone has the other filters in a sheet', (tester) async {
      await pumpMedals(tester, size: medalsPhone);
      await tester.tap(find.byKey(const Key('medals-filter-button')));
      await tester.pumpAndSettle();
      await _tapChip(tester, _t('medals.trait.closed'));
      expect(_countText(tester), isNot(startsWith('39개 · ')));
    });
  });

  group('a hidden medal', () {
    const id = 'medal_hidden_eggstage_01';
    const name = "'화염 속 조각'";

    Future<void> showPage(WidgetTester tester) => _tapChip(tester, '암호화된 훈장');

    testWidgets('says nothing of itself until a tap', (tester) async {
      final images = FakeImageCacheService();
      await pumpMedals(
        tester,
        overrides: [imageCacheServiceProvider.overrideWithValue(images)],
      );
      await showPage(tester);
      expect(_inTile(id, _t('medals.hidden')), findsOneWidget);
      expect(find.textContaining('화염 속'), findsNothing);
      expect(find.textContaining('불타고'), findsNothing);
      expect(images.requestedIds, isNot(contains(id)));

      await tester.tap(_tile(id));
      await tester.pumpAndSettle();
      // In its place, and only this one.
      expect(_inTile(id, name), findsOneWidget);
      expect(images.requestedIds, contains(id));
      expect(
        _inTile('medal_hidden_24side_02', _t('medals.hidden')),
        findsOneWidget,
      );

      await tester.tap(_tile(id));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('medal-picture-$id')),
        findsOneWidget,
      );
    });

    testWidgets('is covered behind a link as well', (tester) async {
      await pumpMedals(tester, location: medalPath(id), size: medalsPhone);
      expect(find.text(_t('medals.hidden.note')), findsOneWidget);
      expect(find.text(name), findsNothing);
      await tester.tap(find.byKey(const Key('medal-reveal')));
      await tester.pumpAndSettle();
      expect(find.text(name), findsWidgets);
      expect(find.text(_t('medals.hidden.note')), findsNothing);
    });

    testWidgets('shows with the switch, which is kept', (tester) async {
      await pumpMedals(tester);
      await showPage(tester);
      await _tapChip(tester, _t('medals.hidden.show'));
      expect(_inTile(id, name), findsOneWidget);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(MedalTile).first),
      );
      expect(container.read(medalsSettingsProvider).showHidden, isTrue);
      expect(
        await container
            .read(userDataServiceProvider)
            .readToolState(medalsTool.id),
        {'showHidden': true},
      );
      await _tapChip(tester, _t('medals.hidden.show'));
      expect(find.text(name), findsNothing);
    });
  });

  group('what the region does not have yet', () {
    testWidgets('has a badge and the text of its source', (tester) async {
      await pumpMedals(
        tester,
        location: medalGroupPath('medalGroupActivity55side'),
        size: medalsPhone,
      );
      expect(find.text('时间啊，向前！蚀刻章套组'), findsOneWidget);
      expect(
        find.text(_t('medals.unreleased.setNote', {'source': 'CN'})),
        findsOneWidget,
      );
      expect(
        _inTile(
          'medal_activity_55side_01',
          _t('rd.operators.unreleased', {'source': 'CN'}),
        ),
        findsOneWidget,
      );
      await tester.tap(_tile('medal_activity_55side_02'));
      await tester.pumpAndSettle();
      expect(
        find.text(_t('medals.unreleased.note', {'source': 'CN'})),
        findsOneWidget,
      );
      expect(find.text(_t('medals.period')), findsNothing);
    });

    testWidgets('is neither listed nor counted when the user leaves it out',
        (tester) async {
      await pumpMedals(tester, includeUnreleased: false);
      expect(_countText(tester), '39개');
      expect(find.text(_t('medals.trait.unreleased')), findsNothing);
      await _search(tester, '铁流');
      expect(find.text(_t('medals.empty')), findsOneWidget);
    });

    testWidgets('has no set page then', (tester) async {
      await pumpMedals(
        tester,
        includeUnreleased: false,
        location: medalGroupPath('medalGroupActivity55side'),
      );
      expect(find.text(_t('medals.missing.set')), findsOneWidget);
      await tester.tap(find.text(_t('medals.missing.action')));
      await tester.pumpAndSettle();
      expect(_countText(tester), '39개');
    });

    testWidgets('has no sheet then either', (tester) async {
      await pumpMedals(
        tester,
        includeUnreleased: false,
        location: medalPath('medal_activity_55side_01'),
      );
      expect(find.text(_t('medals.missing.title')), findsOneWidget);
    });
  });

  group('links', () {
    testWidgets('of the sheet lead to the set and the event', (tester) async {
      await pumpMedals(
        tester,
        location: medalPath('medal_activity_43side_02'),
        otherTools: [eventsTool],
      );
      expect(
        find.byKey(const ValueKey('medal-event-act43side')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('medal-set')));
      await tester.pumpAndSettle();
      expect(find.byType(MedalTile), findsNWidgets(11));
      // On its own page the set needs no link.
      await tester.tap(_tile('medal_activity_43side_02'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('medal-set')), findsNothing);
      // The page behind the sheet has the same link.
      await tester
          .tap(find.byKey(const ValueKey('medal-event-act43side')).last);
      await tester.pumpAndSettle();
      expect(toolTopLocation(tester), '/tools/events/act43side');
    });

    testWidgets('of a contract medal lead to its season', (tester) async {
      const medalId = 'medal_activity_18d5_02';
      const season = ContractSeason(
        id: 'rune_season_5_1',
        kind: ContractSeriesKind.risk,
        number: 5,
        name: '스펙트럼',
        medals: [ContractMedal(id: medalId, name: '스펙트럼 협약 훈장')],
      );
      final packs = medalsFakePacks()
        ..put(
          RegionCode.kr,
          crisisHistoryPack,
          const CrisisHistoryData(seasons: [season]),
        );
      await pumpMedals(
        tester,
        packs: packs,
        location: medalPath('medal_player_lv_01'),
        otherTools: [eventsTool, crisisTool],
      );
      // Only a medal of the events can be one of the contract.
      expect(find.byKey(const Key('medal-contract')), findsNothing);
      expect(packs.loads, isNot(contains('kr|crisis_history|')));

      await tester.pumpWidget(const SizedBox());
      await pumpMedals(
        tester,
        packs: packs,
        location: medalPath(medalId),
        otherTools: [eventsTool, crisisTool],
      );
      final link = find.byKey(const Key('medal-contract'));
      await tester.ensureVisible(link);
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(toolTopLocation(tester), crisisHistorySeasonPath(season.id));
    });

    testWidgets('lead to an operator record, and only to tools that are there',
        (tester) async {
      await pumpMedals(
        tester,
        location: medalPath('medal_story_12fce_1'),
        otherTools: [storiesTool],
      );
      await tester.tap(find.byKey(const Key('medal-story')));
      await tester.pumpAndSettle();
      expect(toolTopLocation(tester), '/tools/stories/story_12fce_set_1');
    });

    testWidgets('are left out without their tools', (tester) async {
      await pumpMedals(tester, location: medalPath('medal_story_12fce_1'));
      expect(find.text(_t('medals.condition')), findsOneWidget);
      expect(find.byKey(const Key('medal-story')), findsNothing);
    });

    testWidgets('a heading leads to the page of its set', (tester) async {
      await pumpMedals(tester);
      await _search(tester, '붉게 물든');
      await tester.tap(
        find.byKey(const ValueKey('medals-set-medalGroupActivity43side')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('랭크우드 촬영장에서'), findsOneWidget);
    });

    testWidgets('to a medal nobody has say so', (tester) async {
      await pumpMedals(tester, location: medalPath('no_such'));
      expect(find.text(_t('medals.missing.title')), findsOneWidget);
    });
  });

  testWidgets('the times of a medal say what they mean', (tester) async {
    await pumpMedals(
      tester,
      location: medalPath('medal_activity_1lock_01'),
      size: medalsPhone,
    );
    expect(find.text(_t('medals.period.overUnknown')), findsOneWidget);
    expect(find.text(_t('medals.period.note')), findsOneWidget);
  });

  testWidgets('a picture nobody has leaves its room', (tester) async {
    // Every picture is missing here.
    await pumpMedals(tester);
    final tile = _tile('medal_player_lv_01');
    final stand = find.descendant(
      of: tile,
      matching: find.byIcon(Icons.military_tech_outlined),
    );
    expect(stand, findsOneWidget);
    expect(
      tester.getSize(
        find.descendant(of: tile, matching: find.byType(MedalIcon)),
      ),
      const Size.square(60),
    );
    expect(
      tester.getSize(
        find.descendant(of: tile, matching: find.byType(CachedImage)),
      ),
      const Size.square(60),
    );
  });

  testWidgets('loads pictures for what is on screen only', (tester) async {
    final images = FakeImageCacheService();
    await pumpMedals(
      tester,
      size: medalsPhone,
      overrides: [imageCacheServiceProvider.overrideWithValue(images)],
    );
    expect(images.requestedIds, contains('medal_player_lv_01'));
    expect(images.requestedIds, isNot(contains('medal_activity_43side_01')));
  });

  testWidgets('large text keeps the tiles whole', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpMedals(
      tester,
      size: medalsPhone,
      location: medalGroupPath('medalGroupActivity43side'),
    );
    expect(find.byType(MedalTile), findsWidgets);
    expectTilesWhole(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failure can be tried again', (tester) async {
    final packs = OfflineMedalsPacks();
    await pumpMedals(tester, packs: packs);
    final retry = find.text(_t('kit.retry'));
    expect(retry, findsOneWidget);
    packs.isOffline = false;
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(retry, findsNothing);
    expect(_tile('medal_player_lv_01'), findsOneWidget);
  });
}
