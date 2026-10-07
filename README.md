# SignSwipe (간판 스와이프)

한글을 대략 읽을 줄 아는 외국인이 한국 거리 간판을 틴더처럼 좌우로 넘기며 익히는 Flutter 앱입니다.
요구사항 전체는 [docs/PRD_SRS.md](docs/PRD_SRS.md)를 보세요.

## 현재 구현 범위 (M1 + M2 일부)

| 구분 | 구현 내용 | PRD 요구사항 |
|---|---|---|
| 스와이프 학습 | 카드 스택, 드래그 회전·스탬프, 35% 거리/플링 임계값, 버튼·키보드 조작, 되돌리기(최대 5회), 햅틱 | FR-SWP-01~12 |
| 카드 상세 | 탭으로 3D 뒤집기, 한글·로마자·뜻·단어 분해·팁, 기기 TTS 발음 | FR-CARD-01~06 |
| 간격 반복 | 라이트너 6단계(10분/1일/3일/7일/14일/30일), 숙달 후 90일, 처음 보자마자 안 카드는 3단계로 | FR-SRS-01~06 |
| 세션 구성 | 복습 대기 우선 → 새 카드(쉬운 순), 같은 덱 3연속 방지, 몰라요 카드 세션 끝에 1회 재출제 | FR-SWP-09~10 |
| 진도 | 오늘 학습량, 복습 대기 수, 새 카드 수, 연속 학습일, 덱별 숙달률, 결과 화면 | FR-PRG-01, FR-SWP-11 |
| 콘텐츠 | 5개 덱, 42장 (음식·교통·안내/경고·편의시설·의료) | FR-DECK-01~03 (출시 목표: 8덱 400장) |
| 로마자 변환기 | 국립국어원 표기법: 연음, 구개음화, 비음화, 유음화, ㅎ 축약 | FR-OCR-05 |
| 기타 | 온보딩 튜토리얼, 설정(세션 크기, 하루 새 카드, 로마자 힌트, 자동 발음, 느린 발음, 햅틱, 초기화), 다크 모드 | FR-ONB-03, FR-SET |

아직 구현하지 않은 것 (PRD §10 순서): Firebase 연동·계정·동기화(M3), Drift DB 전환(M3), 카메라·OCR·번역(M4), 다국어 UI(M5), 알림(M5).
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
test/          도메인·상태·콘텐츠 검증·위젯 테스트 (46개)
```

`test/content_test.dart`는 모든 공식 카드의 로마자 표기를 변환기 결과와 대조하고, 단어 분해가 원문과 일치하는지 검사합니다. 콘텐츠를 추가할 때 오타를 잡아 줍니다.
