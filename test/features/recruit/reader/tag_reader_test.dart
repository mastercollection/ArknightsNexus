import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/features/recruit/reader/tag_reader_sheet.dart';
import 'package:arknight_nexus/features/recruit/recruit_providers.dart';
import 'package:arknight_nexus/features/recruit/recruit_screen.dart';
import 'package:arknight_nexus/features/recruit/recruit_tool.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/services/text_recognizer.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/text_fit.dart';
import '../../../support/tool_test_support.dart';
import '../../home/home_test_support.dart';
import '../recruit_fixture.dart';

const _sizes = {'phone': Size(390, 844), 'PC': Size(1440, 900)};

/// A PNG of one pixel.
final _picture = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGA'
  'WjR9awAAAABJRU5ErkJggg==',
);

/// A recogniser that finds [found], one line below the other.
class _FakeRecognizer implements TextRecognizer {
  _FakeRecognizer({
    this.installed = const ['ko'],
    this.found = const [],
    this.clipboard,
    this.gate,
  });

  List<String> installed;
  List<String> found;
  Uint8List? clipboard;

  /// What reading fails with.
  TextRecognizerProblem? problem;

  /// What reading waits for.
  Completer<void>? gate;

  final pictures = <(Uint8List, String)>[];

  @override
  Future<List<String>> languages() async => installed;

  @override
  Future<List<TextLine>> read(Uint8List image, String language) async {
    pictures.add((image, language));
    await gate?.future;
    if (problem case final problem?) {
      throw TextRecognizerException(problem);
    }
    return [
      for (final (index, text) in found.indexed)
        TextLine([
          TextWord(
            text: text,
            left: 0,
            top: index * 40,
            width: 60,
            height: 20,
          ),
        ]),
    ];
  }

  @override
  Future<Uint8List?> clipboardImage() async => clipboard;
}

Future<void> _pump(
  WidgetTester tester,
  Size size,
  TextRecognizer? recognizer, {
  Uint8List? file,
  Future<Uint8List?> Function()? pick,
}) {
  final repository = HomeMemoryUserDataRepository();
  return pumpTool(
    tester,
    tool: recruitTool,
    size: size,
    overrides: [
      recruitDataOfProvider.overrideWith((ref, _) async => recruitFixture),
      operatorServiceProvider.overrideWithValue(
        HomeFakeOperatorService(summaries: recruitFixtureOperators),
      ),
      userDataRepositoryProvider.overrideWithValue(repository),
      userDataServiceProvider.overrideWithValue(UserDataService(repository)),
      textRecognizerProvider.overrideWithValue(recognizer),
      tagPictureFileProvider.overrideWithValue(pick ?? () async => file),
    ],
  );
}

final _open = find.byKey(const Key('tag-reader-open'));
final _pick = find.byKey(const Key('tag-reader-pick'));
final _paste = find.byKey(const Key('tag-reader-paste'));
final _use = find.byKey(const Key('tag-reader-use'));
final _note = find.byKey(const Key('tag-reader-note'));

Finder _tag(int id) => find.byKey(Key('tag-reader-tag-$id'));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

List<int> _selected(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(RecruitScreen)))
        .read(recruitSelectionProvider)
        .tagIds;

/// The ids of the proposed tags that are marked.
List<int> _marked(WidgetTester tester) => [
      for (final chip in tester.widgetList<RdChip>(find.byType(RdChip)))
        if (chip.key case ValueKey(value: final String key)
            when key.startsWith('tag-reader-tag-') && chip.selected)
          int.parse(key.substring('tag-reader-tag-'.length)),
    ];

