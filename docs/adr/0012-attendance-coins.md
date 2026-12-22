# 0012. 출석, 코인, 꾸미기: 번 코인은 기록에서 계산하고, 구매와 장착만 추가 전용 기록으로 쌓는다

상태: 채택
날짜: 2026-12-01

## 배경
2026-12-01 사용자 결정: 출석과 코인을 MVP에 넣는다. 코인은 꾸미기 아이템에만 쓴다. 번 코인은 XP처럼 기존 기록에서 계산하고, 쓴 코인만 새 추가 전용 기록(구매)으로 저장한다. 구매 기록은 `attempts`처럼 동기화한다(UUID id, 합집합, RLS 본인 행). 잔액은 번 코인 − 쓴 코인이다. 7일 출석 보상판은 `day_completions`의 순수 뷰로 정한다. 주제 완료 보상과 별도 원장은 뺀다.

팀원 PR에 이미 화면이 있다. #85(`activity_screen.dart`)는 앱을 열 때 "오늘도 출석했어요 +N" 팝업, 연속 출석과 연속 학습을 따로 세는 달력, 7칸 보상판을 그린다. 꾸미기(#69, `codex/publish-20261127-02`의 `wardrobe_*.dart`)는 아이템 56개(30~300코인, 대부분 50~150), 체험 코인 150, 메모리 안 구매·장착을 둔다. 둘 다 가짜 값이다.

원칙은 "언제나 단순한 시스템"이다(ADR 0004). 계산할 수 있는 값은 저장하지 않는다.

## 결정
### 1. 한 줄 규칙
**잔액 = 번 코인 − 쓴 코인.** 번 코인은 출석한 날로 계산한다. 쓴 코인은 `purchases`의 가격 합이다. 잔액은 음수일 수 있고, 잔액이 가격보다 작으면 살 수 없다. 시작 잔액은 0이다.

### 2. 출석과 버는 규칙
- **출석한 날** = `day_completions.completed_on`의 서로 다른 날짜, 즉 그날 데일리를 마친 것이다. 앱을 연 것만으로는 출석이 아니다. 그래서 #85의 "연속 출석"과 "연속 학습"은 같은 값 `Home.streak` 하나다. 카테고리 연습은 `day_completions`를 쓰지 않으므로 출석이 아니다.
- **연속 몇째 날** = 그 날짜에서 끝나는 연속 출석 일수다. 하루 빠지면 다음 출석은 다시 1째 날이다.

| 무엇 | 코인 |
| --- | --- |
| 출석한 날마다 | 10 |
| 연속 7·14·21…째 날 | 20을 더 준다(그날 30) |

- 예: 11-01~11-07 연속이면 90. 11-01~11-06에 11-08이면 70(11-08은 1째 날). 11-01~11-14 연속이면 180.
- **보상판(7칸)** = 연속 학습일 `s`(ADR 0001 §4, `engine.streak`)가 0이면 0, 아니면 `(s − 1) mod 7 + 1`. 하루 빠지면 다음 출석에 1칸부터 다시 간다.
- 도전과제, XP, 레벨은 코인을 주지 않는다. ADR 0010의 "보상 없음"이 그대로다(2026-12-01 사용자).
- 콘텐츠에 없거나 은퇴한 `day_id`도 날짜로 센다. 연속 학습일과 같다(ADR 0004 §5).
- **기록이 늘면 번 코인은 줄지 않는다.** 날짜 하나를 더하면 그날 10이 늘고, 끊겼던 두 연속이 이어지면 보너스 수는 `⌊(a+b+1)/7⌋ ≥ ⌊a/7⌋ + ⌊b/7⌋`라서 줄지 않는다. 그래서 다른 기기의 기록을 pull로 합쳐도 잔액이 내려가지 않는다.

