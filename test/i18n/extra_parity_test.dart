import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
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

    test('the plan has the name the navigation gives it', () {
      const other = {RegionCode.kr: '플랜', RegionCode.jp: 'プラン'};
      final keys = {
        for (final map in nexusExtraMessages)
          for (final messages in map.values)
            for (final key in messages.keys)
              if (key.startsWith('rd.plan.') || key.startsWith('rd.home.plan.'))
                key,
      };
      expect(keys, isNotEmpty);
      for (final MapEntry(key: region, value: word) in other.entries) {
        final i18n = NexusI18n(region);
        expect(
          [
            for (final key in keys)
              if (i18n.t(key).contains(word)) key,
          ],
          isEmpty,
          reason: region.value,
        );
      }
    });

    test('Korean spells a drop one way', () {
      expect(
        [
          for (final messages in [
            nexusMessages['kr']!,
            for (final extra in nexusExtraMessages) extra['kr']!,
          ])
            for (final MapEntry(:key, :value) in messages.entries)
              // The search finds the tool by the other spelling too.
              if (value.contains('드롭') && key != 'search.keywords.farm') key,
        ],
        isEmpty,
      );
    });

    test('one thing has one name on every page', () {
      // Each tool has strings of its own; these say the same thing.
      const same = [
        ['rd.operators.list2.obtain.recruitOnly', 'account.recruit.only'],
        [
          'operatorsList.filters.profession',
          'modules.filter.profession',
          'recruit.group.profession',
        ],
        [
          'sss.tool.title',
          'stages.category.security',
          'enemies.stages.group.sss',
          'rd.items.drops.sss',
        ],
        [
          'events.kind.mainStory',
          'stages.category.main',
          'enemies.stages.group.main',
          'rd.items.drops.mainStory',
        ],
        ['stages.levelType.BOSS', 'stages.boss', 'sss.floor.boss'],
        [
          'operatorDetail.labels.moduleStage',
          'dps.module.stage',
          'sim.module.stage',
        ],
        [
          'rd.operators.detail2.obtain.limited',
          'rd.operators.list2.obtain.limited',
        ],
      ];
      final different = [
        for (final keys in same)
          for (final region in RegionCode.values)
            if ({for (final key in keys) NexusI18n(region).t(key).toLowerCase()}
                case final names when names.length > 1)
              '${region.value}: $names',
      ];
      expect(different, isEmpty);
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
