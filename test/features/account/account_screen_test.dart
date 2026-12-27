import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/account/profile_card.dart';
import 'package:arknight_nexus/features/account/roster_share.dart';
import 'package:arknight_nexus/features/items/item_usage.dart';
import 'package:arknight_nexus/features/items/items_providers.dart';
import 'package:arknight_nexus/features/recruit/recruit_tool.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/shared/operator_obtain.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/repositories/memory_region_cache_repository.dart';
import 'package:arknight_nexus/services/farming_service.dart';
import 'package:arknight_nexus/services/item_service.dart';
import 'package:arknight_nexus/services/operator_service.dart';
import 'package:arknight_nexus/services/roster_share_code.dart';
import 'package:arknight_nexus/services/share_code.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_image_export_service.dart';
import '../../support/fake_pack_service.dart';
import '../../support/fake_penguin_stats_service.dart';
import '../../support/text_fit.dart';
import '../../support/tool_test_support.dart';
import '../home/home_test_support.dart';
import 'account_fixtures.dart';

Future<HomeMemoryUserDataRepository> _open(
  WidgetTester tester, {
  Size size = desktopSize,
  String location = '/account',
  bool account = true,
  Map<String, int> itemCounts = accountItemCounts,
  Map<String, Object?>? state,
  NexusTool? tool,
  RegionCode region = RegionCode.kr,
  MemoryRegionCacheRepository? cache,
  List<Override> overrides = const [],
}) async {
  final data = cache ?? await accountCache(region: region);
  final userData = HomeMemoryUserDataRepository(
    UserData(
      account: account ? accountProfile : null,
      itemCounts: itemCounts,
      toolState: {if (state != null) 'account': state},
    ),
  );
  final service = UserDataService(userData);
  await pumpTool(
    tester,
    tool: tool ?? recruitTool,
    location: location,
    size: size,
    overrides: [
      regionProvider.overrideWith((ref) => region),
      regionCacheRepositoryProvider.overrideWithValue(data),
      operatorServiceProvider.overrideWithValue(CachedOperatorService(data)),
      itemServiceProvider.overrideWithValue(
        CachedItemService(data, userDataRepository: userData),
      ),
      userDataRepositoryProvider.overrideWithValue(userData),
      userDataServiceProvider.overrideWithValue(service),
      ...overrides,
    ],
  );
  return userData;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// A tile is tapped beside its edit button.
Future<void> _tapTile(WidgetTester tester, int index) async {
  final tile = find.byKey(ValueKey('stat-tile-$index'));
  await tester.ensureVisible(tile);
  await tester.pumpAndSettle();
  await tester.tapAt(tester.getTopLeft(tile) + const Offset(20, 20));
  await tester.pumpAndSettle();
}

Finder _in(Key key, Finder finder) =>
    find.descendant(of: find.byKey(key), matching: finder);

/// What the page copies; [fails] is a browser that refuses.
List<String> _clipboard(WidgetTester tester, {bool fails = false}) {
  final copied = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        if (fails) {
          throw PlatformException(code: 'denied');
        }
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return copied;
}

/// Lets a toast run out.
Future<void> _toastGone(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

String get _code => encodeRosterCode(
      SharedRoster(
        region: RegionCode.kr,
        operators: accountProfile.operators,
      ),
    );

const _allSizes = {'phone': phoneSize, 'PC': desktopSize};

void main() {
  test('days since the registration', () {
    expect(accountDays(accountProfile, DateTime(2020, 1, 26, 5)), 10);
  });

  for (final MapEntry(key: name, value: size) in _allSizes.entries) {
    group('on a $name', () {
      testWidgets('shows the account and copies the UID', (tester) async {
        final copied = _clipboard(tester);
        await _open(tester, size: size);

        expect(find.text('박사#1234'), findsOneWidget);
        expect(
          _in(const Key('account-server'), find.text('KR 서버')),
          findsOneWidget,
        );
        expect(
          find.textContaining(RegExp(r'^2020-01-16 입사 · D\+[0-9,]+$')),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel('6★ 보유 2 / 3'), findsOneWidget);
        await _tap(tester, find.byKey(const Key('account-copy-uid')));
        expect(copied, ['12345678']);
        expect(find.text('UID를 복사했습니다.'), findsOneWidget);
        expectNoErrors(tester);
        await _toastGone(tester);
      });

      testWidgets('counts the training, by class if asked', (tester) async {
        await _open(tester, size: size);
        expect(find.text('6 / 10 · 60%'), findsOneWidget);
        expect(find.text('2/3'), findsWidgets);
        expect(
          find.text('1명은 이 데이터에 없어 집계하지 않았습니다.'),
          findsOneWidget,
        );
        await _tap(tester, find.byKey(const Key('account-class-Guard')));
        expect(find.text('3 / 5 · 60%'), findsOneWidget);
        expect(find.text('1/2'), findsWidgets);
        // The same chip again shows every class.
        await _tap(tester, find.byKey(const Key('account-class-Guard')));
        expect(find.text('6 / 10 · 60%'), findsOneWidget);
        expectNoErrors(tester);
      });

      testWidgets('makes, changes and deletes a stat tile', (tester) async {
        final userData = await _open(tester, size: size);
        Object? stored() => userData.data.toolState['account'];
        expect(stored(), isNull);

        await _tap(tester, find.byKey(const Key('stat-tile-add')));
        expect(find.text('조건을 하나 이상 골라 주세요.'), findsOneWidget);
        await _tap(tester, find.text('5★').last);
        expect(find.text('해당 오퍼 2명'), findsOneWidget);
        await _tap(tester, find.text('마스터리 3').last);
        expect(find.text('해당 오퍼 1명'), findsOneWidget);
        await _tap(tester, find.byKey(const Key('stat-tile-save')));
        expect(stored(), {
          'tiles': [
            {
              'rarity': ['5'],
              'mastery': [3],
            },
          ],
        });
        const tile = ValueKey('stat-tile-0');
        expect(_in(tile, find.text('5★ · 마스터리 3')), findsOneWidget);
        expect(_in(tile, find.text('1')), findsOneWidget);

        await _tap(tester, _in(tile, find.byIcon(Icons.tune)));
        await _tap(tester, find.text('6★').last);
        await _tap(tester, find.byKey(const Key('stat-tile-save')));
        expect(_in(tile, find.text('3')), findsOneWidget);

        await _tap(tester, _in(tile, find.byIcon(Icons.tune)));
        await _tap(tester, find.byKey(const Key('stat-tile-delete')));
        expect(find.byKey(tile), findsNothing);
        expect(stored(), {'tiles': <Object?>[]});
        expectNoErrors(tester);
      });

      testWidgets('a tile opens its operators', (tester) async {
        await _open(
          tester,
          size: size,
          state: const {
            'tiles': [
              {
                'mastery': [3],
              },
            ],
          },
        );
        await _tapTile(tester, 0);
        expect(find.text('해당 오퍼 3명'), findsOneWidget);
        await _tap(
          tester,
          find.byKey(const ValueKey('roster-operator-char_103_angel')),
        );
        expect(toolTopLocation(tester), '/operators/char_103_angel');
        toolRouter(tester).pop();
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('stat-tile-0')), findsOneWidget);
        expectNoErrors(tester);
      });

      testWidgets('saves a picture without the UID', (tester) async {
        final export = FakeImageExportService();
        await _open(
          tester,
          size: size,
          overrides: [imageExportServiceProvider.overrideWithValue(export)],
        );
        await _tap(tester, find.byKey(const Key('account-export')));
        expect(find.textContaining('Lv.120 · KR 서버'), findsOneWidget);
        expect(find.textContaining('· UID 12345678'), findsNothing);

        await tester.tap(find.byKey(const Key('account-export-save')));
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 500)),
        );
        await tester.pumpAndSettle();
        expect(
          export.saved.single.fileName,
          matches(RegExp(r'^arknights-roster-kr-\d{8}\.png$')),
        );
        // The signature of a PNG file.
        expect(export.saved.single.bytes.take(4), [0x89, 0x50, 0x4e, 0x47]);
        expect(find.text('이미지를 저장했습니다.'), findsOneWidget);
        await _toastGone(tester);

        await _tap(tester, find.byKey(const Key('account-export-uid')));
        expect(find.textContaining('· UID 12345678'), findsOneWidget);
        expectNoErrors(tester);
      });

      testWidgets('shares the roster as a link and a code', (tester) async {
        final copied = _clipboard(tester);
        await _open(tester, size: size);
        await _tap(tester, find.byKey(const Key('account-share')));
        // Amiya's two classes are one operator.
        expect(find.textContaining('오퍼 7명'), findsOneWidget);
        await _tap(tester, find.byKey(const Key('roster-copy-link')));
        await _toastGone(tester);
        await _tap(tester, find.byKey(const Key('roster-copy-code')));
        await _toastGone(tester);
        expect(copied, hasLength(2));
        final link = Uri.parse(copied.first.replaceFirst('/#/', '/'));
        expect(link.path, endsWith('/account'));
        expect(link.queryParameters['roster'], copied.last);
        final roster = decodeRosterCode(copied.last);
        expect(roster.region, RegionCode.kr);
        expect(roster.operators, hasLength(accountProfile.operators.length));

        await _tap(tester, find.byKey(const Key('roster-preview')));
        expect(find.byKey(const Key('shared-roster-notice')), findsOneWidget);
        expectNoErrors(tester);
      });

      testWidgets('opens a pasted roster and goes back', (tester) async {
        final userData =
            await _open(tester, size: size, account: false, itemCounts: {});
        expect(find.byKey(const Key('account-send-code')), findsOneWidget);
        expect(find.byKey(const Key('account-depot')), findsNothing);

        await tester.ensureVisible(find.byKey(const Key('roster-paste')));
        await tester.enterText(
          _in(const Key('roster-paste'), find.byType(TextField)),
          '봐 줘: https://example.test/account?roster=$_code',
        );
        await _tap(tester, find.byKey(const Key('roster-open')));
        expect(
          find.textContaining('다른 사람의 육성 현황입니다(KR 서버, 오퍼 7명)'),
          findsOneWidget,
        );
        // It replaces the page: nothing of the own account is left.
        expect(find.byKey(const Key('account-send-code')), findsNothing);
        expect(find.text('6 / 10 · 60%'), findsOneWidget);
        expect(userData.data.account, isNull);
        expect(userData.data.toolState, isEmpty);

        await _tap(tester, find.byKey(const Key('shared-roster-back')));
        expect(find.byKey(const Key('account-send-code')), findsOneWidget);
        expectNoErrors(tester);
      });

      testWidgets('fits large text', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.6;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _open(
          tester,
          size: size,
          state: const {
            'tiles': [
              {
                'elite': [2],
                'moduleStage': [1, 2, 3],
              },
            ],
          },
        );
        expectNoErrors(tester);
        for (final table in find.byType(Table).evaluate().toList()) {
          expectTextsWhole(
            tester,
            find.byElementPredicate((element) => element == table),
          );
        }
        await _tap(tester, find.byKey(const Key('account-export')));
        expectNoErrors(tester);
      });
    });
  }

  group('stat tiles', () {
    testWidgets('a tile of list conditions opens the operator list',
        (tester) async {
      await _open(
        tester,
        state: const {
          'tiles': [
            {
              'rarity': ['6'],
              'owned': false,
            },
          ],
        },
      );
      expect(
        _in(const ValueKey('stat-tile-0'), find.text('1')),
        findsOneWidget,
      );
      await _tapTile(tester, 0);
      expect(toolTopLocation(tester), '/operators');
      expect(
        tester.widget<Text>(find.byKey(const Key('operators-count'))).data,
        '1명',
      );
      expect(find.text('실버애쉬'), findsWidgets);
      toolRouter(tester).pop();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('stat-tile-0')), findsOneWidget);
    });

    testWidgets('a suggestion becomes a tile', (tester) async {
      final userData = await _open(tester);
      await _tap(tester, find.byKey(const ValueKey('stat-tile-suggestion-2')));
      expect(userData.data.toolState['account'], {
        'tiles': [
          {
            'mastery': [3],
          },
        ],
      });
      expect(
        _in(const ValueKey('stat-tile-0'), find.text('3')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('stat-tile-suggestion-0')),
        findsNothing,
      );
    });

    testWidgets('refuses the same conditions twice', (tester) async {
      await _open(
        tester,
        state: const {
          'tiles': [
            {
              'rarity': ['6'],
            },
          ],
        },
      );
      await _tap(tester, find.byKey(const Key('stat-tile-add')));
      await _tap(tester, find.text('6★').last);
      expect(find.text('같은 조건의 통계가 이미 있습니다.'), findsOneWidget);
      await _tap(tester, find.byKey(const Key('stat-tile-save')));
      expect(find.byKey(const Key('stat-tile-save')), findsOneWidget);
    });

    testWidgets('operators that are not owned have no training',
        (tester) async {
      await _open(tester);
      await _tap(tester, find.byKey(const Key('stat-tile-add')));
      await _tap(tester, find.text('마스터리 1').last);
      expect(find.text('해당 오퍼 0명'), findsOneWidget);
      await _tap(tester, find.byKey(const Key('stat-tile-not-owned')));
      expect(find.text('가장 높은 마스터리'), findsNothing);
      expect(find.text('해당 오퍼 4명'), findsOneWidget);
    });

    testWidgets('stops at twelve', (tester) async {
      await _open(
        tester,
        state: {
          'tiles': [
            for (var level = 1; level <= 15; level++) {'level': level},
          ],
        },
      );
      expect(find.byKey(const ValueKey('stat-tile-11')), findsOneWidget);
      expect(find.byKey(const ValueKey('stat-tile-12')), findsNothing);
      expect(find.text('통계는 12개까지 만들 수 있습니다.'), findsOneWidget);
      await _tap(tester, find.byKey(const Key('stat-tile-add')));
      expect(find.byKey(const Key('stat-tile-save')), findsNothing);
    });

    group('with a branch only an unreleased operator has', () {
      Future<MemoryRegionCacheRepository> cache() => accountCache(
            data: accountSnapshot(operators: accountOperatorsAhead),
          );
      const stored = {
        'tiles': [
          {
            'branch': ['dispatcher'],
          },
        ],
      };
      const tile = ValueKey('stat-tile-0');

      testWidgets('the editor does not offer it', (tester) async {
        await _open(tester, cache: await cache());
        await _tap(tester, find.byKey(const Key('stat-tile-add')));
        await _tap(tester, find.text('스페셜리스트').last);
        expect(find.text('후크마스터'), findsOneWidget);
        expect(find.text('调度者'), findsNothing);
      });

      for (final MapEntry(key: name, value: size) in _allSizes.entries) {
        testWidgets('a stored tile has the badge on a $name', (tester) async {
          await _open(tester, size: size, cache: await cache(), state: stored);
          expect(_in(tile, find.text('调度者')), findsOneWidget);
          expect(_in(tile, find.text('미실장 · CN')), findsOneWidget);
          expect(_in(tile, find.text('0')), findsOneWidget);

          // The editor shows it under the badge, to be taken off.
          await _tap(tester, _in(tile, find.byIcon(Icons.tune)));
          expect(find.text('미실장 · CN'), findsNWidgets(2));
          await _tap(tester, find.text('调度者').last);
          expect(find.text('조건을 하나 이상 골라 주세요.'), findsOneWidget);
          expect(find.text('미실장 · CN'), findsOneWidget);
          expectNoErrors(tester);
        });
      }

      testWidgets('a stored tile opens no list that drops it', (tester) async {
        await _open(
          tester,
          cache: await cache(),
          state: stored,
          overrides: [includeUnreleasedProvider.overrideWithValue(false)],
        );
        expect(_in(tile, find.text('调度者')), findsOneWidget);
        await _tapTile(tester, 0);
        expect(toolTopLocation(tester), '/account');
        expect(find.text('해당하는 오퍼가 없습니다.'), findsOneWidget);
        expect(find.text('미실장 · CN'), findsNWidgets(2));
      });
    });

    for (final (value, name) in [
      ('recruitOnly', '공개모집 전용'),
      ('limited', '한정')
    ]) {
      testWidgets('obtain $value agrees with the list', (tester) async {
        await _open(tester, state: {
          'tiles': [
            {
              'obtain': [value]
            }
          ]
        }, overrides: [
          operatorObtainFlagsProvider.overrideWithValue(
              const OperatorObtainFlags(
                  recruitOnly: {'char_172_svrash', 'char_123_fang'},
                  limited: {'char_103_angel'})),
        ]);
        const tile = ValueKey('stat-tile-0');
        expect(_in(tile, find.text(name)), findsOneWidget);
        expect(_in(tile, find.text('2')), findsOneWidget);
        await _tapTile(tester, 0);
        expect(toolTopLocation(tester), '/operators');
        expect(
            tester.widget<Text>(find.byKey(const Key('operators-count'))).data,
            '2명');
      });
    }

    testWidgets('are read again after an import', (tester) async {
      final userData = await _open(tester);
      userData.data = userData.data.copyWith(
        toolState: const {
          'account': {
            'tiles': [
              {
                'elite': [2],
              },
            ],
          },
        },
      );
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
          .read(userDataRevisionProvider.notifier)
          .state++;
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('stat-tile-0')), findsOneWidget);
    });
  });

  group('missing recruits', () {
    const silverAsh = ValueKey('account-recruit-char_172_svrash');

    testWidgets('open the recruitment calculator', (tester) async {
      await _open(
        tester,
        overrides: [
          operatorObtainFlagsProvider.overrideWithValue(
            const OperatorObtainFlags(recruitOnly: {'char_172_svrash'}),
          ),
        ],
      );
      expect(find.text('4명을 공개모집에서 얻을 수 있습니다.'), findsOneWidget);
      expect(find.text('공개모집 전용'), findsOneWidget);
      expect(_in(silverAsh, find.text('공개모집 전용')), findsOneWidget);
      await _tap(tester, find.byKey(silverAsh));
      expect(toolTopLocation(tester), '/tools/recruit');
      // The calculator shows the operator in a sheet of its own first.
      while (toolTopLocation(tester) != '/account') {
        toolRouter(tester).pop();
        await tester.pumpAndSettle();
      }
      expect(find.byKey(silverAsh), findsOneWidget);
    });

    testWidgets('open the operator without the calculator', (tester) async {
      await _open(tester, tool: fakeTool('other'));
      expect(find.text('공개모집 전용'), findsNothing);
      await _tap(tester, find.byKey(silverAsh));
      expect(toolTopLocation(tester), '/operators/char_172_svrash');
    });
  });

  group('depot', () {
    testWidgets('lists the items by class and opens one', (tester) async {
      final userData = await _open(
        tester,
        itemCounts: const {...accountItemCounts, '4002': 42},
        overrides: [
          // Counted in another isolate, which a test's clock does not wait for.
          itemUsesOfProvider.overrideWith((ref, _) => ItemUses.of(const [])),
          packServiceProvider.overrideWithValue(FakePackService()),
          farmingServiceProvider
              .overrideWithValue(FakeFarmingService(const {})),
        ],
      );
      const rocks = ValueKey('account-item-30012');
      expect(_in(rocks, find.text('345')), findsOneWidget);
      expect(
        _in(const ValueKey('account-item-4002'), find.text('42')),
        findsOneWidget,
      );
      expect(
        _in(const ValueKey('account-item-4003'), find.text('5,400')),
        findsOneWidget,
      );
      for (final group in ['재화·허가증', '재료', '증표', '이벤트·미분류']) {
        expect(find.textContaining(RegExp('^$group  ')), findsOneWidget);
      }
      expect(find.byKey(const Key('account-depot-unknown')), findsOneWidget);

      await _tap(tester, find.byKey(rocks));
      expect(toolTopLocation(tester), '/items/30012');
      // The item page can change the amount.
      userData.data = userData.data.copyWith(
        itemCounts: {...accountItemCounts, '30012': 346},
      );
      toolRouter(tester).pop();
      await tester.pumpAndSettle();
      expect(_in(rocks, find.text('346')), findsOneWidget);
    });

    testWidgets('is there without an account', (tester) async {
      await _open(tester, account: false);
      expect(find.byKey(const Key('account-depot')), findsOneWidget);
      expect(find.byKey(const ValueKey('account-item-4002')), findsNothing);
      expect(find.byKey(const Key('account-share')), findsNothing);
    });
  });

  group('sharing', () {
    testWidgets('shows the text when the clipboard refuses', (tester) async {
      _clipboard(tester, fails: true);
      await _open(tester);
      await _tap(tester, find.byKey(const Key('account-share')));
      await _tap(tester, find.byKey(const Key('roster-copy-code')));
      final text = tester.widget<SelectableText>(
        find.byKey(const Key('account-copy-manual')),
      );
      expect(decodeRosterCode(text.data!).operators, isNotEmpty);
    });

    testWidgets('a link opens the roster by itself', (tester) async {
      final userData =
          await _open(tester, location: sharedRosterLocation(_code));
      expect(find.byKey(const Key('shared-roster-notice')), findsOneWidget);
      // The own account is not mixed in.
      expect(find.text('박사#1234'), findsNothing);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('shared-operator-char_103_angel')),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      await _tap(
        tester,
        find.byKey(const ValueKey('shared-operator-char_103_angel')),
      );
      expect(toolTopLocation(tester), '/operators/char_103_angel');
      toolRouter(tester).pop();
      await tester.pumpAndSettle();
      await tester.drag(
        find.byType(CustomScrollView).last,
        const Offset(0, 5000),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(const Key('shared-roster-back')));
      expect(toolLocation(tester), '/account');
      expect(find.text('박사#1234'), findsOneWidget);
      expect(userData.data.account!.uid, '12345678');
      expect(userData.data.toolState, isEmpty);
    });

    testWidgets('a roster of another server says so', (tester) async {
      await _open(
        tester,
        location: sharedRosterLocation(_code),
        region: RegionCode.en,
      );
      expect(find.textContaining('EN'), findsWidgets);
      expect(find.textContaining('KR'), findsWidgets);
      expect(
        find.text(
          const NexusI18n(RegionCode.en).t('account.summary.otherRegion', {
            'account': 'KR',
            'region': 'EN',
          }),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a broken code is explained', (tester) async {
      await _open(tester, location: sharedRosterLocation('r1.abc'));
      expect(find.byKey(const Key('shared-roster-error')), findsOneWidget);
      expect(find.textContaining('잘렸거나'), findsOneWidget);
      await _tap(tester, find.byKey(const Key('shared-roster-back')));
      expect(find.text('박사#1234'), findsOneWidget);
    });

    testWidgets('a pasted text without a roster is refused in place',
        (tester) async {
      await _open(tester);
      final field = _in(const Key('roster-paste'), find.byType(TextField));
      for (final (text, message) in [
        ('안녕하세요', '잘렸거나'),
        (encodeShareCode(kind: 'r', version: 9, payload: [1]), '더 새로운 버전'),
        (_code.substring(0, _code.length ~/ 2), '잘렸거나'),
      ]) {
        await tester.ensureVisible(field);
        await tester.enterText(field, text);
        await _tap(tester, find.byKey(const Key('roster-open')));
        expect(find.textContaining(message), findsOneWidget, reason: text);
        expect(toolLocation(tester), '/account');
      }
    });
  });

  testWidgets('a cancelled or failed export says no word of success',
      (tester) async {
    final export = FakeImageExportService(accept: false);
    await _open(
      tester,
      overrides: [imageExportServiceProvider.overrideWithValue(export)],
    );
    await _tap(tester, find.byKey(const Key('account-export')));
    Future<void> save() async {
      await tester.tap(find.byKey(const Key('account-export-save')));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)),
      );
      await tester.pumpAndSettle();
    }

    await save();
    expect(export.saved, hasLength(1));
    expect(find.text('이미지를 저장했습니다.'), findsNothing);
    export.error = StateError('disk');
    await save();
    expect(find.text('이미지를 저장하지 못했습니다.'), findsOneWidget);
    await _toastGone(tester);
  });

  testWidgets('says when the account is on another server', (tester) async {
    await _open(tester, region: RegionCode.jp);
    expect(find.byKey(const Key('account-other-region')), findsOneWidget);
  });

  testWidgets('without data of the region the account still shows',
      (tester) async {
    await _open(tester, cache: MemoryRegionCacheRepository());
    expect(find.text('박사#1234'), findsOneWidget);
    expect(find.text('이 서버의 데이터가 아직 없습니다.'), findsOneWidget);
    expect(find.text('다시 시도'), findsOneWidget);
    expect(find.byKey(const Key('account-six-star-ring')), findsNothing);
  });
}
