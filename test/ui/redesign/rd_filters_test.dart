import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const _i18n = NexusI18n(RegionCode.en);

const _options = [
  RdFacetOption(value: 'guard', label: 'Guard', count: 12),
  RdFacetOption(value: 'caster', label: 'Caster', count: 3),
  RdFacetOption(value: 'medic', label: 'Medic', count: 0),
];

/// Facet chips over a selection the test can read back.
class _FacetHarness extends StatefulWidget {
  const _FacetHarness({
    required this.changes,
    this.single = false,
    this.compact = false,
    this.initial = const {},
  });

  final List<Set<String>> changes;
  final bool single;
  final bool compact;
  final Set<String> initial;

  @override
  State<_FacetHarness> createState() => _FacetHarnessState();
}

class _FacetHarnessState extends State<_FacetHarness> {
  late Set<String> _selected = widget.initial;

  @override
  Widget build(BuildContext context) {
    return RdFacetChips<String>(
      compact: widget.compact,
      facet: RdFacet(
        label: 'Class',
        options: _options,
        selected: _selected,
        single: widget.single,
        onChanged: (next) {
          widget.changes.add(next);
          setState(() => _selected = next);
        },
      ),
    );
  }
}

Future<void> _pump(WidgetTester tester, Widget child) {
  return tester.pumpWidget(
    MaterialApp(home: Scaffold(body: Center(child: child))),
  );
}

RdChip _chip(WidgetTester tester, String label) =>
    tester.widget<RdChip>(find.widgetWithText(RdChip, label));

