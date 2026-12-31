import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/domain/packs/stories.dart';
import 'package:arknight_nexus/domain/packs/story_cast.dart';
import 'package:arknight_nexus/features/operators/sections/operator_appearances_section.dart';
import 'package:arknight_nexus/features/shared/story_cast.dart';
import 'package:arknight_nexus/features/stories/stories_tool.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/tool_test_support.dart';
import '../paradox/operator_extras_support.dart';

/// Lin speaks in [count] sets, one line more in each than in the one after
/// it, and Amiya in the first two.
StoryCastData _cast(int count) {
  return StoryCastData(
    names: const ['린', '아미야', '???'],
    operators: const {0: 'char_4080_lin', 1: 'char_002_amiya'},
    sets: {
      for (var i = 0; i < count; i++)
        'act$i': {
          'e1': [
            0,
            count - i,
            if (i < 2) ...[1, 1200],
          ],
          'e2': [0, 1],
          'e3': const [2, 50],
        },
    },
  );
}

StoriesData _stories(int count) => StoriesData(
      sets: [
        for (var i = 0; i < count; i++)
          StorySet(
            id: 'act$i',
            kind: i == 0 ? StoryKind.record : StoryKind.mini,
            name: '이야기 $i',
            operatorId: i == 0 ? 'char_4080_lin' : null,
          ),
      ],
    );

final _tiles = find.byWidgetPredicate(
  (widget) =>
      widget.key is ValueKey<String> &&
      (widget.key! as ValueKey<String>)
          .value
          .startsWith('operator-appearance-'),
);

void main() {
  test('the section has its tab', () {
    expect(operatorAppearancesSection.id, 'appearances');
    expect(operatorAppearancesSection.available, isTrue);
  });

  for (final (label, size) in extrasSizes) {
    testWidgets('$label: ten stories by lines, then all, each with its page',
        (tester) async {
      await pumpExtras(
        tester,
        operatorId: 'char_4080_lin',
        tab: 'appearances',
        size: size,
        cast: _cast(12),
        stories: _stories(12),
      );
      expect(find.text(extrasText('appearances.note')), findsOneWidget);
      expect(_tiles, findsNWidgets(10));
      expect(find.text('이야기 0'), findsOneWidget);
      expect(find.text('이야기 10'), findsNothing);
      expect(find.text('오퍼레이터 레코드 · 린'), findsOneWidget);
      expect(find.text('대사 13줄 · 2편'), findsOneWidget);
      expect(tester.takeException(), isNull);

      const all = ValueKey('operator-appearances-all');
      await tapExtras(tester, find.byKey(all));
      expect(_tiles, findsNWidgets(12));
      await tapExtras(tester, find.byKey(all));
      expect(_tiles, findsNWidgets(10));

      await tapExtras(tester, find.text('이야기 1'));
      expect(toolTopLocation(tester), storySetPath('act1'));
    });
  }

  testWidgets('ten and fewer need no button; an unknown set is left out',
      (tester) async {
    await pumpExtras(
      tester,
      operatorId: 'char_4080_lin',
      tab: 'appearances',
      size: extrasSizes.first.$2,
      cast: _cast(5),
      stories: _stories(4),
    );
    expect(_tiles, findsNWidgets(4));
    expect(
      find.byKey(const ValueKey('operator-appearances-all')),
      findsNothing,
    );
  });

  testWidgets('without the stories tool a story is no button', (tester) async {
    await pumpExtras(
      tester,
      operatorId: 'char_4080_lin',
      tab: 'appearances',
      size: extrasSizes.first.$2,
      cast: _cast(1),
      stories: _stories(1),
      reader: false,
    );
    expect(find.text('이야기 0'), findsOneWidget);
    expect(
      find.descendant(of: _tiles, matching: find.byIcon(Icons.chevron_right)),
      findsNothing,
    );
  });

  testWidgets('an operator without lines says so', (tester) async {
    await pumpExtras(
      tester,
      operatorId: 'char_230_savage',
      tab: 'appearances',
      size: extrasSizes.first.$2,
      cast: _cast(2),
    );
    expect(find.text(extrasText('appearances.empty')), findsOneWidget);
  });

  testWidgets('a region without the cast says that there is no data',
      (tester) async {
    await pumpExtras(
      tester,
      operatorId: 'char_4080_lin',
      tab: 'appearances',
      size: extrasSizes.first.$2,
    );
    expect(find.text(extrasText('extras.noData')), findsOneWidget);
  });

  testWidgets('a cast that cannot be loaded can be retried', (tester) async {
    var calls = 0;
    await pumpExtras(
      tester,
      operatorId: 'char_4080_lin',
      tab: 'appearances',
      size: extrasSizes.first.$2,
      stories: _stories(1),
      overrides: [
        storyCastOfProvider.overrideWith((ref, region) async {
          if (calls++ == 0) {
            throw const NetworkFailure('offline');
          }
          return _cast(1);
        }),
      ],
    );
    expect(find.byType(ToolFailureView), findsOneWidget);
    await tapExtras(
      tester,
      find.descendant(
        of: find.byType(ToolFailureView),
        matching: find.byType(RdButton),
      ),
    );
    expect(find.text('이야기 0'), findsOneWidget);
  });

  testWidgets('a form of an operator shows the lines of the operator',
      (tester) async {
    await pumpFormSection(
      tester,
      operatorAppearancesSection,
      packs: extrasPacks(),
      cast: _cast(2),
      stories: _stories(2),
    );
    expect(
      find.text(extrasText('extras.form', {'name': '아미야'})),
      findsOneWidget,
    );
    expect(find.text('대사 1,200줄 · 1편'), findsNWidgets(2));
  });
}