### 3. 구매 기록 `purchases`와 장착 기록 `equips` (마이그레이션 초안)
둘 다 ADR 0001 §3의 "같은 모양"을 따른다.
```sql
create table public.purchases (
  id         uuid primary key,                                   -- 앱에서 만든 UUID
  user_id    uuid not null default auth.uid() references auth.users (id) on delete cascade,
  item_id    text not null check (char_length(item_id) between 1 and 100),  -- content/wardrobe.dart의 id
  price      int  not null check (price between 0 and 100000),   -- 산 때의 가격
  created_at timestamptz not null default now()                  -- pull 커서로만 쓴다
);
create index purchases_user_created_idx on public.purchases (user_id, created_at, id);

create table public.equips (
  id          uuid primary key,
  user_id     uuid not null default auth.uid() references auth.users (id) on delete cascade,
  slot        text not null check (char_length(slot) between 1 and 100),     -- 화면이 정한 슬롯 키(예: 'mongmong:hat')
  item_id     text not null check (char_length(item_id) between 1 and 100),
  equipped_at timestamptz not null,                              -- 기기 시각. 마지막 장착을 고르는 데만 쓴다
  created_at  timestamptz not null default now()
);
create index equips_user_created_idx on public.equips (user_id, created_at, id);

-- 두 테이블 모두 같은 권한이다. insert 컬럼만 다르다.
alter table public.purchases enable row level security;
revoke all on public.purchases from anon, authenticated;
grant select on public.purchases to authenticated;
grant insert (id, item_id, price) on public.purchases to authenticated;
create policy purchases_select_own on public.purchases
  for select to authenticated using ((select auth.uid()) = user_id);
create policy purchases_insert_own on public.purchases
  for insert to authenticated with check ((select auth.uid()) = user_id);

alter table public.equips enable row level security;
revoke all on public.equips from anon, authenticated;
grant select on public.equips to authenticated;
grant insert (id, slot, item_id, equipped_at) on public.equips to authenticated;
create policy equips_select_own on public.equips
  for select to authenticated using ((select auth.uid()) = user_id);
create policy equips_insert_own on public.equips
  for insert to authenticated with check ((select auth.uid()) = user_id);
-- update와 delete는 정책도 grant도 없다. 탈퇴하면 cascade로 지워진다.
```
- `price`는 저장한다. 카탈로그 가격은 바뀔 수 있어서 산 때의 가격을 계산으로 되살릴 수 없기 때문이다. 그래서 카탈로그 가격을 바꿔도 지난 잔액은 그대로다. 구매에는 날짜 컬럼을 두지 않는다. 어떤 계산에도 쓰지 않는다.
- 서버는 잔액도, 장착한 아이템을 가졌는지도 검사하지 않는다. 오프라인에서 쓴 행을 서버가 거절하면 그 테이블 동기화가 계속 멈춘다(ADR 0001 §1에서 날짜 검사를 뺀 이유와 같다). 코인은 돈이 아니고 남과 비교하거나 주고받지 않는다. API로 직접 행을 넣어도 바뀌는 것은 자기 꾸미기뿐이다. 음수 가격만 CHECK로 막는다. 음수 가격이 들어오면 코인이 생기기 때문이다.
- `equipped_at`에는 범위 검사를 두지 않는다(같은 이유).

### 4. 장착: 슬롯마다 가장 늦은 기록
- **지금 장착 = 슬롯마다 `equipped_at`이 가장 늦은 `equips` 행의 아이템**이다. 같은 시각이면 `id`가 큰 것이다. 벗기는 그 슬롯의 가격 0 아이템을 장착하는 행이다.
- **장착값이 가진 아이템이 아니면 그 슬롯을 기본(가격 0) 아이템으로 그린다.** 산 기록이 아직 안 온 기기, 로그아웃 뒤, 카탈로그 변경을 이 한 줄이 다룬다.
- 왜 이 방법인가: 장착은 마지막 값만 뜻이 있다. ADR 0001·0005의 동기화는 추가와 id 합집합뿐이라 행을 고칠 수 없다(UPDATE 정책을 열면 같은 모양이 깨진다). 순서를 정할 값으로 서버의 `created_at`은 쓸 수 없다. 아직 안 올린 로컬 행에는 없고, ADR 0005 §2는 받은 행에서도 지운다. 그래서 오프라인에서도 있는 기기 시각을 행에 적는다. 이보다 단순하면서 ADR 0005에 맞는 방법은 찾지 못했다.
- 같은 슬롯에 지금과 같은 아이템을 다시 장착하면 행을 쓰지 않는다.

