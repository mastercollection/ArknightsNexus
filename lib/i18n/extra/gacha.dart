/// Strings of the headhunting simulator. Keys start with `gacha.`; give
/// every key a value for all five locales.
const Map<String, Map<String, String>> gachaExtraMessages = {
  'kr': {
    'gacha.tool.title': '헤드헌팅 시뮬레이터',
    'gacha.tool.summary': '배너를 골라 헤드헌팅 결과와 확률을 확인합니다.',
    'gacha.stars': '{rarity}★',
    'gacha.banner.title': '배너',
    'gacha.type.standard': '표준',
    'gacha.type.limited': '한정',
    'gacha.type.collaboration': '콜라보',
    'gacha.type.kernel': '커널',
    'gacha.type.orienteering': '지향',
    'gacha.kind.standard': '표준 헤드헌팅',
    'gacha.kind.limited': '한정 헤드헌팅',
    'gacha.kind.collaboration': '콜라보 한정 헤드헌팅',
    'gacha.kind.kernel': '커널 헤드헌팅',
    'gacha.kind.kernelLocating': '커널 로케이팅',
    'gacha.kind.orienteering': '지향 헤드헌팅',
    'gacha.kind.returning': '복귀 헤드헌팅',
    'gacha.kind.celebration': '셀러브레이션 헤드헌팅',
    'gacha.kind.kernelCelebration': '커널 셀레브레이션',
    'gacha.kind.other': '기타 ({type})',
    'gacha.dates.from': '{date}부터',
    'gacha.dates.source': '{source} 서버 {dates}',
    'gacha.estimate': '{month} 예상 (추정)',
    'gacha.estimate.none': '시기 추정 불가',
    'gacha.pools.open': '배너 목록에서 고르기',
    'gacha.pools.change': '다른 배너 고르기',
    'gacha.pools.title': '배너 선택',
    'gacha.pools.search': '배너 또는 오퍼레이터 검색',
    'gacha.pools.none': '조건에 맞는 배너가 없습니다',
    'gacha.pools.group.open': '진행 중 {count}',
    'gacha.pools.group.upcoming': '예정 {count}',
    'gacha.pools.group.ahead': '미실장 {count}',
    'gacha.pools.group.past': '종료 {count}',
    'gacha.pools.ahead.note':
        '이 지역에 아직 열리지 않은 CN 서버의 배너입니다. 이름과 날짜는 CN 서버 기준이며, 예상 시기는 최근 '
            '한정·콜라보 배너의 서버 간 간격으로 추정했습니다. 날짜로 비교한 목록이라 이미 열린 복각 배너가 섞여 있을 '
            '수 있습니다.',
    'gacha.pool.leave': '배너 선택 해제',
    'gacha.pool.unknown': '링크의 배너를 이 지역의 데이터에서 찾을 수 없습니다.',
    'gacha.pool.free': '무료 헤드헌팅 제공 · {dates}',
    'gacha.pool.tickets': '전용 허가증: {names}',
    'gacha.rule.guarantee.once': '{pulls}회 안에 {name} 확정 (1회)',
    'gacha.rule.guarantee.repeat': '{pulls}회마다 {name} 확정',
    'gacha.rule.guarantee.featured': '픽업 6★',
    'gacha.rule.guarantee.unset': '{pulls}회 확정은 6★ 픽업을 골라야 적용됩니다.',
    'gacha.rule.only6': '6★은 정해진 {count}명 중에서만 등장',
    'gacha.rule.selection': '"{name}" 규칙은 수치가 데이터에 없어 반영하지 않습니다.',
    'gacha.rule.other': '이 앱이 모르는 유형입니다. 표준 헤드헌팅 규칙으로 계산합니다.',
    'gacha.slots.title': '{stars} 픽업',
    'gacha.slots.share': '{stars} 중 {share}',
    'gacha.slots.none': '픽업 없음',
    'gacha.slots.unknown': '데이터에 없음',
    'gacha.slots.choose': '최대 {count}명 선택',
    'gacha.slots.empty': '추가',
    'gacha.slots.pick': '{stars} 픽업 선택',
    'gacha.inferred.mark': '추정',
    'gacha.inferred.name': '{name} (추정)',
    'gacha.inferred.note':
        '"추정" 픽업은 데이터에 적혀 있지 않아 배너 시작일에 처음 등장한 오퍼레이터로 추정했습니다. 다르면 직접 '
            '바꿔 주세요.',
    'gacha.missing.note':
        '이 배너의 {stars} 픽업은 {total}명이지만 지금 {count}명만 채워져 있습니다. 빠진 픽업을 '
            '추가할 때까지 채워진 픽업은 자기 몫({share})으로만 나옵니다.',
    'gacha.change.hint': '배너나 픽업을 바꾸면 지금까지의 결과가 지워집니다.',
    'gacha.stat.pulls': '헤드헌팅',
    'gacha.stat.since': '마지막 6★ 이후',
    'gacha.stat.next': '다음 6★ 확률',
    'gacha.until.five': '{stars} 이상 확정까지 {count}회',
    'gacha.until.guarantee': '{name} 확정까지 {count}회',
    'gacha.pull.count': '{count}회',
    'gacha.pull.semantics': '헤드헌팅 {count}회',
    'gacha.pull.featured': '픽업',
    'gacha.pull.guaranteed': '확정',
    'gacha.reset': '결과 초기화',
    'gacha.empty.title': '아직 결과가 없습니다',
    'gacha.empty.message': '횟수 버튼을 누르면 결과가 여기에 표시됩니다.',
    'gacha.batch.title': '최근 결과 ({count}회)',
    'gacha.collection.title': '획득한 오퍼레이터 {count}명',
    'gacha.collection.group': '{operators}명 · 총 {copies}회',
    'gacha.export.open': '이미지로 저장',
    'gacha.export.title': '결과 이미지',
    'gacha.export.save': '저장',
    'gacha.export.wait': '이미지를 준비하는 중...',
    'gacha.export.saved': '이미지를 저장했습니다.',
    'gacha.export.failed': '이미지를 저장하지 못했습니다.',
    'gacha.export.note': '시뮬레이션 결과이며 실제 헤드헌팅 기록이 아닙니다.',
    'gacha.help.title': '시뮬레이션 규칙',
    'gacha.help.rates': '기본 확률',
    'gacha.help.rates.pity':
        '{start}회 연속으로 {six}이 나오지 않으면 다음 회부터 {six} 확률이 1회마다 {step}p씩 '
            '오릅니다. {six}이 나오면 처음으로 돌아갑니다.',
    'gacha.help.rates.five': '배너마다 처음 {count}회 안에 {five} 이상이 한 번 확정됩니다.',
    'gacha.help.featured': '픽업 비율',
    'gacha.help.featured.line': '{type}: {six} 중 {share6}, {five} 중 {share5}',
    'gacha.help.featured.guarantee':
        '한정 배너의 300회, 콜라보 배너의 120회 확정은 목록에서 그 배너를 골랐을 때 적용됩니다. 확정 규칙이 '
            '데이터에 없는 배너에는 없습니다.',
    'gacha.help.pools': '현재 등장 오퍼레이터 수',
    'gacha.help.pools.note':
        '이 지역의 데이터로 센 수입니다. 표준과 커널은 {six}과 {five}만 나누고 4★ 이하는 양쪽에 모두 '
            '넣었습니다. 이 구분은 앱의 해석이라 게임과 다를 수 있습니다.',
    'gacha.help.sources': '수치의 출처',
    'gacha.help.sources.text':
        '기본 확률, 처음 10회 규칙, 배너별 확정 횟수, 지향 헤드헌팅의 비율은 게임 데이터에 있는 값입니다. '
            '50회 이후의 상승 폭과 표준·한정·콜라보·커널의 픽업 비율은 데이터에 없어 앱이 정한 값입니다.',
    'gacha.help.limits': '반영하지 않는 것',
    'gacha.help.limits.selection':
        '일정 횟수 뒤 픽업을 확정하는 "셀렉션" 규칙은 이름만 있고 수치가 없어 반영하지 않습니다.',
    'gacha.help.limits.celebration':
        '셀러브레이션 헤드헌팅은 정해진 6★ 명단에서 같은 확률로 뽑습니다. 명단에 딸린 획득 횟수(1명)는 규칙 '
            '설명이 데이터에 없어 반영하지 않습니다.',
    'gacha.help.limits.past':
        '한정 배너에 함께 나오는 지난 한정 오퍼레이터는 넣지 않았습니다. 지난 배너도 지금의 오퍼레이터 목록으로 '
            '계산합니다.',
    'gacha.help.limits.inferred':
        '픽업이 비어 있는 배너는 데이터에 픽업이 없는 것입니다. 직접 골라 넣을 수 있습니다. 한정 배너의 6★ '
            '픽업이 2명이라는 것은 앱의 해석이며, 1명만 알 수 있을 때는 그 1명 몫만 계산합니다.',
  },
  'cn': {
    'gacha.tool.title': '寻访模拟器',
    'gacha.tool.summary': '选择卡池，模拟寻访结果与概率。',
    'gacha.stars': '{rarity}★',
    'gacha.banner.title': '卡池',
    'gacha.type.standard': '标准',
    'gacha.type.limited': '限定',
    'gacha.type.collaboration': '联动',
    'gacha.type.kernel': '中坚',
    'gacha.type.orienteering': '定向甄选',
    'gacha.kind.standard': '标准寻访',
    'gacha.kind.limited': '限定寻访',
    'gacha.kind.collaboration': '联动限定寻访',
    'gacha.kind.kernel': '中坚寻访',
    'gacha.kind.kernelLocating': '中坚甄选',
    'gacha.kind.orienteering': '定向甄选',
    'gacha.kind.returning': '归航寻访',
    'gacha.kind.celebration': '庆典寻访',
    'gacha.kind.kernelCelebration': '庆典寻访·中坚',
    'gacha.kind.other': '其他（{type}）',
    'gacha.dates.from': '{date} 起',
    'gacha.dates.source': '{source} 服 {dates}',
    'gacha.estimate': '预计 {month}（估算）',
    'gacha.estimate.none': '无法估算时间',
    'gacha.pools.open': '从卡池列表选择',
    'gacha.pools.change': '选择其他卡池',
    'gacha.pools.title': '选择卡池',
    'gacha.pools.search': '搜索卡池或干员',
    'gacha.pools.none': '没有符合条件的卡池',
    'gacha.pools.group.open': '进行中 {count}',
    'gacha.pools.group.upcoming': '即将开始 {count}',
    'gacha.pools.group.ahead': '未实装 {count}',
    'gacha.pools.group.past': '已结束 {count}',
    'gacha.pools.ahead.note':
        '这些是本地区尚未开放的国服卡池。名称与日期以国服为准，预计时间根据近期限定与联动卡池的服务器间隔估算。列表按日期比较得出，可'
            '能包含本地区已开放的复刻卡池。',
    'gacha.pool.leave': '取消选择卡池',
    'gacha.pool.unknown': '在该地区的数据中找不到链接指向的卡池。',
    'gacha.pool.free': '提供免费寻访 · {dates}',
    'gacha.pool.tickets': '专用凭证：{names}',
    'gacha.rule.guarantee.once': '{pulls} 次内必得{name}（仅一次）',
    'gacha.rule.guarantee.repeat': '每 {pulls} 次内必得{name}',
    'gacha.rule.guarantee.featured': '概率提升的 6★',
    'gacha.rule.guarantee.unset': '选择概率提升的 6★ 后，{pulls} 次保底才会生效。',
    'gacha.rule.only6': '6★ 仅从指定的 {count} 名干员中出现',
    'gacha.rule.selection': '“{name}”规则在数据中没有数值，未计入模拟。',
    'gacha.rule.other': '本应用尚不了解的类型，按标准寻访规则计算。',
    'gacha.slots.title': '{stars} 概率提升',
    'gacha.slots.share': '占 {stars} 的 {share}',
    'gacha.slots.none': '无概率提升',
    'gacha.slots.unknown': '数据中未注明',
    'gacha.slots.choose': '最多选择 {count} 名',
    'gacha.slots.empty': '添加',
    'gacha.slots.pick': '选择 {stars} 概率提升干员',
    'gacha.inferred.mark': '推测',
    'gacha.inferred.name': '{name}（推测）',
    'gacha.inferred.note': '标为“推测”的干员未写在数据中，是根据卡池开放当天首次登场推测的。如有不符，请自行更改。',
    'gacha.missing.note': '该卡池有 {total} 名 {stars} 概率提升干员，目前只填入了 {count} '
        '名。补全之前，已填入的干员只按自己的份额（{share}）计算。',
    'gacha.change.hint': '更换卡池或概率提升干员会清除当前结果。',
    'gacha.stat.pulls': '寻访次数',
    'gacha.stat.since': '距上次 6★',
    'gacha.stat.next': '下次 6★ 概率',
    'gacha.until.five': '{count} 次内必得 {stars} 以上',
    'gacha.until.guarantee': '{count} 次内必得{name}',
    'gacha.pull.count': '{count}次',
    'gacha.pull.semantics': '寻访 {count} 次',
    'gacha.pull.featured': '概率提升',
    'gacha.pull.guaranteed': '保底',
    'gacha.reset': '清除结果',
    'gacha.empty.title': '尚无结果',
    'gacha.empty.message': '点击次数按钮后，结果会显示在这里。',
    'gacha.batch.title': '最近结果（{count} 次）',
    'gacha.collection.title': '已获得干员 {count} 名',
    'gacha.collection.group': '{operators} 名 · 共 {copies} 次',
    'gacha.export.open': '保存为图片',
    'gacha.export.title': '结果图片',
    'gacha.export.save': '保存',
    'gacha.export.wait': '正在准备图片...',
    'gacha.export.saved': '图片已保存。',
    'gacha.export.failed': '图片保存失败。',
    'gacha.export.note': '此为模拟结果，并非实际寻访记录。',
    'gacha.help.title': '模拟规则',
    'gacha.help.rates': '基础概率',
    'gacha.help.rates.pity':
        '连续 {start} 次未获得 {six} 时，从下一次起每次 {six} 概率提高 {step}，获得 {six} '
            '后恢复。',
    'gacha.help.rates.five': '每个卡池的前 {count} 次内必得一次 {five} 以上。',
    'gacha.help.featured': '概率提升占比',
    'gacha.help.featured.line': '{type}：占 {six} 的 {share6}，占 {five} 的 {share5}',
    'gacha.help.featured.guarantee':
        '限定卡池的 300 次与联动卡池的 120 次保底，在从列表中选择该卡池时生效。数据中没有保底规则的卡池则不适用。',
    'gacha.help.pools': '当前可出现的干员数',
    'gacha.help.pools.note': '根据本地区的数据统计。标准与中坚仅区分 {six} 和 {five}，4★ '
        '及以下两边都会出现。这是本应用的理解，可能与游戏不同。',
    'gacha.help.sources': '数值来源',
    'gacha.help.sources.text': '基础概率、前 10 次规则、各卡池的保底次数以及定向甄选的占比来自游戏数据。50 '
        '次之后的提升幅度，以及标准、限定、联动、中坚的概率提升占比不在数据中，由本应用设定。',
    'gacha.help.limits': '未计入的内容',
    'gacha.help.limits.selection': '达到一定次数后必得概率提升干员的“选调”规则，数据中只有名称而无数值，因此未计入。',
    'gacha.help.limits.celebration':
        '庆典寻访按相同概率从指定的 6★ 名单中抽取。名单附带的获得数量（1 名）在数据中没有规则说明，因此未计入。',
    'gacha.help.limits.past': '限定卡池中同时出现的往期限定干员未计入。往期卡池也按当前的干员名单计算。',
    'gacha.help.limits.inferred':
        '概率提升为空的卡池，是因为数据中没有相关信息，可自行选择。限定卡池有 2 名 6★ 概率提升干员是本应用的理解；只知道 1 '
            '名时，仅计算该干员的份额。',
  },
  'jp': {
    'gacha.tool.title': 'スカウトシミュレーター',
    'gacha.tool.summary': 'スカウトを選び、結果と確率を試せます。',
    'gacha.stars': '★{rarity}',
    'gacha.banner.title': 'スカウト',
    'gacha.type.standard': 'スタンダード',
    'gacha.type.limited': 'リミテッド',
    'gacha.type.collaboration': 'コラボ',
    'gacha.type.kernel': '中堅',
    'gacha.type.orienteering': 'セレクト',
    'gacha.kind.standard': 'スタンダードスカウト',
    'gacha.kind.limited': 'リミテッドスカウト',
    'gacha.kind.collaboration': 'コラボスカウト',
    'gacha.kind.kernel': '中堅スカウト',
    'gacha.kind.kernelLocating': '中堅セレクトスカウト',
    'gacha.kind.orienteering': 'セレクトスカウト',
    'gacha.kind.returning': '帰航スカウト',
    'gacha.kind.celebration': 'スペシャルスカウト',
    'gacha.kind.kernelCelebration': 'スペシャルスカウト・中堅',
    'gacha.kind.other': 'その他（{type}）',
    'gacha.dates.from': '{date}から',
    'gacha.dates.source': '{source}版 {dates}',
    'gacha.estimate': '{month}頃（推定）',
    'gacha.estimate.none': '時期の推定なし',
    'gacha.pools.open': 'スカウト一覧から選ぶ',
    'gacha.pools.change': '別のスカウトを選ぶ',
    'gacha.pools.title': 'スカウトを選択',
    'gacha.pools.search': 'スカウト・オペレーターを検索',
    'gacha.pools.none': '該当するスカウトがありません',
    'gacha.pools.group.open': '開催中 {count}',
    'gacha.pools.group.upcoming': '開催予定 {count}',
    'gacha.pools.group.ahead': '未実装 {count}',
    'gacha.pools.group.past': '終了 {count}',
    'gacha.pools.ahead.note':
        'この地域でまだ開催されていない中国版のスカウトです。名称と日付は中国版のもので、時期は最近の限定・コラボスカウトのサーバー間'
            'の差から推定しています。日付で比べた一覧のため、すでに開催された復刻スカウトが混ざることがあります。',
    'gacha.pool.leave': 'スカウトの選択を解除',
    'gacha.pool.unknown': 'リンク先のスカウトはこの地域のデータにありません。',
    'gacha.pool.free': '無料スカウトあり · {dates}',
    'gacha.pool.tickets': '専用スカウト券：{names}',
    'gacha.rule.guarantee.once': '{pulls}回以内に{name}が確定（1回のみ）',
    'gacha.rule.guarantee.repeat': '{pulls}回ごとに{name}が確定',
    'gacha.rule.guarantee.featured': 'ピックアップ★6',
    'gacha.rule.guarantee.unset': '{pulls}回の確定は、ピックアップ★6を選ぶと適用されます。',
    'gacha.rule.only6': '★6は指定の{count}名からのみ出現',
    'gacha.rule.selection': '「{name}」のルールはデータに数値がないため反映していません。',
    'gacha.rule.other': '未対応の種類です。スタンダードスカウトのルールで計算します。',
    'gacha.slots.title': '{stars} ピックアップ',
    'gacha.slots.share': '{stars}のうち{share}',
    'gacha.slots.none': 'ピックアップなし',
    'gacha.slots.unknown': 'データになし',
    'gacha.slots.choose': '最大{count}名まで選択',
    'gacha.slots.empty': '追加',
    'gacha.slots.pick': '{stars} ピックアップを選択',
    'gacha.inferred.mark': '推定',
    'gacha.inferred.name': '{name}（推定）',
    'gacha.inferred.note':
        '「推定」のピックアップはデータに記載がなく、開始日に初登場したオペレーターから推定しています。違う場合は変更してください。',
    'gacha.missing.note':
        'このスカウトの{stars}ピックアップは{total}名ですが、いまは{count}名しか入っていません。残りを追加するま'
            'で、入っているピックアップは自分の分（{share}）だけで計算します。',
    'gacha.change.hint': 'スカウトやピックアップを変えると、これまでの結果は消えます。',
    'gacha.stat.pulls': 'スカウト回数',
    'gacha.stat.since': '最後の★6から',
    'gacha.stat.next': '次の★6確率',
    'gacha.until.five': '{stars}以上確定まで{count}回',
    'gacha.until.guarantee': '{name}確定まで{count}回',
    'gacha.pull.count': '{count}回',
    'gacha.pull.semantics': 'スカウト{count}回',
    'gacha.pull.featured': 'ピックアップ',
    'gacha.pull.guaranteed': '確定',
    'gacha.reset': '結果をリセット',
    'gacha.empty.title': 'まだ結果がありません',
    'gacha.empty.message': '回数のボタンを押すと、結果がここに表示されます。',
    'gacha.batch.title': '直近の結果（{count}回）',
    'gacha.collection.title': '獲得したオペレーター {count}名',
    'gacha.collection.group': '{operators}名 · 計{copies}回',
    'gacha.export.open': '画像で保存',
    'gacha.export.title': '結果の画像',
    'gacha.export.save': '保存',
    'gacha.export.wait': '画像を準備中...',
    'gacha.export.saved': '画像を保存しました。',
    'gacha.export.failed': '画像を保存できませんでした。',
    'gacha.export.note': 'シミュレーションの結果で、実際のスカウト記録ではありません。',
    'gacha.help.title': 'シミュレーションのルール',
    'gacha.help.rates': '基本確率',
    'gacha.help.rates.pity':
        '{start}回続けて{six}が出ないと、次の回から{six}の確率が1回ごとに{step}ずつ上がります。{six}が出'
            'ると元に戻ります。',
    'gacha.help.rates.five': 'スカウトごとに最初の{count}回以内に{five}以上が1回確定します。',
    'gacha.help.featured': 'ピックアップの割合',
    'gacha.help.featured.line': '{type}：{six}のうち{share6}、{five}のうち{share5}',
    'gacha.help.featured.guarantee':
        'リミテッドの300回、コラボの120回の確定は、一覧からそのスカウトを選んだときに適用されます。データに確定ルールがないスカ'
            'ウトにはありません。',
    'gacha.help.pools': '現在の出現オペレーター数',
    'gacha.help.pools.note':
        'この地域のデータから数えた人数です。スタンダードと中堅で分けるのは{six}と{five}だけで、★4以下は両方に入れていま'
            'す。この分け方はアプリの解釈で、ゲームと異なる場合があります。',
    'gacha.help.sources': '数値の出典',
    'gacha.help.sources.text':
        '基本確率、最初の10回のルール、スカウトごとの確定回数、セレクトの割合はゲームデータの値です。50回以降の上昇幅と、スタンダ'
            'ード・リミテッド・コラボ・中堅のピックアップの割合はデータにないため、アプリが決めた値です。',
    'gacha.help.limits': '反映していないこと',
    'gacha.help.limits.selection':
        '一定回数でピックアップが確定する「指名」のルールは、データに名称しかなく数値がないため反映していません。',
    'gacha.help.limits.celebration':
        'スペシャルスカウトは、指定の★6一覧から同じ確率で選びます。一覧に付いている獲得数（1名）はデータにルールの説明がないため反'
            '映していません。',
    'gacha.help.limits.past':
        'リミテッドで一緒に出る過去の限定オペレーターは含めていません。過去のスカウトも現在のオペレーター一覧で計算します。',
    'gacha.help.limits.inferred':
        'ピックアップが空のスカウトは、データに記載がないものです。自分で選んで入れられます。リミテッドの★6ピックアップを2名とする'
            'のはアプリの解釈で、1名しか分からないときはその1名の分だけを計算します。',
  },
  'tw': {
    'gacha.tool.title': '尋訪模擬器',
    'gacha.tool.summary': '選擇卡池，模擬尋訪結果與機率。',
    'gacha.stars': '{rarity}★',
    'gacha.banner.title': '卡池',
    'gacha.type.standard': '標準',
    'gacha.type.limited': '限定',
    'gacha.type.collaboration': '聯動',
    'gacha.type.kernel': '中堅',
    'gacha.type.orienteering': '定向甄選',
    'gacha.kind.standard': '標準尋訪',
    'gacha.kind.limited': '限定尋訪',
    'gacha.kind.collaboration': '聯動限定尋訪',
    'gacha.kind.kernel': '中堅尋訪',
    'gacha.kind.kernelLocating': '中堅甄選',
    'gacha.kind.orienteering': '定向甄選',
    'gacha.kind.returning': '歸航尋訪',
    'gacha.kind.celebration': '羅德島歡慶',
    'gacha.kind.kernelCelebration': '羅德島歡慶·中堅',
    'gacha.kind.other': '其他（{type}）',
    'gacha.dates.from': '{date} 起',
    'gacha.dates.source': '{source} 伺服器 {dates}',
    'gacha.estimate': '預計 {month}（估算）',
    'gacha.estimate.none': '無法估算時間',
    'gacha.pools.open': '從卡池列表選擇',
    'gacha.pools.change': '選擇其他卡池',
    'gacha.pools.title': '選擇卡池',
    'gacha.pools.search': '搜尋卡池或幹員',
    'gacha.pools.none': '沒有符合條件的卡池',
    'gacha.pools.group.open': '進行中 {count}',
    'gacha.pools.group.upcoming': '即將開始 {count}',
    'gacha.pools.group.ahead': '未實裝 {count}',
    'gacha.pools.group.past': '已結束 {count}',
    'gacha.pools.ahead.note': '這些是本地區尚未開放的 CN 伺服器卡池。名稱與日期以 CN '
        '伺服器為準，預計時間依近期限定與聯動卡池的伺服器間隔估算。清單依日期比較得出，可能包含本地區已開放的復刻卡池。',
    'gacha.pool.leave': '取消選擇卡池',
    'gacha.pool.unknown': '在此地區的資料中找不到連結所指的卡池。',
    'gacha.pool.free': '提供免費尋訪 · {dates}',
    'gacha.pool.tickets': '專用憑證：{names}',
    'gacha.rule.guarantee.once': '{pulls} 次內必得{name}（僅一次）',
    'gacha.rule.guarantee.repeat': '每 {pulls} 次內必得{name}',
    'gacha.rule.guarantee.featured': '機率提升的 6★',
    'gacha.rule.guarantee.unset': '選擇機率提升的 6★ 後，{pulls} 次保底才會生效。',
    'gacha.rule.only6': '6★ 僅從指定的 {count} 名幹員中出現',
    'gacha.rule.selection': '「{name}」規則在資料中沒有數值，未計入模擬。',
    'gacha.rule.other': '本應用尚不了解的類型，依標準尋訪規則計算。',
    'gacha.slots.title': '{stars} 機率提升',
    'gacha.slots.share': '佔 {stars} 的 {share}',
    'gacha.slots.none': '無機率提升',
    'gacha.slots.unknown': '資料中未註明',
    'gacha.slots.choose': '最多選擇 {count} 名',
    'gacha.slots.empty': '新增',
    'gacha.slots.pick': '選擇 {stars} 機率提升幹員',
    'gacha.inferred.mark': '推測',
    'gacha.inferred.name': '{name}（推測）',
    'gacha.inferred.note': '標為「推測」的幹員未寫在資料中，是依卡池開放當天首次登場推測的。如有不符，請自行更改。',
    'gacha.missing.note': '此卡池有 {total} 名 {stars} 機率提升幹員，目前只填入了 {count} '
        '名。補齊之前，已填入的幹員只依自己的份額（{share}）計算。',
    'gacha.change.hint': '更換卡池或機率提升幹員會清除目前結果。',
    'gacha.stat.pulls': '尋訪次數',
    'gacha.stat.since': '距上次 6★',
    'gacha.stat.next': '下次 6★ 機率',
    'gacha.until.five': '{count} 次內必得 {stars} 以上',
    'gacha.until.guarantee': '{count} 次內必得{name}',
    'gacha.pull.count': '{count}次',
    'gacha.pull.semantics': '尋訪 {count} 次',
    'gacha.pull.featured': '機率提升',
    'gacha.pull.guaranteed': '保底',
    'gacha.reset': '清除結果',
    'gacha.empty.title': '尚無結果',
    'gacha.empty.message': '點擊次數按鈕後，結果會顯示在這裡。',
    'gacha.batch.title': '最近結果（{count} 次）',
    'gacha.collection.title': '已獲得幹員 {count} 名',
    'gacha.collection.group': '{operators} 名 · 共 {copies} 次',
    'gacha.export.open': '儲存為圖片',
    'gacha.export.title': '結果圖片',
    'gacha.export.save': '儲存',
    'gacha.export.wait': '正在準備圖片...',
    'gacha.export.saved': '圖片已儲存。',
    'gacha.export.failed': '圖片儲存失敗。',
    'gacha.export.note': '此為模擬結果，並非實際尋訪紀錄。',
    'gacha.help.title': '模擬規則',
    'gacha.help.rates': '基礎機率',
    'gacha.help.rates.pity':
        '連續 {start} 次未獲得 {six} 時，從下一次起每次 {six} 機率提高 {step}，獲得 {six} '
            '後恢復。',
    'gacha.help.rates.five': '每個卡池的前 {count} 次內必得一次 {five} 以上。',
    'gacha.help.featured': '機率提升佔比',
    'gacha.help.featured.line': '{type}：佔 {six} 的 {share6}，佔 {five} 的 {share5}',
    'gacha.help.featured.guarantee':
        '限定卡池的 300 次與聯動卡池的 120 次保底，在從列表中選擇該卡池時生效。資料中沒有保底規則的卡池則不適用。',
    'gacha.help.pools': '目前可出現的幹員數',
    'gacha.help.pools.note': '依本地區的資料統計。標準與中堅僅區分 {six} 和 {five}，4★ '
        '及以下兩邊都會出現。這是本應用的理解，可能與遊戲不同。',
    'gacha.help.sources': '數值來源',
    'gacha.help.sources.text': '基礎機率、前 10 次規則、各卡池的保底次數以及定向甄選的佔比來自遊戲資料。50 '
        '次之後的提升幅度，以及標準、限定、聯動、中堅的機率提升佔比不在資料中，由本應用設定。',
    'gacha.help.limits': '未計入的內容',
    'gacha.help.limits.selection': '達到一定次數後必得機率提升幹員的「指名」規則，資料中只有名稱而無數值，因此未計入。',
    'gacha.help.limits.celebration':
        '羅德島歡慶依相同機率從指定的 6★ 名單中抽取。名單附帶的獲得數量（1 名）在資料中沒有規則說明，因此未計入。',
    'gacha.help.limits.past': '限定卡池中同時出現的往期限定幹員未計入。往期卡池也依目前的幹員名單計算。',
    'gacha.help.limits.inferred':
        '機率提升為空的卡池，是因為資料中沒有相關資訊，可自行選擇。限定卡池有 2 名 6★ 機率提升幹員是本應用的理解；只知道 1 '
            '名時，僅計算該幹員的份額。',
  },
  'en': {
    'gacha.tool.title': 'Headhunting simulator',
    'gacha.tool.summary': 'Try a banner and see results and odds.',
    'gacha.stars': '{rarity}★',
    'gacha.banner.title': 'Banner',
    'gacha.type.standard': 'Standard',
    'gacha.type.limited': 'Limited',
    'gacha.type.collaboration': 'Collab',
    'gacha.type.kernel': 'Kernel',
    'gacha.type.orienteering': 'Orienteering',
    'gacha.kind.standard': 'Standard Headhunting',
    'gacha.kind.limited': 'Limited Headhunting',
    'gacha.kind.collaboration': 'Collab Headhunting',
    'gacha.kind.kernel': 'Kernel Headhunting',
    'gacha.kind.kernelLocating': 'Kernel Locating',
    'gacha.kind.orienteering': 'Orienteering Headhunting',
    'gacha.kind.returning': 'Returning Headhunting',
    'gacha.kind.celebration': 'Special Headhunting',
    'gacha.kind.kernelCelebration': 'Celebration - Kernel',
    'gacha.kind.other': 'Other ({type})',
    'gacha.dates.from': 'From {date}',
    'gacha.dates.source': '{source} server {dates}',
    'gacha.estimate': 'Around {month} (estimate)',
    'gacha.estimate.none': 'No date estimate',
    'gacha.pools.open': 'Choose from the banner list',
    'gacha.pools.change': 'Choose another banner',
    'gacha.pools.title': 'Choose a banner',
    'gacha.pools.search': 'Search banners or operators',
    'gacha.pools.none': 'No banner matches',
    'gacha.pools.group.open': 'Open {count}',
    'gacha.pools.group.upcoming': 'Upcoming {count}',
    'gacha.pools.group.ahead': 'CN only {count}',
    'gacha.pools.group.past': 'Past {count}',
    'gacha.pools.ahead.note':
        'Banners of the CN server that have not opened here yet. Names '
            'and dates are those of the CN server; the expected month is '
            'estimated from the gap between the servers in recent limited '
            'and collaboration banners. The list compares dates, so a '
            'rerun that has already opened here may be in it.',
    'gacha.pool.leave': 'Stop using this banner',
    'gacha.pool.unknown': 'The linked banner is not in this region’s data.',
    'gacha.pool.free': 'Free headhunting · {dates}',
    'gacha.pool.tickets': 'Banner permits: {names}',
    'gacha.rule.guarantee.once':
        '{name} guaranteed within {pulls} pulls (once)',
    'gacha.rule.guarantee.repeat':
        '{name} guaranteed within every {pulls} pulls',
    'gacha.rule.guarantee.featured': 'the rate-up 6★',
    'gacha.rule.guarantee.unset':
        'The guarantee at {pulls} pulls applies once you choose the '
            'rate-up 6★.',
    'gacha.rule.only6': '6★ operators come from a list of {count} only',
    'gacha.rule.selection':
        'The “{name}” rule has no numbers in the data and is not '
            'simulated.',
    'gacha.rule.other':
        'This app does not know this type. It is simulated like a '
            'standard banner.',
    'gacha.slots.title': '{stars} rate-up',
    'gacha.slots.share': '{share} of {stars}',
    'gacha.slots.none': 'No rate-up',
    'gacha.slots.unknown': 'Not in the data',
    'gacha.slots.choose': 'Choose up to {count}',
    'gacha.slots.empty': 'Add',
    'gacha.slots.pick': 'Choose {stars} rate-ups',
    'gacha.inferred.mark': 'Inferred',
    'gacha.inferred.name': '{name} (inferred)',
    'gacha.inferred.note':
        '“Inferred” rate-ups are not named in the data: they are the '
            'operators who joined the game on the opening day. Change them '
            'if they are wrong.',
    'gacha.missing.note':
        'This banner has {total} rate-ups of {stars}, but only {count} is '
            'set. Until you add the missing one, the one that is set gets '
            'its own share ({share}) and no more.',
    'gacha.change.hint':
        'Changing the banner or its rate-ups clears the results.',
    'gacha.stat.pulls': 'Pulls',
    'gacha.stat.since': 'Since last 6★',
    'gacha.stat.next': 'Next 6★ chance',
    'gacha.until.five': '{stars} or better within {count}',
    'gacha.until.guarantee': '{name} within {count}',
    'gacha.pull.count': '×{count}',
    'gacha.pull.semantics': 'Pull {count} times',
    'gacha.pull.featured': 'Rate-up',
    'gacha.pull.guaranteed': 'Guaranteed',
    'gacha.reset': 'Clear results',
    'gacha.empty.title': 'No results yet',
    'gacha.empty.message': 'Press one of the pull buttons to see what comes.',
    'gacha.batch.title': 'Latest pulls ({count})',
    'gacha.collection.title': 'Collection ({count})',
    'gacha.collection.group': 'Operators: {operators} · Copies: {copies}',
    'gacha.export.open': 'Save as image',
    'gacha.export.title': 'Result image',
    'gacha.export.save': 'Save',
    'gacha.export.wait': 'Preparing the image...',
    'gacha.export.saved': 'Image saved.',
    'gacha.export.failed': 'The image could not be saved.',
    'gacha.export.note': 'Simulated results, not a real headhunting record.',
    'gacha.help.title': 'How it is simulated',
    'gacha.help.rates': 'Base rates',
    'gacha.help.rates.pity':
        'After {start} pulls in a row without a {six}, the {six} '
            'chance rises by {step} with every further pull. It starts '
            'over once a {six} comes.',
    'gacha.help.rates.five':
        'Each banner brings one {five} or better within its first '
            '{count} pulls.',
    'gacha.help.featured': 'Rate-ups',
    'gacha.help.featured.line': '{type}: {share6} of {six}, {share5} of {five}',
    'gacha.help.featured.guarantee':
        'The guarantee at 300 pulls of limited banners and at 120 of '
            'collaborations applies when you choose that banner from the '
            'list. Banners without one in the data have none.',
    'gacha.help.pools': 'Operators in the pools today',
    'gacha.help.pools.note':
        'Counted from this region’s data. Standard and kernel differ '
            'in {six} and {five} only; 4★ and below are in both. That '
            'split is this app’s reading and may differ from the game.',
    'gacha.help.sources': 'Where the numbers come from',
    'gacha.help.sources.text':
        'The base rates, the first-ten rule, each banner’s guarantee '
            'and the orienteering shares are in the game’s data. How much '
            'the chance rises after 50 pulls and the rate-up shares of '
            'standard, limited, collab and kernel banners are not: those '
            'are values set by this app.',
    'gacha.help.limits': 'What is left out',
    'gacha.help.limits.selection':
        'The “Selection” rules that make a rate-up certain after some '
            'pulls are named in the data without numbers, so they are not '
            'simulated.',
    'gacha.help.limits.celebration':
        'Celebration banners draw their 6★ evenly from a set list. The '
            'data also gives that list a number to obtain (1) without '
            'explaining the rule, so it is not simulated.',
    'gacha.help.limits.past':
        'Earlier limited operators that also appear on limited banners '
            'are not included. Past banners use today’s operators too.',
    'gacha.help.limits.inferred':
        'A banner without rate-ups has none in the data. You can fill '
            'them in yourself. That limited banners have two 6★ rate-ups '
            'is this app’s reading; where only one is known, it gets one '
            'share.',
  },
};
