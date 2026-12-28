/// Redesign strings shared by several areas (close buttons, sync progress,
/// plan links) that `src/i18n.ts` does not have. Keys are looked up after
/// `nexus_messages.g.dart`; give every key a value for all five locales.
const Map<String, Map<String, String>> commonExtraMessages = {
  'kr': {
    'common.close': '닫기',
    'common.syncing': '동기화 중…',
    'common.openPlan': '계획 열기 →',
    'common.missing.message': '선택한 서버에 없거나, 숨겨 둔 미실장 콘텐츠입니다.',
    'common.unreleased.description':
        '선택한 서버에 아직 나오지 않은 내용입니다. {source} 서버의 공식 데이터를 그 서버의 언어로 표시합니다.',
    // Operators of the selected region (native · unreleased).
    'common.operatorCount': '{count}명',
    'common.operatorCountUnreleased': '{count}명 · 미실장 {unreleased}명',
  },
  'cn': {
    'common.close': '关闭',
    'common.syncing': '同步中…',
    'common.openPlan': '打开计划 →',
    'common.missing.message': '所选服务器中没有，或属于已设为不显示的未实装内容。',
    'common.unreleased.description': '所选服务器尚未实装的内容，以 {source} 服务器的官方数据和原文显示。',
    // Operators of the selected region (native · unreleased).
    'common.operatorCount': '{count}名',
    'common.operatorCountUnreleased': '{count}名 · 未实装 {unreleased}名',
  },
  'jp': {
    'common.close': '閉じる',
    'common.syncing': '同期中…',
    'common.openPlan': '計画を開く →',
    'common.missing.message': '選択中のサーバーにないか、非表示にしている未実装コンテンツです。',
    'common.unreleased.description':
        '選択したサーバーにはまだ実装されていない内容です。{source} サーバーの公式データを原文のまま表示しています。',
    // Operators of the selected region (native · unreleased).
    'common.operatorCount': '{count}名',
    'common.operatorCountUnreleased': '{count}名 · 未実装 {unreleased}名',
  },
  'tw': {
    'common.close': '關閉',
    'common.syncing': '同步中…',
    'common.openPlan': '開啟計畫 →',
    'common.missing.message': '所選伺服器中沒有，或屬於已設為不顯示的未實裝內容。',
    'common.unreleased.description': '所選伺服器尚未實裝的內容，以 {source} 伺服器的官方資料和原文顯示。',
    // Operators of the selected region (native · unreleased).
    'common.operatorCount': '{count}名',
    'common.operatorCountUnreleased': '{count}名 · 未實裝 {unreleased}名',
  },
  'en': {
    'common.close': 'Close',
    'common.syncing': 'Syncing…',
    'common.openPlan': 'Open plan →',
    'common.missing.message':
        'The selected server does not have it, or it is unreleased content you chose not to see.',
    'common.unreleased.description':
        'Not yet released on the selected server; shown with the official {source} server data in its own language.',
    // Operators of the selected region (native · unreleased).
    'common.operatorCount': '{count} operators',
    'common.operatorCountUnreleased':
        '{count} operators · {unreleased} unreleased',
    // `src/i18n.ts` has no English hero title; the redesign showed this.
    'home.hero.title': 'Exploration Hub',
  },
};