### 5. 기기 안 저장과 동기화 (ADR 0005 재사용)
- `sync/store.dart`의 `tables`에 `'purchases'`, `'equips'`를 더한다. 행은 insert 권한 컬럼과 `synced`다(ADR 0005 §2 규칙 그대로): `{id, item_id, price, synced}`, `{id, slot, item_id, equipped_at, synced}`. `equipped_at`은 `toUtc().toIso8601String()`의 `Z` 문자열이다. `addPurchase`, `addEquip`과 getter `purchases`, `equips`를 더한다. push, pull, 커서, `unsynced`, `clear()`는 바꾸지 않는다.
- `engine/engine.dart`에 기록 타입 `Purchase { id, itemId, price }`, `Equip { id, slot, itemId, equippedAt }`을 둔다.
- `live/`는 `buy()`·`equip()`에서 행을 쓴 뒤 그 테이블을 `sync`하고, 실패하면 무시한다. 앱 시작, 세트 끝, 앞으로 올 때의 sync(ADR 0005 §4)가 다시 한다.
- 게스트, 로그인, 로그아웃, 탈퇴는 ADR 0001 §3·§5 그대로다. 못 올린 구매와 장착도 로그아웃 확인 "N개가 사라진다"의 N에 들어간다.

### 6. 엔진 `engine/coins.dart` (순수 Dart)
```dart
const dayCoins = 10, runBonus = 20; // 연속 7·14·21…째 날은 10 + 20 = 30

/// 출석한 날마다 10, 그날에서 끝나는 연속 일수가 7의 배수면 20을 더한다.
int earned(Iterable<DayCompletion> done) {
  final days = {for (final d in done) day(d.completedOn)}.toList()..sort();
  var sum = 0, run = 0;
  for (var i = 0; i < days.length; i++) {
    run = i > 0 && days[i].difference(days[i - 1]).inDays == 1 ? run + 1 : 1;
    sum += dayCoins + (run % 7 == 0 ? runBonus : 0);
  }
  return sum;
}

int spent(Iterable<Purchase> purchases) => purchases.fold(0, (s, p) => s + p.price);

/// 보상판 칸 0~7.
int board(Iterable<DayCompletion> done, DateTime today) {
  final s = streak(done, today);
  return s == 0 ? 0 : (s - 1) % 7 + 1;
}

/// 슬롯 → 아이템 id. 슬롯마다 equippedAt이 가장 늦은 기록, 같으면 id가 큰 것.
Map<String, String> equipped(Iterable<Equip> equips);
```
- 잔액은 `earned(done) − spent(purchases)`이고 `live/`가 계산한다.
- `day()`는 UTC 연월일이라 `difference().inDays`가 서머타임에 흔들리지 않는다.

### 7. 꾸미기 카탈로그 `content/wardrobe.dart` (번들 전용)
```dart
const slots = ['hat', 'outfit', 'acc', 'furniture', 'prop', 'bg']; // 화면 순서: 모자, 의상, 액세서리, 가구, 소품, 배경
const wardrobe = <({String id, String slot, String name, int price})>[
  (id: 'hat-none', slot: 'hat', name: '모자 벗기', price: 0),
  (id: 'hat-beret', slot: 'hat', name: '베레모', price: 80),
  // …스택 wardrobe_samples.dart의 56개. 가격은 카탈로그를 확정할 때 정한다
];
```
- 코드 상수 하나다. 아이템 그림은 화면 코드와 번들에 있으므로 앱을 새로 낼 때만 바뀐다. Storage로 받지 않는다.
- id는 데일리 id와 같은 형식(`^[a-z0-9]+(-[a-z0-9]+)*$`, 40자 이하, ADR 0003 §1)이다. 구매·장착 기록이 가리키므로 출시 뒤에는 지우거나 다른 아이템에 다시 쓰지 않는다. 가격과 이름은 바꿔도 된다.
- **가진 아이템** = 가격 0인 아이템 ∪ 구매 기록의 `item_id`. 가격 0은 슬롯마다 하나 있는 기본값(모자 없음, 기본 정장, 기본 방 등)이다.
- 카탈로그에 없는 `item_id`(다른 기기의 새 앱이 판 것)는 쓴 코인에는 들어가고 목록에는 보이지 않는다. 장착돼 있으면 기본 아이템으로 그린다.

