# SIGNO: 거리의 간판으로 배우는 한국어

> 생성형AI와서비스개발 중간 프로젝트 · 20210908 강재석

SIGNO는 한국에 여행 온 외국인이 거리에서 본 한국어 간판을 사진으로 찍어 **원하는 부분만 드래그하면 Gemini가 읽어 주고**, 그 결과를 단어장·퀴즈·카드 학습으로 이어 주는 Flutter 앱입니다.

| Home | Study | Sign card | Me |
|---|---|---|---|
| ![홈](docs/screens/web_home.png) | ![학습](docs/screens/web_study.png) | ![카드 학습](docs/screens/web_session_card.png) | ![마이](docs/screens/web_profile.png) |

## 주요 기능

| 기능 | 내용 |
|---|---|
| 드래그 영역 분석 | 사진에서 손가락으로 고른 영역만 분석. 보내기 전에 흐림·크기·밝기 검사 |
| Gemini 간판 분석 | 글자·로마자 발음·뜻·간판 유형·설명·퀴즈 등 13개 항목을 정해진 형식으로 받음. 브랜드 간판은 어떤 가게인지 설명 |
| 학습 연결 | 결과를 단어장에 저장, 퀴즈로 확인, 실사진 간판 142장 카드 학습(간격 반복) |
| 커뮤니티·계정 | 게시글·댓글·좋아요·저장, 회원가입·로그인·프로필·비밀번호 찾기·회원탈퇴 |
| 5개 언어 | 영어·일본어·중국어·베트남어·한국어 화면 |

- **구성:** Flutter 앱(`lib/`) + Node.js 서버(`server/community_server.mjs`, Node 기본 모듈과 SQLite만 사용)
- **API 키 보호:** Gemini 키는 서버의 `.env`에만 두고, 앱 코드와 이 저장소에는 없습니다. 이름만 적힌 예시는 [`.env.example`](.env.example)에 있습니다.
- **안정성:** 주 모델이 혼잡하거나 느리면 대체 모델로 자동 전환하고, 단계마다 시간 제한이 있습니다.
- **테스트:** `flutter test`, `node --test server/`

### 빠른 실행

```bash
flutter pub get
flutter build web
cp .env.example .env   # GEMINI_API_KEY 채우기
node server/community_server.mjs 8080   # http://localhost:8080
```

## 세부 구현 기록

