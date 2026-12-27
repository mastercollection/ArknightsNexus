import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/services/text_recognizer.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const recognizer = WindowsTextRecognizer();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void answer(Future<Object?> Function(MethodCall call)? handler) =>
      messenger.setMockMethodCallHandler(
        WindowsTextRecognizer.channel,
        handler,
      );
  tearDown(() => answer(null));

  test('only Windows has a recogniser', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    for (final platform in TargetPlatform.values) {
      debugDefaultTargetPlatformOverride = platform;
      final container = ProviderContainer();
      expect(
        container.read(textRecognizerProvider) != null,
        platform == TargetPlatform.windows,
        reason: platform.name,
      );
      container.dispose();
    }
  });

  test('a region is read in its own language and script', () {
    const installed = ['ko', 'zh-Hant-TW', 'en-GB', 'zh-Hans-CN', 'ja'];
    expect(
      {
        for (final region in RegionCode.values)
          region: recognizerLanguageOf(region, installed),
      },
      {
        RegionCode.kr: 'ko',
        RegionCode.tw: 'zh-Hant-TW',
        RegionCode.en: 'en-GB',
        RegionCode.cn: 'zh-Hans-CN',
        RegionCode.jp: 'ja',
      },
    );
    expect(recognizerLanguageOf(RegionCode.cn, const ['zh-CN']), 'zh-CN');
    expect(recognizerLanguageOf(RegionCode.tw, const ['zh-HK']), 'zh-HK');
    expect(recognizerLanguageOf(RegionCode.cn, const ['zh-Hant']), isNull);
    expect(recognizerLanguageOf(RegionCode.en, const ['ko']), isNull);
    expect(recognizerLanguageOf(RegionCode.kr, const []), isNull);
  });

  test('a picture goes over the channel and comes back as lines', () async {
    MethodCall? received;
    answer((call) async {
      received = call;
      return [
        [
          {
            'text': '특별',
            'left': 382.0,
            'top': 374.0,
            'width': 38.0,
            'height': 18.0,
          },
          {
            'text': '채용',
            'left': 431.0,
            'top': 374.0,
            'width': 37.0,
            'height': 18.0,
          },
        ],
        <Object?>[],
      ];
    });

    final lines = await recognizer.read(Uint8List.fromList([1, 2]), 'ko');

    expect(received!.method, 'read');
    expect(received!.arguments, {
      'image': [1, 2],
      'language': 'ko',
    });
    expect(lines.map((line) => line.text), ['특별 채용', '']);
    expect(lines.first.words.last.left, 431);
    expect(lines.first.words.last.right, 468);
  });

  test('languages and the picture of the clipboard', () async {
    answer(
      (call) async => switch (call.method) {
        'languages' => ['ko', 'en-US'],
        _ => null,
      },
    );
    expect(await recognizer.languages(), ['ko', 'en-US']);
    expect(await recognizer.clipboardImage(), isNull);

    answer((_) async => Uint8List.fromList([7]));
    expect(await recognizer.clipboardImage(), [7]);
  });

  test('a failure says what the matter is', () async {
    for (final (code, problem) in const [
      ('language', TextRecognizerProblem.language),
      ('image', TextRecognizerProblem.image),
      ('clipboard', TextRecognizerProblem.clipboard),
      ('failed', TextRecognizerProblem.other),
    ]) {
      answer((_) async => throw PlatformException(code: code, message: 'why'));
      await expectLater(
        recognizer.read(Uint8List(0), 'ko'),
        throwsA(
          isA<TextRecognizerException>()
              .having((error) => error.problem, 'problem', problem)
              .having((error) => error.message, 'message', 'why'),
        ),
      );
    }
  });

  test('a runner without the channel is a failure, not a crash', () async {
    await expectLater(
      recognizer.languages(),
      throwsA(isA<TextRecognizerException>()),
    );
  });
}