### 8. 화면 인터페이스 (`backend.dart`에 더하는 것)
```dart
abstract interface class Backend {
  // ...기존 그대로
  ValueListenable<Activity> get activity;  // 출석 화면
  ValueListenable<Wardrobe> get wardrobe;  // 꾸미기
  BuyResult buy(String itemId);            // 로컬에 쓰고 바로 돌아온다. 네트워크를 기다리지 않는다
  void equip(String slot, String itemId);  // slot은 화면이 정한 키. 가지지 않았거나 이미 장착한 아이템이면 아무것도 안 한다
}
class Home { /* 기존 */ final int coins; }              // 잔액. 음수일 수 있다
class Finished { /* 기존 */ final int? coinsGained; }   // 데일리만. 이 세트로 새로 출석해서 번 코인(10 또는 30)
class Activity { final List<ActivityDay> days; final int board; } // board 0~7
class ActivityDay { final DateTime date; final int problems; final bool attended; } // 기록이 있는 날만, 날짜순
class Wardrobe { final List<Item> items; final Set<String> owned; final Map<String, String> equipped; } // equipped에는 가진 아이템만 있다. 빠진 슬롯은 기본 아이템
class Item { final String id, slot, name; final int price; }
enum BuyResult { ok, notEnough, owned }
```
- "오늘도 출석했어요 +10" 카드는 데일리 완료 화면에서 `coinsGained`로 보인다. 앱을 열 때 띄우지 않는다. 그러면 "오늘 띄웠는지"를 저장할 필요가 없다.
- `coinsGained`는 세트 앞뒤의 `earned()` 차이다. 저장하지 않는다.
- `buy()`는 가진 아이템이면 `owned`, 잔액이 가격보다 작으면 `notEnough`, 아니면 구매 행을 쓰고 `home`과 `wardrobe`를 다시 계산한 뒤 `ok`를 돌려준다.
- `ActivityDay.problems`는 그날 `solved_on`인 `attempts` 수다. "총 학습일", "총 문제 수"는 화면이 `days`에서 센다.
- `LoggedBackend`는 `buy`, `equip`을 화면 동작으로 남긴다(ADR 0007 §4). 분석 이벤트는 더하지 않는다(ADR 0006).
- 가짜: `FakeBackend({int coins = 150, …})`. 체험용 150은 가짜에만 있다. 구매와 장착은 메모리에서 한다. 데일리를 끝내면 `coinsGained: 10`이고 `coins`가 10 는다. 카탈로그는 `fake/samples.dart`에 몇 개만 둔다. 실행 묶음은 기존 `--dart-define=FAKE=`를 그대로 쓴다(ADR 0002 §3).

### 9. 개인정보와 스토어
- 계정에 묶이는 새 데이터는 꾸미기 구매 기록(아이템 id, 가격)과 장착 기록(슬롯, 아이템 id, 장착한 기기 시각)이다. 처리방침의 수집 항목, 목적, 탈퇴로 지우는 범위에 더한다(아래 "다른 문서에 미치는 영향").
- 실제 돈으로 사는 것은 없다. Play 결제와 콘텐츠 등급 설문의 디지털 상품 구매 항목은 해당하지 않는다. 코인을 돈으로 팔게 되면 Play 결제와 서버 검증이 필요하므로 이 ADR을 다시 쓴다.

