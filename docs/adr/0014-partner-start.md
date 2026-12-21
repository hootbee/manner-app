# 0014. 고른 파트너를 기기에 저장하고, 저장된 파트너가 있으면 홈에서 시작한다

상태: 채택
날짜: 2026-12-21

## 배경
실제 앱은 켤 때마다 환영 화면에서 시작한다. `app/lib/main.dart`의 `MaterialApp(home: _WelcomeRoute(...))`가 고정이고, 흐름은 `_WelcomeRoute` → `PartnerSelectionScreen` → `PartnerGrowthScreen`("이 파트너 선택하기") → `HomeScreen(partner: …)`이다. 고른 파트너는 생성자 인자로만 넘어가고 어디에도 저장되지 않는다(`dev` `f847122` 확인). 기록·XP·연속 학습일은 `records.json`(ADR 0005)에 남아 있으므로(2026-12-21 에뮬레이터, 요청자 확인) 다시 켠 사용자는 기록은 그대로인데 환영·파트너 고르기·성장 미리보기를 매번 다시 지나야 한다. 출시 전에 고쳐야 할 흐름 결함이다.

파트너는 표시용이다(`MannerPartner` 주석 "choosing a partner does not change learning rewards"). 다만 홈, 마이페이지, 문제 화면, 스탯 공유 카드(`docs/decisions.md` 스탯 공유)에 그 이름과 그림이 쓰인다. ADR 0013 §"팀원이 정할 것"은 "파트너는 화면 상태"라고 적었는데, 다시 켜도 남아야 하므로 이제 화면 상태가 아니다.

## 결정
### 1. 한 줄 규칙
**고른 파트너는 기기 기록 파일(`records.json`)에 같이 두고 서버로 보내지 않는다. 앱은 저장된 파트너가 있으면 홈에서, 없으면 환영 화면에서 시작한다.** 게스트와 로그인 사용자가 같은 규칙을 탄다.

- 저장된 파트너가 없는 경우: 첫 설치, 로그아웃·탈퇴 뒤(아래), 새 기기, 이 변경 전 버전에서 올라온 기기, 저장 값이 `MannerPartner` 이름(`cat`·`dog`·`monkey`)이 아닌 경우. 모두 환영 화면이다.
- 로그아웃·탈퇴는 이미 `Store.clear()`로 `records.json`을 통째로 지운다(ADR 0005 §4, ADR 0001 §5). 파트너가 같은 파일에 있으므로 따로 지우는 코드 없이 함께 지워지고, 다음 시작은 환영 화면이다. "기기 기록이 지워지면 첫 설치와 같다"가 규칙이다.
- 저장 시점: `PartnerGrowthScreen`의 "이 파트너 선택하기"를 눌러 홈으로 갈 때 한 번. 고르다가 뒤로 나가면 저장하지 않는다. 다시 고르면 덮어쓴다.
- 설정에 "파트너 바꾸기" 메뉴는 두지 않는다(2026-12-21 사용자). 파트너를 고르는 곳은 환영 화면 뒤 흐름 하나뿐이다.

### 2. 인터페이스 (`backend.dart`에 두 줄)
```dart
abstract interface class Backend {
  // ...기존 그대로
  ValueListenable<String?> get partner; // 고른 파트너의 enum 이름('cat'·'dog'·'monkey'). null이면 아직 안 골랐다
  void choosePartner(String name);      // 기기에만 저장한다. 로그아웃·탈퇴로 기기 기록이 지워지면 null로 돌아간다
}
```
- 화면은 `MannerPartner.values.asNameMap()[backend.partner.value]`로 바꾼다. null이면 환영 화면이다. `backend.dart`는 `screens/`의 enum을 모르므로 이름 문자열로 둔다.
- **`partner.name`을 쓰지 않는다.** `MannerPartner`는 자기 필드 `name`(표시 이름 '댕댕이')을 가지고 있어 `Enum.name`을 가린다. 저장할 값은 `EnumName(partner).name`('dog')이다. `asNameMap()`은 enum 이름을 쓰므로 영향이 없다.
- `sync/store.dart`: `String? get partner`(`_data['partner']`가 문자열이 아니면 null), `void setPartner(String name)`(`_save()`로 tmp→rename). `records.json`에 최상위 키 `"partner": "dog"`가 하나 는다. 키가 없으면 null이므로 기존 파일과 호환되고 버전을 올리지 않는다(ADR 0005 §2 "키가 없으면 빈 것으로 읽는다"). push·pull·`unsynced`는 이 키를 보지 않는다.
- `live/`: `partner` 노티파이어를 `_store.partner`로 시작하고 `_refresh()`에서 다시 읽는다. `_forget()`(로그아웃, 다시 켰을 때 세션 없음)과 `deleteAccount()`(auth의 `clearLocal = store.clear`)가 이미 `_refresh()`를 부르므로 지운 뒤 null이 된다.
- `fake/`: `FakeBackend({String? partner})` 메모리 값. `_signedOut()`에서 null. 프리셋은 그대로 null이다(`guest`는 "첫 실행"이다, ADR 0002 §3).
- `LoggedBackend`: `choosePartner`를 화면 동작으로 남긴다(ADR 0007 §4). 이름만 적는다.
- 분석 이벤트는 더하지 않는다(ADR 0006 §1 그대로).

