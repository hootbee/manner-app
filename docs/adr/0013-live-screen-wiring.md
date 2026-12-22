# 0013. 실제 앱 화면 연결: 문제는 공통 문제 화면 하나로 내고, 주제는 카테고리 안의 매너다

상태: 채택
날짜: 2026-12-14

## 배경
#136으로 팀원의 UI 스택이 `dev`에 들어왔고 `main.dart`는 `MannersPrototype(preview: false)`에 `LiveBackend`를 넣어 띄운다. 그런데 화면 대부분이 아직 `Backend`를 보지 않는다(2026-12-14 `0e20809` 확인).

- **데일리가 없다.** `startDaily()`와 `Session`을 부르는 화면이 하나도 없다. 홈의 "오늘의 데일리 미션" 버튼은 `TransportLessonScreen`을 연다.
- **홈 값이 가짜다.** `home_screen.dart`의 '안녕하세요, 준님!'과 '7일 연속 학습'은 고정 문구다. 레벨은 `Lv. ${2 + store.xp ~/ 400}`이고 `store.xp`는 `TransportProgress`의 `320 + completed * 10`이다. 오늘 기록 목록도 `TransportProgress.todayRecords`다.
- **학습 목록이 콘텐츠와 따로 논다.** `learning_catalog.dart`가 카테고리 6개 × 주제 10개 제목을 코드에 들고 있고(id `transport-1` 등), 주제를 누르면 손으로 만든 화면(`transport_lesson_screen`, `dining01~04`, `application01~06`, `subway01~03`, `transit04~06`, `public01`, `digital01`, `conversation01`)으로 간다. 그 화면들의 지문·정답·"3번 틀리면 정답 공개" 채점은 Dart(`*_questions.dart`, `*_state.dart`)에 있고 진행은 `TransportProgress`(기기 파일)에 쌓인다. `attempts`를 남기지 않으므로 XP, Leitner, 연속 학습일, 도전과제에서 빠진다(ADR 0011 배경과 같은 문제).
- **주제 완료가 끊겨 있다.** 주제를 끝내면 `TopicCompletionBinding`을 찾는데 실제 앱에는 없다(ADR 0011 §4). 그래서 `application01·04·05·06`, `dining01`은 개발용 스낵바 '학습 완료 서비스를 연결해 주세요.'를 띄우고 `dining03_screen.dart` 229행은 아무 말 없이 돌아간다.
- **출석·꾸미기는 체험 값뿐이다.** `ActivityBinding`, `WardrobeBinding`은 `preview: true`(`main_prototype.dart`)에서만 고정 값으로 넣는다. 실제 앱에서는 활동 화면이 '활동 기록을 준비 중이에요.'를 보이고, 마이페이지의 꾸미기 메뉴와 코인 칸은 숨는다.
- 콘텐츠: 번들 `content.json`은 시나리오 74개이고 모두 카테고리 태그가 하나씩 있다(dining 25, public 16, digital 14, transport 10, school-work 7, conversation 2). 시나리오에 제목 칸은 없다. 데일리는 `day-01` 하나다.
- 남은 작업: ADR 0011은 작업 1~3만 끝났고 4~9(연출 목록, 내용 옮기기, `startPractice`)가 남았다. ADR 0012는 작업 2(`engine/coins.dart`)만 끝났다. ADR 0010 작업 10(도전과제 화면 연결)도 남았다(`challenges_screen.dart`가 고정 문구다).

지금 정해야 하는 이유: 화면을 `Backend`에 붙이는 PR을 나눠 시작하려면 (1) 학습 목록의 주제를 누르면 무엇이 열리는지, (2) 홈과 데일리가 무엇을 보이는지, (3) 옮기기 전의 손으로 만든 화면을 실제 앱에서 어떻게 할지가 먼저 정해져야 한다. 그런데 (1)에서 ADR 0011 §6이 서로 부딪힌다. "카테고리 연습은 `startPractice(categoryId)`로 카테고리에서 6문제를 낸다"와 "주제 목록은 그 카테고리 태그의 기본 시나리오다"가 둘 다 있는데, UI는 주제를 골라 누르게 되어 있다. 카테고리 세트라면 주제를 고르는 뜻이 없다.

원칙은 "언제나 단순한 시스템"이다(ADR 0004). 예외 규칙을 두지 않는다.