void _setWindow(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  group('RdChip', () {
    const long = 'Reduces the redeployment time of every operator on the field';

    RenderParagraph paragraph(WidgetTester tester, String text) =>
        tester.renderObject<RenderParagraph>(find.text(text));

    testWidgets('a short chip is as wide as its label and padding',
        (tester) async {
      await _pump(
        tester,
        const SizedBox(
          width: 300,
          child: Align(
            alignment: Alignment.centerLeft,
            child: RdChip(label: 'Guard', trailing: Text('12')),
          ),
        ),
      );

      final label = paragraph(tester, 'Guard');
      expect(label.didExceedMaxLines, isFalse);
      expect(label.size.width, label.getMaxIntrinsicWidth(double.infinity));
      // 12 px padding on each side and 6 px before the trailing count.
      expect(
        tester.getSize(find.byType(RdChip)).width,
        label.size.width + tester.getSize(find.text('12')).width + 30,
      );
    });

    testWidgets('a label wider than its parent ends in an ellipsis',
        (tester) async {
      await _pump(
        tester,
        const SizedBox(
          width: 160,
          child: Align(
            alignment: Alignment.centerLeft,
            child: RdChip(label: long, trailing: Text('12')),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(RdChip)).width, 160);
      expect(tester.getSize(find.byType(RdChip)).height, 36);
      final label = paragraph(tester, long);
      expect(label.didExceedMaxLines, isTrue);
      expect(
        tester.widget<Text>(find.text(long)).overflow,
        TextOverflow.ellipsis,
      );
      // The count keeps its place at the end of the chip.
      expect(
        tester.getTopRight(find.text('12')).dx,
        tester.getTopRight(find.byType(RdChip)).dx - 12,
      );
    });

    testWidgets('a facet option wider than the panel stays inside it',
        (tester) async {
      await _pump(
        tester,
        SizedBox(
          width: 160,
          child: RdFacetChips<String>(
            facet: RdFacet(
              label: 'Trait',
              options: const [
                RdFacetOption(value: 'long', label: long, count: 3),
                RdFacetOption(value: 'short', label: 'Slow', count: 1),
              ],
              selected: const {},
              onChanged: (_) {},
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.widgetWithText(RdChip, long)).width, 160);
      expect(
        tester.getSize(find.widgetWithText(RdChip, 'Slow')).width,
        lessThan(160),
      );
    });

    testWidgets('keeps its full label in a row without a width limit',
        (tester) async {
      await _pump(
        tester,
        const SizedBox(
          width: 160,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                RdChip(label: long),
                SizedBox(width: 8),
                RdChip(label: 'Guard'),
              ],
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      final label = paragraph(tester, long);
      expect(label.didExceedMaxLines, isFalse);
      expect(label.size.width, label.getMaxIntrinsicWidth(double.infinity));
      expect(
        tester.getSize(find.widgetWithText(RdChip, long)).width,
        greaterThan(160),
      );
    });
  });

  group('RdFacetChips', () {
    testWidgets('a tap toggles membership of a multi-select facet',
        (tester) async {
      final changes = <Set<String>>[];
      const initial = <String>{};
      await _pump(tester, _FacetHarness(changes: changes));

      await tester.tap(find.text('Guard'));
      await tester.pump();
      await tester.tap(find.text('Caster'));
      await tester.pump();
      expect(changes.last, {'guard', 'caster'});
      expect(_chip(tester, 'Guard').selected, isTrue);
      expect(_chip(tester, 'Caster').selected, isTrue);
      expect(_chip(tester, 'Medic').selected, isFalse);

      await tester.tap(find.text('Guard'));
      await tester.pump();
      expect(changes.last, {'caster'});
      expect(_chip(tester, 'Guard').selected, isFalse);
      // Each change is a new set; the one handed in is left alone.
      expect(initial, isEmpty);
      expect(changes[0], {'guard'});
      expect(changes[1], {'guard', 'caster'});
    });

    testWidgets('a single facet replaces its selection', (tester) async {
      final changes = <Set<String>>[];
      await _pump(tester, _FacetHarness(changes: changes, single: true));

      await tester.tap(find.text('Guard'));
      await tester.pump();
      await tester.tap(find.text('Caster'));
      await tester.pump();

      expect(changes, [
        {'guard'},
        {'caster'},
      ]);
      expect(_chip(tester, 'Guard').selected, isFalse);
      expect(_chip(tester, 'Caster').selected, isTrue);
    });

    testWidgets('a tap on the selected chip of a single facet clears it',
        (tester) async {
      final changes = <Set<String>>[];
      await _pump(
        tester,
        _FacetHarness(changes: changes, single: true, initial: const {'guard'}),
      );

      await tester.tap(find.text('Guard'));
      await tester.pump();

      expect(changes.single, isEmpty);
      expect(_chip(tester, 'Guard').selected, isFalse);
    });

    testWidgets('shows the heading and the counts', (tester) async {
      await _pump(tester, _FacetHarness(changes: []));

      expect(find.text('Class'), findsOneWidget);
      expect(
        find.descendant(
          of: find.widgetWithText(RdChip, 'Guard'),
          matching: find.text('12'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.widgetWithText(RdChip, 'Caster'),
          matching: find.text('3'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('an option without a count has no trailing text',
        (tester) async {
      await _pump(
        tester,
        RdFacetChips<int>(
          facet: RdFacet(
            label: '',
            options: const [RdFacetOption(value: 6, label: '6★')],
            selected: const {},
            onChanged: (_) {},
          ),
        ),
      );

      expect(_chip(tester, '6★').trailing, isNull);
      // An empty label gives no heading: the chips alone.
      expect(find.byType(Text), findsOneWidget);
    });

    testWidgets('dims an option with no matches but keeps it usable',
        (tester) async {
      final changes = <Set<String>>[];
      await _pump(tester, _FacetHarness(changes: changes));

      Finder dimmed(String label) => find.ancestor(
            of: find.widgetWithText(RdChip, label),
            matching: find.byWidgetPredicate(
              (widget) => widget is Opacity && widget.opacity < 1,
            ),
          );
      expect(find.text('Medic'), findsOneWidget);
      expect(dimmed('Medic'), findsOneWidget);
      expect(dimmed('Guard'), findsNothing);

      await tester.tap(find.text('Medic'));
      await tester.pump();
      expect(changes.single, {'medic'});
      // Selected, it is shown in full so it can be found and cleared.
      expect(dimmed('Medic'), findsNothing);
    });

    testWidgets('compact chips are 32 px high', (tester) async {
      await _pump(tester, _FacetHarness(changes: [], compact: true));
      expect(_chip(tester, 'Guard').height, 32);

      await _pump(tester, _FacetHarness(changes: []));
      expect(_chip(tester, 'Guard').height, 36);
    });

    testWidgets('wraps its chips in a narrow column', (tester) async {
      await _pump(
        tester,
        SizedBox(width: 160, child: _FacetHarness(changes: [])),
      );

      expect(tester.takeException(), isNull);
      expect(
        tester.getTopLeft(find.widgetWithText(RdChip, 'Medic')).dy,
        greaterThan(tester.getTopLeft(find.widgetWithText(RdChip, 'Guard')).dy),
      );
    });
  });

  group('RdFilterPanel', () {
    Widget panel({VoidCallback? onReset, int activeCount = 0}) {
      return SizedBox(
        width: RdFilterPanel.sideWidth,
        height: 400,
        child: RdFilterPanel(
          resetLabel: 'Reset',
          onReset: onReset,
          activeCount: activeCount,
          children: [
            for (var i = 0; i < 12; i++)
              SizedBox(height: 60, child: Text('group $i')),
          ],
        ),
      );
    }

    RdButton resetButton(WidgetTester tester) =>
        tester.widget<RdButton>(find.widgetWithText(RdButton, 'Reset'));

    testWidgets('reset calls back when filters are active', (tester) async {
      var resets = 0;
      await _pump(tester, panel(onReset: () => resets++, activeCount: 2));

      expect(resetButton(tester).onPressed, isNotNull);
      await tester.tap(find.text('Reset'));
      await tester.pump();

      expect(resets, 1);
    });

    testWidgets('reset is disabled when nothing is active', (tester) async {
      var resets = 0;
      await _pump(tester, panel(onReset: () => resets++));

      expect(resetButton(tester).onPressed, isNull);
      await tester.tap(find.text('Reset'));
      await tester.pump();
      expect(resets, 0);
    });

    testWidgets('reset is disabled without a callback', (tester) async {
      await _pump(tester, panel(activeCount: 3));

      expect(resetButton(tester).onPressed, isNull);
    });

    testWidgets('scrolls its groups and keeps the reset row in view',
        (tester) async {
      await _pump(tester, panel(onReset: () {}, activeCount: 1));
      expect(tester.takeException(), isNull);
      final reset = tester.getRect(find.widgetWithText(RdButton, 'Reset'));

      await tester.drag(find.text('group 1'), const Offset(0, -400));
      await tester.pumpAndSettle();

      expect(tester.getRect(find.widgetWithText(RdButton, 'Reset')), reset);
      expect(
        tester.getRect(find.text('group 0')).bottom,
        lessThan(tester.getRect(find.byType(RdFilterPanel)).top),
      );
    });

    testWidgets('lays out inside another scroll view', (tester) async {
      await _pump(
        tester,
        SingleChildScrollView(
          child: RdFilterPanel(
            resetLabel: 'Reset',
            children: [
              for (var i = 0; i < 3; i++)
                SizedBox(height: 60, child: Text('group $i')),
            ],
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('group 2'), findsOneWidget);
      expect(find.text('Reset'), findsOneWidget);
    });
  });

  group('showRdFilterSheet', () {
    /// A page whose button opens a sheet with one facet; the sheet follows
    /// the selection through [selection].
    Widget page(ValueNotifier<Set<String>> selection) {
      return MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showRdFilterSheet(
                context,
                title: _i18n.t('kit.filter.title'),
                builder: (context) => ValueListenableBuilder<Set<String>>(
                  valueListenable: selection,
                  builder: (context, selected, _) => RdFilterPanel(
                    resetLabel: _i18n.t('kit.filter.reset'),
                    activeCount: selected.length,
                    onReset: () => selection.value = {},
                    children: [
                      RdFacetChips<String>(
                        facet: RdFacet(
                          label: 'Class',
                          options: _options,
                          selected: selected,
                          onChanged: (next) => selection.value = next,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              child: const Text('filters'),
            ),
          ),
        ),
      );
    }

    for (final size in const [Size(390, 844), Size(1440, 900)]) {
      testWidgets('filters and resets at ${size.width.toInt()} wide',
          (tester) async {
        _setWindow(tester, size);
        final selection = ValueNotifier<Set<String>>({});
        addTearDown(selection.dispose);
        await tester.pumpWidget(page(selection));

        await tester.tap(find.text('filters'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Filters'), findsOneWidget);
        expect(
          find.byType(BottomSheet),
          size.width < RdBreakpoints.medium ? findsOneWidget : findsNothing,
        );

        await tester.tap(find.text('Guard'));
        await tester.pumpAndSettle();
        expect(selection.value, {'guard'});
        expect(_chip(tester, 'Guard').selected, isTrue);

        await tester.tap(find.text('Reset'));
        await tester.pumpAndSettle();
        expect(selection.value, isEmpty);
        expect(_chip(tester, 'Guard').selected, isFalse);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Filters'), findsNothing);
        expect(find.text('filters'), findsOneWidget);
      });
    }
  });

  group('RdCountdownChip', () {
    final until = DateTime.utc(2026, 12, 25, 12);

    Future<void> pumpAt(
      WidgetTester tester,
      Duration left, {
      NexusI18n i18n = _i18n,
      String? prefix,
      String? endedLabel,
    }) {
      return _pump(
        tester,
        RdCountdownChip(
          until: until,
          i18n: i18n,
          prefix: prefix,
          endedLabel: endedLabel,
          now: () => until.subtract(left),
        ),
      );
    }

    testWidgets('shows days and hours, hours and minutes, or minutes',
        (tester) async {
      await pumpAt(tester, const Duration(days: 3, hours: 4, minutes: 20));
      expect(find.text('3d 4h'), findsOneWidget);

      await pumpAt(tester, const Duration(hours: 4, minutes: 12));
      expect(find.text('4h 12m'), findsOneWidget);

      await pumpAt(tester, const Duration(minutes: 12));
      expect(find.text('12m'), findsOneWidget);
      expect(find.byType(RdPill), findsOneWidget);
    });

    testWidgets('counts a started minute as a whole one', (tester) async {
      await pumpAt(tester, const Duration(hours: 4, minutes: 11, seconds: 1));
      expect(find.text('4h 12m'), findsOneWidget);

      await pumpAt(tester, const Duration(seconds: 20));
      expect(find.text('1m'), findsOneWidget);

      await pumpAt(tester, const Duration(hours: 23, minutes: 59, seconds: 30));
      expect(find.text('1d 0h'), findsOneWidget);
    });

    testWidgets('shows the ended label at and after the end', (tester) async {
      await pumpAt(tester, Duration.zero);
      expect(find.text('Ended'), findsOneWidget);

      await pumpAt(tester, const Duration(hours: -5), prefix: 'Ends in');
      expect(find.text('Ended'), findsOneWidget);

      await pumpAt(tester, const Duration(minutes: -1), endedLabel: 'Closed');
      expect(find.text('Closed'), findsOneWidget);
      expect(find.text('Ended'), findsNothing);
    });

    testWidgets('puts the prefix before the time left', (tester) async {
      await pumpAt(
        tester,
        const Duration(hours: 2, minutes: 5),
        prefix: 'Ends in',
      );

      expect(find.text('Ends in 2h 5m'), findsOneWidget);
    });

    testWidgets('reads the strings of the region', (tester) async {
      await pumpAt(
        tester,
        const Duration(days: 1, hours: 2),
        i18n: const NexusI18n(RegionCode.kr),
      );
      expect(find.text('1일 2시간'), findsOneWidget);

      await pumpAt(
        tester,
        const Duration(hours: -1),
        i18n: const NexusI18n(RegionCode.jp),
      );
      expect(find.text('終了'), findsOneWidget);
    });

    testWidgets('ticks once a minute and then ends', (tester) async {
      var clock = until.subtract(const Duration(minutes: 2, seconds: 30));
      var reads = 0;
      DateTime now() {
        reads++;
        return clock;
      }

      Future<void> advance(Duration time) async {
        clock = clock.add(time);
        await tester.pump(time);
      }

      await _pump(
        tester,
        RdCountdownChip(until: until, i18n: _i18n, now: now),
      );
      expect(find.text('3m'), findsOneWidget);

      // The first tick comes when the shown minute changes, not a full
      // minute after the chip appeared.
      await advance(const Duration(seconds: 29));
      expect(find.text('3m'), findsOneWidget);
      await advance(const Duration(seconds: 1));
      expect(find.text('2m'), findsOneWidget);

      await advance(const Duration(seconds: 59));
      expect(find.text('2m'), findsOneWidget);
      await advance(const Duration(seconds: 1));
      expect(find.text('1m'), findsOneWidget);

      await advance(const Duration(minutes: 1));
      expect(find.text('Ended'), findsOneWidget);

      // Nothing is left to wait for once it ended.
      final readsAtEnd = reads;
      await advance(const Duration(minutes: 10));
      expect(reads, readsAtEnd);
      expect(find.text('Ended'), findsOneWidget);
    });

    testWidgets('cancels its timer when it is removed', (tester) async {
      var clock = until.subtract(const Duration(hours: 1));
      var reads = 0;
      DateTime now() {
        reads++;
        return clock;
      }

      await _pump(
        tester,
        RdCountdownChip(until: until, i18n: _i18n, now: now),
      );
      expect(find.text('1h 0m'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      final readsAfterDispose = reads;
      clock = clock.add(const Duration(minutes: 5));
      await tester.pump(const Duration(minutes: 5));

      // The test binding would also fail on a timer left pending.
      expect(reads, readsAfterDispose);
    });

    testWidgets('follows a new end time', (tester) async {
      DateTime now() => until.subtract(const Duration(minutes: 30));
      await _pump(
        tester,
        RdCountdownChip(until: until, i18n: _i18n, now: now),
      );
      expect(find.text('30m'), findsOneWidget);

      await _pump(
        tester,
        RdCountdownChip(
          until: until.add(const Duration(hours: 1)),
          i18n: _i18n,
          now: now,
        ),
      );
      expect(find.text('1h 30m'), findsOneWidget);
    });
  });
}