## 고려한 대안
- **코인 지급 기록(원장) 테이블, 스택 #88의 주제 보상 방식**: 기기 두 대가 같은 출석에 지급 행을 하나씩 쓰면 두 번 받는다. 막으려면 고유 키와 한 트랜잭션 처리(스택 `reward_config.json`의 "ONE database transaction")가 필요하고, 그러면 오프라인에서 받을 수 없다. 계산하면 둘 다 필요 없다.
- **서버의 잔액 컬럼을 RPC로 차감**: 오프라인에서 살 수 없고 서버 함수가 생긴다.
- **누적 보상판(빠진 날이 있어도 칸이 이어짐)**: 계산은 같은 크기지만 연속을 이어 가라는 뜻이 약해진다. 2026-12-01 사용자 결정으로 연속을 골랐다.
- **장착을 기기 안에만 두기**: 가장 단순하지만 새 기기에서 옷이 기본으로 돌아간다. 2026-12-01 사용자 결정으로 동기화한다.
- **장착을 사용자·슬롯당 한 행으로 두고 고치기(upsert)**: UPDATE 정책이 필요하고, 기기 두 대가 오프라인에서 고친 값 중 무엇을 남길지 서버가 정해야 한다. 추가 전용 기록과 합집합(ADR 0001 §3)에서 벗어난다.

## 결과
- **쉬워지는 것**: 새 테이블 둘이 기존 모양 그대로라 동기화 코드는 `tables`에 이름을 더하는 것이 전부다. 지급 수치를 바꾸면 지난 기록으로 바로 다시 계산된다. 원장도 트랜잭션도 없다.
- **어려워지는 것**: 출시 뒤 지급 수치를 낮추면 이미 쓴 사용자의 잔액이 음수가 된다. 그래서 수치는 올리기만 한다. 장착 순서가 기기 시계에 기댄다. 처리방침을 고쳐야 한다.
- **확인할 점**
  - 네트워크 없음: 출석, 잔액, 구매, 장착이 모두 로컬에서 된다. 게스트도 같다.
  - 같은 요청 두 번: 구매 버튼을 연달아 누르면 두 번째는 `owned`다. 같은 장착을 다시 누르면 행을 쓰지 않는다. 같은 행을 다시 보내면 `ignoreDuplicates`가 무시한다(ADR 0001 §2).
  - 기기 두 대
    - 같은 날 두 기기에서 마쳐도 출석은 하루다. 한 기기에 빠졌던 날이 다른 기기에서 들어와 연속이 이어지면 보너스가 생길 수 있고, 줄지는 않는다(2절).
    - 오프라인인 두 기기가 남은 코인으로 각자 다른 아이템을 사면, pull 뒤 둘 다 가지고 잔액이 음수가 된다. 다시 쌓일 때까지 못 산다. 같은 아이템을 두 기기에서 각자 사면 UUID가 달라 두 번 낸다. 드물어서 받아들인다.
    - 두 기기에서 같은 슬롯을 각자 바꾸면 pull 뒤 기기 시각이 늦은 쪽으로 두 기기가 같아진다. 시계가 앞선 기기가 이긴다.
  - 탈퇴: 서버 행은 cascade로 지워진다. 로컬은 `Store.clear()`가 지운다.
  - 콘텐츠 업데이트: 출석은 날짜만 보므로 영향이 없다. 카탈로그는 번들 전용이다.
  - 기기 시계: 시계를 앞당겨 데일리를 풀면 출석이 늘어난다. 연속 학습일과 같은 한계이고, 얻는 것은 꾸미기뿐이다. 한 기기에서 시계를 뒤로 돌린 뒤 장착하면 새 장착이 예전 행보다 이르게 적혀 반영되지 않을 수 있다.
  - 데일리 경로가 끝나면(`Home.today == null`, ADR 0004 §4) 출석도 늘지 않는다. 경로 길이가 곧 벌 수 있는 코인의 상한이다.