| 구분 | 구현 내용 | PRD 요구사항 |
|---|---|---|
| 스와이프 학습 | 카드 스택, 드래그 회전·스탬프, 35% 거리/플링 임계값, 버튼·키보드 조작, 되돌리기(최대 5회), 햅틱, 넘김 소리 | FR-SWP-01~13 |
| 카드 상세 | 탭으로 3D 뒤집기, 한글·로마자·뜻·단어 분해(조각을 누르면 그 부분 발음)·팁, 기기 TTS 발음. 실사진 카드는 앞면에서 "사진 분석"으로 사진 속 모든 글자·기호를 번호로 보고, 카드의 정답 영역은 "읽는 법 보기" 전까지 가림 | FR-CARD-01~06, FR-OCR-13 |
| 간격 반복 | 라이트너 6단계(10분/1일/3일/7일/14일/30일), 숙달 후 90일, 처음 보자마자 안 카드는 3단계로 | FR-SRS-01~06 |
| 세션 구성 | 복습 대기 우선 → 새 카드(쉬운 순), 같은 덱 3연속 방지, 몰라요 카드 세션 끝에 1회 재출제 | FR-SWP-09~10 |
| 진도 | 오늘 학습량, 복습 대기 수, 새 카드 수, 연속 학습일, 덱별 숙달률, 결과 화면 | FR-PRG-01, FR-SWP-11 |
| 콘텐츠 | 8개 덱, 122장 (음식점·메뉴/주문·교통·안내/경고·영업/결제·편의시설·의료·관광/숙소). 뜻·단어 풀이·팁 모두 영어·일본어·중국어·베트남어. 14장은 Wikimedia Commons 실사진(항상 전체 표시) | FR-DECK-01~03 (출시 목표: 400장) |
| 간판 사전 | 홈 🔍: 모든 간판을 한글·로마자·뜻(앱 언어·영어)으로 오프라인 검색. 덱 상세: 간판별 상태(새 카드·학습 중·앎·완전히 익힘)와 "이 덱 학습하기". 간판 상세: 사진·발음·단어 풀이·팁·다음 복습 시점 | FR-DECK-03, FR-DICT-01~03 |
| 내 간판 | 찍은 사진의 한글 줄을 카드로 저장(글자·뜻 수정 가능, 번역으로 뜻 자동 채움). 사진과 사진 속 모든 줄을 함께 저장해 나중에 사진 분석. 다른 덱처럼 간격 반복 학습, 편집·삭제(사진과 기록까지) | FR-DECK-05, FR-OCR-08·10 |
| 다국어 UI | 화면 문구 전체를 영어·일본어·중국어(간체)·베트남어·한국어로. 첫 실행 때 휴대폰 언어를 따르고, 온보딩 첫 화면에서 고를 수 있음(누르는 즉시 전환). 일본어·중국어 사용자는 한자를 자기 글꼴 모양으로 봄 | FR-ONB-01, FR-SET-01, NFR-L10N-01 |
| 로마자 변환기 | 국립국어원 표기법: 연음, 구개음화, 비음화, 유음화, ㅎ 축약 | FR-OCR-05 |
| 기타 | 디자인 v2(브랜드 초록, 알약형 버튼, 실사진 히어로), 다크 모드, 온보딩, 설정(언어, 세션 크기, 하루 새 카드, 로마자 힌트, 자동 발음, 느린 발음, 햅틱, 스와이프 소리, 사진 출처, 오픈소스 라이선스, 초기화), 앱 아이콘·이름 | FR-ONB-03, FR-SET |
| 카메라 (Android·iOS) | 홈 "간판 찍기". 실시간 촬영 품질 안내(흔들림·밝기·초점·간판 위치·잘림·거리·기울기·글자 크기 중 가장 중요한 하나), 수평선 가이드, 탭 초점, 손전등, 셔터 순간 흔들림 재확인, ML Kit OCR(한국어·일본어·중국어·라틴 문자), 전체 사진 위 글자 선택 + 로마자·발음, **어느 나라 간판이든 앱 언어로 온디바이스 번역**(언어 팩은 처음 한 번 받음), **사진 분석**: 찍은 사진 전체에 번호 붙은 영역 표시, 영역을 누르면 그 부분으로 확대하고 그 영역만 읽기, 핀치·두 번 탭·버튼으로 확대/축소·이동 | FR-CAM-01~12, FR-OCR-01~03·05·12·13 |


### 카메라 구조 (`lib/scan/`)

| 파일 | 역할 |
|---|---|
| `quality/gray_frame.dart` | 카메라 프레임(Android NV21 밝기 면, iOS BGRA)을 똑바로 세운 240px 흑백 축소본으로 변환 |
| `quality/frame_analyzer.dart` | 밝기·하이라이트, 초점(라플라시안 분산), 프레임 차이 흔들림, 직선 기울기(소벨 4θ) |
| `quality/text_layout.dart` | ML Kit 글자 줄 상자 → 간판 영역, 잘림, 가이드 대비 크기, 글자 높이(px) |
| `quality/capture_quality.dart` | 기준값, 우선순위 판단, 깜빡임 방지·✓ 확인·자동 촬영 준비 필터 |
| `sign_language.dart` | 문자 체계 판별, 세 인식기 결과 합치기, 줄별 언어 결정 |
| `sign_translator.dart` / `translation_card.dart` | ML Kit 온디바이스 번역(언어 팩 확인·받기) / 영역 결과의 번역 카드 |
| `photo_explorer.dart` | 사진 분석 뷰어: 번호 붙은 영역, 영역으로 확대·이동, 핀치·두 번 탭·버튼 확대, 영역 칩 |
| `motion_monitor.dart` | 자이로(흔들림 °/s)·중력(기울기) 센서 |
| `scan_controller.dart` | 카메라·이미지 스트림(분석 200ms, OCR 700ms 간격)·탭 초점·손전등·촬영 |
| `scan_page_io.dart` / `scan_page_stub.dart` | 카메라·결과 화면 / 웹 빌드용 안내 화면 |

판단 로직은 기기 없이 `test/scan/quality_test.dart`로 검증합니다. 카메라·센서·ML Kit 연결은 실제 기기에서 확인해야 합니다.

**기기에서 실행하기**