void main() {
  testWidgets('no recogniser, no button', (tester) async {
    await _pump(tester, _sizes['PC']!, null);
    expect(find.byType(RecruitScreen), findsOneWidget);
    expect(_open, findsNothing);
  });

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    testWidgets('$name: a picture becomes a proposal, then the selection', (
      tester,
    ) async {
      final recognizer = _FakeRecognizer(
        found: ['공개모집', '가드', '디비프', '근거리', '힐링', '코스트+'],
      );
      await _pump(tester, size, recognizer, file: _picture);
      await _tap(tester, _open);
      expect(_use, findsNothing);

      await _tap(tester, _pick);
      expect(recognizer.pictures.single, (_picture, 'ko'));
      expect(_marked(tester), [1, 24, 9, 15, 18]);
      // Nothing happens in the calculator before the user says so.
      expect(_selected(tester), isEmpty);
      // The uncertain one is marked and says what was read.
      expect(
        find.descendant(
          of: _tag(24),
          matching: find.byIcon(Icons.help_outline),
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.help_outline), findsWidgets);
      expect(find.textContaining('디비프'), findsOneWidget);
      expectTextsWhole(tester, find.byType(RdSheetFrame));

      await _tap(tester, _tag(9));
      expect(_marked(tester), [1, 24, 15, 18]);
      await _tap(tester, _use);
      expect(find.byType(RdSheetFrame), findsNothing);
      expect(_selected(tester), [1, 24, 15, 18]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('$name: says which language Windows cannot read', (
      tester,
    ) async {
      final recognizer = _FakeRecognizer(installed: ['en-US']);
      await _pump(tester, size, recognizer);
      await _tap(tester, _open);
      expect(find.byKey(const Key('tag-reader-language')), findsOneWidget);
      expect(find.textContaining('한국어'), findsWidgets);
      expect(_pick, findsNothing);

      // Installed in the meantime.
      recognizer.installed = ['en-US', 'ko'];
      await _tap(tester, find.text('다시 확인'));
      expect(_pick, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the clipboard, by the button and by Ctrl+V', (tester) async {
    final recognizer = _FakeRecognizer(found: ['지원']);
    await _pump(tester, _sizes['PC']!, recognizer);
    await _tap(tester, _open);
    await _tap(tester, _paste);
    expect(find.text('클립보드에 이미지가 없습니다'), findsOneWidget);

    recognizer.clipboard = _picture;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(_note, findsNothing);
    expect(_marked(tester), [16]);
  });

  testWidgets('a new selection replaces the old one', (tester) async {
    await _pump(
      tester,
      _sizes['PC']!,
      _FakeRecognizer(found: ['지원', '로봇']),
      file: _picture,
    );
    await _tap(tester, find.byKey(const Key('recruit-tag-1')));
    expect(_selected(tester), [1]);
    await _tap(tester, _open);
    await _tap(tester, _pick);
    await _tap(tester, _use);
    expect(_selected(tester), [16, 28]);
  });

  testWidgets('of more than five tags the certain ones are marked', (
    tester,
  ) async {
    await _pump(
      tester,
      _sizes['PC']!,
      _FakeRecognizer(found: ['디비프', '가드', '메딕', '지원', '로봇', '소환', '감속']),
      file: _picture,
    );
    await _tap(tester, _open);
    await _tap(tester, _pick);
    expect(_marked(tester), [1, 4, 16, 28, 27]);
    // A sixth is refused until one goes.
    await _tap(tester, _tag(23));
    expect(_marked(tester), hasLength(5));
    await _tap(tester, _tag(1));
    await _tap(tester, _tag(23));
    expect(_marked(tester), [4, 16, 28, 27, 23]);
  });

  testWidgets('with every tag taken out there is nothing to use', (
    tester,
  ) async {
    await _pump(
      tester,
      _sizes['PC']!,
      _FakeRecognizer(found: ['지원']),
      file: _picture,
    );
    await _tap(tester, _open);
    await _tap(tester, _pick);
    await _tap(tester, _tag(16));
    expect(tester.widget<RdButton>(_use).onPressed, isNull);
  });

  testWidgets('pictures without tags, no picture and failures', (tester) async {
    final recognizer = _FakeRecognizer(found: ['공개모집']);
    await _pump(tester, _sizes['phone']!, recognizer, file: _picture);
    await _tap(tester, _open);
    await _tap(tester, _pick);
    expect(find.text('태그를 찾지 못했습니다'), findsOneWidget);

    for (final (problem, title) in const [
      (TextRecognizerProblem.image, '이미지를 열 수 없습니다'),
      (TextRecognizerProblem.clipboard, '클립보드를 읽지 못했습니다'),
      (TextRecognizerProblem.other, '이미지를 읽지 못했습니다'),
    ]) {
      recognizer.problem = problem;
      await _tap(tester, _pick);
      expect(find.text(title), findsOneWidget);
      expect(_use, findsNothing);
    }
  });

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    testWidgets('$name: a file that cannot be read is no dead end', (
      tester,
    ) async {
      var locked = true;
      await _pump(
        tester,
        size,
        _FakeRecognizer(found: ['지원']),
        pick: () async => locked
            ? throw const FileSystemException('Cannot open file')
            : _picture,
      );
      await _tap(tester, _open);
      await _tap(tester, _pick);
      expect(find.text('이미지를 열 수 없습니다'), findsOneWidget);
      expect(find.text('이미지를 읽는 중입니다'), findsNothing);
      expect(tester.widget<RdButton>(_paste).onPressed, isNotNull);
      expectTextsWhole(tester, find.byType(RdSheetFrame));

      locked = false;
      await _tap(tester, _pick);
      expect(_note, findsNothing);
      expect(_marked(tester), [16]);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a cancelled file dialog leaves the proposal', (tester) async {
    final recognizer = _FakeRecognizer(found: ['지원'], clipboard: _picture);
    await _pump(tester, _sizes['PC']!, recognizer);
    await _tap(tester, _open);
    await _tap(tester, _paste);
    await _tap(tester, _tag(16));
    await _tap(tester, _pick);
    expect(_tag(16), findsOneWidget);
    expect(_marked(tester), isEmpty);
  });

  testWidgets('closing the sheet while a picture is read', (tester) async {
    final gate = Completer<void>();
    final recognizer = _FakeRecognizer(found: ['지원'], gate: gate);
    await _pump(tester, _sizes['PC']!, recognizer, file: _picture);
    await _tap(tester, _open);
    await tester.tap(_pick);
    await tester.pump();
    expect(find.text('이미지를 읽는 중입니다'), findsOneWidget);
    // A second picture has to wait.
    expect(tester.widget<RdButton>(_paste).onPressed, isNull);

    await tester.tap(find.byTooltip('닫기'));
    await tester.pumpAndSettle();
    gate.complete();
    await tester.pumpAndSettle();
    expect(_selected(tester), isEmpty);
    expect(tester.takeException(), isNull);
  });
}
