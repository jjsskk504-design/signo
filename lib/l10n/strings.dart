import 'package:flutter/widgets.dart';

/// App UI in five languages (FR-SET-01, NFR-L10N-01). English is the key;
/// each entry gives [ja, zh-Hans, vi, ko]. `{name}` placeholders are filled
/// from the args map. test/l10n_test.dart checks that every string the code
/// asks for is here, in every language, with the same placeholders.
const appLanguages = ['en', 'ja', 'zh-Hans', 'vi', 'ko'];

/// Flutter locale for an app language code (zh-Hans → zh_Hans).
Locale localeFor(String lang) {
  final parts = lang.split('-');
  return parts.length == 1 ? Locale(parts[0]) : Locale.fromSubtags(languageCode: parts[0], scriptCode: parts[1]);
}

String _key(String lang) => lang.split('-').first;
const _index = {'ja': 0, 'zh': 1, 'vi': 2, 'ko': 3};

/// [en] in [lang], with `{name}` placeholders replaced from [args].
String tr(String lang, String en, [Map<String, Object?> args = const {}]) {
  final i = _index[_key(lang)];
  var s = i == null ? en : (strings[en]?[i] ?? en);
  args.forEach((k, v) => s = s.replaceAll('{$k}', '$v'));
  return s;
}

extension L10nContext on BuildContext {
  /// The app language, from the locale MaterialApp was given.
  String get lang {
    final l = Localizations.maybeLocaleOf(this);
    if (l == null) return 'en';
    return l.languageCode == 'zh' ? 'zh-Hans' : l.languageCode;
  }

  String t(String en, [Map<String, Object?> args = const {}]) => tr(lang, en, args);

  /// English needs "1 sign" / "2 signs"; the other app languages don't.
  String tn(int n, String one, String other, [Map<String, Object?> args = const {}]) =>
      tr(lang, n == 1 ? one : other, {'n': n, ...args});
}

/// Names of sign languages for "Japanese → English" labels, per app language.
String languageNameIn(String uiLang, String code) {
  final names = _languageNames[code];
  if (names == null) return code.toUpperCase();
  final i = _index[_key(uiLang)];
  return i == null ? names.$1 : names.$2[i];
}

const _languageNames = <String, (String, List<String>)>{
  'ko': ('Korean', ['韓国語', '韩语', 'Tiếng Hàn', '한국어']),
  'en': ('English', ['英語', '英语', 'Tiếng Anh', '영어']),
  'ja': ('Japanese', ['日本語', '日语', 'Tiếng Nhật', '일본어']),
  'zh': ('Chinese', ['中国語', '中文', 'Tiếng Trung', '중국어']),
  'vi': ('Vietnamese', ['ベトナム語', '越南语', 'Tiếng Việt', '베트남어']),
  'th': ('Thai', ['タイ語', '泰语', 'Tiếng Thái', '태국어']),
  'id': ('Indonesian', ['インドネシア語', '印尼语', 'Tiếng Indonesia', '인도네시아어']),
  'ms': ('Malay', ['マレー語', '马来语', 'Tiếng Mã Lai', '말레이어']),
  'tl': ('Tagalog', ['タガログ語', '他加禄语', 'Tiếng Tagalog', '타갈로그어']),
  'hi': ('Hindi', ['ヒンディー語', '印地语', 'Tiếng Hindi', '힌디어']),
  'ru': ('Russian', ['ロシア語', '俄语', 'Tiếng Nga', '러시아어']),
  'fr': ('French', ['フランス語', '法语', 'Tiếng Pháp', '프랑스어']),
  'de': ('German', ['ドイツ語', '德语', 'Tiếng Đức', '독일어']),
  'es': ('Spanish', ['スペイン語', '西班牙语', 'Tiếng Tây Ban Nha', '스페인어']),
  'it': ('Italian', ['イタリア語', '意大利语', 'Tiếng Ý', '이탈리아어']),
  'pt': ('Portuguese', ['ポルトガル語', '葡萄牙语', 'Tiếng Bồ Đào Nha', '포르투갈어']),
  'ar': ('Arabic', ['アラビア語', '阿拉伯语', 'Tiếng Ả Rập', '아랍어']),
  'tr': ('Turkish', ['トルコ語', '土耳其语', 'Tiếng Thổ Nhĩ Kỳ', '터키어']),
};