- **넣지 않은 것과 넣을 시점**
  - 구매 날짜와 구매 내역 화면: 요청이 나오면 `purchased_on date` 컬럼을 더한다(추가 전용이라 nullable로 더하면 된다).
  - 환불, 되팔기, 선물: 없다. 선물이 생기면 서버 검증이 필요하다.
  - 장착 시각 보정(`equipped_at = max(지금, 그 슬롯의 마지막 + 1µs)`): 시계를 돌린 뒤 옷이 안 바뀐다는 신고가 나오면 넣는다.
- **다시 볼 조건**: 코인을 돈으로 팔 때, 순위·선물처럼 남과 비교하거나 주고받는 기능이 생길 때, 지급 수치를 바꿀 때.

## 다른 문서에 미치는 영향 (2026-12-01 채택 때 모두 반영했다. 4·5번은 바꿀 것이 없다)

1. `docs/decisions.md` 동기화 "서버에는 추가 전용 기록 두 가지만 쌓는다.": "네 가지"로 바꾸고 두 줄을 더한다: "꾸미기 구매 기록 `purchases`: id, 아이템, 산 가격", "꾸미기 장착 기록 `equips`: id, 슬롯, 아이템, 기기 기준 장착 시각".
2. `docs/decisions.md` 동기화 "XP, 레벨, 연속 학습일, 복습 일정, 도전과제는 이 기록으로 앱에서 계산한다.": "코인 잔액, 가진 아이템, 지금 장착"을 더한다.
3. `docs/decisions.md`에 새 항목 "출석·코인·꾸미기(2026-12-01 사용자 결정으로 MVP에 넣음)"를 더한다. 내용: 출석 = 데일리를 마친 날, 출석마다 10코인이고 연속 7째 날마다 30, 보상판은 연속 학습일 기준 7칸, 시작 잔액 0, 번 코인은 계산하고 쓴 코인만 저장, 코인은 꾸미기에만 쓴다, 장착은 동기화한다. 규칙은 ADR 0012에 둔다.
4. `docs/decisions.md` 트랙 "주간 보상, 하루 돌아보기, 시간 제한 모드는 없다.": 그대로 맞다. 보상판은 달력 주가 아니라 연속 출석 7일이다. 헷갈리면 "(출석 보상판은 ADR 0012)"를 덧붙인다.
5. `docs/decisions.md` 도전과제 "보상(XP, 아이템)은 주지 않고 진행만 보여 준다."와 ADR 0010 §1 "보상(XP, 코인, 아이템)은 없고 진행만 보여 준다.": 바꿀 것 없다(2026-12-01 사용자).
6. ADR 0002 §2 "MVP에서 빼는 것: 원칙 스킬, 칭호, 옷장·옷차림 아이템, 약한 매너": "옷장·옷차림 아이템"을 빼고 "꾸미기는 ADR 0012"를 적는다. 인터페이스 코드에 8절을 더한다. §3 `FakeBackend` 생성자에 `coins`를 더한다.
7. ADR 0001 §6 `/privacy/` 항목
   - "수집 항목(Google 이름과 이메일, 풀이 기록, 완료 기록, …)": "꾸미기 구매·장착 기록"을 더한다.
   - "처리 목적: … 풀이·완료 기록은 학습 진도 계산과 기기 간 동기화": "구매·장착 기록은 가진 아이템, 코인, 꾸민 모습 계산과 기기 간 동기화"를 더한다.
   - "탈퇴로 지우는 범위: 계정과 서버의 풀이·완료 기록.": "구매·장착 기록"을 더한다.
   - `docs/privacy/index.html` 34·37·42·53·64·95행의 같은 문구와 시행일도 고친다.
8. ADR 0005
   - §4 `const tables = ['attempts', 'day_completions'];`와 `Store` API: `'purchases'`, `'equips'`, `addPurchase`, `addEquip`, getter 둘을 더한다.
   - §2 "날짜는 `YYYY-MM-DD` 문자열이다.": "시각(`equipped_at`)은 UTC `Z` ISO 문자열이다"를 더한다.
