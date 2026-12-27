/// Strings of the cast of a story. Keys start with `story_cast.`; give every
/// key a value for all five locales.
const Map<String, Map<String, String>> storyCastExtraMessages = {
  'kr': {
    'story_cast.title': '등장인물',
    'story_cast.spoiler': '누가 나오는지 미리 알게 됩니다',
    'story_cast.lines': '대사 {count}줄',
    'story_cast.most': '대사가 많은 {count}명',
    'story_cast.all': '{count}명 모두 보기',
    'story_cast.note':
        '스토리에 표시된 이름별로 대사를 셉니다. 이름이 “???”로 나온 대사는 빠집니다. 이름이 같은 오퍼레이터가 있으면 초상화를 표시합니다.',
    'story_cast.nobody': '이 스토리에는 기록된 화자가 없습니다',
    'story_cast.failed': '등장인물을 불러오지 못했습니다',
  },
  'cn': {
    'story_cast.title': '登场人物',
    'story_cast.spoiler': '会提前知道有谁登场',
    'story_cast.lines': '台词{count}句',
    'story_cast.most': '台词最多的{count}人',
    'story_cast.all': '查看全部{count}人',
    'story_cast.note': '按剧情中显示的名字统计台词，名字显示为“？？？”的台词不计入。有同名干员时显示其头像。',
    'story_cast.nobody': '该剧情没有记录说话人',
    'story_cast.failed': '登场人物加载失败',
  },
  'jp': {
    'story_cast.title': '登場人物',
    'story_cast.spoiler': '誰が登場するかが先に分かります',
    'story_cast.lines': 'セリフ{count}行',
    'story_cast.most': 'セリフの多い{count}人',
    'story_cast.all': '{count}人をすべて表示',
    'story_cast.note':
        'ストーリーに表示される名前ごとにセリフを数えています。名前が「？？？」のセリフは含みません。同じ名前のオペレーターがいる場合は、その画像を表示します。',
    'story_cast.nobody': 'このストーリーには話者の記録がありません',
    'story_cast.failed': '登場人物を読み込めませんでした',
  },
  'tw': {
    'story_cast.title': '登場人物',
    'story_cast.spoiler': '會提前知道有誰登場',
    'story_cast.lines': '台詞{count}句',
    'story_cast.most': '台詞最多的{count}人',
    'story_cast.all': '查看全部{count}人',
    'story_cast.note': '依劇情中顯示的名字統計台詞，名字顯示為「？？？」的台詞不計入。有同名幹員時顯示其頭像。',
    'story_cast.nobody': '此劇情沒有記錄說話者',
    'story_cast.failed': '登場人物載入失敗',
  },
  'en': {
    'story_cast.title': 'Characters',
    'story_cast.spoiler': 'Reveals who appears in the story',
    'story_cast.lines': 'Lines: {count}',
    'story_cast.most': 'The {count} with the most lines',
    'story_cast.all': 'Show all {count}',
    'story_cast.note':
        'Lines are counted by the name shown in the story. Lines spoken as “???” are left out. A portrait is shown where an operator has the same name.',
    'story_cast.nobody': 'No speakers are recorded for this story',
    'story_cast.failed': 'The characters could not be loaded',
  },
};
