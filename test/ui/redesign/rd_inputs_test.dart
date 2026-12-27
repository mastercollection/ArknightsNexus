import 'package:arknight_nexus/app/theme.dart';
import 'package:arknight_nexus/features/account/account_widgets.dart';
import 'package:arknight_nexus/features/sim/sim_dialogs.dart';
import 'package:arknight_nexus/features/skin_planner/skin_planner_widgets.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  double width = 300,
  double textScale = 1,
}) =>
    tester.pumpWidget(
      MaterialApp(
        theme: NexusTheme.dark(),
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: Scaffold(
            body: Center(child: SizedBox(width: width, child: child)),
          ),
        ),
      ),
    );

/// The nodes assistive technology can tap.
List<SemanticsNode> _tapNodes(WidgetTester tester) {
  final nodes = <SemanticsNode>[];
  void visit(SemanticsNode node) {
    if (node.getSemanticsData().hasAction(SemanticsAction.tap)) {
      nodes.add(node);
    }
    if (!node.mergeAllDescendantsIntoThisNode) {
      node.visitChildren((child) {
        visit(child);
        return true;
      });
    }
  }

  visit(
    tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!,
  );
  return nodes;
}

void main() {
  late TextEditingController controller;
  late FocusNode focusNode;

  setUp(() {
    controller = TextEditingController();
    focusNode = FocusNode();
  });
  tearDown(() {
    controller.dispose();
    focusNode.dispose();
  });

  final fields = <String, (Type, Widget Function())>{
    'number field': (
      RdNumberField,
      () => RdNumberField(
            controller: controller,
            focusNode: focusNode,
            semanticLabel: 'Name',
          ),
    ),
    'price field': (
      PlannerAmountField,
      () => PlannerAmountField(
            value: null,
            fallback: '18',
            semanticLabel: 'Name',
            width: 72,
            onChanged: (_) {},
          ),
    ),
    'search field': (
      RdSearchField,
      () => RdSearchField(controller: controller, hintText: 'Name'),
    ),
    'layout name': (
      SimTextField,
      () => SimTextField(
            controller: controller,
            hint: 'Hint',
            label: 'Name',
            height: 44,
            maxLength: 20,
          ),
    ),
    'account field': (
      AccountTextField,
      () => AccountTextField(
            controller: controller,
            height: 44,
            hint: 'Hint',
            semanticLabel: 'Name',
            onSubmitted: (_) {},
          ),
    ),
  };

  for (final MapEntry(key: name, value: (type, build)) in fields.entries) {
    testWidgets('$name: a tap anywhere in the box focuses it', (tester) async {
      await _pump(tester, build(), width: name == 'price field' ? 72 : 300);
      final box = tester.getRect(find.byType(type));
      expect(box.height, greaterThanOrEqualTo(40));
      bool focused() => tester
          .widget<EditableText>(find.byType(EditableText))
          .focusNode
          .hasFocus;
      for (final at in [
        box.centerLeft + const Offset(4, 0),
        box.topCenter + const Offset(0, 3),
        box.bottomCenter - const Offset(0, 3),
        box.topLeft + const Offset(4, 4),
      ]) {
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pump();
        expect(focused(), isFalse);
        await tester.tapAt(at);
        await tester.pump(const Duration(milliseconds: 400));
        expect(focused(), isTrue, reason: '$at in $box');
      }
    });

    testWidgets('$name: the node that is tapped has the name', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, build(), width: name == 'price field' ? 72 : 300);
      final node = _tapNodes(tester).single;
      final data = node.getSemanticsData();
      expect('${data.label} ${data.hint}', contains('Name'));
      expect(data.flagsCollection.isTextField, isTrue);
      expect(node.rect.height, greaterThanOrEqualTo(38));

      tester.binding.renderViews.first.owner!.semanticsOwner!
          .performAction(node.id, SemanticsAction.tap);
      await tester.pump();
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText))
            .focusNode
            .hasFocus,
        isTrue,
      );
      semantics.dispose();
    });
  }

  testWidgets('an empty price field says what stands in it', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, fields['price field']!.$2(), width: 72);
    final data = _tapNodes(tester).single.getSemanticsData();
    expect(data.label, 'Name');
    expect(data.hint, '18');
    semantics.dispose();
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('the text stays in the middle at text size $scale',
        (tester) async {
      controller.text = '12';
      await _pump(
        tester,
        RdNumberField(controller: controller, focusNode: focusNode),
        width: 92,
        textScale: scale,
      );
      final box = tester.getRect(find.byType(RdNumberField));
      final text = tester.getRect(find.byType(EditableText));
      expect(text.center.dy, moreOrLessEquals(box.center.dy, epsilon: 1));
      expect(text.center.dx, moreOrLessEquals(box.center.dx, epsilon: 1));
      expect(box.height, 44);
      expect(tester.takeException(), isNull);
    });
  }
}
