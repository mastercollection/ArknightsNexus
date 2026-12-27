import 'package:arknight_nexus/domain/story_script.dart';
import 'package:arknight_nexus/services/story_script_parser.dart';
import 'package:flutter_test/flutter_test.dart';

/// A block in a few words, for comparing whole scripts.
Object _brief(StoryBlock block) => switch (block) {
      StoryLine(:final speaker, :final text) => '$speaker: $text',
      StoryNarration(:final text) => '- $text',
      StoryCaption(:final text) => '# $text',
      StoryPicture(:final ids, :final layout) => switch (layout) {
          StoryPictureLayout.row => 'picture ${ids.join('+')}',
          StoryPictureLayout.column => 'picture ${ids.join('/')}',
          StoryPictureLayout.grid => 'grid ${ids.join(' ')}',
        },
      StoryScene(:final backgroundId) => 'scene $backgroundId',
      StoryChoice(:final options, :final branches) => [
          options.map((option) => option.plain).join(' / '),
          for (final branch in branches)
            {
              branch.options.join('+'): [
                for (final block in branch.blocks) _brief(block),
              ],
            },
        ],
    };

List<Object> _parse(String source) =>
    [for (final block in parseStoryScript(source).blocks) _brief(block)];

List<StorySpan> _spans(String line) =>
    (parseStoryScript(line).blocks.single as StoryNarration).text.spans;

