import 'package:arknight_nexus/raw_models/enemy_database.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _field(Object? value, {bool defined = true}) =>
    {'m_defined': defined, 'm_value': value};

void main() {
  List<String> immuneTo(RawEnemyAttributes attributes) => [
        for (final entry in attributes.immunities.entries)
          if (entry.value.value) entry.key,
      ];

  test('reads whether an enemy counts, and lets a level say otherwise', () {
    final data = RawEnemyData.fromJson({
      'notCountInTotal': _field(true),
      'attributes': {'maxHp': _field(1000)},
    });
    expect(data.notCountInTotal.value, isTrue);
    // No stat.
    expect(data.definedAttributes, isNot(contains('notCountInTotal')));

    final silent = RawEnemyData.fromJson({
      'notCountInTotal': _field(false, defined: false),
    });
    final said = RawEnemyData.fromJson({'notCountInTotal': _field(false)});
    expect(data.overlay(silent).notCountInTotal.value, isTrue);
    expect(data.overlay(said).notCountInTotal.value, isFalse);
    expect(RawEnemyData.fromJson({}).notCountInTotal.value, isFalse);
  });

  test('reads the immunities of a row under their own names', () {
    final attributes = RawEnemyAttributes.fromJson({
      'maxHp': _field(1000),
      'blockVolume': _field(-1, defined: false),
      'stunImmune': _field(false),
      'silenceImmune': _field(true),
      'sleepImmune': _field(false, defined: false),
      'isolateImmune': _field(false, defined: false),
    });
    expect(immuneTo(attributes), ['silence']);
    expect(
      attributes.defined,
      ['maxHp', 'stunImmune', 'silenceImmune'],
    );
  });

  // The five regions' tables: CN has one more field before the immunities,
  // and the others export theirs under CN's names.
  test('moves the immunities of a shifted row back to their names', () {
    final attributes = RawEnemyAttributes.fromJson({
      'maxHp': _field(1000),
      // The stun flag is the low byte; the rest is what lay beside it.
      'blockVolume': _field(859832577),
      'stunImmune': _field(false),
      'silenceImmune': _field(true),
      'sleepImmune': _field(true),
      'frozenImmune': _field(false, defined: false),
      'isolateImmune': null,
    });
    expect(immuneTo(attributes), ['stun', 'sleep', 'frozen']);
    expect(attributes.immunities['silence']!.defined, isTrue);
    expect(attributes.immunities['isolate']!.defined, isFalse);
    expect(attributes.defined, [
      'maxHp',
      'stunImmune',
      'silenceImmune',
      'sleepImmune',
      'frozenImmune',
    ]);

    final none = RawEnemyAttributes.fromJson({
      'blockVolume': _field(859832576),
      'stunImmune': _field(false),
      'silenceImmune': null,
    });
    expect(immuneTo(none), isEmpty);
  });

  test('a row that only lacks the newest fields is not shifted', () {
    final attributes = RawEnemyAttributes.fromJson({
      'stunImmune': _field(true),
      'silenceImmune': _field(false),
      'teleportImmune': null,
    });
    expect(immuneTo(attributes), ['stun']);
  });
}
