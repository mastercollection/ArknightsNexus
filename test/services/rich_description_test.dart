import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/rich_text_segment.dart';
import 'package:arknight_nexus/services/rich_description.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseRichDescription', () {
    test('plain text becomes a single text run', () {
      final segments = parseRichDescription('단일 적에게 피해를 준다.');
      expect(segments, hasLength(1));
      expect(segments.single, isA<RichTextRun>());
      expect((segments.single as RichTextRun).text, '단일 적에게 피해를 준다.');
    });

    test('interpolates {key} placeholders from the blackboard', () {
      final segments = parseRichDescription(
        '공격력 +{atk}',
        const [OperatorBlackboardEntry(key: 'atk', value: 120)],
      );
      expect(segments, hasLength(2));
      expect((segments[0] as RichTextRun).text, '공격력 +');
      expect(segments[1], isA<RichValueRun>());
      expect((segments[1] as RichValueRun).text, '120');
    });

    test('formats {key:0%} placeholders as a percentage', () {
      final segments = parseRichDescription(
        '{atk_scale:0%} 증가',
        const [OperatorBlackboardEntry(key: 'atk_scale', value: 0.5)],
      );
      expect((segments[0] as RichValueRun).text, '50%');
    });

    test('keeps the literal token when no blackboard value exists', () {
      final segments = parseRichDescription('값 {missing}');
      expect((segments[1] as RichValueRun).text, '{missing}');
    });

    test('parses <@ba.*> as a nested highlight run', () {
      final segments = parseRichDescription(
        '<@ba.vup>공격력 {atk}</> 상승',
        const [OperatorBlackboardEntry(key: 'atk', value: 80)],
      );
      expect(segments[0], isA<RichHighlightRun>());
      final highlight = segments[0] as RichHighlightRun;
      expect((highlight.children[0] as RichTextRun).text, '공격력 ');
      expect((highlight.children[1] as RichValueRun).text, '80');
      expect((segments[1] as RichTextRun).text, ' 상승');
    });

    test('parses <\$...> as a term run carrying its key', () {
      final segments = parseRichDescription(r'<$ba.stun>기절</> 부여');
      expect(segments[0], isA<RichTermRun>());
      final term = segments[0] as RichTermRun;
      expect(term.key, 'ba.stun');
      expect(term.text, '기절');
    });

    test('prefers valueStr over the numeric value', () {
      final segments = parseRichDescription(
        '{duration}',
        const [
          OperatorBlackboardEntry(key: 'duration', value: 3, valueStr: '영구'),
        ],
      );
      expect((segments[0] as RichValueRun).text, '영구');
    });

    test('trims trailing zeros from fractional values', () {
      final segments = parseRichDescription(
        '{rate}',
        const [OperatorBlackboardEntry(key: 'rate', value: 1.5)],
      );
      expect((segments[0] as RichValueRun).text, '1.5');
    });

    test('{-key} negates the value and keys match in any case', () {
      final segments = parseRichDescription(
        '이동 속도 {-move_speed:0%}, {ATK_SCALE_aoe:0%}',
        const [
          OperatorBlackboardEntry(key: 'move_speed', value: -0.3),
          OperatorBlackboardEntry(key: 'atk_scale_AOE', value: 1.2),
        ],
      );
      expect((segments[1] as RichValueRun).text, '30%');
      expect((segments[3] as RichValueRun).text, '120%');
    });

    test('formats 0.0, 0 and 0.0% placeholders', () {
      final segments = parseRichDescription(
        '{a:0.0} {b:0} {c:0.0%}',
        const [
          OperatorBlackboardEntry(key: 'a', value: 2),
          OperatorBlackboardEntry(key: 'b', value: 2.6),
          OperatorBlackboardEntry(key: 'c', value: 0.125),
        ],
      );
      expect(
        segments.whereType<RichValueRun>().map((run) => run.text),
        ['2.0', '3', '12.5%'],
      );
    });

    test('closes nested tags at their own </>', () {
      // A KR talent (하루카) with a value tag inside a remark tag.
      final segments = parseRichDescription(
        '<@ba.rem>2회차부터 공격력 <@ba.vup>+{atk:0%}</>, 무한 지속</>',
        const [OperatorBlackboardEntry(key: 'atk', value: 0.1)],
      );
      expect(segments, hasLength(1));
      final outer = segments.single as RichHighlightRun;
      expect((outer.children[0] as RichTextRun).text, '2회차부터 공격력 ');
      final inner = outer.children[1] as RichHighlightRun;
      expect((inner.children[0] as RichTextRun).text, '+');
      expect((inner.children[1] as RichValueRun).text, '10%');
      expect((outer.children[2] as RichTextRun).text, ', 무한 지속');
    });

    test('a term wrapping a styled tag keeps its text only', () {
      final segments = parseRichDescription(
        '<\$ba.root><@ba.vup>속박</></> 효과',
      );
      final term = segments[0] as RichTermRun;
      expect(term.key, 'ba.root');
      expect(term.text, '속박');
      expect((segments[1] as RichTextRun).text, ' 효과');
    });

    test('a tag the data never closes runs to the end', () {
      final segments = parseRichDescription('+23%<@ba.talpu>(+3%)');
      expect((segments[0] as RichTextRun).text, '+23%');
      final tail = segments[1] as RichHighlightRun;
      expect((tail.children.single as RichTextRun).text, '(+3%)');
    });

    test('a highlight run carries the tag that opened it', () {
      final nested = parseRichDescription(
        '<@ba.rem>2회차부터 공격력 <@ba.vup>+{atk:0%}</>, 무한 지속</>',
        const [OperatorBlackboardEntry(key: 'atk', value: 0.1)],
      );
      final outer = nested.single as RichHighlightRun;
      expect(outer.tag, 'ba.rem');
      expect((outer.children[1] as RichHighlightRun).tag, 'ba.vup');

      final unclosed = parseRichDescription('+23%<@ba.talpu>(+3%)');
      expect((unclosed[1] as RichHighlightRun).tag, 'ba.talpu');
    });

    test('a run built by hand has no tag', () {
      expect(const RichHighlightRun([RichTextRun('x')]).tag, isNull);
    });
  });

  // Base skill texts, copied from `buffs` of the KR `building_data.json`.
  group('parseRichMarkup', () {
    // manu_formula_spd[100]
    const preciousMetal = '제조소에 배치 시, <@cc.kw>귀금속</>류에 대한 생산력 <@cc.vup>+30%</>';
    // control_bd_spd[000]
    const oldFriends = '제어 센터에 배치 시, 자신의 시간당 컨디션 소모 <@cc.vdown>+0.5</>, '
        r'제조소에 배치된 <$cc.g.bs><@cc.kw>블랙스틸 월드와이드</></> 오퍼레이터 '
        '1명당 생산력 <@cc.vup>+5%</>';
    // manu_prod_spd_bd[110]: a term inside a highlight.
    const robots = r'제조소에 배치 시, <@cc.kw><$cc.bd_malist>공사용 로봇</></> '
        '<@cc.vup>8</>대당 생산력 <@cc.vup>+5%</>';
    const cc = {'ba', 'cc'};

    test('a cc tag is plain text by default', () {
      for (final segments in [
        parseRichMarkup(preciousMetal),
        parseRichDescription(preciousMetal),
      ]) {
        expect(segments, hasLength(1));
        expect(
          (segments.single as RichTextRun).text,
          '제조소에 배치 시, 귀금속류에 대한 생산력 +30%',
        );
      }
    });

    test('a cc tag is a highlight when the family is asked for', () {
      final segments = parseRichMarkup(preciousMetal, highlightFamilies: cc);

      expect(_outline(segments), [
        'text:제조소에 배치 시, ',
        'cc.kw[text:귀금속]',
        'text:류에 대한 생산력 ',
        'cc.vup[text:+30%]',
      ]);
    });

    test('ba tags stay highlights beside cc ones', () {
      // No table mixes the families; a ba span from the cases above joined
      // to the cc span of `preciousMetal`.
      final segments = parseRichMarkup(
        '<@ba.vup>공격력 {atk}</> <@cc.vup>+30%</>',
        blackboard: const [OperatorBlackboardEntry(key: 'atk', value: 80)],
        highlightFamilies: cc,
      );

      expect(_outline(segments), [
        'ba.vup[text:공격력 , value:80]',
        'text: ',
        'cc.vup[text:+30%]',
      ]);
    });

    test('only the families asked for are highlights', () {
      final segments = parseRichMarkup(
        '<@ba.vup>공격력</> <@cc.vup>+30%</>',
        highlightFamilies: const {'cc'},
      );

      expect(_outline(segments), ['text:공격력 ', 'cc.vup[text:+30%]']);
    });

    test(r'<$cc.*> is a term in either mode', () {
      const expectedTerm = 'term:cc.g.bs:블랙스틸 월드와이드';

      expect(_outline(parseRichMarkup(oldFriends)), [
        'text:제어 센터에 배치 시, 자신의 시간당 컨디션 소모 +0.5, 제조소에 배치된 ',
        expectedTerm,
        'text: 오퍼레이터 1명당 생산력 +5%',
      ]);
      expect(_outline(parseRichMarkup(oldFriends, highlightFamilies: cc)), [
        'text:제어 센터에 배치 시, 자신의 시간당 컨디션 소모 ',
        'cc.vdown[text:+0.5]',
        'text:, 제조소에 배치된 ',
        expectedTerm,
        'text: 오퍼레이터 1명당 생산력 ',
        'cc.vup[text:+5%]',
      ]);
    });

    test('a term nested in a cc tag stays a term', () {
      expect(_outline(parseRichMarkup(robots, highlightFamilies: cc)), [
        'text:제조소에 배치 시, ',
        'cc.kw[term:cc.bd_malist:공사용 로봇]',
        'text: ',
        'cc.vup[text:8]',
        'text:대당 생산력 ',
        'cc.vup[text:+5%]',
      ]);
      // Without the family the tag goes and its content is still parsed.
      expect(_outline(parseRichDescription(robots)), [
        'text:제조소에 배치 시, ',
        'term:cc.bd_malist:공사용 로봇',
        'text: 8대당 생산력 +5%',
      ]);
    });

    test('a cc tag the text never closes runs to the end', () {
      // No base skill has one; this is `preciousMetal` cut before its last
      // `</>`, the shape `<@ba.talpu>` has in operator data.
      const cut = '제조소에 배치 시, <@cc.kw>귀금속</>류에 대한 생산력 <@cc.vup>+30%';

      expect(_outline(parseRichMarkup(cut, highlightFamilies: cc)), [
        'text:제조소에 배치 시, ',
        'cc.kw[text:귀금속]',
        'text:류에 대한 생산력 ',
        'cc.vup[text:+30%]',
      ]);
      expect(
        (parseRichMarkup(cut).single as RichTextRun).text,
        '제조소에 배치 시, 귀금속류에 대한 생산력 +30%',
      );
    });

    group('colors', () {
      List<String> outline(String text,
              [Set<String> families = const {'ba'}]) =>
          _outline(
            parseRichMarkup(text, colors: true, highlightFamilies: families),
          );

      test('are literal text unless asked for', () {
        const text = '<color=#ffb525>{0}</color> 박사님';
        expect(_outline(parseRichMarkup(text)), [
          'text:<color=#ffb525>',
          'value:{0}',
          'text:</color> 박사님',
        ]);
      });

      test('read both ways of writing them', () {
        // An ending of Integrated Strategies, and an outfit.
        expect(outline('당신은 코인을 <color=#ffb525>{0}</color>회 투입했습니다'), [
          'text:당신은 코인을 ',
          '#ffffb525[value:{0}]',
          'text:회 투입했습니다',
        ]);
        // char_1026_gvial2@summer#12, shortened.
        expect(outline('<color name=#000000>MARTHE [코랄코스트]</color>'), [
          '#ff000000[text:MARTHE [코랄코스트]]',
        ]);
        expect(outline('<color name=#1D1d1d>새로운 가지</color>'), [
          '#ff1d1d1d[text:새로운 가지]',
        ]);
        // A JP outfit writes the space as a no-break one.
        expect(outline('<color\u00a0name=#ffffff>『BanG Dream!』</color>'), [
          '#ffffffff[text:『BanG Dream!』]',
        ]);
      });

      test('nest with the other tags in either order', () {
        expect(
          outline(
            '<color=#2fac78>소모 <@ro.lose>2</> 획득</color> '
            '<@ro.get>희망 <color=#FF4200>+3</color></>',
            const {'ba', 'ro'},
          ),
          [
            '#ff2fac78[text:소모 , ro.lose[text:2], text: 획득]',
            'text: ',
            'ro.get[text:희망 , #ffff4200[text:+3]]',
          ],
        );
        expect(outline('<color=#2fac78>a<color=#c23361>b</color>c</color>d'), [
          '#ff2fac78[text:a, #ffc23361[text:b], text:c]',
          'text:d',
        ]);
        // A family that was not asked for goes, the colour inside stays.
        expect(outline('<@ro.get>희망 <color=#FF4200>+3</color></>!'), [
          'text:희망 ',
          '#ffff4200[text:+3]',
          'text:!',
        ]);
        expect(outline(r'<$ba.stun><color=#FF4200>기절</color></>'), [
          'term:ba.stun:기절',
        ]);
      });

      test('that are never closed run to the end', () {
        expect(outline('가 <color=#FF4200>나 <@ba.kw>다</> 라'), [
          'text:가 ',
          '#ffff4200[text:나 , ba.kw[text:다], text: 라]',
        ]);
      });

      test('of another form lose their tag only', () {
        // Four KR outfits (`ambienceSynesthesia#6`).
        expect(outline('<color name=#fffff>앰비언스 시네스티시아</color> 시리즈'), [
          'text:앰비언스 시네스티시아 시리즈',
        ]);
        for (final value in ['red', '#12345678', '', '#gggggg']) {
          expect(outline('a<color=$value>b</color>c'), ['text:abc']);
        }
      });

      test('drop the italics of the English texts', () {
        final segments = parseRichMarkup('knocked eight <i>zhang</i> away');
        expect(
          segments.map((segment) => (segment as RichTextRun).text).join(),
          'knocked eight zhang away',
        );
      });

      test('leave names in angle brackets alone', () {
        expect(
          outline(
            '<@lv.item><염괴포></> 포탄 <활성 오리지늄> <colorful> </color>',
            const {'lv'},
          ),
          [
            'lv.item[text:<염괴포>]',
            'text: 포탄 <활성 오리지늄> <colorful> </color>',
          ],
        );
        expect(outline('<품상: 녹빛> <{0}·{1}>'), [
          'text:<품상: 녹빛> <',
          'value:{0}',
          'text:·',
          'value:{1}',
          'text:>',
        ]);
      });
    });

    test('parseRichDescription is parseRichMarkup with the ba family', () {
      const blackboard = [
        OperatorBlackboardEntry(key: 'atk', value: 0.1),
        OperatorBlackboardEntry(key: 'atk_scale', value: 0.5),
      ];
      for (final text in [
        '단일 적에게 피해를 준다.',
        '{atk_scale:0%} 증가',
        '<@ba.vup>공격력 {atk}</> 상승',
        r'<$ba.stun>기절</> 부여',
        '<@ba.rem>2회차부터 공격력 <@ba.vup>+{atk:0%}</>, 무한 지속</>',
        r'<$ba.root><@ba.vup>속박</></> 효과',
        '+23%<@ba.talpu>(+3%)',
        preciousMetal,
        oldFriends,
        robots,
      ]) {
        expect(
          _outline(parseRichDescription(text, blackboard)),
          _outline(parseRichMarkup(text, blackboard: blackboard)),
          reason: text,
        );
      }
    });
  });
}

/// One line per segment, with the tag of every highlight.
List<String> _outline(List<RichTextSegment> segments) => [
      for (final segment in segments)
        switch (segment) {
          RichTextRun(:final text) => 'text:$text',
          RichValueRun(:final text) => 'value:$text',
          RichTermRun(:final key, :final text) => 'term:$key:$text',
          RichHighlightRun(:final children, :final tag, :final color) =>
            '${color == null ? tag : '#${color.toRadixString(16)}'}'
                '[${_outline(children).join(', ')}]',
        },
    ];
