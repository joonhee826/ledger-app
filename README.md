# 가계부 앱 (Ledger)

국민은행 앱 알림함 **스크린샷**을 읽어서 거래를 자동 정리하는 개인용 iOS 앱.

스크린샷 → OCR(Vision) → 파싱 → **검토 화면에서 확인** → 저장 → 카테고리 분류(내 규칙 → 온디바이스 AI 추천) → 통계

## 먼저 알아둘 것
- 이 코드는 **빌드/실행을 못 해본 상태**야 (만든 환경에 Xcode가 없었어). 컴파일 에러가 몇 개 날 수 있어.
  에러 메시지를 그대로 복사해서 Claude에게 보내면 바로 고쳐줄 거야.
- 파서 로직(스크린샷 → 거래)은 Python으로 옮겨서 네 스크린샷 내용을 흉내낸 입력으로 검증했어. Vision OCR이 실제로 줄을 어떻게 묶는지는 실기기에서만 확인 가능해.
- **Mac + Xcode가 필요해.** (iOS 앱은 Windows에선 빌드할 수 없어.)
  AI 분류까지 쓰려면 Xcode 26 이상. 더 낮은 버전이면 AI 부분은 자동으로 빠지고 나머지는 동작해.

## 프로젝트 만들기

### 방법 A: XcodeGen (빠름)
1. `brew install xcodegen`
2. 이 폴더(project.yml 있는 곳)에서 `xcodegen generate`
3. 생성된 `Ledger.xcodeproj`를 열어.
4. `project.yml` 안의 `com.example`을 본인 값으로 바꿔서 번들 ID를 고유하게 만들어.

### 방법 B: 직접 만들기 (A가 안 될 때)
1. Xcode → File → New → Project → **iOS → App**
   - Product Name: `Ledger`, Interface: **SwiftUI**, Language: Swift, **Storage: None**
2. 자동 생성된 `LedgerApp.swift`, `ContentView.swift`는 **삭제**(Move to Trash).
3. 이 폴더의 `Ledger/` 안에 있는 파일 전부(`Views` 폴더 포함)를 Xcode 왼쪽 파일 목록의 `Ledger` 그룹으로 드래그.
   → "Copy items if needed" 체크, Add to targets에 Ledger 체크.
4. 프로젝트 → Target `Ledger` → General → **Minimum Deployments: iOS 17.0** 이상.
5. Build Settings에서 검색해서 바꿔줘:
   - **Swift Language Version → Swift 5**
   - **Default Actor Isolation**이 있으면 → **nonisolated** (이 항목이 없으면 건너뛰어)

## 내 아이폰에 설치하기
1. **Apple ID 등록**: Xcode → Settings → Accounts → `+` → Apple ID 로그인 (무료 계정도 됨)
2. Target → **Signing & Capabilities** → Team에서 내 Apple ID 선택, Bundle Identifier는 남과 안 겹치게(예: `com.내이름.ledger`)
3. 아이폰을 **USB로 Mac에 연결** → 아이폰에서 "이 컴퓨터를 신뢰" → 허용
4. 아이폰 **설정 → 개인정보 보호 및 보안 → 개발자 모드 → 켜기** → 재시작
   (Xcode에 기기가 처음 연결된 뒤에야 이 항목이 나타나)
5. Xcode 상단 기기 선택에서 **내 아이폰** 고르고 **▶ (Cmd+R)**
6. 처음 실행하면 "신뢰할 수 없는 개발자" 경고가 뜰 수 있어:
   아이폰 **설정 → 일반 → VPN 및 기기 관리 → 내 Apple ID → 신뢰**
7. 이후엔 홈 화면에서 일반 앱처럼 실행.

### 무료 Apple ID의 제한
- 설치한 앱이 **7일 뒤에 만료**돼서 실행이 안 돼. 그땐 Mac에 연결하고 Xcode에서 **다시 ▶ 실행**하면 돼.
- **앱을 삭제하면 저장된 거래 데이터도 같이 사라져.** 7일마다 재설치할 때는 삭제하지 말고 덮어서 실행해.
- 그래도 모르니 가끔 **내역 탭 왼쪽 위 공유 버튼**으로 CSV 텍스트를 내보내서 백업해둬.
- 유료 Apple Developer Program(연 $99 안팎, 가격은 바뀔 수 있어)에 가입하면 1년짜리 서명이 돼.

### AI 분류를 쓰려면
- 아이폰이 iOS 26 이상이고, 설정에서 **Apple Intelligence가 켜져** 있어야 해. 한국어가 지원되는지도 실기기에서 확인해봐.
- 안 되면 앱이 알아서 AI 없이 동작해 (추천이 안 붙고 "분류 필요"로 남아).