### 3. 화면
- `main.dart`: `home:`을 `backend.partner`로 고른다. **파트너는 `State`에서 한 번만 읽는다**(`late final`). `MaterialApp.home`은 다시 그릴 때마다 다시 읽히므로, `build`에서 `backend.partner.value`를 읽으면 고르는 도중 `choosePartner`가 루트를 다시 그려 맨 아래 화면이 홈으로 바뀐다(작업 4 구현 중 확인). 파트너가 있으면 `HomeScreen(partner: p, preview: …)`, 없으면 환영 화면. 체험(`main_prototype.dart`, `--dart-define=FAKE=`)도 같은 코드를 탄다. `FakeBackend`는 메모리뿐이라 켤 때마다 환영 화면이고, 지금 동작과 같다. 갈림은 없다.
- `_WelcomeRoute`를 `screens/welcome_route.dart`의 `WelcomeRoute`로 옮겨 `main.dart`와 `settings_screen.dart`의 `_guestHome()`이 같이 쓴다. 지금 `_guestHome()`은 `onGoogle` 없이 `WelcomeScreen`을 만들어 로그아웃·탈퇴 뒤 "구글로 계속하기"가 눌리지 않는다(스낵바만 뜬다).
- `PartnerGrowthScreen` "이 파트너 선택하기": `backend.choosePartner(EnumName(partner).name)` 뒤 지금처럼 `pushAndRemoveUntil(HomeScreen)`.

## 고려한 대안
- **서버에 동기화**: `docs/decisions.md` 동기화는 추가 전용 기록 네 가지뿐이다. 파트너는 바뀌는 값이라 새 테이블, RLS, 기기 두 대가 다르게 고를 때의 규칙(마지막 쓰기 우선과 시각)이 필요하다. 얻는 것은 새 기기에서 파트너 화면 한 번을 건너뛰는 것뿐이다. 개인정보는 아니지만 계정에 묶을 이유도 없다.
- **`screens/` 아래 따로 파일**(`transport_progress.dart`, `lesson_storage_native.dart`처럼): ADR 0002 §1 경계 검사는 `path_provider`·`dart:io`를 막지 않으므로 규칙 위반은 아니다. 그러나 (1) 로그아웃·탈퇴 때 지우는 코드를 화면에 따로 둬야 하고 `_forget()`의 "다시 켰을 때 세션 없음" 경로는 화면이 모른다, (2) `FAKE=` 실행과 체험 앱이 같은 기기 파일을 읽어 `guest` 프리셋이 첫 실행이 아니게 되므로 "실제일 때만 읽는다"는 예외가 생긴다, (3) 화면 테스트마다 파일을 흉내 내야 한다. ADR 0013 §6은 이런 화면 쪽 저장(`TransportProgress`, `lesson_storage*`)을 지우는 방향이다.
- **`live/`의 별도 파일 `partner`**: 파일 하나가 망가져도 기록과 따로 산다는 장점이 있지만, `clearLocal`과 `_forget()` 두 곳에 지우는 코드를 더해야 한다. `records.json`은 이미 원자적 쓰기와 지우기를 갖고 있다.

