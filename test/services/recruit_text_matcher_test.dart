import 'package:arknight_nexus/domain/recruit_data.dart';
import 'package:arknight_nexus/services/recruit_text_matcher.dart';
import 'package:flutter_test/flutter_test.dart';

/// The tags of the regions' tables that the tests need.
const _kr = [
  RecruitTag(id: 1, name: '가드'),
  RecruitTag(id: 2, name: '스나이퍼'),
  RecruitTag(id: 4, name: '메딕'),
  RecruitTag(id: 8, name: '뱅가드'),
  RecruitTag(id: 9, name: '근거리'),
  RecruitTag(id: 10, name: '원거리'),
  RecruitTag(id: 11, name: '고급 특별 채용'),
  RecruitTag(id: 12, name: '제어형'),
  RecruitTag(id: 14, name: '특별 채용'),
  RecruitTag(id: 15, name: '힐링'),
  RecruitTag(id: 16, name: '지원'),
  RecruitTag(id: 18, name: '코스트+'),
  RecruitTag(id: 20, name: '생존형'),
  RecruitTag(id: 22, name: '방어형'),
  RecruitTag(id: 24, name: '디버프'),
  RecruitTag(id: 27, name: '소환'),
];

const _cn = [
  RecruitTag(id: 1, name: '近卫干员'),
  RecruitTag(id: 9, name: '近战位'),
  RecruitTag(id: 10, name: '远程位'),
  RecruitTag(id: 11, name: '高级资深干员'),
  RecruitTag(id: 14, name: '资深干员'),
  RecruitTag(id: 16, name: '支援'),
  RecruitTag(id: 18, name: '费用回复'),
  RecruitTag(id: 28, name: '支援机械'),
];

const _jp = [
  RecruitTag(id: 6, name: '術師タイプ'),
  RecruitTag(id: 11, name: '上級エリート'),
  RecruitTag(id: 14, name: 'エリート'),
  RecruitTag(id: 18, name: 'COST回復'),
  RecruitTag(id: 28, name: 'ロボット'),
];

const _en = [
  RecruitTag(id: 5, name: 'Supporter'),
  RecruitTag(id: 11, name: 'Top Operator'),
  RecruitTag(id: 12, name: 'Crowd-Control'),
  RecruitTag(id: 14, name: 'Senior Operator'),
  RecruitTag(id: 16, name: 'Support'),
  RecruitTag(id: 18, name: 'DP-Recovery'),
  RecruitTag(id: 19, name: 'DPS'),
  RecruitTag(id: 21, name: 'AoE'),
];

/// A line at [left], [top] whose words are [gap] pixels apart; a character
/// is 20 by 20.
TextLine _line(
  List<String> words, {
  double left = 0,
  double top = 0,
  double gap = 10,
}) {
  var x = left;
  return TextLine([
    for (final word in words)
      () {
        final entry = TextWord(
          text: word,
          left: x,
          top: top,
          width: word.length * 20,
          height: 20,
        );
        x += entry.width + gap;
        return entry;
      }(),
  ]);
}

List<(int, bool)> _match(List<TextLine> lines, List<RecruitTag> tags) => [
      for (final reading in matchRecognizedTags(lines, tags))
        (reading.tagId, reading.isExact),
    ];

/// The one tag [text] is taken for, and whether it is certain.
(int, bool)? _one(String text, List<RecruitTag> tags) =>
    _match([_line(text.split(' '))], tags).singleOrNull;

