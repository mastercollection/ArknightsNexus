/// Strings of the reader of recruitment tags. Keys start with
/// `recruit_reader.`; give every key a value for all five locales.
///
/// A region is a language here, so `language.*` names the language of its own
/// locale. The names of the Windows settings are those of Windows in that
/// language.
const Map<String, Map<String, String>> recruitReaderExtraMessages = {
  'kr': {
    'recruit_reader.title': '스크린샷에서 태그 읽기',
    'recruit_reader.intro':
        '게임 공개모집 화면의 스크린샷을 고르거나 붙여넣으세요(Ctrl+V). 이 PC의 Windows가 글자를 읽으며, 이미지는 저장하거나 전송하지 않습니다.',
    'recruit_reader.pick': '이미지 고르기',
    'recruit_reader.paste': '붙여넣기',
    'recruit_reader.reading': '이미지를 읽는 중입니다',
    'recruit_reader.found': '찾은 태그 {count}개',
    'recruit_reader.check': '잘못 읽은 태그가 있으면 눌러서 빼세요.',
    'recruit_reader.tooFew':
        '잘못 읽은 태그는 눌러서 빼고, 빠진 태그는 계산기에서 직접 추가하세요. 짧은 태그는 읽지 못할 때가 있습니다.',
    'recruit_reader.tooMany': '태그는 {limit}개까지 선택할 수 있습니다. 공개모집에 나온 태그만 남기세요.',
    'recruit_reader.unsure': '확실하지 않은 태그',
    'recruit_reader.readAs': '{tag}: 이미지에서는 "{text}"(으)로 읽었습니다.',
    'recruit_reader.rule':
        '이름과 다른 글자가 3분의 1 이하이면 그 태그로 봅니다. 한글은 자음과 모음을 따로 셉니다. 이름이 맞아도 바로 옆에 다른 글자가 있으면 확실하지 않은 것으로 표시합니다. 앱에서 정한 추정 기준입니다.',
    'recruit_reader.use': '태그 {count}개 사용',
    'recruit_reader.none.title': '태그를 찾지 못했습니다',
    'recruit_reader.none.message':
        '이 서버 언어의 태그가 보이는 화면인지 확인하세요. 태그 부분만 크게 잘라 내면 더 잘 읽힙니다.',
    'recruit_reader.badPicture.title': '이미지를 열 수 없습니다',
    'recruit_reader.badPicture.message': 'PNG나 JPG 같은 일반적인 이미지 파일을 사용하세요.',
    'recruit_reader.noAccess.title': '이미지를 열 수 없습니다',
    'recruit_reader.noAccess.message':
        '다른 프로그램이 사용 중이거나 이 PC에 내려받지 않은 파일일 수 있습니다. 잠시 뒤 다시 고르거나 스크린샷을 붙여넣으세요.',
    'recruit_reader.clipboardEmpty.title': '클립보드에 이미지가 없습니다',
    'recruit_reader.clipboardEmpty.message':
        '화면을 캡처(Windows + Shift + S)하거나 이미지를 복사한 뒤 다시 붙여넣으세요.',
    'recruit_reader.clipboardBusy.title': '클립보드를 읽지 못했습니다',
    'recruit_reader.clipboardBusy.message': '다른 프로그램이 사용 중입니다. 잠시 뒤 다시 시도하세요.',
    'recruit_reader.failed.title': '이미지를 읽지 못했습니다',
    'recruit_reader.failed.message':
        'Windows의 문자 인식 기능이 응답하지 않습니다. 태그는 계산기에서 직접 선택할 수 있습니다.',
    'recruit_reader.language.title': '이 PC에는 한국어 문자 인식이 없습니다',
    'recruit_reader.language.message':
        'Windows 설정 > 시간 및 언어 > 언어 및 지역에서 한국어를 추가하면 Windows가 문자 인식도 설치합니다. 앱은 아무것도 설치하지 않습니다.',
    'recruit_reader.language.retry': '다시 확인',
  },
  'cn': {
    'recruit_reader.title': '从截图识别标签',
    'recruit_reader.intro':
        '选择或粘贴（Ctrl+V）游戏公开招募界面的截图。文字由本机的 Windows 识别，图片不会被保存或上传。',
    'recruit_reader.pick': '选择图片',
    'recruit_reader.paste': '粘贴',
    'recruit_reader.reading': '正在识别图片',
    'recruit_reader.found': '找到 {count} 个标签',
    'recruit_reader.check': '如有识别错误的标签，点击即可去掉。',
    'recruit_reader.tooFew': '识别错误的标签可点击去掉，缺少的标签请在计算器中自行添加。较短的标签有时无法识别。',
    'recruit_reader.tooMany': '最多可选择 {limit} 个标签，请只保留招募中出现的标签。',
    'recruit_reader.unsure': '不确定的标签',
    'recruit_reader.readAs': '{tag}：图片中识别为“{text}”。',
    'recruit_reader.rule':
        '与标签名称不同的字不超过三分之一时，视为该标签。名称一致但旁边紧跟其他文字时，也标为不确定。这是本应用自定的推测标准。',
    'recruit_reader.use': '使用 {count} 个标签',
    'recruit_reader.none.title': '没有找到标签',
    'recruit_reader.none.message': '请确认截图中有本服务器语言的标签。只截取标签部分并放大，识别效果更好。',
    'recruit_reader.badPicture.title': '无法打开图片',
    'recruit_reader.badPicture.message': '请使用 PNG、JPG 等常见的图片文件。',
    'recruit_reader.noAccess.title': '无法打开图片',
    'recruit_reader.noAccess.message':
        '该文件可能正被其他程序使用，或尚未下载到本机。请稍后重新选择，或直接粘贴截图。',
    'recruit_reader.clipboardEmpty.title': '剪贴板中没有图片',
    'recruit_reader.clipboardEmpty.message':
        '请先截图（Windows + Shift + S）或复制图片，然后再粘贴。',
    'recruit_reader.clipboardBusy.title': '无法读取剪贴板',
    'recruit_reader.clipboardBusy.message': '其他程序正在使用剪贴板，请稍后再试。',
    'recruit_reader.failed.title': '无法识别图片',
    'recruit_reader.failed.message': 'Windows 的文字识别功能没有响应。可以在计算器中直接选择标签。',
    'recruit_reader.language.title': '本机没有简体中文的文字识别功能',
    'recruit_reader.language.message':
        '在 Windows 设置 > 时间和语言 > 语言和区域中添加简体中文后，Windows 会一并安装文字识别。本应用不会安装任何内容。',
    'recruit_reader.language.retry': '重新检查',
  },
  'jp': {
    'recruit_reader.title': 'スクリーンショットからタグを読み取る',
    'recruit_reader.intro':
        'ゲームの公開求人画面のスクリーンショットを選ぶか、貼り付けて（Ctrl+V）ください。文字はこの PC の Windows が読み取り、画像は保存も送信もされません。',
    'recruit_reader.pick': '画像を選ぶ',
    'recruit_reader.paste': '貼り付け',
    'recruit_reader.reading': '画像を読み取っています',
    'recruit_reader.found': '見つかったタグ {count}個',
    'recruit_reader.check': '間違って読み取られたタグは、タップすると外せます。',
    'recruit_reader.tooFew':
        '間違ったタグはタップで外し、足りないタグは計算機で追加してください。短いタグは読み取れないことがあります。',
    'recruit_reader.tooMany': 'タグは{limit}個まで選択できます。公開求人に出たタグだけを残してください。',
    'recruit_reader.unsure': '確実ではないタグ',
    'recruit_reader.readAs': '{tag}：画像では「{text}」と読み取りました。',
    'recruit_reader.rule':
        '名前と違う文字が3分の1以下なら、そのタグとみなします。名前が合っていても、すぐ横に別の文字があれば確実ではないタグとして示します。アプリ独自の推定基準です。',
    'recruit_reader.use': 'タグ{count}個を使う',
    'recruit_reader.none.title': 'タグが見つかりませんでした',
    'recruit_reader.none.message':
        'このサーバーの言語のタグが写っているか確認してください。タグの部分だけを大きく切り取ると読み取りやすくなります。',
    'recruit_reader.badPicture.title': '画像を開けません',
    'recruit_reader.badPicture.message': 'PNG や JPG などの一般的な画像ファイルを使ってください。',
    'recruit_reader.noAccess.title': '画像を開けません',
    'recruit_reader.noAccess.message':
        '別のプログラムが使用中か、この PC にダウンロードされていない可能性があります。少し待ってから選び直すか、スクリーンショットを貼り付けてください。',
    'recruit_reader.clipboardEmpty.title': 'クリップボードに画像がありません',
    'recruit_reader.clipboardEmpty.message':
        '画面を切り取る（Windows + Shift + S）か画像をコピーしてから、もう一度貼り付けてください。',
    'recruit_reader.clipboardBusy.title': 'クリップボードを読み取れません',
    'recruit_reader.clipboardBusy.message': '別のプログラムが使用中です。少し待ってからもう一度お試しください。',
    'recruit_reader.failed.title': '画像を読み取れませんでした',
    'recruit_reader.failed.message': 'Windows の文字認識が応答しません。タグは計算機で直接選択できます。',
    'recruit_reader.language.title': 'この PC には日本語の文字認識がありません',
    'recruit_reader.language.message':
        'Windows の設定 > 時刻と言語 > 言語と地域で日本語を追加すると、Windows が文字認識も一緒にインストールします。アプリは何もインストールしません。',
    'recruit_reader.language.retry': 'もう一度確認',
  },
  'tw': {
    'recruit_reader.title': '從截圖辨識標籤',
    'recruit_reader.intro':
        '選擇或貼上（Ctrl+V）遊戲公開招募畫面的截圖。文字由這台電腦的 Windows 辨識，圖片不會被儲存或上傳。',
    'recruit_reader.pick': '選擇圖片',
    'recruit_reader.paste': '貼上',
    'recruit_reader.reading': '正在辨識圖片',
    'recruit_reader.found': '找到 {count} 個標籤',
    'recruit_reader.check': '如有辨識錯誤的標籤，點擊即可移除。',
    'recruit_reader.tooFew': '辨識錯誤的標籤可點擊移除，缺少的標籤請在計算機中自行加入。較短的標籤有時無法辨識。',
    'recruit_reader.tooMany': '最多可選擇 {limit} 個標籤，請只保留招募中出現的標籤。',
    'recruit_reader.unsure': '不確定的標籤',
    'recruit_reader.readAs': '{tag}：圖片中辨識為「{text}」。',
    'recruit_reader.rule':
        '與標籤名稱不同的字不超過三分之一時，視為該標籤。名稱相符但旁邊緊接其他文字時，也標為不確定。這是本應用程式自訂的推測標準。',
    'recruit_reader.use': '使用 {count} 個標籤',
    'recruit_reader.none.title': '沒有找到標籤',
    'recruit_reader.none.message': '請確認截圖中有本伺服器語言的標籤。只擷取標籤部分並放大，辨識效果更好。',
    'recruit_reader.badPicture.title': '無法開啟圖片',
    'recruit_reader.badPicture.message': '請使用 PNG、JPG 等常見的圖片檔案。',
    'recruit_reader.noAccess.title': '無法開啟圖片',
    'recruit_reader.noAccess.message':
        '該檔案可能正被其他程式使用，或尚未下載到這台電腦。請稍後重新選擇，或直接貼上截圖。',
    'recruit_reader.clipboardEmpty.title': '剪貼簿中沒有圖片',
    'recruit_reader.clipboardEmpty.message':
        '請先截圖（Windows + Shift + S）或複製圖片，然後再貼上。',
    'recruit_reader.clipboardBusy.title': '無法讀取剪貼簿',
    'recruit_reader.clipboardBusy.message': '其他程式正在使用剪貼簿，請稍後再試。',
    'recruit_reader.failed.title': '無法辨識圖片',
    'recruit_reader.failed.message': 'Windows 的文字辨識功能沒有回應。可以在計算機中直接選擇標籤。',
    'recruit_reader.language.title': '這台電腦沒有繁體中文的文字辨識功能',
    'recruit_reader.language.message':
        '在 Windows 設定 > 時間與語言 > 語言與地區中新增繁體中文後，Windows 會一併安裝文字辨識。本應用程式不會安裝任何內容。',
    'recruit_reader.language.retry': '重新檢查',
  },
  'en': {
    'recruit_reader.title': 'Read tags from a screenshot',
    'recruit_reader.intro':
        'Choose or paste (Ctrl+V) a screenshot of the recruitment screen. Windows reads the text on this PC; the picture is neither saved nor sent.',
    'recruit_reader.pick': 'Choose picture',
    'recruit_reader.paste': 'Paste',
    'recruit_reader.reading': 'Reading the picture',
    'recruit_reader.found': 'Tags found: {count}',
    'recruit_reader.check': 'Click a tag that was misread to leave it out.',
    'recruit_reader.tooFew':
        'Click a misread tag to leave it out, and add missing ones in the calculator. Short tags are sometimes not recognized.',
    'recruit_reader.tooMany':
        'You can select up to {limit} tags. Keep only those of your recruitment.',
    'recruit_reader.unsure': 'Uncertain tags',
    'recruit_reader.readAs': '{tag}: read as “{text}” in the picture.',
    'recruit_reader.rule':
        'Text counts as a tag when at most a third of the letters differ from its name. A name with other text right beside it is uncertain too. These limits are estimates of ours.',
    'recruit_reader.use': 'Use these tags ({count})',
    'recruit_reader.none.title': 'No tags found',
    'recruit_reader.none.message':
        'Check that the picture shows tags in this server’s language. Cropping it to the tags, enlarged, helps.',
    'recruit_reader.badPicture.title': 'Can’t open the picture',
    'recruit_reader.badPicture.message':
        'Use a common picture file such as PNG or JPG.',
    'recruit_reader.noAccess.title': 'Can’t open the picture',
    'recruit_reader.noAccess.message':
        'Another program may be using the file, or it is not downloaded to this PC. Choose it again in a moment, or paste the screenshot.',
    'recruit_reader.clipboardEmpty.title': 'No picture on the clipboard',
    'recruit_reader.clipboardEmpty.message':
        'Capture the screen (Windows + Shift + S) or copy a picture, then paste again.',
    'recruit_reader.clipboardBusy.title': 'Can’t read the clipboard',
    'recruit_reader.clipboardBusy.message':
        'Another program is using it. Try again in a moment.',
    'recruit_reader.failed.title': 'Can’t read the picture',
    'recruit_reader.failed.message':
        'The text recognition of Windows does not respond. You can select the tags in the calculator instead.',
    'recruit_reader.language.title':
        'This PC has no text recognition for English',
    'recruit_reader.language.message':
        'Add English under Windows Settings > Time & language > Language & region and Windows installs the recognition with it. The app installs nothing.',
    'recruit_reader.language.retry': 'Check again',
  },
};