## 결정
### 1. 한 줄 규칙
**실제 앱에서 문제를 내는 화면은 공통 문제 화면(`SessionScreen`) 하나이고, 그 화면은 `Session`만 본다.** 데일리는 `startDaily()`, 카테고리 연습은 `startPractice(topic)`으로 `Session`을 받아 같은 화면에 넘긴다. `Session`을 거치지 않는 문제 화면은 실제 앱에서 열리지 않는다.

### 2. 주제 = 카테고리 안의 매너
- **주제**는 (카테고리, 매너) 한 쌍이다. 그 카테고리 태그가 붙은 출제 가능한 펼친 문제가 하나라도 있는 매너마다 주제가 하나 있다. 한 매너의 문제가 여러 카테고리에 있으면 카테고리마다 주제가 하나씩 생기고, 각 주제에는 그 카테고리의 문제만 들어간다.
- **제목**은 매너의 `name`이다. 이미 콘텐츠에 있으므로 시나리오에 제목 칸을 더하지 않는다. 매너 id는 지우거나 다시 쓰지 않으므로(ADR 0003 §1) 주제를 가리키는 키로 쓸 수 있다.
- **순서**는 카테고리 순서(`content/content.dart`의 `categories`) 다음 매너 id 순이다.
- **세트**: 주제를 누르면 그 주제의 출제 가능한 문제를 마지막으로 푼 날이 오래된 순으로 최대 6개 낸다. 안 푼 문제가 가장 오래된 것이고 같으면 무작위다. `planDay`의 문제 고르기(ADR 0004 §4)와 같은 규칙이다. 틀린 문제는 세트 끝에 다시 낸다(ADR 0004 §4). `day_completions`를 쓰지 않으므로 연속 학습일과 출석(ADR 0012)에 들어가지 않는다. 장면이 없으므로 첫 `Phase`는 `Intro`가 아니라 `Asking`이다.
- **푼 정도**: `total`은 그 주제의 출제 가능한 펼친 문제 수, `solved`는 그중 `best` 기록이 하나라도 있는 문제 수다. 데일리에서 푼 기록도 같이 센다. 화면은 `solved == 0`이면 시작 전, `solved == total`이면 완료, 그 사이면 진행 중으로 그린다. 기록은 합집합으로만 늘어나므로 `solved`는 줄지 않는다(콘텐츠 업데이트로 문제가 은퇴하는 경우만 빼고).
- 카테고리 전체에서 섞어 내는 세트(ADR 0011 §6의 `startPractice(categoryId)`)는 두지 않는다. "카테고리 전체 연습" 버튼 요청이 나오면 그때 더한다.
- 지금 콘텐츠로는 주제가 42개이고 문제가 1~2개인 주제가 많다(예: transport 7개 주제 중 6개가 1~2문제). 세트가 짧을 뿐 흐름은 같다. 콘텐츠가 늘면 저절로 길어진다.

### 3. 화면 인터페이스 (`backend.dart`에 더하는 것)
```dart
abstract interface class Backend {
  // ...기존 그대로. "카테고리 연습: ADR 0011 작업 9에서 …" 주석은 아래 두 줄로 바꾼다
  ValueListenable<List<Topic>> get topics; // 카테고리 6개의 주제 전부. 카테고리 순서 다음 매너 id 순. 화면이 category로 거른다
  Session startPractice(Topic topic);      // 첫 Phase는 Asking. Finished.streak·coinsGained는 null. 기록은 answer()에서만 쓴다
}

/// 카테고리 연습의 주제(ADR 0013 §2). 화면은 받은 값을 그대로 startPractice에 돌려준다.
class Topic {
  final String category;   // 카테고리 id(ADR 0010 §3)
  final int manner;        // 매너 id
  final String title;      // 매너 name
  final int solved, total; // total: 출제 가능한 펼친 문제 수, solved: 그중 best 기록이 있는 수
}
```