- Android: 휴대폰을 USB 디버깅으로 연결하고 `flutter run`. 한국어·일본어·중국어 OCR 모델은 `android/app/build.gradle.kts`에 들어 있습니다.
- iOS: `ios/Podfile`이 처음 생성된 뒤(첫 `flutter build ios`) 아래 줄들을 넣고 `pod install`. 카메라 권한 문구는 `Info.plist`에 있습니다.

```ruby
platform :ios, '15.5'
pod 'GoogleMLKit/TextRecognitionKorean', '~> 9.0.0'
pod 'GoogleMLKit/TextRecognitionJapanese', '~> 9.0.0'
pod 'GoogleMLKit/TextRecognitionChinese', '~> 9.0.0'
```

번역 언어 팩은 앱 안에서 처음 번역할 때 사용자가 "Download"를 눌러 받습니다(언어당 약 30 MB, 영어는 내장).
간판 사진이 아직 없어서 카드 앞면은 간판 스타일로 그린 그림을 씁니다. 카드에 `imageAsset`을 넣으면 실제 사진으로 바뀝니다.

## 실행

Flutter 3.47 이상이 필요합니다.

```bash
flutter pub get
```

```bash
flutter run
```

```bash
flutter test
```

웹 빌드를 브라우저로 미리 보려면: 프로젝트 폴더의 **open_web_app.bat**를 더블클릭하세요(로컬 서버를 켜고 http://localhost:8765 를 엽니다). `web/index.html`이나 `build/web/index.html`을 직접 열면 Flutter 웹 앱이 `file://`에서 실행되지 않아 빈 화면만 나옵니다. 코드를 바꾼 뒤에는 먼저 다시 빌드하세요:

```bash
flutter build web
```

```bash
node tool/serve_web.mjs 8080
```

HTML 프로토타입(사진 포함)은 `node tool/serve_web.mjs 8090 docs` 후 http://localhost:8090/prototype.html.

### 사진 분석 AI (Gemini)

사진 분석에서 드래그한 영역은 앱 서버(`server/community_server.mjs`)가 Gemini로 분석합니다(`POST /api/analyze-sign`). API 키는 서버 환경변수로만 두고 앱 코드에는 넣지 않습니다.

| 환경변수 | 필수 | 설명 |
| --- | --- | --- |
| `GEMINI_API_KEY` | 예 | Google AI Studio에서 발급한 키. 없으면 분석이 꺼지고(503 `ai_not_configured`) 앱은 기존 방식(카드 사진의 저장된 글자 정보, 웹 Tesseract, 폰 ML Kit)으로 분석하되, 그 결과에 "저장된 판독 결과(Gemini 분석 아님)"와 이유를 표시합니다. 키가 있는데 거부되면 502 `ai_key_refused` 오류를 보여 줍니다. |
| `GEMINI_MODEL` | 아니요 | 기본 `gemini-3.8-flash` |
| `GEMINI_BASE_URL` | 아니요 | 기본 `https://generativelanguage.googleapis.com/v1beta` |
| `GEMINI_TIMEOUT_MS` | 아니요 | 기본 `15000`(15초). 기본 모델을 기다리는 시간 |
| `GEMINI_FALLBACK_MODEL` | 아니요 | 기본 `gemini-3.5-flash-lite`. 기본 모델이 15초 안에 답하지 않거나 혼잡(503)·한도(429)일 때 대신 답하고, 그 뒤 5분간은 이 모델을 바로 씀. `none`이면 끔 |
| `GEMINI_FALLBACK_TIMEOUT_MS` | 아니요 | 기본 `20000`(20초). 앱은 최대 40초 기다린 뒤 오류와 재시도를 보여 줌 |
| `GEMINI_THINKING_LEVEL` | 아니요 | 기본 `low`. 간판 한 장을 읽는 데는 깊은 추론이 필요 없어 낮게 둡니다(`medium`, `high`는 더 느리고 비쌈). |
| `GEMINI_MAX_OUTPUT_TOKENS` | 아니요 | 기본 `2048`. 답(생각 토큰 포함)의 최대 길이. 넘으면 잘린 답을 쓰지 않고 `502 ai_incomplete` 오류. |
| `GEMINI_DIAGNOSTICS` | 아니요 | `1`이면 분석마다 서버 로그에 답의 형태(종료 이유, 길이, JSON 여부, 확신도, 빠진 항목, 걸린 검사)만 기록. 키·사진·답 내용은 기록하지 않음. |

**로컬에서 키 설정하기.** 프로젝트 폴더의 `.env` 파일(`.gitignore`에 있어 커밋되지 않음)에 한 줄을 넣습니다. 서버가 시작할 때 이 파일을 읽고, 이미 설정된 환경변수가 있으면 그쪽이 우선입니다. 키를 명령줄에 직접 쓰면 셸 기록에 남으니 메모장 등으로 파일에 넣으세요.

```
GEMINI_API_KEY=발급받은_키
```

키는 어떤 로그에도 출력되지 않습니다. 서버 로그에는 분석 한 번마다 결과와 걸린 시간만 남습니다(이미지, 키, 접속 주소는 남기지 않음).

웹 빌드와 API를 함께 실행합니다:

```
node server/community_server.mjs 8080
```

시작 메시지에 `Sign analysis: on, Gemini model ...`이 보이면 키가 읽힌 것입니다. 다른 터미널에서 실제 Gemini 호출을 확인합니다(실제 간판 사진 한 장을 보내고 Gemini의 답을 출력, 실패하면 이유와 함께 종료 코드 1):

```
node tool/check_gemini.mjs http://localhost:8080
```

`GET /api/analyze-sign`은 키 설정 여부와 모델 이름만 알려 줍니다(키는 알려 주지 않음). Gemini가 읽은 결과에는 `"source": "gemini"`가 붙고, 앱에는 "Gemini AI가 분석한 결과예요"로 표시됩니다. 카드 사진에 저장된 판독(`photos.json`)은 "저장된 판독 결과예요. Gemini 실시간 분석이 아니에요"로 따로 표시됩니다.

그다음 http://localhost:8080 을 엽니다. 폰 앱은 커뮤니티 설정의 서버 주소(또는 빌드 시 `--dart-define=COMMUNITY_URL=...`)로 같은 서버를 씁니다. 같은 주소에서 1분에 20회까지 분석할 수 있습니다.

### 비밀번호 찾기 (이메일)

계정에 이메일을 등록하고 인증해 두면(가입할 때 '이메일 (선택)' 칸, 또는 커뮤니티 계정 메뉴의 '비밀번호 찾기 이메일'), 비밀번호를 잊었을 때 로그인 화면의 '비밀번호를 잊으셨나요?' → 이메일 입력 → 메일로 받은 코드 → 새 비밀번호(두 번)로 바꿀 수 있습니다. 바꾸면 모든 기기의 로그인이 끝나고 새 비밀번호로 다시 로그인합니다. 복구 코드로 바꾸는 방법도 그대로 있습니다.

- 코드: 8자리(예: K7QF-2M9X), 해시로만 저장, 15분 유효, 한 번만 사용, 틀리면 5번까지, 새 코드를 받으면 이전 코드는 무효
- 코드 확인 후 새 비밀번호를 정할 수 있는 시간: 10분, 한 번만
- 재요청 제한: 같은 이메일은 1분 간격·15분에 3번, 같은 접속 주소는 1시간에 10번
- 이메일이 계정에 있든 없든 같은 안내("인증된 계정에 등록되어 있으면 보냈어요")를 보여 줘, 계정 존재 여부를 알 수 없습니다.
- 로그에는 "코드를 보냈다/못 보냈다"만 남고 이메일 주소, 코드, 키는 남지 않습니다.

메일은 [Resend](https://resend.com) HTTP API로 보냅니다. 설정하지 않으면 메일을 보낸 척하지 않고 "이 서버에는 이메일 재설정이 아직 설정되지 않았어요"라고 안내합니다(아티팩트판은 서버가 없어 항상 이 상태입니다).

| 환경변수 | 필수 | 설명 |
| --- | --- | --- |
| `RESEND_API_KEY` | 예 | Resend에서 발급한 API 키 |
| `MAIL_FROM` | 예 | 보내는 사람. Resend에서 인증한 도메인의 주소, 예: `Signo <no-reply@내도메인>` |

설정 순서: Resend 가입 → 보낼 도메인 추가 후 DNS(SPF·DKIM) 레코드 등록·인증 → API 키 발급 → 프로젝트 `.env`에 두 줄 추가 → 서버 재시작(시작 메시지에 `Password reset email: on (Resend)`).

### 프로필

프로필 탭에 로그인한 계정의 사진, 닉네임(없으면 계정 이름), `@계정 이름`, 자기소개가 레벨·XP와 함께 표시됩니다. '프로필 수정'에서 사진(갤러리·카메라, 원형 미리보기, 기본 이미지로 되돌리기), 닉네임(2~20자, 글자·숫자·공백·`_ . -`, 공백만 불가, 다른 계정의 닉네임·계정 이름과 중복 불가), 자기소개(150자)를 바꿉니다. 닉네임은 표시용이라 로그인 이름과 비밀번호는 바뀌지 않습니다. 로그인하지 않았으면 로그인 화면을 거쳐 수정 화면으로 돌아옵니다.

- 사진: 앱에서 JPG·PNG·WebP 등(15MB 이하)을 읽어 가운데 정사각형 512px JPEG로 바꾼 뒤 보냅니다. 서버는 JPEG만, 1MB 이하만 받고 메타데이터(위치 등)를 지운 뒤 `server/data/uploads/avatar-<무작위>.jpg`로 저장하며, 바꾸거나 지우면 이전 파일을 삭제합니다.
- API: `GET /api/profile`, `PUT /api/profile`, `PUT·DELETE /api/profile/avatar`(로그인한 본인 계정만, 요청에 사용자 번호를 넣어도 무시), `GET /api/users/<번호>/profile`(로그인 없이, 이름·닉네임·자기소개·사진만 공개).
- 게시글·댓글 작성자는 저장된 글을 바꾸지 않고, 볼 때마다 최신 닉네임과 사진으로 표시됩니다.
- 아티팩트판: 프로필은 각자의 `members/<viewer>` 문서에, 사진은 아티팩트 asset 저장소에 둡니다. 사진을 올릴 권한이 없는 보기 전용 사용자는 사진을 등록할 수 없고(`read_only`), 닉네임·자기소개는 저장됩니다.

### 회원탈퇴

커뮤니티 보기 설정의 계정 영역 맨 아래 '회원탈퇴'에서 할 수 있습니다. 데이터 처리 안내 → '되돌릴 수 없다는 것을 확인했어요' 체크 → 현재 비밀번호 → 마지막 확인 후에야 서버에 요청합니다(`POST /api/account/delete`). 비밀번호가 틀리면 아무것도 지우지 않고, 15분에 5번까지만 시도할 수 있습니다.

| 데이터 | 처리 |
| --- | --- |
| 이름, 비밀번호 해시, 복구 코드 해시, 이메일, 이메일 인증 코드, 재설정 권한, 모든 로그인 세션 | 삭제 |
| 내 댓글, 좋아요, 저장 | 삭제 |
| 다른 사람의 반응이 없는 내 게시글 | 사진 파일까지 삭제 |
| 다른 사람이 댓글·좋아요·저장한 내 게시글 | 그 사람들의 데이터를 지키려고 남기고, 작성자를 '탈퇴한 사용자'로 익명화(내 계정과 연결 끊김) |
| 단어장, 학습 기록, 배지(기기 저장) | 탈퇴한 기기에서 그 계정 것만 삭제. 다른 기기 기록은 그 기기에 남음 |
| 다른 사람의 게시글, 댓글, 좋아요, 저장 | 건드리지 않음 |

서버는 이 과정을 한 트랜잭션으로 처리해, 중간에 실패하면 아무것도 바뀌지 않고 `500 delete_failed`를 돌려줍니다. 아티팩트판은 저장소에 트랜잭션이 없어 계정을 맨 마지막에 지우고, 중간에 실패하면 `delete_incomplete`로 "일부만 지워졌을 수 있다, 다시 시도하라"고 안내합니다. 아티팩트판의 사진 파일은 아티팩트 소유자만 지울 수 있어, 지우지 못한 사진 수를 그대로 알려 줍니다.

### 현재 위치의 시·군·구 (카카오 로컬)

새 게시글의 '현재 위치' 버튼은 위치를 받으면 폰 안에서 가장 가까운 시·도를 고릅니다(키 없이 동작). 서버에 카카오 키가 있으면 서버(`POST /api/region`)가 카카오 로컬 `coord2regioncode`로 시·도와 시·군·구 이름을 찾아 지역 칸 아래에 "현재 위치: 인천광역시 미추홀구"처럼 보여 줍니다. 위치는 약 100m 단위로 줄여 한 번만 보내고, 서버는 저장하거나 기록하지 않습니다. 게시글에는 시·도 이름만 올라갑니다.

| 환경변수 | 필수 | 설명 |
| --- | --- | --- |
| `KAKAO_REST_API_KEY` | 아니요 | [Kakao Developers](https://developers.kakao.com)에서 앱을 만들고 받은 REST API 키. 호출이 거부되면 앱 설정에서 카카오맵(로컬 API) 사용이 켜져 있는지 확인하세요. 없으면 503 `region_not_configured`이고 앱은 시·도만 고릅니다. |

```powershell
$env:KAKAO_REST_API_KEY = "발급받은 REST 키"; node server/community_server.mjs 8080
```

브라우저는 HTTPS(또는 localhost) 페이지에만 위치를 줍니다. 휴대폰에서 `http://192.168.x.x:8080`처럼 열면 위치를 쓸 수 없다는 안내가 나옵니다. Claude 아티팩트 화면은 페이지에 위치 권한을 주지 않으므로, 그곳에서는 목록에서 지역을 고릅니다.

키보드: ← 몰라요, → 알아요, Space 뒤집기, Z 되돌리기.

### 다국어 글꼴과 번역 검사

웹 빌드는 휴대폰의 글꼴을 쓸 수 없어 일본어·중국어 글자를 fonts.gstatic.com에서 받아 오는데, Claude 아티팩트(와 오프라인)에서는 받을 수 없어 네모로 보였습니다. 그래서 앱 문구와 콘텐츠에 쓰인 일본어·중국어 글자가 든 Noto Sans JP/SC 조각을 `assets/fonts/cjk/`(약 2MB)에 담아 웹에서 먼저 씁니다. 문구나 콘텐츠를 바꾸면 웹 빌드 뒤에 다시 만듭니다.

```bash
node tool/cjk_font_pieces.mjs
```

`node --test tool/cjk_font_pieces.test.mjs`는 빠진 글자가 없는지, `flutter test test/l10n_quality_test.dart test/l10n_screens_test.dart`는 번역 누락·언어 섞임·깨진 글자와 5개 언어의 주요 화면(375×812)에서 글자 잘림을 검사합니다.

### 한글 경로 주의

이 폴더처럼 경로에 한글이 있으면 `flutter analyze`(Dart 분석 서버)가 `FormatException`으로 멈춥니다.
영문 가상 드라이브를 만들어 그 안에서 실행하세요.

```bash
subst S: "C:\Users\jjssk\Desktop\간판 읽기앱(중간고사 프로젝트)"
```

`subst S: /d`로 지울 수 있습니다. 근본적으로는 프로젝트를 영문 경로로 옮기는 것을 권장합니다.

## 구조

```
lib/
  models/      SignCard, Deck, CardProgress, AppSettings, SignPhoto
  domain/      LeitnerScheduler, SessionBuilder, Romanizer (순수 Dart, 단위 테스트 대상)
  data/        ContentRepository (번들 JSON), ProgressRepository, MySignsRepository (SharedPreferences)
  state/       Riverpod providers, SessionController, TTS, 스와이프 소리
  l10n/        화면 문구 5개 언어 (strings.dart)
  scan/        카메라, 품질 안내, OCR, 언어 판별, 번역, 사진 분석 뷰어
  ui/          screens/ (onboarding, home, deck, search, card detail, card photo, session, result, settings, credits), widgets/
assets/content/decks.json   공식 덱 콘텐츠 (tool/content/decks.src.mjs → node tool/build_content.mjs)
assets/content/photos.json  실사진 출처·영역·번역 (node tool/build_photo_content.mjs)
assets/photos/              카드 실사진 (Wikimedia Commons)
assets/sounds/              스와이프 넘김 소리 (`node tool/generate_swipe_sounds.mjs`로 생성)
test/          도메인·상태·콘텐츠·번역표·위젯 테스트 (Flutter + `server/*.test.mjs`)
test/screenshots/           휴대폰 크기 화면 캡처 (--dart-define=SCREENSHOTS=true --update-goldens)
test/tool/app_icon_test.dart  앱 아이콘 생성 (--dart-define=ICONS=true)
```

`test/content_test.dart`는 모든 공식 카드의 로마자 표기를 변환기 결과와 대조하고, 단어 분해가 원문과 일치하는지 검사합니다. 콘텐츠를 추가할 때 오타를 잡아 줍니다.