void main() {
  test('names match whatever their spaces, signs, case and width', () {
    expect(_one('특별 채용', _kr), (14, true));
    expect(_one('특별채용', _kr), (14, true));
    expect(_one('Crowd Control', _en), (12, true));
    expect(_one('DP—RECOVERY', _en), (18, true));
    expect(_one('ＣＯＳＴ回復', _jp), (18, true));
    // A character with the shape of a sign or a katakana.
    expect(_one('코 스 트 十', _kr), (18, true));
    expect(_one('術師夕イプ', _jp), (6, true));
    expect(_one('口ボット', _jp), (28, true));
  });

  test('a slip within a third of the letters is an uncertain tag', () {
    // What Windows made of drawn tags.
    for (final (text, tagId) in const [
      ('디비프', 24),
      ('스나이피', 2),
      ('특별 재용', 14),
      ('방01형', 22),
      ('제01형', 12),
      ('뱀가드', 8),
      ('힐렁', 15),
      ('소화', 27),
    ]) {
      expect(_one(text, _kr), (tagId, false), reason: text);
    }
  });

  test('other text of the screen is no tag', () {
    for (final text in const [
      '공개모집',
      '모집 시간',
      '모집 조건',
      '지원자의 태그를 선택하세요',
      '09 : 00 : 00',
      '에드!',
      'AH 조',
      '',
      '-',
    ]) {
      expect(_one(text, _kr), isNull, reason: text);
    }
  });

  test('a text as near to one tag as to another is neither', () {
    const tags = [
      RecruitTag(id: 1, name: 'abcx'),
      RecruitTag(id: 2, name: 'abcy'),
    ];
    expect(_one('abcz', tags), isNull);
    expect(_one('abcy', tags), (2, true));
  });

  test('a long name with a slip is not the short name inside it', () {
    expect(_one('고급 특별 채용', _kr), (11, true));
    expect(_one('기급 특별 채용', _kr), (11, false));
    expect(_one('离级资深干员', _cn), (11, false));
    expect(_one('Tcp Operator', _en), (11, false));
    expect(_one('Supporte', _en), (5, false));
  });

  test('a name beside an unknown word is not certain', () {
    // Nearer to the long name as a whole.
    expect(_one('고※ 특별 채용', _kr), (11, false));
    expect(_one('조건 특별 채용', _kr), (11, false));
    // Too far from it, or nearer to the short one.
    expect(_one('공개모집 특별 채용', _kr), (14, false));
    expect(_one('고 특별 채용', _kr), (14, false));
    expect(_one('ㅣ 특별 채용', _kr), (14, false));
    expect(_one('※※ 가드', _kr), (1, false));
    expect(
      matchRecognizedTags(
        [
          _line(['공개모집', '특별', '채용']),
        ],
        _kr,
      ).single.text,
      '공개모집 특별 채용',
    );
    // Windows made this of the heading 공개모집 in a small picture.
    expect(_one('가드 진', _kr), (1, false));
    // The word is on another button.
    expect(
      _match(
        [
          _line(['조건', '특별채용'], gap: 40),
        ],
        _kr,
      ),
      [(14, true)],
    );
    // The word beside it is a tag of its own, or only a sign.
    expect(_one('- 특별 채용', _kr), (14, true));
    expect(_match([_line('힐링 지원'.split(' '))], _kr), [
      (15, true),
      (16, true),
    ]);
  });

  test('a word that only one reading of the place has still counts', () {
    final lost = _line(['특별', '채용'], left: 50, top: 1);
    expect(
      _match([lost, _line('고※ 특별 채용'.split(' '))], _kr),
      [(11, false)],
    );
    expect(
      _match([lost, _line('공개모집 특별 채용'.split(' '), left: -40)], _kr),
      [(14, false)],
    );
    expect(
      _match([lost, _line('고급 특별 채용'.split(' '))], _kr),
      [(11, true)],
    );
  });

  test('a language read by the character gives whole names', () {
    // Characters of one name touch, names stand apart.
    final line = TextLine([
      ..._line('高级资深干员'.split(''), gap: 1).words,
      ..._line('近战位'.split(''), left: 200, gap: 1).words,
    ]);
    expect(_match([line], _cn), [(11, true), (9, true)]);
    expect(
      _match([_line('支援机械'.split(''), gap: 1)], _cn),
      [(28, true)],
    );
    // Part of an unknown word is no tag.
    expect(_match([_line('支援者'.split(''), gap: 1)], _cn), isEmpty);
  });

  test('a name on two lines of its button is one tag', () {
    final senior = [
      _line(['Senior'], left: 20),
      _line(['Operator'], top: 25),
    ];
    expect(_match(senior, _en), [(14, true)]);
    // One of them alone does not say which tag it is.
    expect(_match([senior.last], _en), isEmpty);
    // The buttons of the next row are further away.
    expect(
      _match(
        [
          _line(['Support']),
          _line(['DPS'], top: 70, left: 40),
        ],
        _en,
      ),
      [(16, true), (19, true)],
    );
  });

  test('several names in one line are told apart', () {
    expect(
      _match(
        [
          _line(['가드', '근거리', '메딕'], gap: 60),
        ],
        _kr,
      ),
      [(1, true), (9, true), (4, true)],
    );
  });

  test('a place read twice counts once, with the better reading', () {
    expect(
      _match(
        [
          _line(['디비프'], left: 5, top: 5),
          _line(['디버프'], left: 4, top: 6),
        ],
        _kr,
      ),
      [(24, true)],
    );
    // A wrong tag from one of the readings goes.
    expect(
      _match([
        _line(['소화'], left: 2),
        _line(['쾌속부활']),
      ], [
        ..._kr,
        const RecruitTag(id: 25, name: '쾌속부활'),
      ]),
      [(25, true)],
    );
  });

  test('tags come in reading order', () {
    // The recogniser goes column by column.
    final readings = _match(
      [
        _line(['가드'], top: 101),
        _line(['근거리'], top: 1),
        _line(['메딕'], left: 200, top: 100),
        _line(['지원'], left: 200, top: 3),
        _line(['힐링'], left: 400),
      ],
      _kr,
    );
    expect(readings.map((entry) => entry.$1), [9, 16, 15, 1, 4]);
  });

  test('no lines and no tags give nothing', () {
    expect(matchRecognizedTags(const [], _kr), isEmpty);
    expect(matchRecognizedTags(const [TextLine([])], _kr), isEmpty);
    expect(
      matchRecognizedTags(
        [
          _line(['가드']),
        ],
        const [],
      ),
      isEmpty,
    );
  });
}