```dart
// app/lib/engine/practice.dart (순수 Dart)
/// (카테고리, 매너)마다 출제 가능한 펼친 문제 수와 그중 best 기록이 있는 수. 문제가 0개인 쌍은 없다.
List<({String category, int manner, String title, int solved, int total})> topics(Content c, Iterable<Attempt> attempts);

/// 그 주제의 출제 가능한 문제를 마지막으로 푼 날이 오래된 순으로 최대 6개(같으면 rng). planDay의 고르기와 같은 규칙이다.
List<String> planPractice(Content c, String category, int manner, Iterable<Attempt> attempts, Random rng);
```
- 문제의 카테고리는 그 기본 시나리오 `tags`의 카테고리 id다(ADR 0010 §3, 시나리오마다 하나).
- `planDay`의 `pick`을 함수 하나로 빼서 `planPractice`와 같이 쓴다. `plan_day_test`는 그대로 통과해야 한다.
- `live/`: 하루가 없는 세트가 연습이다. 연습 세트는 `Intro`를 건너뛰고, `Finished`로 갈 때 `day_completions`를 쓰지 않는다. `answer()`의 기록·XP·`answer` 분석 이벤트는 데일리와 같다. 연습의 시작·완료 분석 이벤트는 더하지 않는다(ADR 0006 §1의 "그 기능을 넣을 때 정한다"를 여기서 "보내지 않는다"로 정한다). `_refresh()`가 `topics`도 다시 계산한다.
- `fake/`: `samples.dart`의 시나리오에 카테고리 태그를 붙여 주제 두세 개를 만든다. `FakeBackend`는 메모리 기록으로 `solved`를 센다.
- `LoggedBackend`: `startPractice`를 화면 동작으로 남긴다(ADR 0007 §4). 매너 id와 카테고리만 적는다.

### 4. 홈과 데일리
홈은 아래 값만 그린다. `TransportProgress`를 읽지 않는다.

| 홈 칸 | 값 |
| --- | --- |
| 인사 | 이름 = `account.value?.name ?? ''`. 비었으면 '안녕하세요!', 아니면 '안녕하세요, {이름}님!'. 게스트와 이름이 빈 Google 계정이 같은 줄을 탄다 |
| 연속 학습 | '{home.streak}일 연속 학습' |
| 레벨 | 'Lv. {home.level}', 게이지 `home.levelProgress`, 글자 '{home.xp} XP'. 화면은 `xp % 100`처럼 레벨 규칙을 다시 계산하지 않는다 |
| 오늘 | `home.today`가 null이면 "준비된 하루가 없어요"와 눌리지 않는 버튼. 있으면 제목 `today.title`, 장면 목록 `today.scenes`(시각, 제목), 완료 여부 `today.doneToday`. 완료면 버튼이 눌리지 않고 `nextTitle`이 있으면 보인다 |

- **데일리 진입**: 홈의 데일리 버튼 하나다. 누르면 `SessionScreen(session: backend.startDaily(), partner: …)`를 push한다. `doneToday`면 부르지 않는다(ADR 0002 §2).
- **오늘 진행은 0 아니면 끝이다.** 데일리는 중간 저장이 없으므로(`docs/decisions.md` 트랙) 홈에 "3/10 문제" 같은 중간 진행은 없다. `DailyMissionProgress`의 고정 10문제, `DEMO_COMPLETED`, 고정 제목·시각 목록과 문제별 기록 목록은 지운다. 풀이 기록은 화면에 드러내지 않는다(ADR 0002 §2). 펼친 목록 자리에는 장면 3개를 보인다.
- 데일리를 마치고 돌아오면 `home`이 다시 계산되어 있으므로 홈은 저절로 다시 그려진다(ADR 0002 §4).

### 5. 공통 문제 화면 `screens/session_screen.dart`
- `SessionScreen({required Session session, required MannerPartner partner})` 하나가 `ValueListenableBuilder(valueListenable: session.phase)`로 네 `Phase`를 그린다.
  - `Intro`: 장면 시각·제목·소개, "시작" → `next()`
  - `Asking`: 진행 바 `progress`, 영역 칩, 지문, 원칙 문구, `retry`면 "다시 풀기" 칩, 답 자리 `answerArea(q, null, session.answer)`
  - `Answered`: 답 자리 `answerArea(q, e, …)`, 결과 팝업, 해설(제목 `title`, 이유 `why`, choice면 보기별 `grade`·`note`, `evidence`가 있으면 "근거 보기"), "다음" → `next()`
  - `Finished`: `xpGained`, `firstTry`/`total`, `bestCombo`, `streak`(데일리만), `retryTomorrow`. `coinsGained`는 ADR 0012 작업 5에서 필드가 생기면 보인다
  - 닫기: 확인 뒤 `quit()`하고 pop한다. 이미 답한 기록과 XP는 남는다는 문구만 쓴다(ADR 0002 결과 절)