## 첫 실행 체크리스트
1. **가져오기** 탭 → 국민은행 앱 알림함 스크린샷 선택
2. **검토 화면**에서
   - 스크린샷과 "인식된 거래 N건"을 비교
   - 금액/날짜/적요가 맞는지 확인, 틀리면 바로 수정
   - 거래가 0건이면 아래 **"OCR 원문 보기"**를 열어서 텍스트가 어떻게 읽혔는지 확인
3. 저장 → **내역** 탭에서 확인, **통계** 탭에서 월별 합계 확인
4. 이상하면 "OCR 원문"을 복사해서 Claude에게 붙여넣기 → 파서/줄 묶기를 거기에 맞춰 고칠 수 있어

## 파일 구성
| 파일 | 역할 |
|---|---|
| LedgerApp.swift | 앱 시작, 탭 구성 |
| Models.swift | 거래/규칙/카테고리 모델, 기본 카테고리 21개 |
| KBInboxParser.swift | 알림함 OCR 줄 → 거래 파싱, 잔액 체인 검증 |
| OCR.swift | Vision OCR, 줄 묶기 (y 임계값 0.012) |
| Drafts.swift | 저장 전 임시 거래, 중복/규칙/AI 분류 |
| Classification.swift | 규칙 분류, 온디바이스 AI 추천 |
| Stats.swift | 월별 통계 계산 |
| Views/ | 가져오기, 검토, 내역, 수정, 카테고리 선택, 통계 화면 |

## 알려진 한계
- 국민은행 알림함 화면 형식만 지원. 토스/우리은행은 샘플을 받아서 파서를 추가해야 해.
- OCR이 놓친 거래는 앱이 알 수 없어 (건수 비교로만 확인 가능).
- 삭제한 거래는 같은 스크린샷을 다시 가져오면 다시 나타나.
- 모델(DB 구조)을 바꾸면 기존 앱을 지우고 다시 설치해야 할 수 있어 (개발 중에만).

---

## 맥 없이 빌드하기 (GitHub Actions + 사이드로딩)

### 1. GitHub에 올리기
1. github.com 가입/로그인 → **New repository** → 이름 `ledger-app`, **Public**으로 생성
   (코드에 개인정보는 없어. 거래 데이터는 폰 안에만 저장돼.)
2. 먼저 `project.yml`을 열어서 `com.example`을 `com.내영문이름`으로 바꿔 (번들 ID가 남과 겹치면 서명이 안 돼).
3. 저장소 화면에서 **Add file → Upload files** → 이 폴더의 **안쪽 내용물 전부**
   (`project.yml`, `Ledger` 폴더, `.github` 폴더, README)를 드래그 → **Commit changes**
   - `.github` 폴더가 안 올라가면: **Add file → Create new file** → 이름 칸에 `.github/workflows/build.yml` 입력 → `build.yml` 내용 붙여넣기 → Commit

### 2. 빌드
1. 저장소의 **Actions** 탭 → **Build IPA** → (파일을 올리면 자동 실행됨. 안 돌면 **Run workflow**)
2. 5~10분쯤 기다려. 초록 체크면 성공.
3. 실행 결과 페이지 맨 아래 **Artifacts → Ledger-ipa** 다운로드 → 압축을 풀면 `Ledger.ipa`
4. 빨간 X면 실패: 실행 결과에서 **Show build errors** 단계를 열어 나온 `error:` 줄을 복사해서 Claude에게 보내.

### 3. 아이폰에 설치 (Windows, Sideloadly)
1. Windows에 **iTunes**를 설치 (Microsoft Store 버전 말고 애플 사이트 버전. Sideloadly 공식 안내를 한 번 확인해)
2. **Sideloadly** 설치 (sideloadly.io)
3. 아이폰을 USB로 연결 → "이 컴퓨터를 신뢰"
4. Sideloadly에 `Ledger.ipa`를 끌어놓고 Apple ID 입력 → **Start**
   (걱정되면 이 용도로 **보조 Apple ID**를 따로 만들어 써)
5. 아이폰 **설정 → 개인정보 보호 및 보안 → 개발자 모드 켜기** → 재시작
6. **설정 → 일반 → VPN 및 기기 관리 → 내 Apple ID → 신뢰**
7. 홈 화면의 "가계부" 실행

### 4. 7일마다 해야 할 것
- 무료 Apple ID 서명은 7일 뒤 만료돼. 그 전에 Sideloadly로 **같은 ipa를 다시 설치**(앱 삭제 X → 데이터 유지).
- Sideloadly의 자동 갱신 기능을 쓸 수도 있는데, PC가 켜져 있고 폰과 연결 가능해야 해서 상황에 따라 달라.
- 데이터 백업: 내역 탭 왼쪽 위 공유 버튼으로 CSV 내보내기.

### 5. 코드를 고칠 때
GitHub에서 해당 파일을 열고 연필 아이콘 → 내용 교체 → Commit 하면 자동으로 다시 빌드돼.
