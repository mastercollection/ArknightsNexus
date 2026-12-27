import 'package:arknight_nexus/i18n/extra/crisis.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every string is there in all five locales, with its placeholders', () {
    final placeholder = RegExp(r'\{\w+\}');
    Set<String?> placeholdersOf(String text) =>
        placeholder.allMatches(text).map((match) => match[0]).toSet();

    expect(crisisExtraMessages.keys.toSet(), {'kr', 'cn', 'jp', 'tw', 'en'});
    final kr = crisisExtraMessages['kr']!;
    for (final MapEntry(key: locale, value: messages)
        in crisisExtraMessages.entries) {
      expect(messages.keys.toSet(), kr.keys.toSet(), reason: locale);
      for (final MapEntry(:key, :value) in messages.entries) {
        expect(value.trim(), isNotEmpty, reason: '$locale $key');
        expect(
          placeholdersOf(value),
          placeholdersOf(kr[key]!),
          reason: '$locale $key',
        );
      }
    }
  });
}