- `screens/stages/stages.dart`(ADR 0011 §3)를 이 PR에서 빈 목록으로 만든다. `answerArea`가 목록에 없으면 `defaultAnswer`(위치·보기·O·X·순서 4형식 기본 위젯)를 그린다.
- **다시 쓰는 팀원 위젯**: `MannersLearningHeader`, `LessonResultPresenter`·`CommonResultPopup`(`correct = e.grade == Grade.best`, `finalFailure`는 항상 false. 정답 공개가 없다), `ResultFeedbackSymbol`, `PartnerArtwork`, `ResultPopupAudioScope`의 효과음.
- **다시 쓰지 않는 것**: `ChoiceLessonScreen`, `SequenceLessonScreen`, `LessonExplanationScreen`, `MannersLessonProgress`, `MannersHintBubble`, `TopicCompletionScreen`. 앞의 셋은 자기 JSON을 읽고 채점·힌트·3번 시도 상태를 가진다. `LessonExplanationContent`의 `faqs`, `practice`, `disclaimer`는 `content.json`에 없는 칸이다(ADR 0011 §4). `MannersLessonProgress`는 "기본/응용 ··/20" 문구가 고정이다. 모양이 필요하면 `Question`·`Explanation`을 받는 새 위젯으로 옮겨 그린다.

### 6. 손으로 만든 화면, `TransportProgress`, `TopicCompletion*`
- **실제 앱(`preview: false`)**: 홈 데일리 버튼(4절)과 학습 목록(2절)만 문제로 가는 입구다. 둘 다 `SessionScreen`으로 간다. 그래서 손으로 만든 화면, `TransportProgress`의 진행·XP, 주제 완료 스낵바와 `dining03`의 조용한 반환은 실제 앱에서 닿지 않는다.
- **체험(`preview: true`, `main_prototype.dart`)**: 홈의 학습 목록 입구 한 곳에서만 지금의 `learningCategories`와 손으로 만든 화면으로 간다. 팀원이 ADR 0011 작업 7에서 연출을 옮길 때 원본을 보기 위해서다. 홈의 데일리 버튼은 체험에서도 `startDaily()`다(`FakeBackend`가 있다). 갈림은 이 한 곳뿐이다.
- `backend.dart`의 `TopicCompletion*` 타입, `fake/preview_topic_completion.dart`, `topic_reward_storage*`, `TransportProgress`와 `lesson_storage*`, 손으로 만든 화면과 `*_questions.dart`·`*_state.dart`, `learning_catalog.dart`의 주제 목록, `main_prototype.dart`와 `preview` 인자는 ADR 0011 작업 8이 끝나면 한 PR로 지운다(작업 목록 12). 그때까지 실제 앱은 이것들을 부르지 않는다.
- 옮기기 전까지 실제 앱의 학습 목록에는 `content.json`에 있는 문제만 나온다. 손으로 만든 대중교통 01~06과 `*_questions.dart` 61문제는 ADR 0011 작업 6·8로 `content.json`에 들어오면 같은 목록에 나온다.

### 7. 출석·꾸미기
- ADR 0012 작업 순서는 그대로다(1~3 동시, 4는 1 뒤, 5는 2·3 뒤, 6은 4·5 뒤, 7·8은 5 뒤). 작업 2는 끝났다.
- 하나만 더한다: **ADR 0012 작업 7은 이 ADR의 작업 2(공통 문제 화면) 뒤에 한다.** "+10" 출석 카드를 그릴 `Finished` 화면이 작업 2에서 생긴다.
- 그때까지 실제 앱은 지금 그대로 둔다. 활동 화면은 '활동 기록을 준비 중이에요.', 마이페이지의 꾸미기 메뉴와 코인 칸은 숨김, 캐릭터는 기본 그림이다. 홈에 들어갈 때 출석 팝업은 실제 앱에 바인딩이 없어 뜨지 않는다(ADR 0012 작업 7에서 코드도 지운다).