9. `docs/concept.md` 84행 "세계관과 꾸미기 상점은 넣지 않는다", 92행 "옷차림: … MVP 이후", 196행 "원칙 스킬, 칭호, 옷장, 약한 매너는 MVP 이후": 꾸미기와 출석이 MVP에 들어왔다.
10. `docs/architecture.md` 42행 `app -->|"풀이 기록, 완료 기록"| db`: "구매·장착 기록"을 더한다.
11. ADR 0008 G2 4번 "기록이 서버에서 돌아온다": "산 아이템과 입힌 옷도 돌아온다"를 더할 수 있다.

## 작업 목록
1~3은 동시에 한다. 4는 1 뒤, 5는 2·3 뒤, 6은 4·5 뒤, 7·8은 5 뒤(가짜로)에 한다. 7은 ADR 0013 작업 2(공통 문제 화면) 뒤에도 한다. 날짜는 모두 2026년이다.

| # | 담당 | 작업 | 먼저 쓸 실패하는 테스트 |
| --- | --- | --- | --- |
| 1 | 사용자 | 마이그레이션 `purchases`, `equips`(3절), pgTAP `supabase/tests/wardrobe_records_test.sql` | 두 테이블 각각: A로 같은 행을 `on conflict (id) do nothing`으로 두 번 넣어도 오류 없이 1행. B로 select하면 0행. update·delete는 권한 오류. `user_id`를 넣으면 권한 오류. A를 `auth.users`에서 지우면 A의 행이 없다. `purchases.price = -1`은 CHECK 위반 |
| 2 | 사용자 | `engine/engine.dart` `Purchase`·`Equip`, `engine/coins.dart` | `earned`: 기록 없음 → 0. 11-01~11-06 → 60. 11-01~11-07 → 90. 11-01~11-08 → 100. 11-01~11-06과 11-08(11-07 빠짐) → 70. 11-01~11-05와 11-07~11-13 → 140. 11-01~11-14 → 180. 같은 날 기록 둘 → 10. 11-01~11-03과 11-05~11-08(70)에 11-04를 더하면 100(줄지 않는다). `board`: 11-01~11-07에 오늘 11-07 → 7, 오늘 11-08(아직 안 함) → 7, 11-01~11-08에 오늘 11-08 → 1, 11-07을 뺀 기록에 오늘 11-08 → 1, 마지막 출석이 11-08이고 오늘 11-10 → 0. `spent`: 80·50 → 130. `equipped`: 같은 슬롯에 시각 1·2 행이면 2의 아이템이다. 시각이 같으면 id가 큰 행이다. 넣는 순서와 상관없다 |
| 3 | 사용자 | `content/wardrobe.dart` 카탈로그 | id가 모두 다르고 데일리 id 형식이다. `slot`이 `slots` 안에 있다. 가격이 0 이상이다. 슬롯마다 가격 0 아이템이 정확히 하나다 |
| 4 | 사용자 | `sync/store.dart`에 `purchases`, `equips` | `store_test`: 같은 id로 `addPurchase`(또는 `addEquip`) 두 번 → 1행, `unsynced` 1. 다시 연 `Store`의 `Equip.equippedAt`이 처음과 마이크로초까지 같다. `sync_test`의 세 경우(네트워크 없음, 같은 요청 두 번, 기기 두 대)를 두 테이블로도 돌려 같은 결과가 나온다 |
| 5 | 사용자 | `backend.dart` 8절 타입, `fake/`, `LoggedBackend` | `FakeBackend(coins: 100)`: 80짜리 `buy` → `ok`, `home.coins` 20. 같은 아이템 다시 → `owned`. 100짜리 → `notEnough`. 산 아이템 `equip` → `wardrobe.value.equipped`에 있다. 안 산 아이템 `equip` → 그대로. 데일리를 끝내면 `Finished.coinsGained` 10, `home.coins` 30 |
| 6 | 사용자 | `live/`: `buy`, `equip`, `_refresh`의 `coins`·`activity`·`wardrobe`, `coinsGained` | `buy()` 한 번에 로컬 `purchases`에 `synced=false` 행이 하나 생기고 `home.coins`가 가격만큼 준다. 연속 6일인 사용자가 데일리를 마치면 `coinsGained` 30, `activity.board` 7. 어제를 빠뜨린 사용자는 10, 1칸. 같은 아이템을 두 번 `equip`하면 `equips` 행은 1개다. pull로 받은 다른 기기의 더 늦은 장착이 `wardrobe.value.equipped`에 나온다. 장착한 아이템의 구매 기록이 없으면 그 슬롯이 `equipped`에서 빠진다 |
| 7 | 팀원 | #85 출석 화면을 `activity`, `home.coins`, `home.streak`, `Finished.coinsGained`에 연결. 앱을 열 때의 팝업과 `activity_preview.dart`를 지운다 | `FakeBackend()`로 데일리를 끝내면 완료 화면에 "+10" 출석 카드가 보인다. 홈에 들어갈 때는 출석 팝업이 뜨지 않는다 |
| 8 | 팀원 | 꾸미기 화면을 `wardrobe`, `buy`, `equip`에 연결. `wardrobe_preview.dart`, `wardrobe_samples.dart`를 지운다 | `FakeBackend(coins: 0)`에서 가격 있는 아이템을 사면 "코인이 부족해요"가 보이고 잔액이 그대로다 |
| 9 | 콘텐츠 담당 | 카탈로그 이름과 가격 확정(스택 `wardrobe_samples.dart` 기준) | 3번 테스트가 통과한다 |
| 10 | 사용자 | 처리방침 페이지와 ADR 0001 §6 문구(위 7번) | 문서. 출시 PR 전에 G2 4번에서 산 아이템과 입힌 옷이 돌아오는지 본다 |

