import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:arknight_nexus/services/share_code.dart';
import 'package:flutter_test/flutter_test.dart';

/// The codes below were written by Python's `zlib` (raw deflate), not by
/// this app: users keep codes, so these have to decode in every version.
const _planPayload = '{"v":1,"o":[["char_002_amiya",2,80]]}';
const _planCode = 'p1.q1YqU7Iy1FHKV7KKjlZKzkgsijcwMIpPzM2sTFTSMdKxMIiNrQUA';
const _storedCode =
    'p1.ASUA2v97InYiOjEsIm8iOltbImNoYXJfMDAyX2FtaXlhIiwyLDgwXV19';

/// 256 KiB and one byte of zeros.
final _zeros = 'p1.7cExAQAAAMKg9U_tbwag${'A' * 338}DOAA';

String encodeOf(List<int> payload, {String kind = 'p', int version = 1}) =>
    encodeShareCode(kind: kind, version: version, payload: payload);

Matcher _fails(ShareCodeError error) => throwsA(
      isA<ShareCodeException>().having((e) => e.error, 'error', error),
    );

ShareCode _decode(String text, {String kind = 'p', int maxVersion = 1}) =>
    decodeShareCode(text, kind: kind, maxVersion: maxVersion);

void main() {
  group('round trip', () {
    test('gives back the bytes, the kind and the version', () {
      final random = Random(7);
      final roster = [
        for (var i = 0; i < 400; i++) ['char_${i}_x', i % 3, i * 7 % 90],
      ];
      for (final payload in <List<int>>[
        const [],
        const [0],
        utf8.encode(_planPayload),
        utf8.encode('{"메모":"엘리트 2 · Lv.60"}'),
        utf8.encode(jsonEncode(roster)),
        // Bytes that do not compress.
        [for (var i = 0; i < 9000; i++) random.nextInt(256)],
        // Short and long matches in one stream.
        [for (var i = 0; i < 70000; i++) i % 251 == 0 ? i ~/ 251 % 256 : 9],
      ]) {
        final code = encodeOf(payload, kind: 'r', version: 12);
        expect(code, startsWith('r12.'));
        expect(code, matches(RegExp(r'^[a-z0-9]+\.[A-Za-z0-9_-]+$')));
        final decoded = _decode(code, kind: 'r', maxVersion: 12);
        expect(decoded.kind, 'r');
        expect(decoded.version, 12);
        expect(decoded.payload, payload);
      }
    });

    test('of every short length', () {
      // The end of a raw stream is where a decoder that looks ahead stops
      // too early.
      final random = Random(3);
      for (var length = 0; length < 300; length++) {
        final payload = [
          for (var i = 0; i < length; i++) 97 + random.nextInt(4),
        ];
        expect(_decode(encodeOf(payload)).payload, payload, reason: '$length');
      }
    });

    test('an older version is read by a newer app', () {
      expect(_decode(_planCode, maxVersion: 5).version, 1);
    });
  });

  test('codes that must decode for ever', () {
    expect(utf8.decode(_decode(_planCode).payload), _planPayload);
    expect(utf8.decode(_decode(_storedCode).payload), _planPayload);
    // Nothing, as a fixed and as a stored block.
    expect(_decode('p1.AwA').payload, isEmpty);
    expect(_decode('p1.AQAA__8').payload, isEmpty);
  });

  test('white space from a broken line is ignored', () {
    final broken = ' ${_planCode.substring(0, 20)}\r\n'
        '${_planCode.substring(20)}\n';
    expect(utf8.decode(_decode(broken).payload), _planPayload);
  });

  group('refuses', () {
    test('what is not a code', () {
      for (final text in [
        '',
        ' ',
        'hello',
        'p1',
        'p1.',
        'p.abc',
        'p0.$_planPayload',
        'p01.AwA',
        'P1.AwA',
        'pp1.AwA',
        'p1.Aw=A',
        'p1.A+/A',
        'p9999999999.AwA',
        '계획 코드',
        // One character of base64 is no byte.
        'p1.A',
        // A stored block of 206 bytes, cut off right behind its length.
        'p1.Ac4AMf8',
        '\u0000\ud800',
      ]) {
        expect(
          () => _decode(text),
          _fails(ShareCodeError.malformed),
          reason: text,
        );
      }
    });

    test('a code that was cut off', () {
      final random = Random(17);
      for (final code in [
        encodeOf(utf8.encode(_planPayload * 3)),
        // Bytes that do not compress are stored as they are.
        encodeOf([for (var i = 0; i < 200; i++) random.nextInt(256)]),
        _storedCode,
      ]) {
        for (var length = 3; length < code.length - 1; length++) {
          expect(
            () => _decode(code.substring(0, length)),
            _fails(ShareCodeError.malformed),
            reason: '$length of ${code.length}',
          );
        }
      }
    });

    test('nothing with another exception, whatever the bytes are', () {
      final random = Random(11);
      const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
          'abcdefghijklmnopqrstuvwxyz0123456789-_';
      for (var round = 0; round < 3000; round++) {
        final text = String.fromCharCodes([
          for (var i = 0; i < 1 + random.nextInt(80); i++)
            alphabet.codeUnitAt(random.nextInt(alphabet.length)),
        ]);
        try {
          _decode('p1.$text');
        } on ShareCodeException {
          // The only exception callers handle.
        }
      }
    });

    test('a code of another kind', () {
      expect(
        () => _decode(_planCode, kind: 'r'),
        _fails(ShareCodeError.wrongKind),
      );
    });

    test('a newer version, without looking at its payload', () {
      expect(
        () => _decode('p3.zzzz', maxVersion: 2),
        _fails(ShareCodeError.newerVersion),
      );
    });

    test('a text that is too long, before anything else', () {
      expect(
        () => _decode('x' * (maxShareCodeLength + 1)),
        _fails(ShareCodeError.tooLarge),
      );
      expect(
        () => _decode('x' * maxShareCodeLength),
        _fails(ShareCodeError.malformed),
      );
    });

    test('a payload that inflates beyond the limit', () {
      final largest = encodeOf(Uint8List(maxSharePayloadBytes));
      expect(largest.length, lessThan(1000));
      expect(_decode(largest).payload, hasLength(maxSharePayloadBytes));
      expect(
        () => _decode(_zeros),
        _fails(ShareCodeError.tooLarge),
      );
    });
  });

  group('encodeShareCode refuses', () {
    test('a kind or a version no code can carry', () {
      for (final kind in ['', 'P', 'pp', '1', 'p\n']) {
        expect(() => encodeOf([1], kind: kind), throwsArgumentError);
      }
      expect(() => encodeOf([1], version: 0), throwsArgumentError);
      expect(() => encodeOf([1], version: 1000000000), throwsArgumentError);
    });

    test('a payload that would not decode again', () {
      expect(
        () => encodeOf(Uint8List(maxSharePayloadBytes + 1)),
        _fails(ShareCodeError.tooLarge),
      );
      final random = Random(5);
      expect(
        () => encodeOf([for (var i = 0; i < 20000; i++) random.nextInt(256)]),
        _fails(ShareCodeError.tooLarge),
      );
    });
  });

  group('findShareCode', () {
    String? find(String input) => findShareCode(input, parameter: 'p');

    test('takes the code itself', () {
      expect(find(_planCode), _planCode);
      expect(find('\n $_planCode '), _planCode);
      expect(
        find('${_planCode.substring(0, 9)}\n${_planCode.substring(9)}'),
        _planCode,
      );
    });

    test('takes it out of a link, with or without #', () {
      for (final link in [
        'https://example.org/ArknightsNexus/#/plan?p=$_planCode',
        'https://example.org/plan?p=$_planCode',
        'https://example.org/plan?a=1&p=$_planCode&b=2#top',
        'My plan: https://example.org/#/plan?p=$_planCode.',
        '(<https://example.org/#/plan?p=$_planCode>)',
      ]) {
        expect(find(link), _planCode, reason: link);
      }
    });

    test('puts a link together that was broken over lines', () {
      final random = Random(13);
      final code = encodeOf([
        for (var i = 0; i < 400; i++) 97 + random.nextInt(16),
      ]);
      final link = '${shareCodeLink('/plan', 'p', code)}';
      expect(link.length, greaterThan(200));
      // Wherever the first line ends, also before the code begins, and
      // whatever stands on the line after the code.
      for (var width = 40; width < link.length; width++) {
        final lines = [
          for (var at = 0; at < link.length; at += width)
            link.substring(at, min(at + width, link.length)),
        ];
        for (final lineBreak in ['\n', '\r\n', ' \r\n  ']) {
          expect(
            find('My plan: ${lines.join(lineBreak)}${lineBreak}thanks'),
            code,
            reason: '$width',
          );
        }
      }
    });

    test('leaves out what follows the link', () {
      final code = encodeOf(utf8.encode(_planPayload * 3));
      final cut = code.length ~/ 2;
      final broken = '${code.substring(0, cut)}\n${code.substring(cut)}';
      for (final text in [code, broken]) {
        for (final after in [
          ' thanks',
          '\nthanks',
          '\n\nthanks\nBob',
          '&b=2',
        ]) {
          expect(
            find('https://example.org/#/plan?p=$text$after'),
            code,
            reason: '$text$after',
          );
        }
      }
    });

    test('gives back a link that was cut off as it is', () {
      final cut = _planCode.substring(0, 30);
      final link = 'https://example.org/#/plan?p=$cut';
      expect(find(link), cut);
      expect(find('$link\nthanks'), cut);
      expect(find('$link${'\na' * 20000}'), cut);
      expect(find('$link${' ' * 1000000}'), cut);
      // A newer version may pack its payload in another way.
      expect(find('https://example.org/#/plan?p=p3.zzzz\nthanks'), 'p3.zzzz');
    });

    test('finds nothing in anything else', () {
      for (final input in [
        '',
        'hello',
        'https://example.org/#/plan',
        'https://example.org/#/plan?q=$_planCode',
        'https://example.org/#/plan?p=',
        'https://example.org/#/plan?p=hello',
        'https://example.org/#/plan?p=\nhello',
        'https://example.org/#/plan?up=$_planCode',
      ]) {
        expect(find(input), isNull, reason: input);
      }
    });

    test('reads the parameter as text, not as a pattern', () {
      expect(findShareCode('?axb=$_planCode', parameter: 'a.b'), isNull);
    });
  });

  test('shareCodeLink opens the page on the published site', () {
    final link = shareCodeLink('/plan', 'p', _planCode);
    expect(
      '$link',
      'https://mastercollection.github.io/ArknightsNexus/#/plan?p=$_planCode',
    );
    expect(findShareCode('$link', parameter: 'p'), _planCode);
    // What the web app's hash router reads.
    expect(Uri.parse(link.fragment).queryParameters, {'p': _planCode});
  });
}
