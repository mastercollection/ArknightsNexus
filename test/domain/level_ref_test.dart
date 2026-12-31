import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/level_ref.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the key is the lower-cased id and the param one path segment', () {
    const ref = LevelRef(levelId: 'Obt/Main/level_main_01-07');

    expect(ref.key, 'obt/main/level_main_01-07');
    expect(ref.toParam(), 'obt~main~level_main_01-07');
    expect(Uri.encodeComponent(ref.toParam()), ref.toParam());
    expect(const LevelRef(levelId: 'level_x').toParam(), 'level_x');
  });

  test('a param parses back to the same level', () {
    for (final levelId in [
      'Obt/Main/level_main_01-07',
      'Activities/act9d0/level_act9d0_01',
      'Obt/Roguelike/ro1/level_rogue1_1-1',
      'Obt/Memory/level_memory_amgoat_1',
      'level_x',
    ]) {
      final ref = LevelRef(levelId: levelId, code: 'X-1', title: 'Name');
      final parsed = LevelRef.tryParse(
        ref.toParam(),
        code: 'X-1',
        title: 'Name',
      );

      expect(parsed, ref, reason: levelId);
      expect(parsed!.levelId, ref.key);
      expect(parsed.code, 'X-1');
      expect(parsed.title, 'Name');
      expect(parsed.toParam(), ref.toParam());
      // Both name the same upstream file.
      expect(
        RegionCode.kr.descriptor.levelUri(parsed.levelId),
        RegionCode.kr.descriptor.levelUri(levelId),
      );
    }
  });

  test('the difficulty tells two refs apart, not their files', () {
    const normal = LevelRef(levelId: 'level_x');
    const challenge = LevelRef(levelId: 'level_x', difficulty: 'FOUR_STAR');

    expect(normal.difficulty, 'NORMAL');
    expect(challenge, isNot(normal));
    expect(challenge.key, normal.key);
    expect(challenge.toParam(), normal.toParam());
    expect(
      LevelRef.tryParse(challenge.toParam(), difficulty: 'FOUR_STAR'),
      challenge,
    );
    expect(LevelRef.tryParse(challenge.toParam()), normal);
  });

  test('the source region tells two refs apart, not their files', () {
    const own = LevelRef(levelId: 'level_x');
    const ahead = LevelRef(levelId: 'level_x', source: RegionCode.cn);

    expect(own.source, isNull);
    expect(ahead, isNot(own));
    expect({ahead, const LevelRef(levelId: 'LEVEL_X', source: RegionCode.cn)},
        hasLength(1));
    expect(ahead.key, own.key);
    expect(ahead.toParam(), own.toParam());
    expect(LevelRef.tryParse(ahead.toParam(), source: RegionCode.cn), ahead);
    expect(LevelRef.tryParse(ahead.toParam()), own);
  });

  test('accepts an id written with slashes and keeps its case', () {
    final parsed = LevelRef.tryParse('Obt/Main/level_main_01-07');

    expect(parsed!.levelId, 'Obt/Main/level_main_01-07');
    expect(parsed.code, isNull);
    expect(parsed.title, isNull);
    expect(parsed, const LevelRef(levelId: 'obt/main/level_main_01-07'));
  });

  test('rejects what is not a level id', () {
    for (final param in [
      '',
      '~',
      '~obt~main~level_main_01-07',
      'obt~main~level_main_01-07~',
      '/obt/main/level_main_01-07',
      'obt/main/',
      '..',
      'obt~..~secret',
      'obt~main~level..json',
      r'obt\main\level_main_01-07',
      'https:~~example.com~level',
      'obt~main~level?x=1',
      'obt~main~level#f#',
      'obt~main~level%2e%2e',
      'obt~main~level 1',
      'obt~main~level\t1',
      'obt~main~level\n',
      ' obt~main~level',
    ]) {
      expect(LevelRef.tryParse(param), isNull, reason: '"$param"');
    }
  });

  test('equal by key, code and title', () {
    const ref = LevelRef(levelId: 'Obt/Main/level_a', code: '1-1', title: 'A');

    const sameFile = LevelRef(
      levelId: 'obt/main/LEVEL_A',
      code: '1-1',
      title: 'A',
    );
    expect(sameFile, ref);
    expect(sameFile.hashCode, ref.hashCode);

    expect(
      const LevelRef(levelId: 'Obt/Main/level_b', code: '1-1', title: 'A'),
      isNot(ref),
    );
    expect(
      const LevelRef(levelId: 'Obt/Main/level_a', code: '1-2', title: 'A'),
      isNot(ref),
    );
    expect(
      const LevelRef(levelId: 'Obt/Main/level_a', code: '1-1', title: 'B'),
      isNot(ref),
    );
    expect(const LevelRef(levelId: 'Obt/Main/level_a'), isNot(ref));
    expect({ref, sameFile}, hasLength(1));
  });
}
