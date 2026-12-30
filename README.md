# 매너스

매너 트레이닝 앱. Flutter(Android 먼저) + Supabase. 설계 결정은 [`docs/adr/`](docs/adr/)에 있다.

```
app/                      Flutter 앱 (Android 전용, applicationId com.hootbee.mannerfit)
  assets/content.json     콘텐츠 원본 (ADR 0003)
  lib/content/            번들 JSON + Storage 새 버전 로드
  lib/engine/             XP, 연속 학습일, Leitner 계산 (기록 집합만 입력)
  lib/sync/               sync(table) 하나로 attempts, day_completions 동기화
  lib/auth/               Google 로그인, 탈퇴
  lib/screens/            화면
supabase/
  migrations/             DB 스키마와 RLS (ADR 0001)
  functions/delete-account/  탈퇴 Edge Function (ADR 0001)
pipeline/                 문제 생성 프롬프트와 근거 요약 (코드는 app/tool/pipeline.dart, ADR 0009. 아직 없음)
.github/workflows/        PR 검사: content(콘텐츠 JSON 검증), db(pgTAP), app(analyze, 로컬 Supabase 붙인 flutter test)
docs/                     기획서, ADR, 견본, 디자인. GitHub Pages 소스
  privacy/                개인정보처리방침
  delete-account/         앱 밖 삭제 요청 안내
```

## 실행하기

Flutter 3.41.2(CI와 같은 버전)와 Android 폰 또는 에뮬레이터가 필요하다. 키나 비밀 파일은 필요 없다.

```bash
git switch dev && git pull --ff-only
cd app && flutter pub get
```

`app/`에서 목적에 맞는 것을 실행한다.

| 명령 | 무엇이 뜨나 |
| --- | --- |
| `flutter run` | 실제 앱. 기록이 기기에 저장되고, 로그인하면 실제 서버에도 저장된다 |
| `flutter run --dart-define=FAKE=signedIn` | 가짜 데이터로 뜨는 실제 앱 화면. 화면을 개발할 때 쓴다. 다른 상태는 `lib/fake/fake_backend.dart`의 `preset`에 있다 |
| `flutter run -t lib/main_prototype.dart` | 체험 앱. 아직 실제 앱으로 옮기지 않은 손으로 만든 학습 화면을 본다 |

`flutter run`에서 Google 로그인이 안 되면 그 컴퓨터의 디버그 키가 등록되지 않은 것이다. 아래에서 나온 SHA-1 줄을 hootbee에게 보내면 등록한다. 비밀 값이 아니다. 게스트로는 등록 없이 쓸 수 있다.

```bash
keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android
```

작업은 최신 `dev`에서 새 브랜치를 만들어 시작하고 `dev`로 PR을 연다. 브랜치, 커밋, 테스트 규칙은 [`CLAUDE.md`](CLAUDE.md)에 있다.

DB 백업 워크플로는 이 리포가 아니라 별도 비공개 리포에 둔다(ADR 0001 §7).

비밀 키(서비스 키, DB 비밀번호, Claude API 키)는 이 리포에 넣지 않는다. 리포는 공개다. Firebase 설정 파일의 API 키는 공개 식별자라 커밋한다(ADR 0006).
