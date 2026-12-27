import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data_sources/region_code.dart';
import 'recruit_text_matcher.dart';

export 'recruit_text_matcher.dart' show TextLine, TextWord;

/// Reads the text in a picture. The picture stays in the process: it is not
/// stored and not sent anywhere.
///
/// Every method throws a [TextRecognizerException] when it fails.
abstract interface class TextRecognizer {
  /// The BCP 47 tags of the languages it can read now.
  Future<List<String>> languages();

  /// The lines in [image], the bytes of a picture file, read in [language],
  /// one of [languages]. A line can be in the list several times, read
  /// differently each time.
  Future<List<TextLine>> read(Uint8List image, String language);

  /// The picture on the clipboard as the bytes of a file; null when there is
  /// none.
  Future<Uint8List?> clipboardImage();
}

enum TextRecognizerProblem {
  /// The recognition of the language is not installed.
  language,

  /// The bytes are no picture that can be read.
  image,

  /// Another program keeps the clipboard to itself.
  clipboard,

  other,
}

class TextRecognizerException implements Exception {
  const TextRecognizerException(this.problem, [this.message]);

  final TextRecognizerProblem problem;

  /// What the platform says about it, in the language of the system.
  final String? message;

  @override
  String toString() => 'TextRecognizerException(${problem.name}, $message)';
}

/// The recogniser of the platform; null where there is none. Only Windows has
/// one that needs no further package.
final textRecognizerProvider = Provider<TextRecognizer?>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.windows
      ? const WindowsTextRecognizer()
      : null,
);

/// The one of [languages] that reads the texts of [region]'s game; null when
/// none does.
String? recognizerLanguageOf(RegionCode region, List<String> languages) {
  bool reads(String tag) {
    final parts = tag.toLowerCase().split('-');
    bool any(List<String> wanted) => parts.skip(1).any(wanted.contains);
    return switch (region) {
      RegionCode.kr => parts.first == 'ko',
      RegionCode.jp => parts.first == 'ja',
      RegionCode.en => parts.first == 'en',
      RegionCode.cn => parts.first == 'zh' && any(const ['hans', 'cn', 'sg']),
      RegionCode.tw =>
        parts.first == 'zh' && any(const ['hant', 'tw', 'hk', 'mo']),
    };
  }

  return languages.where(reads).firstOrNull;
}

/// The recogniser of Windows, reached through the channel of
/// `windows/runner/text_recognizer_channel.cpp`.
class WindowsTextRecognizer implements TextRecognizer {
  const WindowsTextRecognizer();

  static const channel = MethodChannel('arknights_nexus/text_recognizer');

  @override
  Future<List<String>> languages() => _call(
        'languages',
        null,
        (answer) => (answer as List).cast<String>().toList(),
      );

  @override
  Future<List<TextLine>> read(Uint8List image, String language) => _call(
        'read',
        {'image': image, 'language': language},
        (answer) => [
          for (final line in answer as List)
            TextLine([for (final word in line as List) _word(word as Map)]),
        ],
      );

  @override
  Future<Uint8List?> clipboardImage() =>
      _call('clipboardImage', null, (answer) => answer as Uint8List?);

  static TextWord _word(Map<Object?, Object?> json) => TextWord(
        text: json['text']! as String,
        left: json['left']! as double,
        top: json['top']! as double,
        width: json['width']! as double,
        height: json['height']! as double,
      );

  static Future<T> _call<T>(
    String method,
    Object? arguments,
    T Function(Object? answer) convert,
  ) async {
    try {
      return convert(
        await channel.invokeMethod<Object?>(method, arguments),
      );
    } on PlatformException catch (error) {
      throw TextRecognizerException(
        switch (error.code) {
          'language' => TextRecognizerProblem.language,
          'image' => TextRecognizerProblem.image,
          'clipboard' => TextRecognizerProblem.clipboard,
          _ => TextRecognizerProblem.other,
        },
        error.message,
      );
    } on MissingPluginException catch (error) {
      throw TextRecognizerException(
        TextRecognizerProblem.other,
        error.message,
      );
    }
  }
}