## 결과
- **쉬워지는 것**: 다시 켜면 바로 홈이다. 로그아웃·탈퇴 정리 규칙이 하나(기기 기록 파일 지우기)로 남는다. 화면 테스트는 `FakeBackend(partner: 'cat')` 한 줄로 시작 경로를 만든다.
- **어려워지는 것**: `records.json`에 기록이 아닌 키가 하나 생긴다(ADR 0005 §2 문장 수정). `records.json`을 읽지 못하면 지금처럼 앱 시작이 예외로 끝난다(ADR 0005 §1 "지우고 새로 시작하지 않는다"). "파일이 망가지면 환영 화면" 경우는 따로 두지 않는다. 기록 보존이 우선이다(`docs/decisions.md` 품질 목표 1).
- **확인할 점**
  - 네트워크 없음: 읽기·쓰기 모두 기기 파일이다. 게스트도 같다.
  - 같은 요청 두 번: `choosePartner`는 덮어쓰기라 두 번 불려도 결과가 같다.
  - 기기 두 대: 기기마다 다른 파트너일 수 있다. 스탯 공유 카드의 파트너 이름도 그 기기 값이다. 기록은 지금처럼 합집합이다.
  - 새 기기의 로그인 사용자: 저장된 파트너가 없으므로 환영 화면 → "구글로 계속하기" → 파트너 고르기 → 홈. 로그인 뒤 sync가 기록을 받아 온다(ADR 0001 §3).
  - 이 변경 전 버전에서 올라온 로그인 사용자: `records.json`에 `partner`가 없으므로 한 번 환영 화면을 본다. 세션은 남아 있어 "시작하기"를 눌러도 로그인 상태로 홈에 간다.
  - 탈퇴 실패 중 로컬이 지워지는 경우(401 뒤 세션 갱신 거절, ADR 0001 §5-4): 파트너도 지워진다. 그 자리는 설정 화면이고 다음 시작이 환영 화면이다.
  - 콘텐츠 업데이트: 관계없다.
- **넣지 않은 것과 넣을 시점**
  - 파트너 서버 동기화: 새 기기에서 다시 고르는 것이 불편하다는 의견이 나오거나, 파트너가 보상·꾸미기 소유에 영향을 주게 될 때.
  - 파트너 선택 분석 이벤트: 파트너별 비율을 묻는 질문이 나오면 ADR 0006에서 정한다.
  - 설정의 "파트너 바꾸기": 두지 않는다(2026-12-21 사용자). 그래서 로그인 사용자가 파트너를 바꾸는 길은 로그아웃 뒤 다시 고르는 것뿐이고(기기 기록은 서버에서 다시 받는다), 게스트는 로그아웃이 없으므로 바꿀 수 없다(앱 데이터를 지우면 기록도 사라진다). 바꾸고 싶다는 의견이 나오면 메뉴를 더하고 같은 `choosePartner`로 덮어쓴다.
- **다시 볼 조건**: 기록이 아닌 기기 상태(알림 시간 등)가 `records.json`에 둘 이상 늘어날 때. 그때 기기 설정 파일을 따로 둘지 다시 본다.

## 다른 문서에 미치는 영향 (2026-12-21 채택 때 모두 반영했다)
1. `docs/decisions.md`: "인증" 줄 뒤에 "파트너" 줄을 더했다.
2. ADR 0002 §2 `Backend`: `partner`, `choosePartner` 두 줄을 더했다. 결과 절 "다시 볼 조건"에 파트너를 더했다.
3. ADR 0005 §1·§4: `records.json`에 고른 파트너를 두고 `Store`에 `partner`, `setPartner`를 더했다.
4. ADR 0013 "팀원이 정할 것"의 게스트 인사 문구: "파트너는 화면 상태"를 `backend.partner`(ADR 0014)로 바꿨다.
5. ADR 0007 §4 "남기지 않는 것": 메서드 인자 예외에 `choosePartner`의 파트너 이름을 더했다.
6. `docs/concept.md`: 바꾸지 않았다(온보딩은 처음 한 번이라는 뜻과 맞다).

## 작업 목록
PR 하나에 작업 하나다. 1 뒤에 3, 2 뒤에 3·4, 4 뒤에 5를 한다. 화면 테스트는 `FakeBackend`로 한다.

