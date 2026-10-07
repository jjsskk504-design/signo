# SignSwipe (간판 스와이프)

한글을 대략 읽을 줄 아는 외국인이 한국 거리 간판을 틴더처럼 좌우로 넘기며 익히는 Flutter 앱입니다.
요구사항 전체는 [docs/PRD_SRS.md](docs/PRD_SRS.md)를 보세요.

## 현재 구현 범위 (M1 + M2 일부)

| 구분 | 구현 내용 | PRD 요구사항 |
|---|---|---|
| 스와이프 학습 | 카드 스택, 드래그 회전·스탬프, 35% 거리/플링 임계값, 버튼·키보드 조작, 되돌리기(최대 5회), 햅틱, 넘김 소리 | FR-SWP-01~13 |
| 카드 상세 | 탭으로 3D 뒤집기, 한글·로마자·뜻·단어 분해·팁, 기기 TTS 발음 | FR-CARD-01~06 |
| 간격 반복 | 라이트너 6단계(10분/1일/3일/7일/14일/30일), 숙달 후 90일, 처음 보자마자 안 카드는 3단계로 | FR-SRS-01~06 |
| 세션 구성 | 복습 대기 우선 → 새 카드(쉬운 순), 같은 덱 3연속 방지, 몰라요 카드 세션 끝에 1회 재출제 | FR-SWP-09~10 |
| 진도 | 오늘 학습량, 복습 대기 수, 새 카드 수, 연속 학습일, 덱별 숙달률, 결과 화면 | FR-PRG-01, FR-SWP-11 |
| 콘텐츠 | 5개 덱, 42장 (음식·교통·안내/경고·편의시설·의료) | FR-DECK-01~03 (출시 목표: 8덱 400장) |
| 로마자 변환기 | 국립국어원 표기법: 연음, 구개음화, 비음화, 유음화, ㅎ 축약 | FR-OCR-05 |
| 기타 | 온보딩 튜토리얼, 설정(세션 크기, 하루 새 카드, 로마자 힌트, 자동 발음, 느린 발음, 햅틱, 스와이프 소리, 초기화), 다크 모드 | FR-ONB-03, FR-SET |
| 카메라 (Android·iOS) | 홈 오른쪽 위 📷. 실시간 촬영 품질 안내(흔들림·밝기·초점·간판 위치·잘림·거리·기울기·글자 크기 중 가장 중요한 하나), 수평선 가이드, 탭 초점, 손전등, 셔터 순간 흔들림 재확인, ML Kit OCR(한국어·일본어·중국어·라틴 문자), 전체 사진 위 글자 선택 + 로마자·발음, **어느 나라 간판이든 앱 언어로 온디바이스 번역**(언어 팩은 처음 한 번 받음), **사진 분석**: 찍은 사진 전체에 번호 붙은 영역 표시, 영역을 누르면 그 부분으로 확대하고 그 영역만 읽기, 핀치·두 번 탭·버튼으로 확대/축소·이동 | FR-CAM-01~12, FR-OCR-01~03·05·12·13 |

아직 구현하지 않은 것 (PRD §10 순서): Firebase 연동·계정·동기화(M3), Drift DB 전환(M3), 찍은 간판을 "내 간판" 카드로 저장·번역(M4), 앨범에서 사진 고르기, 화면 문구 다국어화(M5, 지금은 카드 뜻과 간판 번역만 앱 언어를 따름), 알림(M5).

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

웹 빌드를 브라우저로 미리 보려면:

```bash
flutter build web
```

```bash
node tool/serve_web.mjs 8080
```

HTML 프로토타입(사진 포함)은 `node tool/serve_web.mjs 8090 docs` 후 http://localhost:8090/prototype.html.

키보드: ← 몰라요, → 알아요, Space 뒤집기, Z 되돌리기.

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
  models/      SignCard, Deck, CardProgress, AppSettings
  domain/      LeitnerScheduler, SessionBuilder, Romanizer (순수 Dart, 단위 테스트 대상)
  data/        ContentRepository (번들 JSON), ProgressRepository (SharedPreferences)
  state/       Riverpod providers, SessionController, TTS
  ui/          screens/ (onboarding, home, session, result, settings), widgets/ (swipe deck, flip card, signboard)
assets/content/decks.json   공식 덱 콘텐츠
assets/sounds/              스와이프 넘김 소리 (`node tool/generate_swipe_sounds.mjs`로 생성)
test/          도메인·상태·콘텐츠 검증·위젯 테스트 (92개)
```

`test/content_test.dart`는 모든 공식 카드의 로마자 표기를 변환기 결과와 대조하고, 단어 분해가 원문과 일치하는지 검사합니다. 콘텐츠를 추가할 때 오타를 잡아 줍니다.