## 열린 질문 (사용자 결정 필요)
없음.

정해진 것(2026-12-01 사용자)
- 도전과제 달성에는 코인을 주지 않는다. ADR 0010의 "보상 없음"이 그대로다.
- 보상판은 연속이다. 하루 빠지면 1칸부터 다시 간다. 연속 7째 날마다 20을 더 준다.
- 출석 10, 연속 7째 날 30, 시작 잔액 0. 아이템 가격은 카탈로그를 확정할 때 정한다.
- 장착 상태는 동기화한다.

## 확인하지 못한 것
- Play Console 데이터 보안 양식에서 코인으로 산 꾸미기 기록을 어느 항목(앱 활동 등)으로 신고해야 하는지. 실제 결제가 아니므로 "구매 내역(금융 정보)"은 아니라고 보지만 확인하지 않았다.
- 스택의 `activity_screen.dart`가 `ActivityDay`의 `completed`와 `attended`를 다르게 그리는 곳이 있는지. 이 ADR에서는 둘이 같다.
- PostgREST가 `timestamptz` 값을 마이크로초까지 그대로 돌려주는지. 작업 4의 "다시 연 `Store`" 테스트와 기기 두 대 테스트가 확인한다.

## 참고 (2026-12-01 확인)
- 기준 문서: `docs/decisions.md`(동기화, 학습 규칙, 도전과제, 개인정보, 예산), ADR 0001 §1~§5·§6, ADR 0002 §2·§3, ADR 0004 §4·§5, ADR 0005 §1·§2·§4, ADR 0007 §4, ADR 0010 §1·§9
- 코드: `app/lib/engine/engine.dart`(`day`, `streak`), `app/lib/sync/store.dart`(`tables`), `supabase/migrations/20261025000000_attempt_records.sql`, 스택의 `app/lib/screens/activity_screen.dart`·`activity_preview.dart`·`wardrobe_samples.dart`·`wardrobe_preview.dart`, `app/assets/application01/reward_config.json`
- Supabase: [RLS](https://supabase.com/docs/guides/database/postgres/row-level-security), [사용자 삭제와 cascade](https://supabase.com/docs/guides/auth/managing-user-data) · Play: [데이터 보안 양식](https://support.google.com/googleplay/android-developer/answer/10787469)