| # | 담당 | 작업 | 먼저 쓸 실패하는 테스트 |
| --- | --- | --- | --- |
| 1 | 사용자 | `sync/store.dart` `partner`, `setPartner` | `setPartner('cat')` 뒤 같은 파일로 새 `Store`를 열면 `partner == 'cat'`이다. `clear()` 뒤 `partner`가 null이고 새 `Store`도 null이다. `partner` 키가 없는 기존 형식 파일은 null이다. `"partner": 123`이면 null이다. `setPartner` 뒤 `unsynced`는 그대로이고 push 요청에 `partner`가 없다 |
| 2 | 사용자 | `backend.dart` `partner`·`choosePartner`, `fake/`, `LoggedBackend` | `FakeBackend()`의 `partner.value`가 null이고 `FakeBackend(partner: 'cat')`은 `'cat'`이다. `choosePartner('dog')` 뒤 `'dog'`이다. `signOut()`이 `SignedOut`이면 null, `deleteAccount()`가 `ok`면 null, `failed`면 그대로다. `LoggedBackend`로 `choosePartner('dog')`를 부르면 `log`에 `choosePartner dog` 줄이 남는다 |
| 3 | 사용자 | `live/` `partner` 노티파이어와 `_refresh()` | 임시 폴더 `records.json`으로 만든 `LiveBackend`에서 `choosePartner('dog')` 뒤 같은 파일로 다시 만들면 `partner.value == 'dog'`다. `signOut()` 뒤 null이다. `delete-account`가 401을 주고 세션 갱신도 거절되면(ADR 0002 작업 10의 경우) 결과는 `failed`이고 `partner.value`는 null이다 |
| 4 | 팀원 | `main.dart` 시작 경로, "이 파트너 선택하기"에서 `choosePartner` | `FakeBackend()`로 `MannersPrototype(preview: false)`를 띄우면 '시작하기'가 보이고 `HomeScreen`이 없다. `FakeBackend(partner: 'cat')`이면 `WelcomeScreen` 없이 `HomeScreen`이 뜨고 그 `partner`가 `MannerPartner.cat`이다. `FakeBackend(partner: 'rabbit')`이면 환영 화면이다. `FakeBackend()`에서 '시작하기' → '이 캐릭터로 시작하기'(기본 선택 댕댕이) → '이 파트너 선택하기'를 누르면 `HomeScreen`이 뜨고 `backend.partner.value == 'dog'`다('댕댕이'가 아니다). 고르는 도중 `choosePartner`를 불러도 앱 뿌리를 다시 그렸을 때 맨 아래 화면이 바뀌지 않는다. 끝나고 에뮬레이터에서 앱을 다시 켜 홈으로 바로 가는지 손으로 확인한다 |
| 5 | 팀원 | `_WelcomeRoute`를 `screens/welcome_route.dart`로 옮겨 설정의 로그아웃·탈퇴 뒤에도 같이 쓴다 | `FakeBackend(account: …, partner: 'dog')`로 설정에서 로그아웃하면 환영 화면이 뜨고 `backend.partner.value`가 null이다. 그 화면에서 '구글로 계속하기'를 누르면 `signIn()`이 불리고 결과 `ok`면 파트너 고르기 화면이 뜬다(지금은 스낵바만 뜬다). 탈퇴 `ok`도 같다 |

## 열린 질문
없음.

정해진 것(2026-12-21 사용자)
- 이 ADR을 바꾸지 않고 채택한다.
- 설정에 "파트너 바꾸기" 메뉴를 두지 않는다(결정 1절, 결과 절).

## 확인하지 못한 것
- 이 변경 전 버전에서 올라온 로그인 사용자가 환영 화면에서 "구글로 계속하기"를 누를 때, 이미 세션이 있는 상태에서 `Auth.signIn()`이 문제없이 `ok`를 주는지. 코드로 따라가지 않았다. 작업 4·5에서 에뮬레이터로 본다.
- 재시작 뒤 기록·XP·연속 학습일이 남는다는 것은 요청자의 2026-12-21 에뮬레이터 확인이고, 이 ADR을 쓰며 직접 돌려 보지 않았다.

## 참고 (2026-12-21 확인, `dev` `f847122`)
- 기준 문서: `docs/decisions.md`(동기화, 인증, 스탯 공유), ADR 0002 §1·§2·§3, ADR 0005 §1·§2·§4, ADR 0006 §1, ADR 0007 §4, ADR 0013 "팀원이 정할 것"
- 코드: `app/lib/main.dart`(`MaterialApp.home`, `_WelcomeRoute`, `prepareApp`), `app/lib/screens/partner_selection_screen.dart`(`MannerPartner`, `_confirm`), `app/lib/screens/partner_growth_screen.dart`("이 파트너 선택하기"), `app/lib/screens/settings_screen.dart`(`_guestHome`), `app/lib/screens/welcome_screen.dart`(`_activate`), `app/lib/sync/store.dart`(`clear`, `_save`), `app/lib/live/live_backend.dart`(`start`, `_forget`, `signOut`, `deleteAccount`), `app/lib/fake/fake_backend.dart`(`preset`, `_signedOut`), `app/test/boundaries_test.dart`