## 고려한 대안
- **카테고리 세트만(ADR 0011 §6 그대로)**: 백엔드는 같은 크기지만, UI의 주제 행을 누를 수 없는 읽기 전용 목록으로 바꾸고 카테고리마다 "연습하기" 버튼 하나를 둬야 한다. 팀원 화면을 다시 그려야 하고, 주제를 골라 배우는 흐름이 사라진다. 또 "카테고리에서 6문제를 어떻게 고르나"(매너를 어떻게 섞나)를 새로 정해야 한다. 매너 주제 세트는 `planDay`의 매너별 고르기를 그대로 쓴다.
- **주제 = 기본 시나리오(ADR 0011 §6의 목록 문장 그대로)**: 시나리오 74개에 제목 칸을 새로 더해야 한다(스키마, 검사, 생성 프롬프트, 콘텐츠 담당 작업). 펼친 문제가 하나뿐인 시나리오가 많아 1문제 주제가 대부분이 되고, 같은 매너의 시나리오(예: `E-subway-1`, `E-bus-1`, `E-train-1`, 모두 "대중교통에서 백팩은 앞으로 메기")가 따로 줄을 차지한다. 매너는 Leitner, 데일리 장면, "내일 다시 볼 매너"의 단위라 학습 규칙과도 매너 쪽이 맞는다.
- **손으로 만든 화면을 실제 앱에서도 그대로 열기**: 그 풀이는 `attempts`를 남기지 않아 홈의 XP·레벨과 다른 값을 보이고, 완료 버튼이 개발용 스낵바를 띄운다. 출시 품질 기준(ADR 0008)에 맞지 않는다.

## 결과
- **쉬워지는 것**: 실제 앱의 모든 풀이가 `attempts`에 남아 XP, 레벨, Leitner, 도전과제, 코인 계산에 들어간다. 연출(ADR 0011)은 `answerArea` 한 곳으로만 붙는다. 주제 제목에 새 콘텐츠 칸이 필요 없다. 화면 쪽 기록 저장(`TransportProgress`)이 사라진다.
- **어려워지는 것**: 옮기기 전까지 실제 앱에서 손으로 만든 문제(대중교통 01~06 연출 문제와 `*_questions.dart` 61문제)가 빠진다. 주제 제목이 매너 문장이라 UI 스택의 짧은 제목("임산부 배려석 비워 두기")보다 길 수 있다. 매너가 엉뚱한 카테고리에 태그되어 있으면(예: "식당 위치와 주차 정보를 미리 보내주기"가 transport·digital에도 있다) 그 카테고리 목록에 그대로 보인다.
- **확인할 점**
  - 네트워크 없음: `topics`, `startPractice`, `startDaily`, 홈 값이 모두 로컬 기록과 번들(또는 저장된) 콘텐츠로 계산된다. 게스트도 같다.
  - 같은 요청 두 번: `startPractice`·`startDaily`는 기록을 쓰지 않으므로 두 번 불려도 기록이 늘지 않는다(`startDaily`의 `daily_start` 이벤트만 두 번 갈 수 있다. 화면은 push 중에 버튼을 다시 받지 않는다). 답은 `Session`이 첫 번째만 받는다(ADR 0002 결과 절).
  - 기기 두 대: pull 뒤 `_refresh()`가 `home`, `topics`를 다시 계산한다. `solved`는 합집합으로만 늘어나므로 두 기기의 목록이 같아지고 줄지 않는다.
  - 탈퇴·로그아웃: `Store.clear()` 뒤 다시 계산하면 모든 주제가 `solved 0`이 되고 인사는 '안녕하세요!'로 돌아간다.
  - 콘텐츠 업데이트: 새 콘텐츠는 다음 시작부터 쓰므로(ADR 0003 §5-4) 앱이 떠 있는 동안 주제 목록이 바뀌지 않는다. 다음 시작에 문제가 은퇴하면 `total`과 `solved`가 함께 줄고, 문제가 모두 은퇴한 주제는 목록에서 빠진다. 기록은 남는다.
  - 데일리 경로 끝: 지금 `days`는 `day-01` 하나라 첫날을 마친 다음 날부터 모든 사용자의 `home.today`가 null이다. 그러면 데일리, 연속 학습일, 출석 코인이 멈춘다(ADR 0012 결과 절). 열린 질문 1.
