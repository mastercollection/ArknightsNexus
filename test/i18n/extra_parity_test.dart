import 'package:arknight_nexus/i18n/nexus_messages.g.dart';
import 'package:arknight_nexus/i18n/nexus_messages_extra.dart';
import 'package:flutter_test/flutter_test.dart';

const _locales = ['kr', 'cn', 'jp', 'tw', 'en'];

void main() {
  group('extra messages', () {
    test('every map has exactly the five locales', () {
      for (final extra in nexusExtraMessages) {
        expect(extra.keys.toSet(), _locales.toSet());
      }
    });

    test('every key resolves in all five locales without the fallback', () {
      final missing = <String>[];
      for (final extra in nexusExtraMessages) {
        final keys = {for (final messages in extra.values) ...messages.keys};
        for (final key in keys) {
          for (final locale in _locales) {
            if (!_resolves(locale, key)) {
              missing.add('$locale: $key');
            }
          }
        }
      }
      expect(missing, isEmpty);
    });

    test('no key is hidden by a generated key of the same locale', () {
      final hidden = <String>[];
      for (final extra in nexusExtraMessages) {
        for (final locale in _locales) {
          final generated = nexusMessages[locale] ?? const {};
          for (final key in extra[locale]!.keys) {
            if (generated.containsKey(key)) {
              hidden.add('$locale: $key');
            }
          }
        }
      }
      expect(hidden, isEmpty);
    });

    test('no key is defined in two maps', () {
      final owners = <String, int>{};
      final duplicates = <String>{};
      for (var i = 0; i < nexusExtraMessages.length; i++) {
        final extra = nexusExtraMessages[i];
        final keys = {for (final messages in extra.values) ...messages.keys};
        for (final key in keys) {
          final owner = owners.putIfAbsent(key, () => i);
          if (owner != i) {
            duplicates.add(key);
          }
        }
      }
      expect(duplicates, isEmpty);
    });
  });
}

/// The app's lookup order for one locale: generated strings, then the extras.
bool _resolves(String locale, String key) {
  if (nexusMessages[locale]?.containsKey(key) ?? false) {
    return true;
  }
  return nexusExtraMessages.any(
    (extra) => extra[locale]?.containsKey(key) ?? false,
  );
}
