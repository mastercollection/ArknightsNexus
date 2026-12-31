import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/ra_anchor.dart';
import 'package:arknight_nexus/features/ra/anchor/ra_anchor_items_tab.dart';
import 'package:arknight_nexus/features/ra/anchor/ra_anchor_paths.dart';
import 'package:arknight_nexus/i18n/extra/ra_anchor.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every id the season's table uses for a kind of something (2026-12).
const _ids = {
  'type': {
    'BASEBUILDING', 'RECIPE', 'BUILDING', 'RELIC', 'ANIMAL', 'BASEANIMAL', //
    'COOKBOOK', 'PRODUCT', 'FOODMAT', 'TACTICAL', 'BUILDINGMAT', 'COIN',
    'BASECOIN', 'SPECIALMAT', 'TOOLKIT', 'RANDRELIC', 'RANDRECIPE',
    'BASETACTICAL', 'CURRENCY', 'TECHPOINT',
  },
  'baseKind': {
    'PDLINE', 'PATH', 'AGRICULTURE', 'SETTLEMENT', 'DECORATION', 'OTHER', //
  },
  'fieldKind': {
    'INFRASTRUCTURE', 'PRODUCER', 'PROCESSOR', 'SERVICE', 'AESTHETICS', //
    'TACTICAL',
  },
  'attribute': {
    'SKILL_POINT', 'ATTACK', 'SURVIVE', 'COOLDOWN', 'FUNCTION', 'COST', //
    'SPECIAL',
  },
  'branch': {'EXPLORE', 'RESOURCE', 'INITIAL'},
  'merit': {'STORY', 'BUILD', 'EXPLORE'},
  'rank': {'ELITE', 'BOSS'},
  'shopKind': {'BATTLE', 'REST'},
};

void main() {
  test('every kind has a name in every language', () {
    for (final region in RegionCode.values) {
      final i18n = NexusI18n(region);
      for (final key in [
        for (final MapEntry(key: group, value: ids) in _ids.entries)
          for (final id in ids) '$group.$id',
        for (final kind in raAnchorTaskKinds) 'task.$kind',
        for (final id in ['EASY', 'NORMAL', 'HARD']) 'task.$id',
        for (final group in raAnchorItemGroups.keys) 'group.$group',
        for (final tab in RaAnchorTab.values) 'tab.${tab.name}',
        for (final role in RaAnchorEnergyRole.values) ...[
          'energy.${role.name}',
          'energy.${role.name}Note',
        ],
      ]) {
        expect(i18n.has('ra_anchor.$key'), isTrue, reason: '$region $key');
      }
    }
  });

  test('the languages have the same keys and the same blanks', () {
    Set<String> blanks(String text) => {
          for (final match in RegExp(r'\{(\w+)\}').allMatches(text)) match[1]!,
        };
    final kr = raAnchorExtraMessages['kr']!;
    for (final MapEntry(key: locale, value: messages)
        in raAnchorExtraMessages.entries) {
      expect(messages.keys, kr.keys, reason: locale);
      for (final MapEntry(:key, :value) in messages.entries) {
        expect(value.trim(), isNotEmpty, reason: '$locale $key');
        expect(blanks(value), blanks(kr[key]!), reason: '$locale $key');
      }
    }
  });

  test('every kind of item is in one group of the filter', () {
    expect(
      [for (final types in raAnchorItemGroups.values) ...types]..sort(),
      _ids['type']!.toList()..sort(),
    );
  });
}