- **넣지 않은 것과 넣을 시점**
  - 카테고리 전체 섞어 풀기: "카테고리 전체 연습" 요청이 나오면 `startPractice`에 매너 없는 주제를 허용하는 방식으로 더한다.
  - 주제 짧은 제목(매너와 다른 표시용 제목): 매너 문장이 목록에서 너무 길다는 의견이 나오면 매너에 선택 칸 `short`를 더한다.
  - 연습 시작·완료 분석 이벤트: 연습 이용률을 `answer`만으로 볼 수 없다는 질문이 나오면 ADR 0006에서 정한다.
- **다시 볼 조건**: 한 주제의 문제가 6개를 크게 넘어 한 세트로 다 못 보게 될 때(지금 최대는 public 매너 1의 13문제), 카테고리 전체 연습을 넣을 때.

## 다른 문서에 미치는 영향 (2026-12-14 채택 때 모두 반영했다)
1. `docs/decisions.md` 트랙 "카테고리별 연습: XP는 주지만 연속 학습일에는 넣지 않는다.": 뒤에 "카테고리 안의 주제(매너)를 골라 최대 6문제를 푼다(ADR 0013)."를 더한다.
2. `docs/decisions.md` 앱 "따로 체험 앱 진입점을 두지 않는다(2026-12-01 사용자).": 지금 `app/lib/main_prototype.dart`가 있어 이 결정과 어긋난다. 작업 12에서 지운다는 기한을 적는다.
3. ADR 0011 §6 "카테고리 연습은 `Session startPractice(String categoryId)`로 연다 … 세트는 데일리처럼 6문제와 다시 풀기다", "스택의 '대중교통 01~20' 주제 목록은 `tags`에 `transport`가 있는 기본 시나리오 목록이다": "주제(카테고리 안의 매너)를 `startPractice(topic)`으로 연다. 규칙은 ADR 0013 §2"로 바꾼다. "정해진 것"의 둘째 줄에 "(ADR 0013으로 대체)"를 붙인다.
4. ADR 0011 작업 4: "목록에 있는 시나리오는 연출이 보인다" 테스트는 첫 연출이 들어오는 작업 7로 옮긴다. 빈 `stages.dart`와 `answerArea`는 이 ADR 작업 2에서 만든다. 작업 9: 이 ADR 작업 4~6으로 대체한다.
5. ADR 0002 §2 `Backend`의 주석 "카테고리 연습: ADR 0011 작업 9에서 …": 3절의 `topics`, `startPractice`와 `Topic`으로 바꾼다. 결과 절 "다시 볼 조건"의 "카테고리 연습"을 지운다.
6. ADR 0004 결과 "카테고리 연습 출제: 카테고리 연습을 넣을 때 `planDay`의 문제 고르기 규칙을 그대로 쓴다": "주제(매너)의 문제에 쓴다(ADR 0013 §2)"를 더한다.
7. ADR 0006 §1 "카테고리 연습의 시작·완료 이벤트는 그 기능을 넣을 때 정한다.": "보내지 않는다(ADR 0013)."로 바꾼다.
8. ADR 0012 작업 목록 머리 "7·8은 5 뒤(가짜로)": "7은 ADR 0013 작업 2 뒤에도"를 더한다.
9. `docs/concept.md` 카테고리별 연습 설명: "주제 = 그 카테고리 문제가 있는 매너"를 더할 수 있다.

## 작업 목록
PR 하나에 작업 하나다. 1은 구현됐다. 2 뒤에 3, 4 뒤에 5, 5 뒤에 6, 2·5 뒤에 7을 한다. 8~11은 각자 원래 ADR의 순서를 따른다. 12는 ADR 0011 작업 8 뒤에 한다. 화면 테스트는 모두 `FakeBackend`로 한다.

