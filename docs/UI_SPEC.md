# SignSwipe 화면 상세 명세서 (UI Spec)

| 항목 | 내용 |
|---|---|
| 문서 버전 | v1.0 |
| 작성일 | 2026-10-07 |
| 상위 문서 | [PRD_SRS.md](PRD_SRS.md) (요구사항 ID는 이 문서를 따름) |
| 범위 | v1.0 출시 화면 전체 (P0·P1). P2 화면은 §9에 목록만 둠 |
| 기준 해상도 | 360 × 800 dp (Android), 390 × 844 pt (iOS). 최소 폭 320 dp |

이 문서만 보고 와이어프레임과 시안을 그릴 수 있도록, 화면마다 **레이아웃, 요소, 문구, 동작, 상태**를 정의합니다.

---

## 목차
1. [작성 규칙](#1-작성-규칙)
2. [디자인 시스템](#2-디자인-시스템)
3. [공통 컴포넌트](#3-공통-컴포넌트)
4. [정보 구조와 내비게이션](#4-정보-구조와-내비게이션)
5. [주요 사용자 흐름](#5-주요-사용자-흐름)
6. [화면 상세](#6-화면-상세)
7. [공통 다이얼로그·시트·알림](#7-공통-다이얼로그시트알림)
8. [접근성·현지화 체크리스트](#8-접근성현지화-체크리스트)
9. [P2 화면 (출시 후)](#9-p2-화면-출시-후)
10. [현재 구현과의 차이](#10-현재-구현과의-차이)

---

## 1. 작성 규칙

- **화면 ID**: `SCR-번호[-하위번호]`. PRD §4.1의 번호를 그대로 쓰고 하위 화면을 추가했습니다.
- **요소 번호**: 와이어프레임 안의 `①②③`이 요소 표의 번호와 대응합니다.
- **문구**: 앱 UI는 사용자 언어로 보여 주며, 이 문서에는 **영어 기본 문구**와 **문자열 키**(`home.start`)를 적습니다. 다른 언어는 키 기준으로 번역합니다(NFR-L10N-01).
- **단위**: 크기는 dp, 글자는 sp. 색은 §2.1의 토큰 이름으로 씁니다(`primary`, `known` 등).
- **상태 표기**: 각 화면의 상태는 `기본 / 로딩 / 비어 있음 / 오류 / 오프라인` 중 해당하는 것만 적습니다.

---

## 2. 디자인 시스템

톤: **밝고 경쾌한 여행 앱**. 청록(teal)을 주색으로, 둥근 카드와 이모지 아이콘, 넉넉한 여백을 씁니다. 라이트·다크 모드를 모두 지원하며 기본은 시스템 설정을 따릅니다.

### 2.1 색상 토큰

| 토큰 | 라이트 | 다크 | 용도 |
|---|---|---|---|
| `primary` | `#00897B` | `#4DB6AC` | 주요 버튼, 선택 상태, 진행 막대 |
| `onPrimary` | `#FFFFFF` | `#00201C` | primary 위 글자 |
| `primaryContainer` | `#C8ECE7` | `#0F4A44` | 오늘의 학습 카드 배경, 강조 영역 |
| `onPrimaryContainer` | `#00201C` | `#C8ECE7` | primaryContainer 위 글자 |
| `background` | `#F6FAF9` | `#0F1514` | 화면 배경 |
| `surface` | `#FFFFFF` | `#172120` | 카드, 시트, 내비게이션 바 |
| `surfaceVariant` | `#EDF3F2` | `#22302E` | 입력창, 칩, 비활성 진행 막대 |
| `textPrimary` | `#1B2423` | `#E6EFED` | 본문 |
| `textSecondary` | `#5B6B69` | `#A3B3B0` | 보조 설명, 캡션 |
| `outline` | `#C5D1CF` | `#3A4A48` | 테두리, 구분선 |
| `known` | `#2E9E5B` | `#4CC27E` | 알아요 버튼·스탬프 |
| `unknown` | `#EF6C00` | `#FF9640` | 몰라요 버튼·스탬프 |
| `streak` | `#FF7043` | `#FF8A65` | 연속 학습일 불꽃, 축하 |
| `tipContainer` | `#FFF4D6` | `#3A3220` | 문화 팁 상자 |
| `error` | `#D32F2F` | `#FF6F6F` | 오류, 삭제 |
| `scrim` | `#000000` 50% | `#000000` 60% | 시트·다이얼로그 뒤 배경 |

- 글자와 배경의 명도 대비는 본문 4.5:1, 큰 글자·아이콘 3:1 이상을 지킵니다.
- 알아요/몰라요는 색만으로 구분하지 않고 항상 아이콘(✓/✕)과 문구를 함께 씁니다(NFR-UX-04).

### 2.2 타이포그래피

글꼴: **Pretendard** (한글·라틴 모두 지원, OFL 라이선스, 앱에 내장). 일본어·중국어 UI에서는 시스템 글꼴(Noto Sans CJK)로 대체합니다.

| 스타일 | 크기/행간 | 굵기 | 용도 |
|---|---|---|---|
| `display` | 40 / 48 | Bold 700 | 카드 뒷면 한글 원문 |
| `h1` | 28 / 36 | Bold 700 | 화면 큰 제목, 결과 화면 숫자 |
| `h2` | 22 / 30 | SemiBold 600 | 섹션 제목, 카드 뜻 |
| `h3` | 18 / 26 | SemiBold 600 | 목록 항목 제목 |
| `body` | 16 / 24 | Regular 400 | 본문 |
| `bodySmall` | 14 / 20 | Regular 400 | 보조 설명 |
| `caption` | 12 / 16 | Medium 500 | 라벨, 배지, 차트 축 |
| `button` | 16 / 20 | SemiBold 600 | 버튼 |
| `roman` | 16 / 22 | Medium 500, 자간 +0.5 | 로마자 표기 (색 `primary`) |

시스템 글자 크기 200%까지 레이아웃이 깨지지 않아야 합니다(NFR-UX-02). 버튼 문구가 길면 한 줄 안에서 축소하고, 목록 문구는 줄바꿈합니다.

### 2.3 간격·모서리·그림자

| 항목 | 값 |
|---|---|
| 간격 단위 | 4dp 배수: 4, 8, 12, 16, 20, 24, 32, 40 |
| 화면 좌우 여백 | 16dp (태블릿·웹은 콘텐츠 최대 폭 480dp, 가운데 정렬) |
| 섹션 간격 | 24dp |
| 모서리 | 학습 카드 24 / 시트 상단 28 / 일반 카드·버튼 16 / 입력창 12 / 칩 999(알약형) |
| 그림자 | 학습 카드 `0 10 20 rgba(0,0,0,.20)` / 일반 카드 `0 2 8 rgba(0,0,0,.08)` / 다크 모드는 그림자 대신 `surface` 명도 차이 |
| 터치 영역 | 최소 48 × 48dp (NFR-UX-05) |

### 2.4 아이콘·이모지

- 아이콘: **Material Symbols Rounded**, 기본 24dp, 선 굵기 400.
- 덱 아이콘과 축하 표현에는 이모지를 씁니다(🍜 🚇 ⚠️ 🏪 💊 📷 🔥 🎉). 이모지가 없는 기기에서는 같은 의미의 Material 아이콘으로 대체합니다.

### 2.5 모션

| 이름 | 시간 | 곡선 | 사용처 |
|---|---|---|---|
| `flip` | 300ms | easeInOut | 카드 뒤집기 (Y축 3D) |
| `swipeOut` | 250ms | easeOut | 카드가 화면 밖으로 |
| `snapBack` | 220ms | easeOutBack | 임계값 미달 시 복귀 |
| `undoIn` | 300ms | easeOutBack | 되돌리기로 카드 복귀 |
| `page` | 300ms | 플랫폼 기본 | 화면 전환 (Android: 페이드+확대, iOS: 오른쪽에서 밀기) |
| `sheet` | 250ms | easeOut | 바텀시트 올라오기 |

시스템의 "애니메이션 줄이기"가 켜져 있으면 모든 모션 시간을 0으로 합니다.

---

## 3. 공통 컴포넌트

| ID | 컴포넌트 | 사양 |
|---|---|---|
| C-01 | **상단 바** | 높이 56. 왼쪽 뒤로/닫기(아이콘 버튼), 가운데 또는 왼쪽 제목(`h3`), 오른쪽 아이콘 버튼 최대 2개. 배경 `background`, 스크롤 시 `surface` + 하단 구분선 |
| C-02 | **하단 탭 바** | 높이 64 + 안전 영역. 탭 4개(아이콘 24 + `caption` 라벨)와 가운데 카메라 버튼. 선택 탭은 `primary` 아이콘 + 알약형 배경(`primaryContainer`, 64×32) |
| C-03 | **카메라 버튼** | 지름 60 원형, `primary` 배경, 📷 대신 `photo_camera` 아이콘 28 흰색. 탭 바보다 12dp 위로 돌출. 라벨 없음, 접근성 라벨 "Scan a sign" |
| C-04 | **기본 버튼** | 높이 52, 모서리 16, `primary` 배경, 폭은 부모 폭 채움. 비활성 시 `surfaceVariant` 배경 + `textSecondary` 글자. 로딩 시 문구 대신 20dp 원형 진행 표시 |
| C-05 | **보조 버튼** | 기본 버튼과 같은 크기, 배경 없음, 테두리 1dp `outline`, 글자 `primary` |
| C-06 | **텍스트 버튼** | 높이 40, 글자 `primary`. 위험 동작은 `error` |
| C-07 | **답변 버튼** | 높이 56, 모서리 16. 몰라요: `unknown` 배경 + ✕ 아이콘 + "Don't know". 알아요: `known` 배경 + ✓ 아이콘 + "Know it". 글자 흰색 |
| C-08 | **알약 칩** | 높이 32, 좌우 여백 12, 아이콘 16 + `caption`. 선택형(필터)은 선택 시 `primary` 배경 |
| C-09 | **진행 막대** | 높이 8(목록) / 10(오늘의 학습), 모서리 999, 채움 `primary`, 바탕 `surfaceVariant` |
| C-10 | **덱 타일** | §6 SCR-02 참고. 높이 88, 이모지 40, 제목 `h3`, 보조 `caption`, 진행 막대, 숙달률 % |
| C-11 | **학습 카드** | §6 SCR-03 참고. 비율 3:4, 모서리 24, 그림자 |
| C-12 | **스탬프** | 흰색 85% 배경, 테두리 4dp, 모서리 10, 아이콘 28 + `h2` 대문자. 알아요는 카드 왼쪽 위 -14° 회전, 몰라요는 오른쪽 위 +14° 회전 |
| C-13 | **통계 타일** | 높이 96, 모서리 16, 큰 숫자(`h1`) + 라벨(`caption`). 색 강조 시 배경은 해당 색 12% |
| C-14 | **바텀시트** | 상단 모서리 28, 끌기 손잡이(32×4), 내용 최대 높이 화면의 90% |
| C-15 | **다이얼로그** | 폭 화면-48(최대 400), 모서리 24, 제목 `h3`, 본문 `body`, 버튼은 오른쪽 정렬 텍스트 버튼 |
| C-16 | **스낵바** | 하단 탭 바 위 16dp, 모서리 12, 4초 후 사라짐, 선택적으로 동작 버튼 1개 |
| C-17 | **오프라인 배너** | 상단 바 아래 높이 32, `surfaceVariant` 배경, `cloud_off` 아이콘 + "You're offline. Downloaded decks still work." |
| C-18 | **빈 상태** | 가운데 정렬: 이모지 64, 제목 `h3`, 설명 `bodySmall`, 기본 버튼 1개(선택) |
| C-19 | **스켈레톤** | 로딩 중 실제 레이아웃 자리에 `surfaceVariant` 사각형, 1.2초 주기 반짝임 |
| C-20 | **배지** | 높이 20, 좌우 여백 8, `caption`. 종류: `Auto-translated`(primaryContainer), `Pending`(surfaceVariant + 시계 아이콘), `New`(streak 배경 흰 글자) |
| C-21 | **입력창** | 높이 52(한 줄)/가변(여러 줄), 모서리 12, 배경 `surfaceVariant`, 위에 라벨 `caption`, 아래 도움말/오류 문구 |
| C-22 | **간판 이미지** | 사진이 있으면 사진(cover), 없으면 간판 스타일 그림(가게/교통/안내/경고/의료 5종). 썸네일은 모서리 12 |

---

## 4. 정보 구조와 내비게이션

### 4.1 하단 탭 구조

```
┌──────────────────────────────────────────────┐
│                                              │
│                  (화면 내용)                  │
│                                              │
├────────┬────────┬───────────┬────────┬───────┤
│  🏠    │  🪧     │    (📷)   │  📊    │  ⚙️   │
│  Home  │My Signs│           │ Stats  │Settings│
└────────┴────────┴───────────┴────────┴───────┘
```

| 위치 | 탭 | 화면 | 문자열 키 |
|---|---|---|---|
| 1 | Home | SCR-02 | `tab.home` |
| 2 | My Signs | SCR-08 | `tab.mySigns` |
| 가운데 | (카메라 버튼) | SCR-06 전체 화면 모달 | `tab.scan` (접근성 라벨) |
| 3 | Stats | SCR-09 | `tab.stats` |
| 4 | Settings | SCR-10 | `tab.settings` |

- 탭 바는 탭 루트 화면 4개에서만 보입니다. 학습(SCR-03), 결과(SCR-05), 카메라(SCR-06), OCR(SCR-07)은 탭 바를 가린 전체 화면입니다.
- 각 탭은 자기 이동 기록을 유지합니다. 이미 선택된 탭을 다시 누르면 그 탭의 루트로 가서 맨 위로 스크롤합니다.
- Android 뒤로 가기: 탭 루트에서 누르면 홈 탭으로, 홈에서 누르면 앱 종료.

### 4.2 화면 목록

| ID | 화면 | 진입 경로 | 표시 방식 | 우선순위 |
|---|---|---|---|---|
| SCR-00 | 스플래시 | 앱 실행 | 전체 화면 | P0 |
| SCR-01-1 | 언어 선택 | 최초 실행 | 전체 화면 | P0 |
| SCR-01-2 | 한글 읽기 자가진단 | 01-1 다음 | 전체 화면 | P1 |
| SCR-01-3 | 스와이프 튜토리얼 | 01-2 다음 | 전체 화면 | P0 |
| SCR-02 | 홈 | 탭 1 | 탭 루트 | P0 |
| SCR-02-1 | 덱 상세 | 홈 덱 타일 | 푸시 | P0 |
| SCR-03 | 스와이프 학습 | 홈 시작 버튼, 덱 상세, 내 간판 | 전체 화면 모달 | P0 |
| SCR-04 | 카드 뒷면 | SCR-03에서 카드 탭 | SCR-03 안의 상태 | P0 |
| SCR-04-1 | 오류 신고 시트 | 카드 뒷면 ⋯ 메뉴 | 바텀시트 | P1 |
| SCR-05 | 세션 결과 | 세션 종료 | SCR-03을 대체 | P0 |
| SCR-06 | 카메라 | 가운데 카메라 버튼, 내 간판 빈 상태 | 전체 화면 모달 | P0 |
| SCR-07-1 | 텍스트 영역 선택 | 촬영/사진 선택 후 | 푸시 | P0 |
| SCR-07-2 | 카드 만들기 | 07-1에서 Next | 푸시 | P0 |
| SCR-08 | 내 간판 | 탭 2 | 탭 루트 | P0 |
| SCR-08-1 | 내 카드 상세·편집 | 내 간판 카드 탭 | 푸시 | P0 |
| SCR-09 | 통계 | 탭 3 | 탭 루트 | P1 |
| SCR-10 | 설정 | 탭 4 | 탭 루트 | P0 |
| SCR-10-1 | 언어 변경 | 설정 | 푸시 | P0 |
| SCR-10-2 | 계정 | 설정 | 푸시 | P1 |
| SCR-10-3 | 알림 설정 | 설정 | 푸시 | P1 |
| SCR-10-4 | 약관·개인정보·라이선스 | 설정 | 푸시(웹뷰) | P0 |

### 4.3 화면 전이도

```mermaid
flowchart LR
  S00[SCR-00 스플래시] -->|최초 실행| S011[SCR-01-1 언어]
  S011 --> S012[SCR-01-2 자가진단] --> S013[SCR-01-3 튜토리얼] --> S02
  S00 -->|재실행| S02[SCR-02 홈]

  S02 -->|Start swiping| S03[SCR-03 학습]
  S02 -->|덱 타일| S021[SCR-02-1 덱 상세] -->|Study this deck| S03
  S03 -->|카드 탭| S04[SCR-04 뒷면] -->|⋯ Report| S041[SCR-04-1 신고]
  S03 -->|마지막 카드| S05[SCR-05 결과]
  S05 -->|Keep going| S03
  S05 -->|Done| S02

  TAB((📷)) --> S06[SCR-06 카메라] --> S071[SCR-07-1 영역 선택] --> S072[SCR-07-2 카드 만들기]
  S072 -->|Save| S08[SCR-08 내 간판]
  S08 -->|카드 탭| S081[SCR-08-1 상세·편집]
  S08 -->|Study my signs| S03

  S10[SCR-10 설정] --> S101[SCR-10-1 언어]
  S10 --> S102[SCR-10-2 계정]
  S10 --> S103[SCR-10-3 알림]
  S10 --> S104[SCR-10-4 약관]
```

---

## 5. 주요 사용자 흐름

### F-1. 첫 실행 (목표: 60초 안에 첫 카드)
1. SCR-00 스플래시 (콘텐츠 준비, 익명 계정 생성 FR-ONB-04)
2. SCR-01-1 기기 언어가 미리 선택된 상태 → Continue
3. SCR-01-2 3문항 자가진단 (Skip 가능) → 추천 레벨 안내
4. SCR-01-3 연습 카드 3장으로 탭/오른쪽/왼쪽을 직접 해 봄
5. SCR-03 첫 세션 바로 시작 (홈을 거치지 않음)
6. SCR-05 결과 → 알림 권한 사전 안내 다이얼로그 D-05 (FR-ONB-05) → SCR-02 홈

### F-2. 매일 학습
1. 알림 탭 또는 앱 실행 → SCR-02 홈
2. Start swiping → SCR-03 (복습 대기 먼저, 새 카드 나중)
3. 카드마다: 읽어 보기 → (선택) 탭해서 확인 → 좌/우 스와이프
4. SCR-05 결과 → Done → 홈 (연속 학습일 +1 애니메이션)

### F-3. 간판 찍어서 카드 만들기
1. 📷 → SCR-06 (최초 1회 카메라 권한 사전 안내 D-04)
2. 촬영 또는 갤러리 선택 → 온디바이스 OCR (2초 이내)
3. SCR-07-1 인식된 글자 상자 중 하나 이상 선택 → Next
4. SCR-07-2 글자 확인·수정, 로마자 자동, 뜻 자동 번역(온라인) 또는 대기(오프라인) → Save
5. SCR-08 내 간판에 추가, 스낵바 "Added to My Signs" + [Study now]

### F-4. 계정 연결
1. SCR-10 설정 → Account → SCR-10-2
2. Continue with Google / Apple → OS 로그인 창
3. 성공: 스낵바 "Your progress is now backed up" / 이미 다른 계정에 연결된 경우: D-08 다이얼로그

---

## 6. 화면 상세

### SCR-00 스플래시

```
┌────────────────────────────┐
│                            │
│                            │
│          ① [로고]          │
│        ② SignSwipe         │
│   ③ Read Korea, one sign   │
│        at a time           │
│                            │
│                            │
│          ④ ◌               │
└────────────────────────────┘
```

| # | 요소 | 내용·문구 | 동작 |
|---|---|---|---|
| ① | 로고 | 둥근 사각 간판 아이콘 96dp, `primary` 배경 | – |
| ② | 앱 이름 | `h1` | – |
| ③ | 슬로건 | `splash.tagline` "Read Korea, one sign at a time" `bodySmall` | – |
| ④ | 진행 표시 | 1.0초 이후에도 준비 중일 때만 표시 | – |

- 표시 시간: 준비가 끝나는 즉시 넘어감, 최대 2.5초(NFR-PERF-03). 배경 `primaryContainer`.
- 다음 화면: 온보딩 완료 여부에 따라 SCR-01-1 또는 SCR-02.
- 오류: 콘텐츠를 불러올 수 없고 저장된 콘텐츠도 없으면 "Couldn't load signs. Check your connection." + [Try again].

---

### SCR-01-1 언어 선택 (FR-ONB-01)

```
┌────────────────────────────┐
│                            │
│ ① 👋                        │
│ ② Choose your language     │
│ ③ You can change it later  │
│   in Settings.             │
│ ┌────────────────────────┐ │
│ │ ④ English          (●) │ │
│ ├────────────────────────┤ │
│ │   日本語            ( ) │ │
│ ├────────────────────────┤ │
│ │   简体中文          ( ) │ │
│ ├────────────────────────┤ │
│ │   Tiếng Việt       ( ) │ │
│ ├────────────────────────┤ │
│ │   한국어            ( ) │ │
│ └────────────────────────┘ │
│                            │
│ ⑤ [      Continue       ]  │
└────────────────────────────┘
```

| # | 요소 | 내용·문구 | 동작 |
|---|---|---|---|
| ① | 이모지 | 👋 48dp | – |
| ② | 제목 | `onboarding.lang.title` "Choose your language" `h1` | – |
| ③ | 설명 | `onboarding.lang.body` | – |
| ④ | 언어 목록 | 각 언어를 **그 언어로** 표기. 행 높이 56, 라디오 버튼 | 탭하면 선택, 화면 문구가 즉시 그 언어로 바뀜 |
| ⑤ | 기본 버튼 | `common.continue` "Continue" | SCR-01-2로 |

- 기본 선택: 기기 언어가 5개 중 하나면 그것, 아니면 English.
- 한국어는 앱 개발·검수용이며 목록 마지막에 둡니다.

---

### SCR-01-2 한글 읽기 자가진단 (FR-ONB-02)

```
┌────────────────────────────┐
│ ← ①  ●●○  (1/3)     ②Skip  │
│                            │
│ ③ How do you read this?    │
│ ┌────────────────────────┐ │
│ │                        │ │
│ │     ④  [  출구  ]       │ │
│ │                        │ │
│ └────────────────────────┘ │
│ ⑤ ┌──────────┐┌──────────┐ │
│   │  chulgu  ││  churgu  │ │
│   └──────────┘└──────────┘ │
│   ┌──────────┐┌──────────┐ │
│   │  jilgu   ││ I'm not  │ │
│   │          ││  sure    │ │
│   └──────────┘└──────────┘ │
└────────────────────────────┘
```

| # | 요소 | 내용·문구 | 동작 |
|---|---|---|---|
| ① | 단계 표시 | 점 3개 + "1/3" | – |
| ② | Skip | `common.skip` | 레벨 1로 정하고 SCR-01-3으로 |
| ③ | 질문 | `onboarding.quiz.title` "How do you read this?" `h2` | – |
| ④ | 간판 | C-22 간판 이미지, 높이 160 | – |
| ⑤ | 보기 4개 | 2×2 버튼(높이 64). 정답 1, 오답 2, "I'm not sure" 1 | 탭 → 정답이면 `known` 테두리+✓, 오답이면 `unknown` 테두리+✕ 후 정답 표시. 0.8초 뒤 다음 문항 |

- 문항: 1) 출구 (기초 자모) 2) 편의점 (연음) 3) 종로 (비음화). 각 문항의 보기 위치는 무작위.
- 결과 판정: 맞힌 수 0~1 → 레벨 1, 2 → 레벨 2, 3 → 레벨 3. 마지막 문항 다음에 결과 화면(같은 화면 상태 변경):

```
│ ⑥ 🎯                        │
│ ⑦ Nice! You got 2 of 3.    │
│ ⑧ We'll start you with     │
│   everyday signs.          │
│ ⑨ [      Continue       ]  │
```

| # | 요소 | 내용 |
|---|---|---|
| ⑦ | 결과 | `onboarding.quiz.result` "You got {n} of 3." |
| ⑧ | 추천 | 레벨 1: "Let's start with the basics." / 2: "We'll start you with everyday signs." / 3: "You're ready for trickier signs." |

---

### SCR-01-3 스와이프 튜토리얼 (FR-ONB-03)

실제 학습 카드와 같은 컴포넌트로 연습 카드 3장을 차례로 보여 주고, 사용자가 **직접 해야** 다음으로 넘어갑니다.

```
┌────────────────────────────┐
│ ①  ●○○                ②Skip│
│ ③ Tap the card to see      │
│   what it means            │
│ ┌────────────────────────┐ │
│ │                        │ │
│ │      ④ [ 화장실 ]       │ │
│ │                        │ │
│ │          ⑤ 👆           │ │
│ │                        │ │
│ └────────────────────────┘ │
│                            │
└────────────────────────────┘
```

| 단계 | 안내 문구 (③) | 손가락 힌트 (⑤) | 완료 조건 |
|---|---|---|---|
| 1 | `tutorial.tap` "Tap the card to see what it means" | 👆 카드 가운데에서 톡톡 | 카드를 탭해 뒷면 확인 |
| 2 | `tutorial.right` "Know it? Swipe right" | 👉 오른쪽으로 미끄러지는 애니메이션 | 오른쪽 스와이프 |
| 3 | `tutorial.left` "Not sure? Swipe left. We'll show it again later." | 👈 왼쪽으로 | 왼쪽 스와이프 |

- 연습 카드: 화장실, 출구, 약국. 튜토리얼 결과는 학습 기록에 남기지 않습니다.
- 잘못된 방향으로 밀면 카드가 제자리로 돌아오고 안내 문구가 한 번 흔들립니다.
- 3단계 완료 → "You're all set! 🎉" 1초 표시 → SCR-03 첫 세션.
- Skip → SCR-02 홈.

---

### SCR-02 홈 (FR-PRG-01, FR-DECK-01~06)

```
┌────────────────────────────┐
│ ① Annyeong! 👋     ② 🔥 5   │
│ ┌────────────────────────┐ │
│ │ ③ Today's study        │ │
│ │ ④ ▓▓▓▓▓▓░░░░░░  8 / 20 │ │
│ │ ⑤ (↻ 6 to review)      │ │
│ │   (✦ 12 new)           │ │
│ │ ⑥ [   Start swiping  ] │ │
│ └────────────────────────┘ │
│ ⑦ My Signs          See all│
│ ┌───┐┌───┐┌───┐┌───┐       │
│ │ ⑧ ││   ││   ││ + │  →    │
│ └───┘└───┘└───┘└───┘       │
│ ⑨ Decks                    │
│ ┌────────────────────────┐ │
│ │🍜 Food & Cafés    ⑩ 40%│ │
│ │  10 signs · ●○○   ⤓    │ │
│ │  ▓▓▓▓░░░░░░            │ │
│ └────────────────────────┘ │
│ ┌────────────────────────┐ │
│ │🚇 Getting Around    0% │ │
│ └────────────────────────┘ │
│            …               │
├────────────────────────────┤
│ 🏠  🪧   (📷)   📊   ⚙️     │
└────────────────────────────┘
```

| # | 요소 | 내용·문구 | 동작 |
|---|---|---|---|
| ① | 인사 | `home.greeting` "Annyeong! 👋" `h2`. 아래 줄에 날짜 `caption` ("Wed, Oct 7") | – |
| ② | 연속 학습일 칩 | C-08. 오늘 학습했으면 🔥 + `streak` 색, 아직이면 🕯️ + `textSecondary`. "{n}" | 탭 → SCR-09 통계 |
| ③ | 카드 제목 | `home.today.title` "Today's study" `h3` | – |
| ④ | 진행 막대 | C-09(높이 10). 오른쪽 "{done} / {goal}" | 목표 = 세션 크기 설정값 |
| ⑤ | 알약 2개 | `home.today.due` "{n} to review", `home.today.new` "{n} new". 0이면 흐리게 | – |
| ⑥ | 시작 버튼 | `home.start` "Start swiping". 진행 중 세션이 있으면 `home.resume` "Continue ({n} left)" | SCR-03 시작 |
| ⑦ | 섹션 제목 | `home.mySigns` "My Signs" + 텍스트 버튼 "See all" | See all → 탭 2 |
| ⑧ | 내 간판 미리보기 | 가로 스크롤 썸네일(72×72, 모서리 12) 최근 10장 + 마지막에 "+" 타일 | 썸네일 → SCR-08-1, "+" → SCR-06 |
| ⑨ | 섹션 제목 | `home.decks` "Decks" `h3` | – |
| ⑩ | 덱 타일 | C-10. 이모지, 제목, "{n} signs", 난이도 점(●○○), 진행 막대, 숙달률 %. 오프라인 저장 상태 아이콘(⤓ 저장 안 됨 / ✓ 저장됨 / 진행률 원) | 탭 → SCR-02-1 |

**상태**

| 상태 | 표시 |
|---|---|
| 로딩 | ③~⑥ 카드와 덱 타일 3개를 스켈레톤(C-19)으로 |
| 오늘 학습 완료 | ④ 가득 참, ⑤ 숨김, ⑥ 대신 "You're done for today! 🎉" + 보조 버튼 `home.more` "Learn more signs" (새 카드 추가 세션). 다음 복습 시각 `caption` "Next review in 3 h" |
| 모든 카드 학습함 | ⑥ 자리에 "You've seen every sign. New decks are coming soon!" |
| 내 간판 0장 | ⑧ 자리에 점선 상자 "📷 Scan your first sign" (탭 → SCR-06) |
| 오프라인 | C-17 배너. 저장되지 않은 덱은 흐리게, 탭하면 스낵바 "Connect to the internet to download this deck." |

- 당겨서 새로고침: 콘텐츠·동기화 갱신.
- 연속 학습일이 늘어난 직후 처음 홈에 오면 ② 칩이 한 번 튀어 오르는 애니메이션(400ms).

---

### SCR-02-1 덱 상세 (FR-DECK-03, NFR-OFF-02)

```
┌────────────────────────────┐
│ ←                     ①  ⋯ │
│ ② 🍜                        │
│ ③ Food & Cafés             │
│ ④ 10 signs · Level ●○○     │
│ ┌──────┐┌──────┐┌──────┐   │
│ │⑤ 4   ││  3   ││  3   │   │
│ │Master││Learn ││ New  │   │
│ └──────┘└──────┘└──────┘   │
│ ⑥ [  Study this deck   ]   │
│ ⑦ [⤓ Download for offline] │
│ ⑧ Signs in this deck       │
│ ┌────┐ 분식  bunsik     ●●● │
│ │ ⑨  │ Snack bar          │
│ └────┘                     │
│ ┌────┐ 김밥  gimbap     ●○○ │
│ └────┘                     │
│            …               │
└────────────────────────────┘
```

| # | 요소 | 내용·문구 | 동작 |
|---|---|---|---|
| ① | 메뉴 | ⋯ → "Reset this deck" | D-02 다이얼로그 후 이 덱의 진도만 초기화 |
| ②③④ | 머리말 | 이모지 56, 제목 `h1`, 정보 `bodySmall` | – |
| ⑤ | 통계 타일 3개 | C-13: Mastered(숙달·box≥3) / Learning(box 1~2) / New(미학습) | – |
| ⑥ | 기본 버튼 | `deck.study` "Study this deck" | 이 덱만으로 SCR-03 (새 카드 상한 무시) |
| ⑦ | 보조 버튼 | 상태별: "Download for offline (2.4 MB)" → 진행 중 "Downloading… 45%" + 취소 → 완료 "Available offline ✓" (탭하면 D-03 삭제 확인) | – |
| ⑧ | 섹션 제목 | `deck.cards` "Signs in this deck" | – |
| ⑨ | 카드 행 | 썸네일 56, 한글 `h3`, 로마자 `roman`, 뜻 1줄 `bodySmall`, 오른쪽 숙련 점 3개(box 0=○○○, 1~2=●○○, 3~5=●●○, 6=●●●) | 탭 → 카드 뒷면을 바텀시트로 미리보기(학습 기록 없음) |

- 학습 전(New) 카드는 **뜻을 가리고** "Not studied yet"으로 표시해 미리 답을 보지 않게 합니다. 길게 누르면 보여 줌.

---

### SCR-03 스와이프 학습 (FR-SWP-01~12) — 핵심 화면

```
┌────────────────────────────┐
│ ✕①  ▓▓▓▓░░░░░░  ② 4/20  ↶③ │
│                            │
│ ┌────────────────────────┐ │
│ │ ⑤KNOW✓                 │ │
│ │                        │ │
│ │                        │ │
│ │    ④ [   약국   ]       │ │
│ │                        │ │
│ │                        │ │
│ │                        │ │
│ │ ⑥ 👆 Can you read it?  │ │
│ │     Tap to check       │ │
│ └────────────────────────┘ │
│   └──────────────────┘ ⑦   │
│ ⑧[✕ Don't know] ⑨⟲ [✓ Know it]⑩│
└────────────────────────────┘
```

| # | 요소 | 내용·문구 | 동작 |
|---|---|---|---|
| ① | 닫기 | ✕ 아이콘 버튼, 라벨 "End session" | 즉시 홈으로(진도는 카드마다 저장됨). 스낵바 "Progress saved" |
| ② | 진행 | C-09 + "{done}/{total}". total은 몰라요 재출제 시 1 증가 | – |
| ③ | 되돌리기 | ↶ 아이콘 버튼 "Undo". 직전 기록이 없으면 비활성 | 직전 카드가 나간 방향에서 돌아옴(`undoIn`). 연속 최대 5회 |
| ④ | 학습 카드 앞면 | C-11. 카드 영역의 위 80%에 간판 이미지(C-22). 설정에서 로마자 힌트를 켜면 간판 아래에 로마자 `roman` | 탭 → 뒤집기(SCR-04) |
| ⑤ | 스탬프 | C-12. 드래그 중에만 표시, 불투명도 = 이동 거리 / 임계값 | – |
| ⑥ | 안내 | `session.hint` "Can you read it? Tap to check" `bodySmall` `textSecondary` | – |
| ⑦ | 뒤 카드 2장 | 다음 카드를 크기 95%·90%, 아래로 14·28dp 겹쳐 표시. 위 카드를 끄는 만큼 앞으로 당겨짐 | 터치 불가 |
| ⑧ | 몰라요 버튼 | C-07 | 위 카드를 왼쪽으로 날림 |
| ⑨ | 뒤집기 버튼 | 원형 테두리 버튼 56, 아이콘 `flip` | 앞/뒤 전환 |
| ⑩ | 알아요 버튼 | C-07 | 위 카드를 오른쪽으로 날림 |

**제스처 규칙**

| 입력 | 결과 |
|---|---|
| 탭 | 앞↔뒤 뒤집기 (`flip` 300ms) |
| 가로 드래그 | 카드가 손가락을 따라 이동, 이동 거리 비례 최대 ±15° 회전(회전축 카드 아래 가운데) |
| 놓기: 이동 ≥ 카드 폭 35% 또는 속도 ≥ 900dp/s(같은 방향) | 확정 → 화면 밖으로(`swipeOut`) → 햅틱(가벼움) → 다음 카드 |
| 놓기: 그 외 | 제자리 복귀(`snapBack`) |
| 세로 드래그 | 카드 뒷면 내용 스크롤 (앞면은 무시) |
| 키보드(웹·태블릿) | ← 몰라요, → 알아요, Space/Enter 뒤집기, Z 되돌리기 |

**상태**

| 상태 | 표시 |
|---|---|
| 이미지 로딩 | 카드 안 스켈레톤. 다음 2장은 미리 불러옴(NFR-PERF-02) |
| 이미지 실패 | 간판 스타일 그림으로 대체 |
| 애니메이션 중 | 추가 입력 무시 (버튼은 눌림 효과만) |
| 마지막 카드 확정 | SCR-05로 교체(페이드 300ms) |

---

### SCR-04 카드 뒷면 (FR-CARD-01~07)

SCR-03 카드가 뒤집힌 상태입니다. 상단 바, 진행, 답변 버튼은 그대로 있습니다. 내용이 길면 카드 안에서 세로 스크롤합니다.

```
┌────────────────────────┐
│ ┌────────────────────┐ │ ⋯⑧
│ │ ① [ 간판 썸네일 ]   │ │
│ └────────────────────┘ │
│     ② 약국   ③(🔊)      │
│      ④ yakguk           │
│                        │
│   ⑤ Pharmacy            │
│                        │
│ ⑥ ┌──────┐ ┌──────┐    │
│   │  약  │ │  국  │    │
│   │ yak  │ │ guk  │    │
│   │medicine││office│    │
│   └──────┘ └──────┘    │
│ ⑦ ┌──────────────────┐ │
│   │💡 On Sundays only │ │
│   │ designated pharma-│ │
│   │ cies are open.    │ │
│   └──────────────────┘ │
└────────────────────────┘
```

| # | 요소 | 내용 | 동작 |
|---|---|---|---|
| ① | 간판 썸네일 | 높이 96, 모서리 14 | 길게 누르면 원본 이미지 전체 화면 보기 |
| ② | 한글 원문 | `display`, 가운데 | – |
| ③ | 발음 버튼 | 원형 48, `volume_up`, 라벨 "Play pronunciation". 재생 중 물결 애니메이션 | 공식 카드: 녹음 파일, 내 카드: 기기 TTS. 설정 속도 적용 |
| ④ | 로마자 | `roman` | – |
| ⑤ | 뜻 | `h2`, 사용자 언어. 번역 없으면 영어 | – |
| ⑥ | 단어 분해 칩 | 칩마다 한글 `h3` / 로마자 `caption` / 뜻 `bodySmall`. 자동 줄바꿈. 원문이 한 단어면 숨김 | 칩 탭 → 그 부분만 발음 |
| ⑦ | 팁 상자 | `tipContainer` 배경, 💡 + `bodySmall`. 팁 없으면 숨김 | – |
| ⑧ | 더보기 메뉴 | ⋯ (카드 오른쪽 위) → "Report a problem" (공식 카드), "Edit card" (내 카드) | SCR-04-1 / SCR-08-1 |

- 내 카드이고 뜻이 자동 번역이면 ⑤ 옆에 배지 `Auto-translated`(C-20).
- 설정 "Auto-play pronunciation"이 켜져 있으면 뒤집는 순간 1회 재생.

### SCR-04-1 오류 신고 시트 (FR-CARD-07)

```
┌────────────────────────────┐
│          ───               │
│ ① Report a problem         │
│ ② What's wrong with 약국?  │
│ ③ ( ) Wrong meaning        │
│   ( ) Wrong romanization   │
│   ( ) Pronunciation problem│
│   ( ) Image problem        │
│   ( ) Something else       │
│ ④ ┌────────────────────┐   │
│   │ Tell us more (opt.)│   │
│   └────────────────────┘   │
│ ⑤ [        Send        ]   │
└────────────────────────────┘
```

| # | 요소 | 동작 |
|---|---|---|
| ③ | 사유 라디오 5개 | 하나 선택해야 ⑤ 활성 |
| ④ | 입력창 C-21 | 선택, 최대 300자, 글자 수 표시 |
| ⑤ | 기본 버튼 `common.send` | 전송 → 시트 닫힘 → 스낵바 "Thanks! We'll check it." 오프라인이면 저장 후 연결 시 전송 |

---

### SCR-05 세션 결과 (FR-SWP-11)

```
┌────────────────────────────┐
│                            │
│      ① 👏 Nice work!        │
│ ┌───────────┐┌───────────┐ │
│ │ ② 14      ││ ③ 6       │ │
│ │  Knew     ││ To review │ │
│ └───────────┘└───────────┘ │
│ ④ 🔥 5-day streak!          │
│ ⑤ Next review in 10 min    │
│ ⑥ Signs to review          │
│ ┌──┐ 약국 · yakguk          │
│ │⑦│ Pharmacy              │
│ └──┘                       │
│ ┌──┐ 출구 · chulgu          │
│ └──┘                       │
│            …               │
│ ⑧ [      Keep going     ]  │
│ ⑨ [         Done        ]  │
└────────────────────────────┘
```

| # | 요소 | 내용·문구 | 동작 |
|---|---|---|---|
| ① | 제목 | 전부 알아요: "🎉 Perfect!" / 그 외: "👏 Nice work!" `h1` | 진입 시 이모지가 한 번 튀어 오름 |
| ② | 통계 타일 | `known` 강조, "{n} Knew" (카드별 **첫 답변** 기준) | – |
| ③ | 통계 타일 | `unknown` 강조, "{n} To review" | – |
| ④ | 연속 학습일 | 오늘 처음 세션을 끝냈을 때만: "🔥 {n}-day streak!" + 숫자 올라가는 애니메이션 | – |
| ⑤ | 다음 복습 | 이 세션 카드 중 가장 이른 복습 시각: "now / in {m} min / in {h} h / tomorrow / in {d} days" | – |
| ⑥⑦ | 놓친 카드 목록 | 썸네일 56 + "한글 · 로마자" + 뜻 1줄. 없으면 섹션 숨김 | 행 탭 → 카드 뒷면 바텀시트 |
| ⑧ | 기본 버튼 | `result.keepGoing` "Keep going". 학습할 카드가 없으면 "Learn more signs"(새 카드 추가) | 새 세션 시작 |
| ⑨ | 보조 버튼 | `result.done` "Done" | 홈으로 |

- 첫 세션 결과에서 ⑨를 누르면 홈으로 가기 전에 D-05 알림 권한 사전 안내를 띄웁니다(FR-ONB-05).

---

### SCR-06 카메라 (FR-OCR-01, FR-OCR-11)

```
┌────────────────────────────┐
│ ✕①                ⚡②       │
│                            │
│   ┌ ─ ─ ─ ─ ─ ─ ─ ─ ─ ┐    │
│   │                   │    │
│   │  ③ (가이드 틀)     │    │
│   │                   │    │
│   └ ─ ─ ─ ─ ─ ─ ─ ─ ─ ┘    │
│ ④ Fit the sign in the box  │
│                            │
│                            │
│ ⑤[🖼]      ⑥( ◯ )          │
└────────────────────────────┘
```

| # | 요소 | 내용·문구 | 동작 |
|---|---|---|---|
| ① | 닫기 | ✕ (흰색, 배경 원 반투명 검정) | 이전 화면으로 |
| ② | 플래시 | 꺼짐/켜짐/자동 순환 | – |
| ③ | 가이드 틀 | 화면 폭 85%, 4:3, 모서리만 표시(흰색 3dp) | 탭 → 그 위치 초점 |
| ④ | 안내 | `scan.guide` "Fit the sign in the box" 흰 글자 + 그림자 | – |
| ⑤ | 갤러리 | 최근 사진 썸네일 44 원형 | 사진 선택기 → SCR-07-1 |
| ⑥ | 셔터 | 지름 72 흰 원 + 테두리 | 촬영 → 화면이 0.1초 하얗게 → "Reading the sign…" 오버레이(진행 표시) → SCR-07-1 |

**상태**

| 상태 | 표시 |
|---|---|
| 권한 요청 전 | D-04 사전 안내 → OS 권한 창 |
| 권한 거부 | 빈 상태(C-18): 📷 "Camera access is off" / "Allow camera access in Settings to scan signs." / [Open Settings] + 텍스트 버튼 "Choose from gallery" |
| 한글 인식 실패 | 시트: "We couldn't find Korean text" + 팁 3줄(Move closer · Face the sign straight on · Make sure it's well lit) + [Try again] + 텍스트 버튼 "Type it instead" (→ SCR-07-2 빈 글자 상태) |

---

### SCR-07-1 텍스트 영역 선택 (FR-OCR-03)

```
┌────────────────────────────┐
│ ←①   Select the text   ②⟲  │
│ ┌────────────────────────┐ │
│ │  ┏━━━━━━━━┓             │ │
│ │  ┃③김밥천국┃  ┌───────┐ │ │
│ │  ┗━━━━━━━━┛  │ 24시  │ │ │
│ │              └───────┘ │ │
│ │       (사진)            │ │
│ └────────────────────────┘ │
│ ④ Tap the words you want   │
│   to learn                 │
│ ⑤ ☑ 김밥천국   ☐ 24시       │
│                            │
│ ⑥ [        Next        ]   │
└────────────────────────────┘
```

| # | 요소 | 내용·문구 | 동작 |
|---|---|---|---|
| ① | 뒤로 | – | SCR-06으로(사진 버림) |
| ② | 다시 찍기 | ⟲ "Retake" | SCR-06 |
| ③ | 인식 상자 | 사진 위 반투명 상자. 선택: `primary` 굵은 테두리 + 25% 채움, 미선택: 흰 점선 | 탭으로 선택/해제. 두 손가락으로 사진 확대 |
| ④ | 안내 | `ocr.select.hint` | – |
| ⑤ | 인식 결과 칩 | 선택형 칩(C-08), 상자와 같은 순서(위→아래, 왼→오른) | 칩 탭 = 상자 탭 |
| ⑥ | 기본 버튼 | `common.next`. 선택 0개면 비활성 | 여러 개 선택 시 공백으로 이어 붙여 SCR-07-2 |

- 기본 선택: 가장 큰 상자 1개.
- 한글이 없는 상자(숫자·영어만)는 흐리게 표시하고 선택은 가능.

---

### SCR-07-2 카드 만들기 (FR-OCR-04~10)

```
┌────────────────────────────┐
│ ←          New sign        │
│ ┌────────────────────────┐ │
│ │ ① [잘라낸 간판 이미지]   │ │
│ │                  ✂Crop │ │
│ └────────────────────────┘ │
│ ② ☑ Blur faces             │
│ ③ Korean text              │
│ ┌────────────────────────┐ │
│ │ 김밥천국                │ │
│ └────────────────────────┘ │
│ ④ Romanization             │
│   gimbapcheonguk     (🔊)  │
│ ⑤ Meaning  [Auto-translated]│
│ ┌────────────────────────┐ │
│ │ Gimbap Heaven (a snack │ │
│ │ restaurant chain)      │ │
│ └────────────────────────┘ │
│ ⑥ Word by word             │
│   김밥 gimbap · seaweed rice roll │
│   천국 cheonguk · heaven   │
│ ⑦ [         Save        ]  │
└────────────────────────────┘
```

| # | 요소 | 내용·문구 | 동작 |
|---|---|---|---|
| ① | 이미지 | 선택한 상자 주변을 자동으로 잘라 표시. 오른쪽 아래 "Crop" | Crop → 자르기 편집기(모서리 핸들, 회전 90°) |
| ② | 얼굴 흐림 | 체크박스, 기본 켬. 얼굴이 감지되지 않으면 숨김 | 즉시 이미지에 반영 |
| ③ | 한글 입력창 | C-21. 필수, 1~50자. 한글이 하나도 없으면 오류 "Enter Korean text" | 입력이 멈추고 0.6초 뒤 ④⑤⑥ 다시 생성 |
| ④ | 로마자 | 온디바이스 즉시 생성, 읽기 전용 + 🔊 | – |
| ⑤ | 뜻 | 여러 줄 입력창. 라벨 옆 배지: `Auto-translated` / 사용자가 고치면 배지 사라짐 | – |
| ⑥ | 단어 분해 | 자동 생성 결과 목록. 읽기 전용(편집은 저장 후 SCR-08-1) | – |
| ⑦ | 기본 버튼 | `common.save` | 저장 → SCR-08, 스낵바 "Added to My Signs" [Study now] |

**상태** (⑤⑥ 영역)

| 상태 | 표시 |
|---|---|
| 번역 중 | 스켈레톤 2줄, "Translating…" |
| 오프라인 | `Pending` 배지 + "We'll add the meaning when you're back online." 저장 가능 |
| 번역 실패 | "Couldn't translate. Type the meaning or try again." + [Retry] |
| 하루 한도 초과 | "You've used today's auto-translations. Type the meaning yourself or try again tomorrow." |
| 상호명 추정 | 뜻 앞에 "Store name:" 접두어 (PRD §11 대응) |

- 저장하지 않고 뒤로 가면 D-06 "Discard this sign?".

---

### SCR-08 내 간판 (FR-DECK-05)

```
┌────────────────────────────┐
│ ① My Signs            ②⇅   │
│ ③ (All 12)(Learning 5)     │
│   (Mastered 3)(Pending 1)  │
│ ┌───────────┐┌───────────┐ │
│ │ ④[이미지]  ││ [이미지]   │ │
│ │           ││           │ │
│ │ 김밥천국   ││ 약국       │ │
│ │ gimbap…   ││ yakguk    │ │
│ │ ●●○ ⑤     ││ ●○○ ⏱     │ │
│ └───────────┘└───────────┘ │
│ ┌───────────┐┌───────────┐ │
│ │           ││           │ │
│ └───────────┘└───────────┘ │
│ ⑥ [▶ Study my signs (5)]   │  ← 하단 고정
├────────────────────────────┤
│ 🏠  🪧   (📷)   📊   ⚙️     │
└────────────────────────────┘
```

| # | 요소 | 내용·문구 | 동작 |
|---|---|---|---|
| ① | 제목 | `tab.mySigns` `h1` | – |
| ② | 정렬 | 메뉴: Newest / Oldest / A–Z(가나다) / Needs review | – |
| ③ | 필터 칩 | All / Learning / Mastered / Pending(뜻 대기 중). 개수 표시. 0개인 칩은 숨김(All 제외) | 단일 선택 |
| ④ | 카드 격자 | 2열, 간격 12, 카드 비율 3:4. 이미지(위 60%) + 한글 `h3` + 로마자 `caption` | 탭 → SCR-08-1. 길게 누르면 선택 모드(상단 바가 "{n} selected" + 🗑 삭제) |
| ⑤ | 상태 표시 | 숙련 점 3개 + 배지(Pending ⏱, Auto 🌐) | – |
| ⑥ | 고정 버튼 | 탭 바 위 16dp에 떠 있는 기본 버튼. "Study my signs ({복습 대기+새 카드})" | 내 간판만으로 SCR-03. 0이면 숨김 |

**상태**

| 상태 | 표시 |
|---|---|
| 비어 있음 | C-18: 📷 "No signs yet" / "Scan a sign on the street and it becomes a card you can study." / [Scan a sign] |
| 필터 결과 없음 | "Nothing here yet" |
| 선택 모드 삭제 | D-07 확인 → 삭제 → 스낵바 "{n} signs deleted" [Undo] (5초) |

### SCR-08-1 내 카드 상세·편집

```
┌────────────────────────────┐
│ ←  ①                 ✎② ⋯③ │
│ ┌────────────────────────┐ │
│ │ ④ [간판 이미지 전체]     │ │
│ └────────────────────────┘ │
│ ⑤ 김밥천국  (🔊)             │
│   gimbapcheonguk           │
│   Gimbap Heaven [Auto]     │
│ ⑥ Word by word …           │
│ ⑦ Progress                 │
│   ●●○  Next review: Oct 10 │
│   Reviewed 4 times         │
│ ⑧ Added Oct 7 · Mapo-gu    │
└────────────────────────────┘
```

| # | 요소 | 동작 |
|---|---|---|
| ② | 편집 | SCR-07-2와 같은 편집 화면(제목 "Edit sign", 버튼 "Save changes") |
| ③ | 더보기 | Delete (D-07) / Share as image(P2, 숨김) / Submit to SignSwipe(P2, 숨김) |
| ④ | 이미지 | 탭 → 전체 화면 확대 |
| ⑤⑥ | 내용 | SCR-04와 같은 구성 |
| ⑦ | 학습 정보 | 숙련 점, 다음 복습 날짜, 복습 횟수. 학습 전이면 "Not studied yet" |
| ⑧ | 메타 | 만든 날짜, 위치(사용자가 동의한 경우만, 구 단위 FR-OCR-12) |

---

### SCR-09 통계 (FR-PRG-02)

```
┌────────────────────────────┐
│ ① Stats                    │
│ ┌──────┐┌──────┐┌──────┐   │
│ │②🔥 5  ││ 🏆 12 ││ ✅ 38 │   │
│ │Streak││ Best ││Learned│  │
│ └──────┘└──────┘└──────┘   │
│ ③ (7 days)(30 days)        │
│ ┌────────────────────────┐ │
│ │ ④  ▁▃▅█▂▆▇              │ │
│ │    M T W T F S S       │ │
│ └────────────────────────┘ │
│ ⑤ This month               │
│   ⑥ 달력 히트맵 (7열)       │
│ ⑦ By deck                  │
│   🍜 Food & Cafés  ▓▓▓░ 40%│
│   🚇 Getting Around ░░░ 0% │
│   🪧 My Signs      ▓░░ 20% │
├────────────────────────────┤
│ 🏠  🪧   (📷)   📊   ⚙️     │
└────────────────────────────┘
```

| # | 요소 | 내용 | 동작 |
|---|---|---|---|
| ② | 통계 타일 3개 | Current streak / Best streak / Signs learned(box≥3 카드 수) | – |
| ③ | 기간 칩 | 7 days / 30 days | 차트 전환 |
| ④ | 막대 차트 | 일별 복습 카드 수. 막대 `primary`, 오늘 막대는 진하게. y축 눈금 3개 | 막대 탭 → 툴팁 "Oct 5: 24 cards (18 known)" |
| ⑥ | 달력 히트맵 | 이번 달 날짜 칸, 학습량 4단계 농도(`primary` 20/45/70/100%). 오늘은 테두리 | 칸 탭 → 툴팁 |
| ⑦ | 덱별 숙달률 | 덱 이모지·이름·진행 막대·% | 탭 → SCR-02-1 |

- 비어 있음: "Your stats will show up after your first session." + [Start swiping].
- 차트는 색 외에 숫자 툴팁과 스크린리더용 요약 문장("This week you studied 86 cards on 5 days")을 제공합니다.

---

### SCR-10 설정 (FR-SET-01~05)

```
┌────────────────────────────┐
│ ① Settings                 │
│ ② ┌────────────────────────┐│
│   │👤 Guest                ││
│   │Back up your progress  >││
│   └────────────────────────┘│
│ ③ LEARNING                 │
│   Cards per session  [10|20|30]│
│   New signs per day  [10|20|40]│
│   Romanization hint     ( ○)│
│   Auto-play pronunciation(○)│
│   Slow pronunciation    ( ○)│
│ ④ APP                      │
│   Language       English  >│
│   Theme    System/Light/Dark│
│   Haptic feedback       (● )│
│   Reminders     8:00 PM   >│
│ ⑤ DATA                     │
│   Reset learning progress  │
│ ⑥ ABOUT                    │
│   Privacy policy          >│
│   Terms of service        >│
│   Open-source licenses    >│
│   Contact us              >│
│   Version 1.0.0 (12)       │
├────────────────────────────┤
│ 🏠  🪧   (📷)   📊   ⚙️     │
└────────────────────────────┘
```

| # | 요소 | 내용 | 동작 |
|---|---|---|---|
| ② | 계정 카드 | 게스트: 👤 "Guest" + "Back up your progress" / 연결됨: 프로필 이니셜 원 + 이메일 + "Backed up ✓" | 탭 → SCR-10-2 |
| ③ | 학습 | 세그먼트 버튼 2개(C-08 묶음), 스위치 3개 | 즉시 저장 |
| ④ | 앱 | Language → SCR-10-1 / Theme 세그먼트 / Haptics 스위치 / Reminders → SCR-10-3 (꺼져 있으면 "Off") | – |
| ⑤ | 데이터 | 텍스트 버튼(`error` 색) | D-02 확인 |
| ⑥ | 정보 | 행 탭 → SCR-10-4 웹뷰. Contact us → 메일 앱(제목에 앱 버전 자동 입력) | – |

- 섹션 제목: `caption` 대문자, `textSecondary`, 위 여백 24.
- 행 높이 56, 오른쪽 값은 `textSecondary`.

### SCR-10-1 언어 변경
SCR-01-1과 같은 목록. 상단 바 제목 "Language", 선택 즉시 적용 후 뒤로 가기(Continue 버튼 없음).

### SCR-10-2 계정 (FR-ACC-02, FR-ACC-05)

```
게스트 상태                       연결된 상태
┌──────────────────────────┐    ┌──────────────────────────┐
│ ←  Account               │    │ ←  Account               │
│ ① ☁️                      │    │ ⑤ (AB) ab…@example.com   │
│ ② Keep your progress safe│    │    Signed in with Google │
│ ③ Sign in to back up and │    │                          │
│   sync across devices.   │    │ ⑥ [     Sign out     ]   │
│ ④ [G  Continue with Google]│  │                          │
│   [  Continue with Apple]│    │ ⑦ Delete account         │
│                          │    │                          │
│ ⑦ Delete all my data     │    │                          │
└──────────────────────────┘    └──────────────────────────┘
```

| # | 요소 | 동작 |
|---|---|---|
| ④ | 로그인 버튼 | 각 플랫폼 브랜드 가이드를 따른 버튼. iOS에서는 Apple 버튼을 위에. 진행 중 로딩 표시. 성공 → 연결된 상태 + 스낵바 "Your progress is now backed up". 이미 다른 계정에 연결된 계정이면 D-08 |
| ⑥ | 로그아웃 | D-09 "Sign out? Your progress stays in your account." → 로그아웃 후 새 게스트 상태로 시작 |
| ⑦ | 삭제 | `error` 텍스트 버튼 → D-10 2단계 확인 → 서버·기기 데이터 삭제 → SCR-01-1로 |

### SCR-10-3 알림 설정 (FR-PRG-03, FR-PRG-04)

| 요소 | 내용 |
|---|---|
| Daily reminder 스위치 | 끄면 아래 항목 비활성 |
| Time | 시간 선택기(기본 오후 8시) |
| Streak reminder 스위치 | "Remind me before I lose my streak" (기본 켬) |
| 권한 꺼짐 안내 | OS 알림 권한이 없으면 상단에 경고 상자 "Notifications are off for SignSwipe." + [Open Settings] |

### SCR-10-4 약관·개인정보·라이선스
상단 바 + 웹뷰(개인정보처리방침, 이용약관) / Flutter 기본 라이선스 페이지(오픈소스). 오프라인이면 앱에 내장된 마지막 버전을 표시.

---

## 7. 공통 다이얼로그·시트·알림

| ID | 종류 | 제목 / 본문 | 버튼 |
|---|---|---|---|
| D-01 | 다이얼로그 | "Update available" / "Update SignSwipe to get the latest signs." (콘텐츠가 더 높은 앱 버전을 요구할 때, Remote Config) | Later / **Update**(→ 스토어) |
| D-02 | 다이얼로그 | "Reset progress?" / "All review history{ for this deck} and your streak will be deleted. This can't be undone." | Cancel / **Reset**(`error`) |
| D-03 | 다이얼로그 | "Remove offline download?" / "You can download it again anytime." | Cancel / Remove |
| D-04 | 사전 안내 | 📷 "Scan signs with your camera" / "SignSwipe uses the camera only to read sign text. Photos stay private unless you share them." | Not now / **Continue**(→ OS 권한 창) |
| D-05 | 사전 안내 | 🔔 "Want a daily reminder?" / "A short nudge helps you keep your streak." | Not now / **Remind me**(→ OS 권한 창) |
| D-06 | 다이얼로그 | "Discard this sign?" / "Your photo and edits won't be saved." | Keep editing / **Discard** |
| D-07 | 다이얼로그 | "Delete {n} sign(s)?" / "Their photos and progress will be removed." | Cancel / **Delete**(`error`) |
| D-08 | 다이얼로그 | "This account already has progress" / "Use the progress saved in this account? Progress on this device will be replaced." | Cancel / **Use account progress** |
| D-09 | 다이얼로그 | "Sign out?" / "Your progress stays in your account." | Cancel / Sign out |
| D-10 | 2단계 다이얼로그 | 1단계: "Delete your account?" / "This permanently deletes your progress, photos and account. This can't be undone." → 2단계: 입력창에 "DELETE" 입력해야 버튼 활성 | Cancel / **Delete account**(`error`) |

| 스낵바 | 문구 | 동작 버튼 |
|---|---|---|
| 세션 중 닫기 | "Progress saved" | – |
| 내 카드 저장 | "Added to My Signs" | Study now |
| 카드 삭제 | "{n} signs deleted" | Undo |
| 신고 전송 | "Thanks! We'll check it." | – |
| 오프라인 다운로드 시도 | "Connect to the internet to download this deck." | – |
| 계정 연결 | "Your progress is now backed up" | – |
| 동기화 실패 | "Couldn't sync. We'll try again later." | Retry |

**푸시 알림 문구** (로컬 알림)

| 종류 | 제목 / 본문 |
|---|---|
| 매일 알림 | "Time for a quick swipe 🪧" / "{n} signs are waiting for review." (복습 0이면 "Learn a few new signs today.") |
| 연속 학습일 알림 | "Don't lose your 🔥 {n}-day streak" / "One short session keeps it going." |

---

## 8. 접근성·현지화 체크리스트

| 항목 | 기준 |
|---|---|
| 스크린리더 | 학습 카드 앞면: "Korean sign. Double tap to flip." / 뒷면: "약국, yakguk, Pharmacy". 스와이프 대신 답변 버튼과 커스텀 액션("Mark as known", "Mark as unknown") 제공 |
| 초점 순서 | 상단 바 → 카드 → 답변 버튼 → 탭 바 |
| 글자 크기 | 200%에서 버튼 문구는 축소, 목록은 줄바꿈, 카드 뒷면은 스크롤 |
| 색 | 모든 상태는 색 + 아이콘/문구로 표시. 대비 4.5:1 |
| 모션 | 애니메이션 줄이기 설정 시 즉시 전환 |
| 터치 | 모든 탭 영역 48dp 이상 |
| 문구 길이 | 독일어 수준(+35%)까지 늘어나도 깨지지 않게 버튼은 한 줄 축소, 칩은 줄바꿈 |
| 숫자·날짜 | 사용자 언어 형식(예: 일본어 "10月7日(水)") |
| 한글 | 한글 원문과 로마자는 UI 언어와 상관없이 항상 그대로 표시 |

---

## 9. P2 화면 (출시 후)

| ID | 화면 | 요약 |
|---|---|---|
| SCR-11 | 커뮤니티 제보 | 내 카드 → "Submit to SignSwipe" → 공개 동의, 닉네임 선택, 개인정보 체크리스트 → 제출 상태(검토 중/승인/거절) |
| SCR-12 | 즐겨찾기 | 학습 중 위로 스와이프한 카드 모음. 내 간판 탭의 필터 칩으로 추가 |
| SCR-13 | 주변 간판 | 위치 기반 덱. 지도 + 근처 제보 카드 |
| SCR-14 | 이미지로 공유 | 카드를 SNS용 이미지로 저장·공유 |

---

## 10. 현재 구현과의 차이

현재 코드(M1 시제품)는 이 명세의 일부만 구현했습니다. 다음 작업에서 맞춰야 할 차이입니다.

| 항목 | 현재 구현 | 이 명세 |
|---|---|---|
| 내비게이션 | 탭 없이 홈 한 화면 + 설정 바텀시트 | 하단 탭 4개 + 가운데 카메라 |
| 온보딩 | 설명 3장(PageView) | 언어 선택 → 자가진단 → 직접 해 보는 연습 카드 3장 → 첫 세션 |
| 홈 | 오늘의 학습, 덱 목록 | + 인사, 내 간판 미리보기, 덱 상세(SCR-02-1), 오프라인 저장 표시 |
| 결과 화면 | "Back to home" 버튼 | "Done", 연속 학습일 표시, 놓친 카드 탭 시 뒷면 보기 |
| 설정 | 바텀시트 | 탭 화면 + 계정·언어·알림 하위 화면, 테마 선택 |
| 글꼴·색 | Material 기본 + 청록 시드 색 | Pretendard, §2.1 색 토큰 |
| 카메라·OCR·내 간판·통계·계정 | 없음 | SCR-06~10-2 |