const strings = <String, List<String>>{
  // home
  'Search signs': ['看板を検索', '搜索招牌', 'Tìm biển hiệu', '간판 검색'],
  'Settings': ['設定', '设置', 'Cài đặt', '설정'],
  'Could not load signs.': ['看板を読み込めませんでした。', '无法加载招牌。', 'Không tải được biển hiệu.', '간판을 불러오지 못했어요.'],
  '{n} day streak': ['{n}日連続', '连续{n}天', 'Chuỗi {n} ngày', '{n}일 연속'],
  '{n} sign to read today': ['今日読む看板 {n}枚', '今天要读 {n} 块招牌', 'Hôm nay đọc {n} biển', '오늘 읽을 간판 {n}개'],
  '{n} signs to read today': ['今日読む看板 {n}枚', '今天要读 {n} 块招牌', 'Hôm nay đọc {n} biển', '오늘 읽을 간판 {n}개'],
  "Today's study is done!": ['今日の学習は完了!', '今天的学习完成了!', 'Đã học xong hôm nay!', '오늘 학습 완료!'],
  '{due} to review · {fresh} new': ['復習 {due} · 新規 {fresh}', '复习 {due} · 新 {fresh}', 'Ôn {due} · Mới {fresh}', '복습 {due} · 새 카드 {fresh}'],
  'Come back tomorrow, or learn a few more.': ['また明日。もう少し覚えるのもOK。', '明天再来,或者再多学几个。', 'Hẹn mai nhé, hoặc học thêm vài biển.', '내일 또 만나요. 몇 개 더 배워도 좋아요.'],
  'Start swiping': ['スワイプを始める', '开始滑动', 'Bắt đầu vuốt', '스와이프 시작'],
  'Learn more signs': ['もっと覚える', '学习更多招牌', 'Học thêm biển', '간판 더 배우기'],
  'Nothing to study right now.': ['今は学習するカードがありません。', '现在没有要学习的卡片。', 'Hiện không có thẻ nào để học.', '지금은 학습할 카드가 없어요.'],
  "You've seen every sign. Come back for your next review!": ['すべての看板を見ました。次の復習でまた会いましょう!', '所有招牌都看过了,下次复习再来吧!', 'Bạn đã xem hết các biển. Hẹn lần ôn tới!', '모든 간판을 봤어요. 다음 복습 때 만나요!'],
  'Scan a sign': ['看板をスキャン', '扫描招牌', 'Quét biển hiệu', '간판 찍기'],
  'Decks': ['デッキ', '卡组', 'Bộ thẻ', '덱'],
  'Scan a sign to add your own': ['看板を撮って自分のカードを追加', '扫描招牌,添加自己的卡片', 'Quét biển để thêm thẻ của bạn', '간판을 찍어 내 카드를 추가하세요'],
  '{n} sign you saved': ['保存した看板 {n}枚', '已保存 {n} 块招牌', '{n} biển đã lưu', '저장한 간판 {n}개'],
  '{n} signs you saved': ['保存した看板 {n}枚', '已保存 {n} 块招牌', '{n} biển đã lưu', '저장한 간판 {n}개'],
  '{n} signs': ['看板 {n}枚', '{n} 块招牌', '{n} biển', '간판 {n}개'],
  // deck page
  '{known} known · {mastered} mastered · {fresh} new': ['覚えた {known} · 習得 {mastered} · 新規 {fresh}', '已会 {known} · 掌握 {mastered} · 新 {fresh}', 'Đã biết {known} · Thành thạo {mastered} · Mới {fresh}', '앎 {known} · 완전히 익힘 {mastered} · 새 카드 {fresh}'],
  'Study this deck': ['このデッキを学習', '学习这个卡组', 'Học bộ thẻ này', '이 덱 학습하기'],
  'All signs in this deck are scheduled for later.': ['このデッキの看板はすべて後で復習します。', '这个卡组的招牌都安排在之后复习。', 'Các biển trong bộ này đều đã hẹn ôn sau.', '이 덱의 간판은 모두 나중에 복습할 예정이에요.'],
  'No signs saved yet': ['まだ保存した看板はありません', '还没有保存的招牌', 'Chưa lưu biển nào', '아직 저장한 간판이 없어요'],
  'No signs': ['看板がありません', '没有招牌', 'Không có biển', '간판이 없어요'],
  'Scan a sign on the street and save it here to study it like any other card.': ['街の看板を撮ってここに保存すると、他のカードと同じように学習できます。', '扫描街上的招牌并保存到这里,就能像其他卡片一样学习。', 'Quét biển ngoài phố và lưu vào đây để học như các thẻ khác.', '거리의 간판을 찍어 여기에 저장하면 다른 카드처럼 학습할 수 있어요.'],
  // search
  'Clear': ['クリア', '清除', 'Xóa', '지우기'],
  'Search {n} signs by Korean, romanization or meaning.': ['{n}枚の看板を韓国語、ローマ字、意味で検索できます。', '可按韩文、罗马字或意思搜索 {n} 块招牌。', 'Tìm trong {n} biển theo tiếng Hàn, phiên âm hoặc nghĩa.', '간판 {n}개를 한글, 로마자, 뜻으로 검색하세요.'],
  'No signs match “{q}”.': ['「{q}」に一致する看板はありません。', '没有与“{q}”匹配的招牌。', 'Không có biển nào khớp với “{q}”.', '“{q}”에 맞는 간판이 없어요.'],
  // sign info / detail
  'Word by word': ['単語ごとの意味', '逐词释义', 'Nghĩa từng từ', '단어별 뜻'],
  'Play pronunciation': ['発音を聞く', '播放发音', 'Nghe phát âm', '발음 듣기'],
  'No meaning yet': ['意味はまだありません', '还没有意思', 'Chưa có nghĩa', '아직 뜻이 없어요'],
  'New': ['新規', '新', 'Mới', '새 카드'],
  'Learning': ['学習中', '学习中', 'Đang học', '학습 중'],
  'Known': ['覚えた', '已会', 'Đã biết', '앎'],
  'Mastered': ['習得', '已掌握', 'Thành thạo', '완전히 익힘'],
  'Not studied yet': ['まだ学習していません', '还没学过', 'Chưa học', '아직 학습하지 않음'],
  'Due for review now': ['今が復習のタイミング', '现在该复习了', 'Đến lúc ôn rồi', '지금 복습할 차례'],
  'Next review in {n} day': ['次の復習は{n}日後', '{n} 天后复习', 'Ôn lại sau {n} ngày', '{n}일 뒤 복습'],
  'Next review in {n} days': ['次の復習は{n}日後', '{n} 天后复习', 'Ôn lại sau {n} ngày', '{n}일 뒤 복습'],
  'Next review in {n} h': ['次の復習は{n}時間後', '{n} 小时后复习', 'Ôn lại sau {n} giờ', '{n}시간 뒤 복습'],
  'Next review in {n} min': ['次の復習は{n}分後', '{n} 分钟后复习', 'Ôn lại sau {n} phút', '{n}분 뒤 복습'],
  'Edit': ['編集', '编辑', 'Sửa', '편집'],
  'Delete': ['削除', '删除', 'Xóa', '삭제'],
  'Cancel': ['キャンセル', '取消', 'Hủy', '취소'],
  'Delete “{text}”?': ['「{text}」を削除しますか?', '删除“{text}”?', 'Xóa “{text}”?', '“{text}”을(를) 삭제할까요?'],
  'The card, its photo and its review history will be deleted.': ['カード、写真、復習の記録が削除されます。', '卡片、照片和复习记录都会被删除。', 'Thẻ, ảnh và lịch sử ôn tập sẽ bị xóa.', '카드와 사진, 복습 기록이 삭제돼요.'],
  'Edit sign': ['看板を編集', '编辑招牌', 'Sửa biển', '간판 편집'],
  'Explore photo · {n}': ['写真を分析 · {n}', '分析照片 · {n}', 'Phân tích ảnh · {n}', '사진 분석 · {n}'],
  // study session
  'Can you read it? Tap to check': ['読めますか?タップして確認', '你能读出来吗?点一下查看', 'Bạn đọc được không? Chạm để xem', '읽을 수 있나요? 눌러서 확인'],
  'No session in progress': ['進行中の学習はありません', '没有进行中的学习', 'Không có phiên học nào', '진행 중인 학습이 없어요'],
  'End session': ['学習を終える', '结束学习', 'Kết thúc phiên học', '학습 끝내기'],
  'Undo last swipe': ['直前のスワイプを取り消す', '撤销上一次滑动', 'Hoàn tác lần vuốt trước', '마지막 스와이프 되돌리기'],
  '{done} of {total} cards': ['{total}枚中{done}枚', '第 {done} / {total} 张', '{done} / {total} thẻ', '{total}장 중 {done}장'],
  'Flip card': ['カードをめくる', '翻转卡片', 'Lật thẻ', '카드 뒤집기'],
  "Don't know": ['知らない', '不认识', 'Không biết', '몰라요'],
  'Know it': ['知ってる', '认识', 'Biết rồi', '알아요'],
  'KNOW': ['知ってる', '认识', 'BIẾT', '알아요'],
  "DON'T KNOW": ['知らない', '不认识', 'KHÔNG BIẾT', '몰라요'],
  // results
  'Perfect!': ['パーフェクト!', '全对!', 'Hoàn hảo!', '완벽해요!'],
  'Nice work!': ['よくできました!', '做得好!', 'Làm tốt lắm!', '잘했어요!'],
  'Session complete': ['学習完了', '学习完成', 'Hoàn thành phiên học', '학습 완료'],
  'Knew': ['知ってた', '认识', 'Đã biết', '알았어요'],
  'To review': ['要復習', '要复习', 'Cần ôn', '복습할 카드'],
  'Next review {when}': ['次の復習 {when}', '下次复习 {when}', 'Lần ôn tới {when}', '다음 복습 {when}'],
  'in {n} min': ['{n}分後', '{n} 分钟后', 'sau {n} phút', '{n}분 뒤'],
  'in {n} h': ['{n}時間後', '{n} 小时后', 'sau {n} giờ', '{n}시간 뒤'],
  'in {n} days': ['{n}日後', '{n} 天后', 'sau {n} ngày', '{n}일 뒤'],
  'now': ['今', '现在', 'ngay bây giờ', '지금'],
  'tomorrow': ['明日', '明天', 'ngày mai', '내일'],
  'Signs to review': ['復習する看板', '要复习的招牌', 'Biển cần ôn', '복습할 간판'],
  'Keep going': ['続ける', '继续', 'Học tiếp', '계속하기'],
  'Back to home': ['ホームに戻る', '返回首页', 'Về trang chủ', '홈으로'],
  // onboarding
  'Choose your language': ['言語を選んでください', '选择你的语言', 'Chọn ngôn ngữ của bạn', '언어를 선택하세요'],
  'Meanings, tips and scanned signs appear in this language.': ['意味・ヒント・スキャンした看板の翻訳はこの言語で表示されます。', '意思、提示和扫描招牌的翻译都会用这种语言显示。', 'Nghĩa, mẹo và bản dịch biển đã quét sẽ hiển thị bằng ngôn ngữ này.', '뜻, 팁, 찍은 간판 번역이 이 언어로 나와요.'],
  'Read real Korean signs': ['本物の韓国の看板を読もう', '读懂真实的韩国招牌', 'Đọc biển hiệu Hàn thật', '진짜 한국 간판을 읽어 보세요'],
  'You can already sound out Hangul. Now learn what the signs on the street actually mean.': ['ハングルはもう読めますね。次は街の看板の意味を覚えましょう。', '你已经会拼读韩文了。现在来学习街上招牌的真正意思。', 'Bạn đã đánh vần được Hangul. Giờ hãy học ý nghĩa thật của các biển ngoài phố.', '한글은 이미 읽을 수 있죠. 이제 거리 간판이 무슨 뜻인지 배워요.'],
  'Tap to check': ['タップして確認', '点一下查看', 'Chạm để xem', '눌러서 확인'],
  'Try to read the sign first, then tap the card to see the reading, meaning and pronunciation.': ['まず自分で読んでから、カードをタップして読み方・意味・発音を確認します。', '先试着自己读,再点卡片查看读法、意思和发音。', 'Hãy tự đọc trước, rồi chạm vào thẻ để xem cách đọc, nghĩa và phát âm.', '먼저 직접 읽어 보고, 카드를 눌러 읽는 법과 뜻, 발음을 확인하세요.'],
  'Swipe right if you know it': ['知っていたら右へスワイプ', '认识就向右滑', 'Biết thì vuốt sang phải', '알면 오른쪽으로 밀기'],
  "Swipe left if you don't. Signs you miss come back at the right time until they stick.": ['知らなければ左へ。間違えた看板は覚えるまでちょうどいいタイミングで出てきます。', '不认识就向左滑。没记住的招牌会在合适的时间再出现,直到记住为止。', 'Không biết thì vuốt trái. Biển bạn quên sẽ quay lại đúng lúc cho đến khi nhớ.', '모르면 왼쪽으로. 틀린 간판은 외울 때까지 알맞은 때에 다시 나와요.'],
  'Skip': ['スキップ', '跳过', 'Bỏ qua', '건너뛰기'],
  'Next': ['次へ', '下一步', 'Tiếp', '다음'],
  'Start learning': ['学習を始める', '开始学习', 'Bắt đầu học', '학습 시작'],
  // settings
  'Language': ['言語', '语言', 'Ngôn ngữ', '언어'],
  'Card meanings and scanned signs use this language': ['カードの意味とスキャンした看板の翻訳に使います', '卡片意思和扫描招牌的翻译使用这种语言', 'Nghĩa của thẻ và bản dịch biển đã quét dùng ngôn ngữ này', '카드 뜻과 찍은 간판 번역에 이 언어를 써요'],
  'Cards per session': ['1回のカード数', '每次学习的卡片数', 'Số thẻ mỗi phiên', '한 번에 학습할 카드'],
  'New signs per day': ['1日の新しい看板', '每天新招牌数', 'Biển mới mỗi ngày', '하루 새 간판'],
  'Romanization hint on front': ['表面にローマ字ヒント', '正面显示罗马字提示', 'Gợi ý phiên âm ở mặt trước', '앞면에 로마자 힌트'],
  'Show how to read the sign before flipping': ['めくる前に読み方を表示', '翻面前显示读法', 'Hiện cách đọc trước khi lật', '뒤집기 전에 읽는 법 보여주기'],
  'Auto-play pronunciation': ['発音を自動再生', '自动播放发音', 'Tự phát âm', '발음 자동 재생'],
  'Slow pronunciation': ['ゆっくり発音', '慢速发音', 'Phát âm chậm', '느린 발음'],
  'Haptic feedback': ['触覚フィードバック', '触感反馈', 'Rung phản hồi', '진동 피드백'],
  'Swipe sound': ['スワイプ音', '滑动音效', 'Âm thanh khi vuốt', '스와이프 소리'],
  'Page-turn sound as each card leaves. Muted in silent mode.': ['カードをめくるたびに音が鳴ります。マナーモードでは鳴りません。', '每翻过一张卡片都会有翻页声。静音模式下不响。', 'Có tiếng lật trang mỗi khi thẻ được vuốt đi. Tắt khi ở chế độ im lặng.', '카드를 넘길 때마다 넘기는 소리가 나요. 무음 모드에서는 꺼져요.'],
  'Photo credits': ['写真のクレジット', '照片来源', 'Nguồn ảnh', '사진 출처'],
  'Open-source licenses': ['オープンソースライセンス', '开源许可', 'Giấy phép mã nguồn mở', '오픈소스 라이선스'],
  'Reset learning progress': ['学習記録をリセット', '重置学习进度', 'Đặt lại tiến độ học', '학습 기록 초기화'],
  'Reset progress?': ['記録をリセットしますか?', '重置进度?', 'Đặt lại tiến độ?', '기록을 초기화할까요?'],
  'All review history and your streak will be deleted. This cannot be undone.': ['復習の記録と連続日数がすべて消えます。元に戻せません。', '所有复习记录和连续天数都会被删除,且无法恢复。', 'Toàn bộ lịch sử ôn tập và chuỗi ngày sẽ bị xóa. Không thể hoàn tác.', '모든 복습 기록과 연속 학습일이 삭제돼요. 되돌릴 수 없어요.'],
  'Reset': ['リセット', '重置', 'Đặt lại', '초기화'],
  'Real sign photos from Wikimedia Commons, used under the licences below. Photos are always shown whole.': ['Wikimedia Commons の実際の看板写真を、以下のライセンスで使用しています。写真は常に全体を表示します。', '真实招牌照片来自 Wikimedia Commons,按以下许可使用。照片始终完整显示。', 'Ảnh biển hiệu thật từ Wikimedia Commons, dùng theo các giấy phép dưới đây. Ảnh luôn hiển thị đầy đủ.', '실제 간판 사진은 Wikimedia Commons에서 아래 라이선스로 가져왔어요. 사진은 항상 전체를 보여줘요.'],
  // photo analysis
  'Photo analysis': ['写真分析', '照片分析', 'Phân tích ảnh', '사진 분석'],
  'Tap any text in the photo to see what it says.': ['写真の文字をタップすると意味が表示されます。', '点按照片中的文字即可查看意思。', 'Chạm vào chữ trong ảnh để xem nghĩa.', '사진에서 궁금한 글자를 눌러 보세요.'],
  'No text was recognized there. Tap right on the letters, or zoom in for small text.': ['そこでは文字が認識されませんでした。文字の真上をタップするか、小さい文字は拡大してください。', '那里没有识别到文字。请直接点按文字,小字可以先放大。', 'Chỗ đó không nhận ra chữ nào. Hãy chạm ngay vào chữ, hoặc phóng to nếu chữ nhỏ.', '그곳에서는 글자를 찾지 못했어요. 글자 위를 정확히 누르거나, 작은 글씨는 확대해 보세요.'],
  'See the translation below.': ['翻訳は下に表示されます。', '翻译显示在下方。', 'Bản dịch ở bên dưới.', '번역은 아래에 나와요.'],
  "Couldn't open the photo.": ['写真を開けませんでした。', '无法打开照片。', 'Không mở được ảnh.', '사진을 열 수 없어요.'],
  'Tap any word on a sign.': ['看板の文字をタップするだけ。', '点一下招牌上的字就懂。', 'Chạm vào chữ trên biển hiệu.', '간판 글자를 눌러 보세요.'],
  'Take or choose a photo, then tap the text you want: the meaning appears right beside it.': ['写真を撮るか選んで、知りたい文字をタップ。意味がすぐ横に出ます。', '拍照或选一张照片,点想看的文字,意思就会出现在旁边。', 'Chụp hoặc chọn ảnh, rồi chạm vào chữ bạn muốn: nghĩa hiện ngay bên cạnh.', '사진을 찍거나 고른 뒤 궁금한 글자를 누르면, 바로 옆에 뜻이 나와요.'],
  'Take a photo': ['写真を撮る', '拍照', 'Chụp ảnh', '사진 찍기'],
  'Reading your own photos works in the Android and iOS app. Here, try it on the real signs below.': ['自分の写真を読むのはAndroid・iOSアプリでできます。ここでは下の実際の看板で試せます。', '读取自己的照片需要使用 Android 或 iOS 应用。在这里可以用下面的真实招牌试试。', 'Đọc ảnh của bạn có trên ứng dụng Android và iOS. Ở đây, hãy thử với các biển hiệu thật bên dưới.', '내 사진 읽기는 Android·iOS 앱에서 돼요. 여기서는 아래 실제 간판으로 해 보세요.'],
  'Try it on real signs': ['実際の看板で試す', '用真实招牌试试', 'Thử với biển hiệu thật', '실제 간판으로 해 보기'],
  '{n} text to tap': ['文字 {n}件', '{n} 处文字', '{n} chữ', '글자 {n}개'],
  '{n} texts to tap': ['文字 {n}件', '{n} 处文字', '{n} chữ', '글자 {n}개'],
  'Today': ['今日', '今天', 'Hôm nay', '오늘'],
  'sign to read': ['枚の看板を読む', '个招牌要读', 'biển hiệu cần đọc', '장 읽을 간판'],
  'signs to read': ['枚の看板を読む', '个招牌要读', 'biển hiệu cần đọc', '장 읽을 간판'],
  'Start': ['始める', '开始', 'Bắt đầu', '시작'],
  'Learn more': ['もっと覚える', '再学一些', 'Học thêm', '더 배우기'],
  'Signs you save from photos land here': ['写真から保存した看板がここに入ります', '从照片保存的招牌会放在这里', 'Biển hiệu bạn lưu từ ảnh sẽ ở đây', '사진에서 저장한 간판이 여기 모여요'],
  "Couldn't open the photo. Try another one.": ['写真を開けませんでした。別の写真を試してください。', '无法打开这张照片,请换一张试试。', 'Không mở được ảnh. Hãy thử ảnh khác.', '사진을 열 수 없어요. 다른 사진으로 해 보세요.'],
  'Reading the text…': ['文字を読んでいます…', '正在识别文字…', 'Đang đọc chữ…', '글자를 읽는 중…'],
  'Finding every line in the photo.': ['写真のすべての行を探しています。', '正在查找照片中的每一行文字。', 'Đang tìm mọi dòng chữ trong ảnh.', '사진 속 모든 줄을 찾고 있어요.'],
  'Copy': ['コピー', '复制', 'Sao chép', '복사'],
  'Copied': ['コピーしました', '已复制', 'Đã sao chép', '복사했어요'],
  'Show all text': ['すべての文字を表示', '显示所有文字', 'Hiện tất cả chữ', '모든 글자 표시'],
  'Hide text outlines': ['文字の枠を隠す', '隐藏文字框', 'Ẩn khung chữ', '글자 표시 숨기기'],
  'No text found': ['文字なし', '没有文字', 'Không có chữ', '글자 없음'],
  '{n} text found': ['{n}件の文字', '{n} 处文字', '{n} chữ', '글자 {n}개'],
  '{n} texts found': ['{n}件の文字', '{n} 处文字', '{n} chữ', '글자 {n}개'],
  'Choose a photo': ['写真を選ぶ', '选择照片', 'Chọn ảnh', '사진 고르기'],
  'Tap other text to read it.': ['ほかの文字をタップすると読めます。', '点按其他文字即可查看。', 'Chạm vào chữ khác để đọc.', '다른 글자를 누르면 그 글자를 읽어 줘요.'],
  'Tap text in the photo': ['写真の文字をタップ', '点按照片中的文字', 'Chạm vào chữ trong ảnh', '사진 속 글자를 누르세요'],
  'No text found in this photo.': ['この写真に文字は見つかりませんでした。', '这张照片里没有找到文字。', 'Không tìm thấy chữ trong ảnh này.', '이 사진에서 글자를 찾지 못했어요.'],
  'Back to the whole photo': ['写真全体に戻る', '回到整张照片', 'Về toàn bộ ảnh', '사진 전체로'],
  'Whole photo': ['写真全体', '整张照片', 'Toàn bộ ảnh', '사진 전체'],
  'Zoom in': ['拡大', '放大', 'Phóng to', '확대'],
  'Zoom out': ['縮小', '缩小', 'Thu nhỏ', '축소'],
  'Symbol': ['記号', '符号', 'Biểu tượng', '기호'],
  'This is the sign on the card. Try reading it first.': ['これがカードの看板です。まず自分で読んでみましょう。', '这就是卡片上的招牌。先试着自己读一读。', 'Đây là biển trên thẻ. Hãy thử tự đọc trước.', '카드의 간판이에요. 먼저 직접 읽어 보세요.'],
  'Show reading': ['読み方を見る', '查看读法', 'Xem cách đọc', '읽는 법 보기'],
  'Numbers only, nothing to translate': ['数字だけなので翻訳はありません', '只有数字,无需翻译', 'Chỉ có số, không cần dịch', '숫자만 있어 번역할 내용이 없어요'],
  'Already in your language': ['すでにあなたの言語です', '已经是你的语言', 'Đã là ngôn ngữ của bạn', '이미 사용 중인 언어예요'],
  '{from} → {to}': ['{from} → {to}', '{from} → {to}', '{from} → {to}', '{from} → {to}'],
  '{from} (guess) → {to}': ['{from}(推定)→ {to}', '{from}(推测)→ {to}', '{from} (đoán) → {to}', '{from}(추정) → {to}'],
  'Choose the language': ['言語を選ぶ', '选择语言', 'Chọn ngôn ngữ', '언어 고르기'],
  'Change the language': ['言語を変更', '更改语言', 'Đổi ngôn ngữ', '언어 바꾸기'],
  "We couldn't tell the language. Choose it above.": ['言語を判別できませんでした。上で選んでください。', '无法判断语言,请在上方选择。', 'Không xác định được ngôn ngữ. Hãy chọn ở trên.', '언어를 알 수 없어요. 위에서 골라 주세요.'],
  "Translation from {from} isn't available yet.": ['{from}からの翻訳にはまだ対応していません。', '暂不支持从{from}翻译。', 'Chưa hỗ trợ dịch từ {from}.', '{from} 번역은 아직 지원하지 않아요.'],
  'To translate, download the {packs} language pack once (about 30 MB each). After that it works offline.': ['翻訳するには{packs}の言語パックを一度ダウンロードしてください(各約30MB)。その後はオフラインで使えます。', '翻译前需要下载一次{packs}语言包(每个约 30 MB),之后可离线使用。', 'Để dịch, hãy tải gói ngôn ngữ {packs} một lần (mỗi gói khoảng 30 MB). Sau đó dùng được ngoại tuyến.', '번역하려면 {packs} 언어 팩을 한 번 내려받아요(각 약 30MB). 그다음에는 오프라인으로 쓸 수 있어요.'],
  ' and ': ['と', '和', ' và ', '와 '],
  'Download': ['ダウンロード', '下载', 'Tải xuống', '내려받기'],
  'Downloading {packs}…': ['{packs}をダウンロード中…', '正在下载{packs}…', 'Đang tải {packs}…', '{packs} 내려받는 중…'],
  "Couldn't translate. Check your connection and try again.": ['翻訳できませんでした。接続を確認してもう一度お試しください。', '无法翻译。请检查网络后重试。', 'Không dịch được. Hãy kiểm tra kết nối và thử lại.', '번역하지 못했어요. 연결을 확인하고 다시 시도하세요.'],
  'Retry': ['再試行', '重试', 'Thử lại', '다시 시도'],
  // camera
  'Read a sign': ['看板を読む', '读招牌', 'Đọc biển hiệu', '간판 읽기'],
  'Scanning signs with the camera works in the Android and iOS app.': ['カメラでのスキャンは Android・iOS アプリで使えます。', '用相机扫描招牌需在 Android 和 iOS 应用中使用。', 'Quét biển bằng camera dùng được trên ứng dụng Android và iOS.', '카메라로 간판 찍기는 Android·iOS 앱에서 쓸 수 있어요.'],
  'Close': ['閉じる', '关闭', 'Đóng', '닫기'],
  'Flash': ['ライト', '闪光灯', 'Đèn flash', '손전등'],
  'Take photo': ['撮影', '拍照', 'Chụp ảnh', '촬영'],
  'Camera access is off': ['カメラへのアクセスがオフです', '相机权限已关闭', 'Quyền camera đang tắt', '카메라 권한이 꺼져 있어요'],
  'Allow camera access in Settings to scan signs.': ['看板をスキャンするには設定でカメラを許可してください。', '请在设置中允许使用相机来扫描招牌。', 'Hãy cho phép camera trong Cài đặt để quét biển.', '간판을 찍으려면 설정에서 카메라를 허용해 주세요.'],
  'No camera found': ['カメラが見つかりません', '找不到相机', 'Không tìm thấy camera', '카메라를 찾지 못했어요'],
  'This device has no camera SignSwipe can use.': ['この端末には使用できるカメラがありません。', '此设备没有可用的相机。', 'Thiết bị này không có camera dùng được.', '이 기기에는 쓸 수 있는 카메라가 없어요.'],
  'Try closing and opening the camera again.': ['カメラを閉じてもう一度開いてください。', '请关闭后重新打开相机。', 'Hãy đóng và mở lại camera.', '카메라를 닫았다가 다시 열어 보세요.'],
  'The photo may be blurry': ['写真がぶれているかもしれません', '照片可能模糊了', 'Ảnh có thể bị mờ', '사진이 흔들렸을 수 있어요'],
  'Hold still and try again.': ['しっかり構えてもう一度撮ってください。', '请拿稳后再拍一次。', 'Hãy giữ yên và chụp lại.', '흔들리지 않게 다시 찍어 보세요.'],
  "Couldn't take the photo. Try again.": ['撮影できませんでした。もう一度お試しください。', '无法拍照,请重试。', 'Không chụp được ảnh. Hãy thử lại.', '사진을 찍지 못했어요. 다시 시도해 주세요.'],
  "The camera didn't start": ['カメラを起動できませんでした', '相机无法启动', 'Không mở được camera', '카메라가 켜지지 않았어요'],
  'Retake': ['撮り直す', '重拍', 'Chụp lại', '다시 찍기'],
  'Use photo': ['この写真を使う', '使用这张照片', 'Dùng ảnh này', '이 사진 쓰기'],
  "We couldn't find any text": ['文字が見つかりませんでした', '没有找到文字', 'Không tìm thấy chữ nào', '글자를 찾지 못했어요'],
  "• Move closer\n• Face the sign straight on\n• Make sure it's well lit": ['• もっと近づく\n• 看板の正面から撮る\n• 明るい場所で撮る', '• 靠近一点\n• 正对招牌\n• 确保光线充足', '• Lại gần hơn\n• Chụp thẳng vào biển\n• Đủ ánh sáng', '• 더 가까이\n• 간판 정면에서\n• 밝은 곳에서'],
  'Try again': ['もう一度', '再试一次', 'Thử lại', '다시 시도'],
  'Save to My Signs': ['マイ看板に保存', '保存到我的招牌', 'Lưu vào Biển của tôi', '내 간판에 저장'],
  'Saved to My Signs ✓': ['マイ看板に保存しました ✓', '已保存到我的招牌 ✓', 'Đã lưu vào Biển của tôi ✓', '내 간판에 저장됨 ✓'],
  'Saved “{text}” to My Signs': ['「{text}」をマイ看板に保存しました', '已将“{text}”保存到我的招牌', 'Đã lưu “{text}” vào Biển của tôi', '“{text}”을(를) 내 간판에 저장했어요'],
  'Korean text': ['韓国語のテキスト', '韩文', 'Chữ tiếng Hàn', '한글'],
  'Enter Korean text': ['韓国語を入力してください', '请输入韩文', 'Hãy nhập chữ tiếng Hàn', '한글을 입력하세요'],
  'Meaning': ['意味', '意思', 'Nghĩa', '뜻'],
  'What does it mean?': ['どういう意味?', '是什么意思?', 'Nghĩa là gì?', '무슨 뜻인가요?'],
  'Save': ['保存', '保存', 'Lưu', '저장'],
  'Save changes': ['変更を保存', '保存修改', 'Lưu thay đổi', '변경 저장'],
  // capture guidance (FR-CAM)
  "It's shaking": ['ぶれています', '画面在晃动', 'Máy đang rung', '흔들리고 있어요'],
  'Hold a little steadier': ['もう少し安定させて', '再拿稳一点', 'Giữ máy chắc hơn chút', '조금 더 흔들리지 않게'],
  'A bit dark': ['少し暗いです', '有点暗', 'Hơi tối', '조금 어두워요'],
  'Too much light': ['光が強すぎます', '光线太强', 'Quá nhiều ánh sáng', '빛이 너무 강해요'],
  'Fit the sign in the box': ['看板を枠に合わせて', '把招牌放进框里', 'Đặt biển vào khung', '간판을 상자 안에 맞춰 주세요'],
  'Focus on the sign': ['看板にピントを合わせて', '对准招牌对焦', 'Lấy nét vào biển', '간판에 초점을 맞춰 주세요'],
  'Move back a little': ['少し離れて', '退后一点', 'Lùi lại một chút', '조금 뒤로 가 주세요'],
  'Show the whole sign': ['看板全体を入れて', '拍到整个招牌', 'Chụp trọn biển', '간판 전체가 보이게 해 주세요'],
  'Hold your phone straighter': ['スマホをまっすぐに', '把手机拿正一点', 'Cầm điện thoại thẳng hơn', '휴대폰을 똑바로 들어 주세요'],
  'Move a little closer': ['もう少し近づいて', '再靠近一点', 'Lại gần một chút', '조금 더 가까이 가 주세요'],
  'Text is too small': ['文字が小さすぎます', '文字太小', 'Chữ quá nhỏ', '글자가 너무 작아요'],
  'Good to shoot': ['撮影OK', '可以拍了', 'Có thể chụp', '찍기 좋아요'],
  'Hold your phone steady for a moment': ['少しのあいだスマホを動かさないで', '请稳住手机片刻', 'Giữ yên điện thoại một lúc', '잠시 휴대폰을 움직이지 마세요'],
  'Turn on a light or move somewhere brighter': ['明かりをつけるか明るい場所へ', '开灯或换个亮一点的地方', 'Bật đèn hoặc đến chỗ sáng hơn', '불을 켜거나 밝은 곳으로 가 주세요'],
  'The text may wash out': ['文字が白飛びするかもしれません', '文字可能会过曝', 'Chữ có thể bị cháy sáng', '글자가 하얗게 날아갈 수 있어요'],
  'Tap the sign to focus': ['看板をタップしてピント合わせ', '点按招牌对焦', 'Chạm vào biển để lấy nét', '간판을 눌러 초점을 맞추세요'],
  '✓ In focus': ['✓ ピントOK', '✓ 已对焦', '✓ Đã lấy nét', '✓ 초점이 맞았어요'],
  '✓ The sign is clear': ['✓ 看板がはっきり見えます', '✓ 招牌很清楚', '✓ Biển rõ ràng', '✓ 간판이 잘 보여요'],
  '✓ Text size is good': ['✓ 文字の大きさOK', '✓ 文字大小合适', '✓ Cỡ chữ ổn', '✓ 글자 크기가 좋아요'],
};
