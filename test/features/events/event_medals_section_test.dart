import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/medals.dart';
import 'package:arknight_nexus/features/events/event_medals_section.dart';
import 'package:arknight_nexus/features/events/events_tool.dart';
import 'package:arknight_nexus/features/medals/medals_providers.dart';
import 'package:arknight_nexus/features/medals/medals_tool.dart';
import 'package:arknight_nexus/features/medals/medals_widgets.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/services/normalizers/packs/medals_pack.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/fake_pack_service.dart';
import '../../support/tool_test_support.dart';
import '../medals/medals_test_support.dart';
import 'events_test_support.dart';

/// The section alone, the way the event page asks for it.
class _Host extends ConsumerWidget {
  const _Host(this.eventId);

  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Material(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: EventMedalsSection.maybeOf(ref, eventId) ??
              const Text('no section'),
        ),
      );
}

Future<void> _pump(
  WidgetTester tester,
  String eventId, {
  Size size = medalsPhone,
  bool includeUnreleased = true,
  bool medalsOffered = true,
  FakePackService? packs,
}) {
  return pumpTool(
    tester,
    tool: NexusTool(
      id: 'host',
      slug: 'host',
      group: NexusToolGroup.reference,
      icon: Icons.home,
      available: true,
      routes: (page) => [
        GoRoute(
          path: '/tools/host',
          pageBuilder: (context, state) => page(state, _Host(eventId)),
        ),
      ],
    ),
    otherTools: [if (medalsOffered) medalsTool],
    size: size,
    overrides: [
      packServiceProvider.overrideWithValue(packs ?? medalsFakePacks()),
      medalsClockProvider.overrideWithValue(medalsTestNow),
      includeUnreleasedProvider.overrideWithValue(includeUnreleased),
    ],
  );
}

final _section = find.byType(EventMedalsSection);
final _none = find.text('no section');

void main() {
  for (final (name, size, shown) in [
    ('phone', medalsPhone, 4),
    ('desktop', medalsDesktop, 11),
  ]) {
    testWidgets('one row of the set on a $name, then its conditions',
        (tester) async {
      await _pump(tester, 'act43side', size: size);
      expect(_section, findsOneWidget);
      expect(find.text('붉게 물든 벨벳 훈장 세트'), findsOneWidget);
      // With the advanced one, which the table lists nowhere.
      expect(find.text('11'), findsOneWidget);
      expect(find.byType(MedalTile), findsNothing);
      expect(find.byType(MedalIcon), findsNWidgets(shown));
      expect(
        find.byKey(const Key('event-medals-more')),
        shown == 11 ? findsNothing : findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('event-medals-toggle')));
      await tester.pumpAndSettle();
      expect(find.byType(MedalTile), findsNWidgets(11));
      expectTilesWhole(tester);
      await tester.tap(find.byKey(const Key('event-medals-toggle')));
      await tester.pumpAndSettle();
      expect(find.byType(MedalTile), findsNothing);
    });
  }

  testWidgets('a rerun has the same set', (tester) async {
    await _pump(tester, 'act43sre');
    expect(find.text('붉게 물든 벨벳 훈장 세트'), findsOneWidget);
  });

  testWidgets('what does not fit opens the section', (tester) async {
    await _pump(tester, 'act43side');
    await tester.tap(find.byKey(const Key('event-medals-more')));
    await tester.pumpAndSettle();
    expect(find.byType(MedalTile), findsNWidgets(11));
  });

  testWidgets('a medal opens its sheet, the button the set', (tester) async {
    await _pump(tester, 'act43side');
    await tester.tap(
      find.byKey(const ValueKey('event-medal-medal_activity_43side_02')),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('오퍼레이터 미스 크리스틴 획득'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('event-medals-toggle')));
    await tester.pumpAndSettle();
    final button = find.byKey(const Key('event-medals-set'));
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.textContaining('랭크우드 촬영장에서'), findsOneWidget);
  });

  testWidgets('no link without the medals tool', (tester) async {
    await _pump(tester, 'act43side', medalsOffered: false);
    await tester.tap(find.byKey(const Key('event-medals-toggle')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('event-medals-set')), findsNothing);
  });

  testWidgets('an event without a set has no section', (tester) async {
    // It gives two medals by themselves.
    await _pump(tester, 'act21mini');
    expect(_none, findsOneWidget);
  });

  testWidgets('an event ahead has its set', (tester) async {
    await _pump(tester, 'act55side');
    expect(find.text('时间啊，向前！蚀刻章套组'), findsOneWidget);
  });

  testWidgets('unless the user leaves it out', (tester) async {
    await _pump(tester, 'act55side', includeUnreleased: false);
    expect(_none, findsOneWidget);
  });

  testWidgets('no section where the pack is not published', (tester) async {
    await _pump(tester, 'act43side', packs: FakePackService());
    expect(_none, findsOneWidget);
  });

  testWidgets('a failure shows and can be tried again', (tester) async {
    final packs = OfflineMedalsPacks();
    await _pump(tester, 'act43side', packs: packs);
    expect(_section, findsOneWidget);
    final retry = find.text(medalsTestI18n.t('kit.retry'));
    expect(retry, findsOneWidget);
    packs.isOffline = false;
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(retry, findsNothing);
    expect(find.text('붉게 물든 벨벳 훈장 세트'), findsOneWidget);
  });

  group('on the page of an event', () {
    /// A set for a released event and one for an upcoming one.
    final data = MedalsData(
      types: const [MedalType(id: 'page', name: '이벤트 훈장')],
      sets: const [
        MedalSet(
          id: 'own',
          typeId: 'page',
          name: '설산 훈장 세트',
          medalIds: ['a'],
          eventIds: ['act46side'],
        ),
        MedalSet(
          id: 'ahead',
          typeId: 'page',
          name: '酸橙蚀刻章套组',
          medalIds: ['b'],
          eventIds: ['act53side'],
          unreleasedSource: 'cn',
        ),
      ],
      medals: const [
        Medal(id: 'a', name: 'A', typeId: 'page', setId: 'own'),
        Medal(
          id: 'b',
          name: 'B',
          typeId: 'page',
          setId: 'ahead',
          unreleasedSource: 'cn',
        ),
      ],
    );

    Future<void> open(WidgetTester tester, String eventId, Size size) =>
        pumpTool(
          tester,
          tool: eventsTool,
          otherTools: [medalsTool],
          location: eventPath(eventId),
          size: size,
          overrides: [
            packServiceProvider.overrideWithValue(
              eventsFakePacks()..put(RegionCode.kr, medalsPack, data),
            ),
          ],
        );

    for (final size in [medalsPhone, medalsDesktop]) {
      testWidgets('that the region had, $size', (tester) async {
        await open(tester, 'act46side', size);
        await tester.scrollUntilVisible(
          _section,
          400,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('설산 훈장 세트'), findsOneWidget);
      });

      testWidgets('that is to come, $size', (tester) async {
        await open(tester, 'act53side', size);
        expect(find.text('酸橙蚀刻章套组'), findsOneWidget);
      });
    }

    testWidgets('that has no set', (tester) async {
      await open(tester, 'act13sre', medalsDesktop);
      expect(_section, findsNothing);
    });
  });
}