| # | 담당 | 작업 (기존 번호) | 먼저 쓸 실패하는 테스트 |
| --- | --- | --- | --- |
| 1 | 사용자(구현됨) | 홈 머리말을 `backend.account`·`backend.home`에 연결(4절의 인사·연속 학습·레벨 칸). 머리말은 `TransportProgress`를 읽지 않는다 | `FakeBackend(account: Account(name: '민지', email: 'm@example.com'))`에서 '안녕하세요, 민지님!'이 보인다. `FakeBackend()`에서 '안녕하세요!'와 '0일 연속 학습'이 보이고 '준님'과 '7일 연속 학습'은 없다. `FakeBackend(doneToday: true)`에서 '1일 연속 학습', `'Lv. ${home.level}'`, `'${home.xp} XP'`가 보인다 |
| 2 | 팀원 | `screens/session_screen.dart`와 빈 `screens/stages/stages.dart`(`answerArea`, `defaultAnswer` 4형식) (ADR 0002 작업 3·4, ADR 0011 작업 4의 일부) | `guest`로 `SessionScreen(session: backend.startDaily())`를 열어 끝까지 탭하면 완료 화면에 얻은 XP가 보인다. 첫 문제를 틀리면 마지막에 "다시 풀기" 칩이 붙은 같은 문제가 나온다. 목록에 없는 시나리오의 choice 문제는 기본 보기 버튼이 보인다 |
| 3 | 팀원 | 홈 데일리 카드를 `home.today`와 `startDaily()`에 연결. `DailyMissionProgress`, `DEMO_COMPLETED`, 문제별 기록 목록을 지운다 (ADR 0002 작업 2) | `FakeBackend(doneToday: true)`에서 데일리 버튼이 눌리지 않는다. `FakeBackend(noDay: true)`에서 "준비된 하루가 없어요"가 보이고 버튼이 눌리지 않는다. `guest`에서 버튼을 누르면 첫 장면 제목이 보이고, 세트를 끝내고 돌아오면 '1일 연속 학습'과 완료 상태가 보인다 |
| 4 | 사용자 | `engine/practice.dart` `topics`, `planPractice`, `planDay`와 고르기 공유 (ADR 0011 작업 9 대체) | 작은 콘텐츠로: 매너 20의 transport 문제가 3개면 `planPractice(c, 'transport', 20, [], rng)`는 그 3개다. 7개면 6개이고, 1개만 어제 풀었으면 그 문제가 빠진다. 다른 카테고리 태그의 같은 매너 문제는 안 나온다. `topics`: 두 카테고리에 문제가 있는 매너는 두 줄이고 `total`이 카테고리별이다. 데일리에서 `best`로 푼 문제는 `solved`에 들어가고 `ok`는 안 들어간다. 은퇴한 문제는 `total`에서 빠진다. `plan_day_test`는 그대로 통과한다 |
| 5 | 사용자 | `backend.dart` `Topic`·`topics`·`startPractice`, `fake/`, `LoggedBackend` (ADR 0011 작업 9 대체) | `FakeBackend()`의 `startPractice(topics.value.first)` 첫 `phase`가 `Asking`이다. 끝까지 `best`로 풀면 `Finished.streak`가 null, `home.streak`·`doneToday`는 그대로, `home.xp`는 늘고 그 주제의 `solved`가 는다 |
| 6 | 사용자 | `live/` 연습 세트와 `topics` 계산 (ADR 0011 작업 9 대체) | `startPractice` 뒤 `answer()` 한 번에 로컬 `attempts`에 `synced=false` 행이 생기고 `home.xp`가 는다. 세트를 끝내도 `day_completions`는 그대로다. `best`로 푼 뒤 `topics`의 그 주제 `solved`가 1 는다. 기록용 `log`에는 `answer`만 있고 `daily_*` 이벤트는 없다. pull로 다른 기기의 `best` 기록이 들어오면 `solved`가 는다 |
| 7 | 팀원 | 실제 앱 학습 목록을 `backend.topics`와 `startPractice`에 연결(`preview: false`). 체험은 지금 목록 그대로 | `MannersPrototype(preview: false)`에서 카테고리 카드가 `topics`의 그 카테고리 줄 수로 "0 / N 완료"를 보인다. 주제를 누르면 `SessionScreen`이 열리고 `TransportLessonScreen`은 열리지 않는다. 그 주제를 모두 `best`로 풀고 돌아오면 완료로 보인다 |
| 8 | 팀원 | 도전과제 화면을 `backend.challenges`에 연결 (ADR 0010 작업 10) | ADR 0010 작업 10 그대로 |
| 9 | 사용자·팀원 | ADR 0012 작업 1, 3~8 (7은 이 ADR 작업 2 뒤) | ADR 0012 작업 목록 그대로 |
| 10 | 팀원 | 연출 묶음 검사 (ADR 0011 작업 5) | ADR 0011 작업 5 그대로 |
| 11 | 콘텐츠 담당·팀원 | 손으로 만든 문제와 연출 옮기기 (ADR 0011 작업 6~8). 작업 7에 "목록에 있는 시나리오는 연출이 보인다" 테스트를 더한다 | ADR 0011 작업 6~8 그대로 |
| 12 | 팀원 | 6절의 체험 전용 코드 지우기: 손으로 만든 화면, `*_questions.dart`, `*_state.dart`, `TransportProgress`, `lesson_storage*`, `learning_catalog.dart` 주제 목록, `backend.dart`의 `TopicCompletion*`, `fake/preview_topic_completion.dart`, `topic_reward_storage*`, `topic_completion*.dart`, `main_prototype.dart`, `preview` 인자와 7번의 갈림 | `boundaries_test`에 "`lib/` 아래에 `TransportProgress`, `TopicCompletionGateway`, `main_prototype`라는 글자가 없다"를 더하면 실패한다. 지우고 통과시킨다. 지운 화면의 테스트도 함께 지운다 |

