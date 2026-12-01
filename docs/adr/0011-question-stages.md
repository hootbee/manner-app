# 0011. 문제 연출(stage): 그림과 상호작용은 시나리오 id에 붙는 선택 에셋이다

상태: 채택
날짜: 2026-12-01

## 배경
팀원의 PR 스택(#84~#96)이 대중교통 01~06의 손으로 만든 그림과 상호작용(끌어 놓기, 순서 맞추기, 자리 고르기, 애니메이션)을 가져온다. 그런데 지문, 보기, 정답, 해설, 힌트, 채점(4번 틀리면 정답 공개), 보상이 화면 쪽 JSON(`problem_choice_*.json`, `explanation.json`, `reward_config.json`)과 Dart 코드에 들어 있다. 이대로 들이면 그 문제들은 `attempts`를 남기지 않아 XP, Leitner, 연속 학습일, 도전과제에서 빠진다. 콘텐츠 검사(ADR 0003 §6)와 파이프라인(ADR 0009)도 이 문제들을 보지 못한다. 이미 `dev`에 있는 `screens/*_questions.dart`(#64, 60문제)도 같은 상태다. 그림은 PNG 138개, 38MB다.

2026-12-01 사용자 결정
1. 문제 형식은 섞는다. 지문, 보기, 채점 결과, 태그는 `content.json` 시나리오에 남는다(ADR 0003). 그림과 상호작용은 시나리오 id로 찾는 선택 에셋이 된다. 연출이 없는 시나리오는 기본 화면으로 그린다. 채점은 모두 공통 엔진을 거쳐 `attempts`에 쓴다. 파이프라인이 만든 시나리오에는 연출이 없다.
2. 채점과 XP는 그대로다(10·5·0, 틀린 문제는 세트 끝에 다시). 주제 완료 보상은 뺀다.
5. 앱 에셋의 그림은 webp만 쓴다. 긴 변은 1536px 이하, 파일 하나는 300KB 이하다. CI에서 검사한다.

이름: "장면"은 이미 데일리의 장면(`days[].scenes`, `SceneCard`, "하루 3장면")을 뜻한다. 그래서 코드와 폴더 이름은 `stage`, 문서 이름은 "연출"로 한다.

## 결정
### 1. 한 줄 규칙
**연출은 기본 시나리오 id 하나에 붙는 "답 고르는 자리"다.** 공통 문제 화면에서 기본 답 위젯 자리만 연출로 바꾼다. 지문, 원칙 칩, 진행 바, 해설 시트, 다시 풀기는 공통 화면이 그대로 그린다. 연출은 답 하나를 `Session.answer()`로 넘길 뿐이고, 채점과 기록은 엔진이 한다.

### 2. 어디에 두나
| 무엇 | 위치 |
| --- | --- |
| 그림 | `app/assets/stages/<기본 시나리오 id>.<이름>.webp` (예: `T-bus-pizza.bg.webp`, `T-bus-pizza.mongmong.webp`) |
| 좌표·영역·층 순서·상태별 그림 표 (선택) | `app/assets/stages/<기본 시나리오 id>.json` |
| 위젯 | `app/lib/screens/stages/<이름>.dart` |
| 목록 | `app/lib/screens/stages/stages.dart`의 상수 `stages` 하나 |

- 폴더는 `app/assets/stages/` 하나이고 하위 폴더를 두지 않는다. Flutter는 `pubspec.yaml`의 폴더 항목에서 하위 폴더를 읽지 않으므로([Flutter 에셋](https://docs.flutter.dev/ui/assets/assets-and-images)), 평평하게 두면 `pubspec.yaml`에 `- assets/stages/` 한 줄이면 된다. 기본 시나리오 id에는 `.`이 없으므로(ADR 0003 §1) 첫 `.` 앞이 id다.
- 축 보기로 펼친 문제는 모두 기본 시나리오의 연출을 함께 쓴다.
- 파트너 캐릭터(몽몽이·댕댕이·냥냥이)마다 그림이 다르면 파일 이름의 `<이름>`으로 나누고, 화면이 가진 파트너 값으로 고른다. 지문은 캐릭터 이름을 넣지 않고 "나" 시점으로 쓴다(ADR 0003 §3과 같다).

### 3. 연출을 시나리오와 답에 묶는 법
```dart
// app/lib/backend.dart (ADR 0002 §2에 더하는 것)
sealed class Question { final String scenario, area, prompt, motto; } // scenario: 기본 시나리오 id. 연출을 찾는 키
class Option { final String id, text; } // choice는 보기의 key, order는 맞는 순서의 순번("0"부터)

// app/lib/screens/stages/stages.dart
typedef StageBuilder = Widget Function(Question q, Explanation? e, void Function(Answer) answer); // e는 답한 뒤에만 있다
class Stage {
  const Stage(this.format, this.ids, this.build);
  final Type format;      // ChoiceQuestion, OrderQuestion, PositionQuestion, OxQuestion 중 하나
  final Set<String> ids;  // 이 연출이 낼 수 있는 답 id. 검사용
  final StageBuilder build;
}
const stages = <String, Stage>{
  // 'T-subway-luggage': Stage(ChoiceQuestion, {'rack', 'lap', 'aisle'}, subwayLuggage),
};

/// 공통 문제 화면이 부른다. 목록에 없거나 형식이 다르면 기본 위젯이다.
Widget answerArea(Question q, Explanation? e, void Function(Answer) answer) {
  final s = stages[q.scenario];
  return s != null && s.format == q.runtimeType ? s.build(q, e, answer) : defaultAnswer(q, e, answer);
}
```

- **답 id**: 연출은 형식마다 이미 있는 답을 낸다. 끌어 놓기·자리 고르기·누르기는 `PickOption(key)`나 `PickSpot(spotId)`, 카드 순서 맞추기는 `PlaceOrder(ids)`, O·X는 `PickOx`다. 새 `Answer` 종류는 없다.
- **choice 보기에 `key`를 둔다**: 지금 choice 보기 id는 배열 순번이다(ADR 0003 §3). 그러면 보기 순서만 바꿔도 연출의 "이 자리 = 이 보기"가 소리 없이 어긋나 잘못 채점된다. 그래서 choice 보기마다 `key`(축 보기 `key`와 같은 형식)를 필수로 두고 `Option.id = key`로 한다. key는 축 보기 key처럼 지우거나 다른 뜻으로 다시 쓰지 않는다. 그래야 새 콘텐츠를 받은 옛 앱의 연출도 맞게 채점된다. position의 spot id는 이미 고정이다. order 카드 순번은 맞는 순서 자체라서 카드를 바꾸면 문제 뜻이 바뀐다(새 시나리오를 만든다, ADR 0003 §1). 그래서 order는 그대로 둔다.
- **다시 푸는 횟수**: 연출 안에서 다시 고르게 하지 않는다. 답 하나를 넘기면 끝이고, 틀리면 엔진이 세트 끝에 같은 문제를 다시 낸다(ADR 0004 §4). 영역 밖에 놓는 것처럼 답이 아닌 동작은 아무것도 넘기지 않고 제자리로 돌린다. 두 번째 `answer()`는 `Session`이 무시한다(ADR 0002 결과).
- **결과 연출**: 맞았을 때와 틀렸을 때의 애니메이션은 `Explanation`(`grade`, `correct`)을 보고 한다. 연출은 답하기 전에는 정답을 모른다. `Asking`의 `Question`에는 정답이 없다.

### 4. 연출에 넣을 수 있는 것과 없는 것
| 넣는다 (연출) | 넣지 않는다 (`content.json`) |
| --- | --- |
| 그림, 좌표, 끌어 놓는 영역, 층 순서, 상태별 그림 표, 애니메이션 시간, 효과음 이름 | 지문, 보기 문장, 카드 문장, 정답, `grade`, `note`, 해설(`feedback`), 근거(`evidence`), 태그 |
| "여기로 끌어 놓아요"처럼 형식마다 같은 조작 안내(위젯 코드) | 문제마다 다른 안내 |

- `<id>.json`에는 한글을 쓰지 않는다. 사람이 읽을 문장은 모두 `content.json`이나 형식 공통 위젯에 있다. 이 한 줄을 CI가 검사한다(5절).
- 위젯 코드에 지문, 보기, 정답이 들어갔는지는 리뷰에서 본다. 기계로 막지 않는다.
- 힌트와 해설의 추가 칸("왜 중요한가요?", "실전 팁")은 어디에도 두지 않는다. 옮길 때 필요한 내용만 `feedback.why`에 합친다. 틀리면 해설을 보고 세트 끝에 다시 푸므로 힌트 없이도 흐름이 닫힌다(2026-12-01 사용자).
- 스택의 주제 완료 보상(`TopicCompletionGateway`, `reward_config.json`, `topic_reward_storage*`), 4번 틀리면 정답 공개, `*_state.dart`의 채점 상태는 들이지 않는다(사용자 결정 2).

### 5. 에셋 한도와 CI
규칙은 세 줄이고 `app/assets/` 전체에 적용한다.
1. 그림 파일은 `.webp`만 둔다. `.png`, `.jpg`, `.jpeg`, `.gif`, `.bmp`가 있으면 오류다.
2. `.webp`는 긴 변 1536px 이하, 300KB(307,200바이트) 이하다.
3. `app/assets/stages/`에는 하위 폴더가 없고, 파일은 `*.webp`와 `*.json`뿐이며, `*.json`에는 한글(`[가-힣]`)이 없다.

- 검사기는 `app/tool/check_assets.dart` 하나다. `dart:io`만 쓰고 webp 머리(RIFF의 `VP8 `·`VP8L`·`VP8X` 청크)에서 가로·세로를 읽는다. 새 패키지와 러너 설치는 없다. 오류는 파일 경로와 이유를 한 줄씩 찍고 종료 코드 1이다.
- `.github/workflows/content.yml`의 `paths`에 `app/assets/**`를 더하고, 콘텐츠 검사 다음에 `cd app && dart run tool/check_assets.dart assets` 단계를 둔다.
- 연출과 콘텐츠가 맞는지는 앱 테스트 `app/test/stages_test.dart`가 본다(`app.yml`이 `app/**` 변경마다 돈다). `stages`의 키마다 번들 `content.json`에 그 기본 시나리오가 있고, 형식이 `format`과 같고, `ids`가 그 시나리오의 답 id(choice key, spot id, order 순번, `o`·`x`) 안에 있어야 한다. `assets/stages/`의 파일 이름 앞 id는 모두 `stages`에 있어야 한다.
- 1536은 스택의 좌표계(1536×1024)와 같다. 그래서 좌표를 다시 계산하지 않아도 된다.

### 6. 콘텐츠 업데이트와 파이프라인
- **연출은 번들 전용이다.** Storage로 받는 것은 `content.json`뿐이다(ADR 0003 §5). 연출은 위젯 코드와 함께 있어야 하므로 앱을 새로 낼 때만 바뀐다.
- 새 콘텐츠의 시나리오에 연출이 없으면 기본 화면이다. 받은 콘텐츠에서 형식이 바뀐 시나리오도 기본 화면이다(3절 `answerArea`). 연출이 쓰는 choice key는 지워지지 않는다(3절). 그래서 콘텐츠 버전이 달라도 깨지는 조합이 없다.
- **연출은 어느 세트에서든 나온다**: 데일리와 카테고리 연습이다. 카테고리 연습은 `Session startPractice(String categoryId)`로 연다(ADR 0002 §2 주석, 2026-12-01 사용자). 문제 고르기는 `planDay`의 규칙(ADR 0004 결과)을 그 카테고리의 출제 가능한 문제에 쓰고, 세트는 데일리처럼 6문제와 다시 풀기다. `day_completions`를 쓰지 않으므로 연속 학습일과 출석(ADR 0012)에는 들어가지 않는다. 스택의 "대중교통 01~20" 주제 목록은 `tags`에 `transport`가 있는 기본 시나리오 목록이다. 목록이 쓸 값(제목, 푼 여부)은 `startPractice`를 더하는 작업에서 `backend.dart`에 함께 더한다.
- 파이프라인(ADR 0009)은 연출을 만들지 않는다. 생성 결과는 스키마를 따르므로 choice 보기에 `key`가 붙는다. `key`에는 정답 정보가 없으므로 블라인드 풀이(`blindHidden`)에서 지우지 않는다.

## 고려한 대안
- **연출이 문제 전체를 가진다(스택 그대로)**: 연출 문제마다 채점, 기록, 해설, 검사를 따로 짜야 한다. 그 문제들은 XP, 복습, 도전과제에서 빠진다.
- **데이터로 그리는 범용 연출 엔진(JSON만으로 끌어 놓기·순서·자리 고르기)**: 지금 연출은 대중교통 01~06의 기본·응용 12문제이고 하나하나 모양이 다르다. 범용 형식을 먼저 정하면 12개 모두를 그 틀에 맞춰 다시 만들어야 한다. 비슷한 연출이 많아지면 그때 공통 위젯으로 뽑는다.
- **choice 보기를 순번으로 묶고 "연출이 있는 시나리오는 보기 순서를 바꾸지 않는다"**: 문구와 순서를 함께 바꾸면 CI가 알아채지 못하고, 규칙에 예외가 하나 생긴다.

## 결과
- **쉬워지는 것**: 연출이 있는 문제도 XP, Leitner, 연속 학습일, 도전과제, 콘텐츠 검사, 다시 풀기를 그대로 따른다. 연출이 없어도 문제는 나가므로, 그림은 나중에 붙여도 된다. 파이프라인은 바뀌지 않는다.
- **어려워지는 것**: 스택의 연출을 "답 하나만 넘기는 위젯"으로 고쳐야 하고, 문구는 `content.json`으로 옮겨야 한다. PNG를 webp로 바꾸고 1536px로 줄여야 한다. 연출 문구를 고치려면 콘텐츠와 연출 두 곳을 본다.
- **확인할 점**
  - 네트워크 없음: 연출은 번들이라 네트워크가 필요 없다.
  - 같은 요청 두 번: 연출이 `answer()`를 두 번 불러도 `Session`이 첫 번째만 받는다.
  - 기기 두 대: 연출은 기록을 만들지 않는다. 기록은 `attempts`뿐이다.
  - 콘텐츠 업데이트: 6절. 연출이 있는 시나리오를 은퇴시키면 연출은 나오지 않을 뿐 앱에 남는다. 다음 출시 때 지운다.
  - 탈퇴: 영향 없음.
- **넣지 않은 것과 넣을 시점**
  - 연출을 Storage로 받기: 앱 출시 없이 그림을 바꿔야 하는 일이 한 달에 두 번 넘게 생기면 본다. 위젯 코드는 받을 수 없으므로 그림만 바꾸는 범위다.
  - 앱 전체 크기 상한: Play 크기 한도([Play 앱 크기](https://support.google.com/googleplay/android-developer/answer/9859372))에 가까워지면 본다. 대중교통 01~06 연출의 그림은 약 160장이라 300KB 상한이면 최대 약 48MB다. 실제로는 훨씬 작다(스택의 webp 111장이 10.6MB).
  - 축 보기마다 다른 그림: 필요해지면 `Question`에 `vars`를 공통으로 올린다. 지금은 `PositionQuestion`만 `vars`를 가진다.
- **다시 볼 조건**: 비슷한 연출이 5개를 넘을 때(공통 위젯), 첫 출시 PR에서 schema 1을 확정할 때(choice `key`가 그 안에 들어가야 한다).

## 다른 문서에 미치는 영향 (2026-12-01 채택 때 1~8번을 반영했다. 9번 코드 주석은 작업 2에서 고친다)

1. `docs/decisions.md` "콘텐츠: 앱 번들 JSON이 기본이다. Supabase Storage에 올린 새 버전을 받아 덮어쓴다. 못 받으면 번들을 쓴다." 뒤에 "문제 연출(그림·상호작용)은 시나리오 id로 찾는 선택 에셋이고 번들에만 있다(ADR 0011)."를 더한다. "운영"이나 "콘텐츠"에 에셋 한도 한 줄(webp, 1536px, 300KB, CI 검사)을 더한다.
2. ADR 0002 §2 `sealed class Question { final String area, prompt, motto; }`: `scenario`를 더한다. `class Option { final String id, text; }` 주석에 "choice는 key, order는 순번"을 적는다.
3. ADR 0003 §1 "첫 공개 버전부터 매너, 기본 시나리오, 축 보기, 데일리 id는 지우거나 다른 뜻으로 다시 쓰지 않는다.": "choice 보기 key"를 더한다. 표에 `choice 보기 key` 줄(축 보기 `key`와 같은 형식, 시나리오 안에서 고유)을 더한다.
4. ADR 0003 §3 "`choice`는 `options[{text, grade, note?}]`를 쓰고": `options[{key, text, grade, note?}]`로 바꾼다. "choice 보기 id와 order 카드 id는 배열 순번(`"0"`, `"1"`…)으로 앱이 붙인다. 기록에 남지 않으므로 고정할 필요가 없다.": "choice 보기 id는 `key`다. order 카드 id는 맞는 순서의 순번이다."로 바꾼다.
5. ADR 0003 §6 검사표 "`--previous`에 있던 매너·기본 시나리오·펼친 문제·데일리 id가 사라짐": "choice 보기 key"를 더한다. "choice 보기 key가 시나리오 안에서 중복" 오류 줄을 더한다.
6. ADR 0009 §4 표 "형식을 더하거나 빼거나 필드를 바꿈" 줄: choice `key`는 이 경우에 해당한다. 생성 프롬프트(`generate.md`)에 key를 행동을 줄인 영어로 쓰라고 적는다. `blindHidden`은 바꾸지 않는다.
7. ADR 0002 §2 `Backend`의 주석 "카테고리 연습: 넣을 때 `Session startPractice(String categoryId)` 하나를 더한다": 작업 9에서 메서드가 된다. 주제 목록용 값도 같이 더한다.
8. `docs/concept.md`의 카테고리별 연습 설명에 "주제 목록 = 그 카테고리 태그의 기본 시나리오"를 더할 수 있다.
9. `app/lib/live/question.dart` 10행 주석 "choice 보기와 order 카드는 배열 순번을 id로 붙이고"(코드, 작업 2에서 함께 고친다).

## 작업 목록
1이 끝나야 4~6을 시작한다. 3은 언제든 한다. 9는 2 뒤에 한다.

| # | 담당 | 작업 | 먼저 쓸 실패하는 테스트 |
| --- | --- | --- | --- |
| 1 | 사용자 | 스키마에 choice `key`(필수), `validate.dart`의 중복·`--previous` 검사, 지금 choice 3개(`A-umbrella-01~03`)에 key 붙이기 | ajv가 `key` 없는 choice 보기를 거절한다. 이전 파일에 있던 `A-umbrella-01`의 key 하나를 지우면 오류이고 종료 코드 1이다. 한 시나리오에 같은 key가 둘이면 오류다 |
| 2 | 사용자 | `backend.dart` `Question.scenario`, `Option.id = key`, `live/question.dart`, `fake/samples.dart` | `A-sidewalk~partner.right`를 화면 문제로 옮기면 `scenario`가 `A-sidewalk`다. `A-umbrella-01`의 `ChoiceQuestion.options` id 집합이 콘텐츠 key 집합과 같고, 고른 key의 `grade`로 채점된다 |
| 3 | 사용자 | `app/tool/check_assets.dart`, `content.yml` 단계와 `paths` | 임시 폴더에 `a.png`가 있으면 오류. 머리만 쓴 1600×900 webp, 307,201바이트 webp는 오류. `stages/x/` 하위 폴더, 한글이 든 `stages/X.json`은 오류. 지금 `dev`의 `app/assets`에서는 `transport/touch_success.webp`(1774×887)와 `transport/action_scenes.webp`(2172×724) 두 개만 오류다. 둘을 줄이면 종료 코드 0이다 |
| 4 | 팀원 | `screens/stages/stages.dart`(목록, `answerArea`), 공통 문제 화면 연결, `pubspec.yaml`에 `assets/stages/` | 위젯 테스트: 목록에 없는 시나리오의 choice 문제는 기본 보기 버튼이 보인다. 목록에 있는 시나리오는 연출이 보인다. 목록에 `OrderQuestion`으로 등록된 시나리오가 choice로 오면 기본 버튼이 보인다 |
| 5 | 팀원 | `app/test/stages_test.dart`(5절의 묶음 검사) | 목록에 콘텐츠에 없는 `Z-none`을 넣으면 실패한다. `ids`에 콘텐츠에 없는 key가 있으면 실패한다 |
| 6 | 콘텐츠 담당 | 대중교통 01~06의 기본·응용 문제를 `content.json` 시나리오로 옮기기(지문, key 붙인 보기, `grade`, `feedback`, `evidence`, `tags: ["transport"]`). 스택의 `problem_*.json`, `explanation.json`이 원본이다. 힌트와 "실전 팁"은 옮기지 않고, 필요한 내용만 `feedback.why`에 합친다 | `check_content.sh`가 오류 없이 끝나고, 옮긴 시나리오마다 펼친 문제가 하나 이상 출제 가능하다 |
| 7 | 팀원 | 대중교통 01~06 연출을 이 ADR 모양으로 옮기기: PNG → webp(1536px, 300KB), 평평한 이름, 좌표는 한글 없는 `<id>.json`, 답 하나만 넘기기, 결과 연출은 `Explanation`으로 | 연출마다 위젯 테스트: 정답 영역에 끌어 놓으면 `answer`가 그 key로 한 번 불린다. 영역 밖에 놓으면 불리지 않는다. 답한 뒤 또 끌어도 더 불리지 않는다 |
| 8 | 콘텐츠 담당·팀원 | `dev`의 `screens/*_questions.dart` 61문제를 `content.json`으로 옮기고(힌트는 버린다), 문제별 그림(`assets/<카테고리>/question_N.webp`)은 그림만 있는 연출(그림 + `defaultAnswer`)로 `stages/`에 옮긴 뒤 그 파일들을 지우기 | 그림을 `stages/`에 먼저 옮기면 `stages_test`가 "목록에 없는 id"로 실패한다. 시나리오와 목록 항목을 더해 통과시킨다. 화면에 문구가 남았는지는 리뷰에서 본다 |
| 9 | 사용자 | `startPractice(categoryId)`와 주제 목록 값(`backend.dart`, `fake/`, `live/`, `LoggedBackend`) | `startPractice('transport')`로 낸 문제는 모두 기본 시나리오 `tags`에 `transport`가 있다. 세트를 끝내도 `day_completions`가 늘지 않고 `home.streak`도 그대로다. 답한 문제는 `attempts`에 남고 XP가 는다 |

## 열린 질문 (사용자 결정 필요)
없음.

정해진 것(2026-12-01 사용자)
- 힌트와 해설의 추가 칸("왜 중요한가요?", "실전 팁")은 뺀다. 필요한 내용은 `feedback.why`에 합친다.
- 카테고리 연습은 `startPractice(categoryId)`로 카테고리를 받는다. "대중교통 01~20" 주제 목록은 `transport` 태그가 붙은 기본 시나리오다.

## 확인하지 못한 것
- 스택의 PNG를 1536px·300KB webp로 바꿨을 때 투명 배경 가장자리와 글자 그림의 화질. 몇 장을 바꿔 보고 품질 값을 정한다.
- `VP8X` 머리의 캔버스 크기가 애니메이션 webp에서도 실제 프레임 크기와 같은지. 지금 연출은 정지 그림만 쓴다.
- Play 크기 한도: 도움말(500MB)과 App Bundle FAQ(200MB)의 숫자가 다르다. 지금 크기에서는 어느 쪽이어도 멀다.

## 참고 (2026-12-01 확인)
- 기준 문서: `docs/decisions.md`(콘텐츠, 학습 규칙), ADR 0002 §1~§3, ADR 0003 §1·§3·§5·§6, ADR 0004 §4, ADR 0009 §2·§4
- 코드: `app/lib/live/question.dart`(`Shown`), `app/lib/screens/*_questions.dart`(#64), `.github/workflows/content.yml`, `.github/scripts/check_content.sh`, 스택 `origin/codex/publish-20261127-14`의 `app/assets/application0X/`, `subway0X/`, `transit0X/`, `app/lib/backend.dart`(`TopicCompletionGateway`)
- Flutter: [에셋과 이미지](https://docs.flutter.dev/ui/assets/assets-and-images)(폴더 항목은 하위 폴더를 읽지 않는다, WebP 지원) · WebP: [컨테이너 명세](https://developers.google.com/speed/webp/docs/riff_container) · Play: [앱 크기 한도](https://support.google.com/googleplay/android-developer/answer/9859372), [App Bundle FAQ](https://developer.android.com/guide/app-bundle/faq)