void main() {
  test('reads speech and narration, and leaves out the staging', () {
    expect(
      _parse('''
\uFEFF[HEADER(key="title_test", is_skippable=true, fit_mode="BLACK_MASK")] 第一关（前）
// a comment
[stopmusic(fadetime=1)]
[charslot(slot="m", name="avg_npc_1723_1#9\$1", duration=0)]
[name="켈시"]  {@nickname} 박사, 너
[name= "지마"]  그래.
[name='산탈라'](지티아……)
[name=""]아무도 말하지 않는다.
[name="아미야"]
[Dialog]

눈보라가 다가오고 있다.\r
'''),
      [
        '켈시: {@nickname} 박사, 너',
        '지마: 그래.',
        '산탈라: (지티아……)',
        '- 아무도 말하지 않는다.',
        '- 눈보라가 다가오고 있다.',
      ],
    );
  });

  test('keeps the text after a command it does not know', () {
    expect(
      _parse('''
[daley(time=1)]첫째
[delay=0.51]둘째
[fadetime=1.5]
[]셋째
[newcommand(text="a) b", x=1)]넷째]
[Dialog]다섯째 [둘]
[musicvolune(volume=0.4'''),
      ['- 첫째', '- 둘째', '- 셋째', '- 넷째', '- 다섯째 [둘]'],
    );
  });

  test('joins the parts of one speech', () {
    expect(
      _parse('''
[multiline(name="마을 판사")]잠깐……
[Delay(time=1)]
[multiline(name="마을 판사")] 이건
[multiline(name="마을 판사",end=true)]앗!
[multiline(name="마을 판사")]다른 말.
[multiline(name="아크토즈")]꽉 잡아.
[name="아크토즈"]셋!
'''),
      [
        '마을 판사: 잠깐…… 이건앗!',
        '마을 판사: 다른 말.',
        '아크토즈: 꽉 잡아.',
        '아크토즈: 셋!',
      ],
    );
  });

  test('reads the texts written over the picture', () {
    expect(
      _parse(r'''
[Subtitle(text="세 갈래의 유성이\n어두운 통로를 비추었다.", x=300, y=370, alignment="center")]
[subtitle]
[Sticker(id="st1", text="亲爱的玛蒂娜：", x=200,y=220, size=24)]
[Sticker(id="st1", multi = true, text="\n嗯，似乎，还差些什么……",block = true)]
[Sticker(id="st2", text="둘째")]
[Sticker(id="st1", duration=0.5, block = false)]
[Sticker(id="st1", multi = true, text="새로",block = true)]
[animtext(id = "at1", name = "group_location_stamp", style="avg_both")]<p=1>성벽 아래</><p=2>1098년 9월 25일 3:03 P.M.</>
[spellsticker(id="spell1", action="show")]<p=1>그것은 나를 꿰뚫고,</><p=2>Sá máttur stingr mik,</>
'''),
      [
        '# 세 갈래의 유성이\n어두운 통로를 비추었다.',
        '# 亲爱的玛蒂娜：\n嗯，似乎，还差些什么……',
        '# 둘째',
        '# 새로',
        '# 성벽 아래\n1098년 9월 25일 3:03 P.M.',
        '# 그것은 나를 꿰뚫고,\nSá máttur stingr mik,',
      ],
    );
  });

  test('names pictures once, and the scene when it changes', () {
    expect(
      _parse('''
[Background(image="bg_barracks",screenadapt="showall")]
하나
[Image(image="avg_ac15_9",xScale=1.5, x=-300,y=150,fadetime=1)]
[Image(image="avg_ac15_9",xScale=1, x=0,y=0)]
[Image]
[Image(image="avg_ac15_9")]
[largebg(imagegroup="bg_20_G04_1/bg_20_G04_2", solidwidth="920/920")]
[verticalbg(imagegroup="38_g17_2/38_g17_1", solidwidth=1280, solidheight="1116.25/1117.5",x=0,y=920)]
[largebgtween(duration = 4,yFrom = 920, yTo = 0, block = true,ease="InExpo")]
[verticalbg]
[verticalbg(cggroup="69_i12_1/69_i12_2", solidwidth="1600", solidheight="900/900",y=200,xScale=0.8, yScale=0.8,fadetime=0)]
[cgitem(image="cgitem_68_i17", style="cg")]
[Background(image="bg_barracks")]
둘
[Background(image="bg_black")]
[Background(image="bg_forest")]
셋
[Background(image="bg_black")]
넷
[Background(image="bg_corridor")]
'''),
      [
        'scene bg_barracks',
        '- 하나',
        'picture avg_ac15_9',
        'picture avg_ac15_9',
        'picture bg_20_G04_1+bg_20_G04_2',
        'picture 38_g17_2/38_g17_1',
        'picture 69_i12_1/69_i12_2',
        '- 둘',
        'scene bg_forest',
        '- 셋',
        'scene null',
        '- 넷',
      ],
    );
  });

  test('reads a picture of two by two parts, by the names of its files', () {
    expect(
      _parse('''
[gridbg(imagegroup="44_g13_afterglow_L1/44_g13_afterglow_R1/44_g13_afterglow_L2/44_g13_afterglow_R2", solidwidth="1280/1280/1280/1280", solidheight="720/720/720/720",x=-1280,fadetime=0)]
[largebgtween(duration = 60,yFrom = 720, yTo = 360,block = false)]
[gridbg]
[gridbg(imagegroup="38_g20_skyblue_L1/38_g20_skyblue_r1/38_g20_skyblue_L2/38_g20_skyblue_r2", solidwidth="1280/1280/1280/1280", solidheight="720/720/720/720",x=-600,y=200,fadetime=0)]
[gridbg(imagegroup="44_g14_1/44_g14_2/44_g14_3/44_g14_4", solidwidth="1280/1280/1280/1280", solidheight="720/720/720/720")]
'''),
      [
        'grid 44_g13_afterglow_L1 44_g13_afterglow_R1 '
            '44_g13_afterglow_L2 44_g13_afterglow_R2',
        'grid 38_g20_skyblue_L1 38_g20_skyblue_R1 '
            '38_g20_skyblue_L2 38_g20_skyblue_R2',
        'grid 44_g14_1 44_g14_2 44_g14_3 44_g14_4',
      ],
    );
  });

  group('a choice', () {
    test('has a branch for each answer until one names them all', () {
      expect(
        _parse('''
[Decision(options="Sorry...;That swimsuit looks good on you, Amiya.;......",values="1;2;3")]
[Predicate(references="1")]
[name="Amiya"]One.
[Predicate(references="2;3")]
[name="Amiya"]Two.
[Predicate(references="1;2;3")]
[name="Amiya"]All.
'''),
        [
          [
            'Sorry... / That swimsuit looks good on you, Amiya. / ......',
            {
              '0': ['Amiya: One.'],
            },
            {
              '1+2': ['Amiya: Two.'],
            },
          ],
          'Amiya: All.',
        ],
      );
    });

    test('without branches leads on', () {
      expect(
        _parse('''
[Decision(options="확실히 수상해.", values="1")]
[Predicate(references="1")]
가
[Decision(options="때가 된 것 같아.", values="1;2")]
[Predicate(references="1;2")]
나
[Decision(options="하나;둘", values="1;2")]
다
'''),
        [
          ['확실히 수상해.'],
          '- 가',
          ['때가 된 것 같아.'],
          '- 나',
          ['하나 / 둘'],
          '- 다',
        ],
      );
    });

    // main_17-09_end and st_10-01.
    test('has no branch for answers that nothing follows', () {
      expect(
        _parse('''
[Decision(options="믿어.;잘 모르겠어.;……", values="1;2;3")]
[Predicate(references="1;2")]
[Predicate(references="1")]
가
[Predicate(references="2")]
[Background(image="bg_forest")]
[Predicate(references="1;2;3")]
나
'''),
        [
          [
            '믿어. / 잘 모르겠어. / ……',
            {
              '0': ['- 가'],
            },
          ],
          '- 나',
        ],
      );
    });

    // main_16-08_end.
    test('inside a branch numbers its answers from 1 again', () {
      expect(
        _parse('''
[Decision(options="고개를 젓는다;고개를 끄덕인다", values="1;2")]
[Predicate(references="1")]
가
[Decision(options="아니야, 계속해.", values="1")]
[Predicate(references="1")]
나
[Predicate(references="2")]
다
[Predicate(references="1;2")]
라
'''),
        [
          [
            '고개를 젓는다 / 고개를 끄덕인다',
            {
              '0': [
                '- 가',
                ['아니야, 계속해.'],
                '- 나',
              ],
            },
            {
              '1': ['- 다'],
            },
          ],
          '- 라',
        ],
      );
    });

    // main_07-01_beg: the end names the answers of the inner choices only.
    test('ends with the answers of the choices inside it', () {
      expect(
        _parse('''
[Decision(options="（默許）;（出聲阻止）", values="1;2")]
[Predicate(references="1")]
[Decision(options="四;五", values="4;5")]
[Predicate(references="4")]
A
[Predicate(references="5")]
B
[Predicate(references="2")]
C
[Decision(options="七;八", values="7;8")]
[Predicate(references="7")]
D
[Predicate(references="8")]
E
[Predicate(references="4;5;7;8")]
F
'''),
        [
          [
            '（默許） / （出聲阻止）',
            {
              '0': [
                [
                  '四 / 五',
                  {
                    '0': ['- A'],
                  },
                  {
                    '1': ['- B'],
                  },
                ],
              ],
            },
            {
              '1': [
                '- C',
                [
                  '七 / 八',
                  {
                    '0': ['- D'],
                  },
                  {
                    '1': ['- E'],
                  },
                ],
              ],
            },
          ],
          '- F',
        ],
      );
    });

    test('that has not the answers asked about shows the text to all', () {
      expect(
        _parse('''
[Decision(options="하나;둘", values="1;2")]
[Predicate(references="3")]
가
[Predicate(references="1")]
나
'''),
        [
          ['하나 / 둘'],
          '- 가',
          '- 나',
        ],
      );
    });
  });

  group('a text', () {
    test('has the styles of its tags', () {
      expect(_spans('<i>Lemuen</i>은 <b>웃</b>었다'), [
        const StorySpan('Lemuen', italic: true),
        const StorySpan('은 '),
        const StorySpan('웃', bold: true),
        const StorySpan('었다'),
      ]);
      expect(_spans('<color=#ff0000>源石<i>必</i></color>。'), [
        const StorySpan('源石', color: 0xff0000),
        const StorySpan('必', color: 0xff0000, italic: true),
        const StorySpan('。'),
      ]);
      expect(_spans('<p=2>망일</>'), [const StorySpan('망일')]);
    });

    test('keeps what only looks like a tag, and the no-break space', () {
      expect(_spans('a < b, {@nbs}c </i>d'), [
        const StorySpan('a < b, \u00a0c d'),
      ]);
    });

    test('is absent when only its tags are there', () {
      expect(_parse('<i></i>\n<p=1> </>'), isEmpty);
    });
  });

  test('a script of commands only is empty', () {
    final script = parseStoryScript('[Dialog]\n[Background(image="a")]\n');
    expect(script.isEmpty, isTrue);
    expect(parseStoryScript('글').isEmpty, isFalse);
  });
}
