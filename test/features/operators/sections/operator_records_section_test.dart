import 'dart:async';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/stories.dart';
import 'package:arknight_nexus/features/operators/operators_common.dart';
import 'package:arknight_nexus/features/operators/sections/operator_records_section.dart';
import 'package:arknight_nexus/features/stories/stories_providers.dart';
import 'package:arknight_nexus/features/stories/stories_tool.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/normalizers/packs/operator_extras_pack.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_pack_service.dart';
import '../../../support/tool_test_support.dart';
import '../paradox/operator_extras_support.dart';

final _read = find.widgetWithText(RdButton, extrasText('records.read'));

void main() {
  test('the section has its tab', () {
    expect(operatorRecordsSection.id, 'records');
    expect(operatorRecordsSection.available, isTrue);
  });

  for (final (label, size) in extrasSizes) {
    testWidgets('$label: a record has its conditions and opens the reader',
        (tester) async {
      await pumpExtras(
        tester,
        operatorId: 'char_4080_lin',
        tab: 'records',
        size: size,
      );
      expect(find.text('새로운 물결과 낡은 파도'), findsOneWidget);
      expect(find.text('2차 정예화'), findsOneWidget);
      expect(find.text('신뢰도 50%'), findsOneWidget);
      expect(find.textContaining('슬럼가의 규칙은'), findsOneWidget);
      expect(find.byType(UnreleasedBadge), findsNothing);
      expect(tester.takeException(), isNull);

      await tapExtras(tester, _read);
      expect(
        toolTopLocation(tester),
        storyEpisodePath('story_lin_set_1', 'story_lin_1_1'),
      );
    });

    testWidgets('$label: both stories of a set can be read', (tester) async {
      await pumpExtras(
        tester,
        operatorId: 'char_230_savage',
        tab: 'records',
        size: size,
      );
      expect(find.text('2차 정예화 Lv.60'), findsOneWidget);
      expect(find.text('신뢰도 200%'), findsOneWidget);
      expect(_read, findsNWidgets(3));
      expect(
        find.bySemanticsLabel(
          extrasText('records.readNamed', {'name': "자신만의 '스타일' (2/2)"}),
        ),
        findsOneWidget,
      );
      await tapExtras(tester, _read.last);
      expect(
        toolTopLocation(tester),
        storyEpisodePath('story_savage_set_2', 'story_savage_2_2'),
      );
    });

    testWidgets('$label: a record of a region ahead says so', (tester) async {
      await pumpExtras(
        tester,
        operatorId: 'char_476_blkngt',
        tab: 'records',
        size: size,
      );
      final ahead =
          find.byKey(const ValueKey('operator-record-story_blkngt_set_2'));
      expect(
        find.descendant(of: ahead, matching: find.byType(UnreleasedBadge)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: ahead, matching: find.text('미실장 · CN')),
        findsOneWidget,
      );
      // The archive of the region does not have it: nothing to open.
      expect(
        find.descendant(of: ahead, matching: _read),
        findsNothing,
      );
      expect(find.text(extrasText('records.later')), findsOneWidget);
      expect(_read, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a record of a region ahead opens once the archive has it',
      (tester) async {
    await pumpExtras(
      tester,
      operatorId: 'char_4155_talr',
      tab: 'records',
      size: extrasSizes.first.$2,
      stories: StoriesData(
        sets: const [
          StorySet(id: 'story_talr_set_1', kind: StoryKind.record),
        ],
      ),
    );
    expect(find.text(extrasText('records.later')), findsNothing);
    await tapExtras(tester, _read);
    expect(
      toolTopLocation(tester),
      storyEpisodePath('story_talr_set_1', 'story_talr_1_1'),
    );
  });

  testWidgets('a record of a region ahead claims nothing while loading',
      (tester) async {
    final archive = Completer<StoriesData>();
    await pumpExtras(
      tester,
      operatorId: 'char_4155_talr',
      tab: 'records',
      size: extrasSizes.first.$2,
      overrides: [
        storiesDataOfProvider.overrideWith((ref, region) => archive.future),
      ],
    );
    expect(find.byType(UnreleasedBadge), findsWidgets);
    expect(find.text(extrasText('records.later')), findsNothing);
    expect(find.byType(ToolFailureView), findsNothing);
    expect(_read, findsNothing);

    archive.complete(StoriesData());
    await tester.pumpAndSettle();
    expect(find.text(extrasText('records.later')), findsOneWidget);
  });

  testWidgets('a failed archive can be loaded again for a record ahead',
      (tester) async {
    var loads = 0;
    await pumpExtras(
      tester,
      operatorId: 'char_4155_talr',
      tab: 'records',
      size: extrasSizes.first.$2,
      overrides: [
        storiesDataOfProvider.overrideWith((ref, region) async {
          if (++loads == 1) {
            throw const NetworkFailure('offline');
          }
          return StoriesData(
            sets: const [
              StorySet(id: 'story_talr_set_1', kind: StoryKind.record),
            ],
          );
        }),
      ],
    );
    expect(find.text(extrasText('records.later')), findsNothing);
    expect(find.byType(ToolFailureView), findsOneWidget);
    expect(_read, findsNothing);
    expect(tester.takeException(), isNull);

    await tapExtras(
      tester,
      find.text(NexusI18n(RegionCode.kr).t('kit.retry')),
    );
    expect(loads, 2);
    expect(find.byType(ToolFailureView), findsNothing);
    expect(_read, findsOneWidget);
  });

  testWidgets('without unreleased content only the own records are there',
      (tester) async {
    await pumpExtras(
      tester,
      operatorId: 'char_476_blkngt',
      tab: 'records',
      size: extrasSizes.first.$2,
      includeUnreleased: false,
    );
    expect(find.byType(UnreleasedBadge), findsNothing);
    expect(_read, findsOneWidget);
  });

  testWidgets('an operator with none but unreleased records has none then',
      (tester) async {
    await pumpExtras(
      tester,
      operatorId: 'char_4155_talr',
      tab: 'records',
      size: extrasSizes.first.$2,
      includeUnreleased: false,
    );
    expect(find.text(extrasText('records.empty')), findsOneWidget);
  });

  testWidgets('without the stories tool a record has no button',
      (tester) async {
    await pumpExtras(
      tester,
      operatorId: 'char_4080_lin',
      tab: 'records',
      size: extrasSizes.first.$2,
      reader: false,
    );
    expect(find.text('새로운 물결과 낡은 파도'), findsOneWidget);
    expect(_read, findsNothing);
  });

  testWidgets('an operator without records says so', (tester) async {
    await pumpExtras(
      tester,
      operatorId: 'char_002_amiya',
      tab: 'records',
      size: extrasSizes.first.$2,
    );
    expect(find.text(extrasText('records.empty')), findsOneWidget);
  });

  testWidgets('a region without the pack says that there is no data',
      (tester) async {
    await pumpExtras(
      tester,
      operatorId: 'char_4080_lin',
      tab: 'records',
      size: extrasSizes.first.$2,
      packs: FakePackService(),
    );
    expect(find.text(extrasText('extras.noData')), findsOneWidget);
  });

  testWidgets('a failed load can be retried', (tester) async {
    final packs = extrasPacks()
      ..fail(
        RegionCode.kr,
        operatorExtrasPack.id,
        PackUnavailableReason.network,
      );
    await pumpExtras(
      tester,
      operatorId: 'char_4080_lin',
      tab: 'records',
      size: extrasSizes.first.$2,
      packs: packs,
    );
    expect(find.byType(ToolFailureView), findsOneWidget);
    final before =
        packs.loads.where((key) => key.contains('operator_extras')).length;
    await tapExtras(
      tester,
      find.text(NexusI18n(RegionCode.kr).t('kit.retry')),
    );
    expect(
      packs.loads.where((key) => key.contains('operator_extras')).length,
      before + 1,
    );
  });

  testWidgets('a form of an operator shows what the operator has',
      (tester) async {
    await pumpFormSection(
      tester,
      operatorRecordsSection,
      packs: extrasPacks(),
    );
    expect(
      find.text(extrasText('extras.form', {'name': '아미야'})),
      findsOneWidget,
    );
    expect(find.text(extrasText('records.empty')), findsOneWidget);
  });
}
