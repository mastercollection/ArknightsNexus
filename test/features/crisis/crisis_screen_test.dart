import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/features/crisis/crisis_tool.dart';
import 'package:arknight_nexus/features/operators/operators_common.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/tool_test_support.dart';
import 'crisis_test_support.dart';

void main() {
  const kr = NexusI18n(RegionCode.kr);
  const tw = NexusI18n(RegionCode.tw);

  test('the tool is in the hub', () => expect(crisisTool.available, isTrue));

  for (final (label, size) in crisisSizes) {
    testWidgets('$label lists the seasons and opens a stage', (tester) async {
      await pumpCrisis(tester, size: size);

      expect(
        tester.getTopLeft(find.text(kr.t('crisis.season', {'number': 2}))).dy,
        lessThan(
          tester
              .getTopLeft(
                find.text(
                  kr.t('crisis.season', {'number': 1}),
                  skipOffstage: false,
                ),
              )
              .dy,
        ),
      );
      // The text is CN's, the season is not called unreleased.
      expect(
        find.text(kr.t('crisis.source', {'source': 'CN'})),
        findsNWidgets(2),
      );
      expect(find.byType(UnreleasedBadge), findsNothing);
      expect(
        find.text(kr.t('crisis.season.start', {'date': 'CN 2025-08-28'})),
        findsOneWidget,
      );
      expect(
        find.text(kr.t('crisis.medal.season', {'count': 4, 'score': 15})),
        findsNWidgets(2),
      );
      expect(find.text('7-18 애국자의 죽음'), findsOneWidget);
      // Without the stage in the list, its code alone.
      expect(find.text('M8-8'), findsOneWidget);

      final tile = crisisKey('crisis-stage-$crisisFirstStage');
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(toolTopLocation(tester), crisisStagePath(crisisFirstStage));
      expect(tester.takeException(), isNull);
    });

    testWidgets('$label says when the pack cannot be loaded', (tester) async {
      final packs = crisisPacks(RegionCode.kr)
        ..fail(RegionCode.kr, 'crisis', PackUnavailableReason.network);
      await pumpCrisis(tester, size: size, packs: packs);
      expect(find.byType(ToolFailureView), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('an unreleased season has its badge', (tester) async {
    await pumpCrisis(tester, size: crisisSizes.last.$2, region: RegionCode.tw);
    expect(find.byType(UnreleasedBadge), findsOneWidget);
    expect(find.text(tw.t('crisis.source', {'source': 'CN'})), findsNothing);
    // The region's own season has a date without a region.
    expect(
      find.text(tw.t('crisis.season.start', {'date': '2026-02-26'})),
      findsOneWidget,
    );
  });

  testWidgets('an unreleased season is only in a link when it is not wanted',
      (tester) async {
    await pumpCrisis(
      tester,
      size: crisisSizes.last.$2,
      region: RegionCode.tw,
      includeUnreleased: false,
    );
    expect(find.text(tw.t('crisis.season', {'number': 2})), findsNothing);
    expect(find.text(tw.t('crisis.season', {'number': 1})), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await pumpCrisis(
      tester,
      size: crisisSizes.last.$2,
      region: RegionCode.tw,
      includeUnreleased: false,
      location: crisisStagePath('level_recalrune_02-01'),
    );
    expect(find.byType(UnreleasedBadge), findsOneWidget);
  });

  testWidgets('texts from CN stay without unreleased content', (tester) async {
    await pumpCrisis(
      tester,
      size: crisisSizes.last.$2,
      includeUnreleased: false,
    );
    expect(
      find.text(kr.t('crisis.source', {'source': 'CN'})),
      findsNWidgets(2),
    );
  });

  for (final (label, size) in crisisSizes) {
    testWidgets('$label opens at the season of its address', (tester) async {
      final first = find.text(
        kr.t('crisis.season', {'number': 1}),
        skipOffstage: false,
      );
      await pumpCrisis(tester, size: size);
      expect(tester.getTopLeft(first).dy, greaterThan(size.height / 2));

      await tester.pumpWidget(const SizedBox());
      await pumpCrisis(
        tester,
        size: size,
        location: crisisSeasonPath('recalRune_season_1'),
      );
      expect(tester.getTopLeft(first).dy, inInclusiveRange(0, size.height / 2));
      expect(first.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a season the list does not have leaves it at the top',
      (tester) async {
    await pumpCrisis(
      tester,
      size: crisisSizes.first.$2,
      location: crisisSeasonPath('nope'),
    );
    expect(
      find.text(kr.t('crisis.season', {'number': 2})).hitTestable(),
      findsOneWidget,
    );
  });
}