## 열린 질문 (사용자 결정 필요)
1. **데일리가 `day-01` 하나뿐이다** (콘텐츠 담당, 작업 3을 머지하기 전): 첫날 다음부터 홈이 "준비된 하루가 없어요"이고 연속 학습일과 출석 코인이 멈춘다. 추천은 `days`를 출석 보상판 한 바퀴인 7개 이상으로 늘리는 것이다. 출시 전 필요한 일수는 따로 정한다.

팀원이 정할 것(아래 추천을 기본값으로 두고, 팀원이 바꿔도 인터페이스는 같다)
- **게스트 인사 문구**: '안녕하세요!'. 파트너 이름을 넣고 싶으면 `backend.partner`로 읽는다(ADR 0014).
- **홈 데일리 카드의 진행 표시**: 중간 진행이 없으므로 원형 게이지는 0% 아니면 100%다. 게이지를 두고 펼친 목록을 장면 3개로 바꾼다.
- **출석·꾸미기 바인딩**(ADR 0012 작업 7·8 안): `ActivityBinding`·`WardrobeBinding`을 지우고 화면이 `backend.activity`·`backend.wardrobe`를 `ValueListenableBuilder`로 직접 읽는다(ADR 0002 §4의 한 가지 패턴). 바인딩을 남기면 `main.dart`가 `backend` 값을 바인딩에 옮겨 담는 코드가 하나 더 생긴다.

정해진 것(2026-12-14 사용자)
- 주제는 카테고리 안의 매너다(2절). ADR 0011 "정해진 것"(2026-12-01)의 `startPractice(categoryId)`와 "주제 = 기본 시나리오"를 대체한다.
- `main_prototype.dart`는 작업 12까지 둔다(추천 기본값을 따름). 팀원이 연출을 옮기며 원본 화면을 볼 수 있는 곳이 여기뿐이다.

## 확인하지 못한 것
- 매너 `name`이 학습 목록 한 줄에 들어가는지. 가장 긴 것은 "어른이 따라주는 술잔은 두 손으로 받고, 고개를 돌려 마시기"(33자)다. 두 줄로 접히는지는 작업 7에서 본다.

## 참고 (2026-12-14 확인, `dev` `0e20809`)
- 기준 문서: `docs/decisions.md`(앱, 트랙, 학습 규칙), ADR 0002 §1·§2·§4, ADR 0003 §1·§5, ADR 0004 §2·§4, ADR 0006 §1, ADR 0007 §4, ADR 0010 §3, ADR 0011 §1·§3·§4·§6, ADR 0012 §8·작업 목록
- 코드: `app/lib/main.dart`(`MannersPrototype`, `preview`), `app/lib/main_prototype.dart`, `app/lib/backend.dart`(`TopicCompletionGateway`), `app/lib/screens/home_screen.dart`(244·289·308행, 데일리 버튼 505~529행), `app/lib/screens/learning_catalog.dart`, `app/lib/screens/learning_screens.dart`(`_open`), `app/lib/screens/transport_progress.dart`, `app/lib/screens/daily_mission_progress.dart`, `app/lib/screens/dining03_screen.dart`(229행), `app/lib/screens/activity_screen.dart`, `app/lib/screens/my_page_screen.dart`(꾸미기 숨김), `app/lib/engine/daily.dart`(`planDay`), `app/lib/content/content.dart`(`categories`, `selectable`), `app/assets/content.json`(version 28)
