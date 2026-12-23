// 화면이 보는 인터페이스와 값 타입(ADR 0002 §2). 화면은 이 파일만 import한다.
// 모든 값은 화면에 그대로 그릴 수 있는 모양이다. 풀이 기록, Leitner 단계, 동기화 상태는 드러내지 않는다.
import 'package:flutter/foundation.dart';

late Backend backend; // main.dart와 테스트 setUp에서 넣는다

abstract interface class Backend {
  ValueListenable<Home> get home;
  ValueListenable<List<AreaStat>> get stats; // 영역 6개, 고정 순서
  ValueListenable<Account?> get account; // null이면 게스트
  ValueListenable<bool> get online;
  ValueListenable<Challenges> get challenges; // 도전과제 탭(ADR 0010)
  Session startDaily(); // home.value.today!.doneToday면 부르지 않는다
  Future<SignInResult> signIn();
  Future<SignOutResult> signOut({bool discardUnsynced = false});
  Future<DeleteResult> deleteAccount();
  ValueListenable<List<Topic>> get topics; // 카테고리 6개의 주제 전부. 카테고리 순서 다음 매너 id 순. 화면이 category로 거른다
  Session startPractice(Topic topic); // 첫 Phase는 Asking. Finished.streak·coinsGained는 null. 기록은 answer()에서만 쓴다
  ValueListenable<String?> get partner; // 고른 파트너의 enum 이름('cat'·'dog'·'monkey'). `partner.name`이 아니라 `EnumName(partner).name`으로 만든다(ADR 0014 §2). null이면 아직 안 골랐다
  void choosePartner(String name); // 기기에만 저장한다. 로그아웃·탈퇴로 기기 기록이 지워지면 null로 돌아간다
  ValueListenable<Activity> get activity; // 출석 화면(ADR 0012 §8)
  ValueListenable<Wardrobe> get wardrobe; // 꾸미기(ADR 0012 §8)
  BuyResult buy(String itemId); // 로컬에 쓰고 바로 돌아온다. 네트워크를 기다리지 않는다
  void equip(String slot, String itemId); // slot은 화면이 정한 키(예: 'dog:hat'). 가지지 않았거나 이미 장착한 아이템이면 아무것도 안 한다
}

/// 카테고리 연습의 주제(ADR 0013 §2). 화면은 받은 값을 그대로 startPractice에 돌려준다.
class Topic {
  const Topic({
    required this.category,
    required this.manner,
    required this.title,
    required this.solved,
    required this.total,
  });
  final String category; // 카테고리 id(ADR 0010 §3)
  final int manner; // 매너 id
  final String title; // 매너 name
  final int solved, total; // total: 출제 가능한 펼친 문제 수, solved: 그중 best 기록이 있는 수
}

/// today가 null이면 준비된 하루가 없다.
class Home {
  const Home({
    required this.today,
    required this.streak,
    required this.reviewsDue,
    required this.xp,
    required this.level,
    required this.levelProgress,
    required this.coins,
  });
  final DayCard? today;
  final int streak, reviewsDue, xp, level;
  final int coins; // 잔액. 음수일 수 있다(ADR 0012 §1)
  final double levelProgress;
}

class DayCard {
  const DayCard({
    required this.number,
    required this.title,
    required this.scenes,
    required this.doneToday,
    this.nextTitle,
  });
  final int number;
  final String title;
  final List<SceneCard> scenes;
  final bool doneToday;
  final String? nextTitle;
}

class SceneCard {
  const SceneCard({required this.time, required this.title, required this.short});
  final String time, title, short;
}

/// value는 0~100. 공식은 ADR 0004 §3.
class AreaStat {
  const AreaStat(this.area, this.value);
  final String area;
  final int value;
}

/// 도전과제 탭(ADR 0010). 목록은 ADR 0010 §5 순서.
class Challenges {
  const Challenges({
    required this.daily,
    required this.weekly,
    required this.achievements,
    required this.todayXp,
    required this.weekXp,
  });
  final List<Mission> daily, weekly, achievements;
  final int todayXp, weekXp;
}

/// value == goal이면 달성. category는 categoryMaster만(카테고리 id).
class Mission {
  const Mission(this.id, this.value, this.goal, {this.category});
  final MissionId id;
  final int value, goal;
  final String? category;
}

enum MissionId {
  todayStart,
  todayHalf,
  todayDone,
  weekDays,
  weekManners,
  weekCategories,
  weekReviews,
  firstStep,
  collector,
  steady,
  explorer,
  positionBest,
  orderBest,
  reviews,
  categoryMaster,
  allCategories,
}

/// 출석 화면(ADR 0012 §8). board는 7칸 보상판의 0~7. 연속 학습일은 Home.streak을 쓴다.
class Activity {
  const Activity({required this.days, required this.board});
  final List<ActivityDay> days; // 기록이 있는 날만, 날짜순
  final int board;
}

/// date는 연월일만 있는 UTC 날짜(DateTime.utc). attended: 그날 데일리를 마쳤다. problems: 그날 푼 문제 수(연습 포함).
class ActivityDay {
  const ActivityDay({required this.date, required this.problems, required this.attended});
  final DateTime date;
  final int problems;
  final bool attended;
}

/// owned: 가격 0인 아이템과 산 아이템. equipped: 화면이 정한 슬롯 키 → 아이템 id.
/// equipped에는 가진 아이템만 있다. 빠진 슬롯은 기본(가격 0) 아이템으로 그린다(ADR 0012 §4).
class Wardrobe {
  const Wardrobe({required this.items, required this.owned, required this.equipped});
  final List<Item> items;
  final Set<String> owned;
  final Map<String, String> equipped;
}

/// slot: 'hat', 'outfit', 'acc', 'furniture', 'prop', 'bg' 중 하나(ADR 0012 §7).
class Item {
  const Item({required this.id, required this.slot, required this.name, required this.price});
  final String id, slot, name;
  final int price;
}

enum BuyResult { ok, notEnough, owned }

class Account {
  const Account({required this.name, required this.email});
  final String name, email;
}

enum SignInResult { ok, cancelled, offline, failed }

sealed class SignOutResult {
  const SignOutResult();
}

class SignedOut extends SignOutResult {
  const SignedOut();
}

/// 확인받고 discardUnsynced: true로 다시 부른다.
class WouldLose extends SignOutResult {
  const WouldLose(this.count);
  final int count;
}

enum DeleteResult { ok, offline, failed }

/// 세트 하나. Finished 뒤에는 버린다.
abstract interface class Session {
  ValueListenable<Phase> get phase;
  void answer(Answer a); // Asking일 때만 받는다. 두 번째 탭은 무시한다
  void next(); // Intro → Asking, Answered → 다음 문제·장면·Finished. Finished로 갈 때 하루 완료를 기록한다
  void quit(); // 중간 저장 없음. 이미 답한 기록과 XP는 남는다
}

/// progress는 0~1, 진행 바. 다시 풀기가 붙으면 줄 수 있다.
sealed class Phase {
  const Phase(this.progress);
  final double progress;
}

class Intro extends Phase {
  const Intro(super.progress, {required this.dayTitle, required this.intro, required this.scene});
  final String dayTitle, intro;
  final SceneCard scene;
}

/// retry: "다시 풀기" 칩.
class Asking extends Phase {
  const Asking(super.progress, {required this.q, required this.retry});
  final Question q;
  final bool retry;
}

/// 다시 풀기 문제의 nextScene은 null. last는 남은 문제가 없을 때만 참.
class Answered extends Phase {
  const Answered(super.progress, {required this.q, required this.e, required this.nextScene, required this.last});
  final Question q;
  final Explanation e;
  final SceneCard? nextScene;
  final bool last;
}

/// streak, coinsGained: 데일리만. coinsGained는 이 세트로 새로 출석해서 번 코인(10 또는 30, ADR 0012 §2).
/// 푸는 사이 다른 기기의 오늘 출석이 들어왔으면 0이다.
class Finished extends Phase {
  const Finished({
    required this.xpGained,
    required this.firstTry,
    required this.total,
    required this.bestCombo,
    required this.streak,
    required this.coinsGained,
    required this.retryTomorrow,
  }) : super(1);
  final int xpGained, firstTry, total, bestCombo;
  final int? streak, coinsGained;
  final List<String> retryTomorrow;
}

/// scenario: 기본 시나리오 id(연출을 찾는 키, ADR 0011 §3), area: 영역 칩, motto: 원칙 문구.
sealed class Question {
  const Question({required this.scenario, required this.area, required this.prompt, required this.motto});
  final String scenario, area, prompt, motto;
}

/// vars: mirror, direction 등.
class PositionQuestion extends Question {
  const PositionQuestion({
    required super.scenario,
    required super.area,
    required super.prompt,
    required super.motto,
    required this.template,
    required this.me,
    required this.other,
    required this.vars,
    required this.spots,
  });
  final String template, me, other;
  final Map<String, Object> vars;
  final List<Spot> spots;
}

/// options는 이미 섞인 표시 순서.
class ChoiceQuestion extends Question {
  const ChoiceQuestion({required super.scenario, required super.area, required super.prompt, required super.motto, required this.options});
  final List<Option> options;
}

class OxQuestion extends Question {
  const OxQuestion({required super.scenario, required super.area, required super.prompt, required super.motto});
}

/// cards는 이미 섞인 순서.
class OrderQuestion extends Question {
  const OrderQuestion({required super.scenario, required super.area, required super.prompt, required super.motto, required this.cards});
  final List<Option> cards;
}

class Spot {
  const Spot(this.id, this.label);
  final String id, label;
}

/// id: choice는 보기 key, order는 맞는 순서의 순번(ADR 0011 §3).
class Option {
  const Option(this.id, this.text);
  final String id, text;
}

sealed class Answer {
  const Answer();
}

class PickSpot extends Answer {
  const PickSpot(this.id);
  final String id;
}

class PickOption extends Answer {
  const PickOption(this.id);
  final String id;
}

class PickOx extends Answer {
  const PickOx(this.o);
  final bool o;
}

class PlaceOrder extends Answer {
  const PlaceOrder(this.ids);
  final List<String> ids;
}

enum Grade { best, ok, avoid }

class Explanation {
  const Explanation({
    required this.grade,
    required this.xp,
    required this.combo,
    required this.title,
    required this.why,
    required this.correct,
    this.options = const {},
    this.evidence,
  });
  final Grade grade;
  final int xp, combo; // xp는 10·5·0. combo는 연출용(보너스 XP 없음)
  final String title, why;
  final List<String> correct; // position [spotId], choice [optionId], ox ['o'|'x'], order 카드 id 순서
  final Map<String, ({Grade grade, String? note})> options; // choice만. 나머지는 빈 맵
  final Evidence? evidence; // 출처가 없으면 null → "근거 보기" 숨김
}

class Evidence {
  const Evidence({required this.summary, required this.sources});
  final String summary;
  final List<Source> sources;
}

class Source {
  const Source({
    required this.title,
    required this.publisher,
    required this.date,
    this.locator,
    required this.url,
  });
  final String title, publisher, date, url;
  final String? locator; // 선택(ADR 0009 §6)
}

// Optional topic-completion contract. Existing daily Backend/Session APIs remain unchanged.
enum LearningEnd { directCorrect, answerRevealed }

enum TopicCompletionKind { firstDirect, firstReveal, review }

class TopicSetOutcome {
  const TopicSetOutcome({
    required this.topicId,
    required this.basic,
    required this.application,
  });
  final String topicId;
  final LearningEnd? basic, application;
  bool get finished => basic != null && application != null;
  bool get direct =>
      basic == LearningEnd.directCorrect &&
      application == LearningEnd.directCorrect;
}

class TopicRewardConfig {
  TopicRewardConfig.fromJson(Map<String, dynamic> j)
    : allowSuccessAfterReveal = j['allow_success_after_reveal'] == true,
      direct = j['rewards']['FIRST_DIRECT'] as int,
      reveal = j['rewards']['FIRST_ANSWER_REVEAL'] as int;
  final int direct, reveal;
  final bool allowSuccessAfterReveal;
}

class CompletionProfile {
  const CompletionProfile({
    required this.totalXp,
    required this.level,
    required this.levelXp,
    required this.levelMax,
  });
  final int totalXp, level, levelXp, levelMax;
  double get fraction => levelMax <= 0 ? 0 : (levelXp / levelMax).clamp(0, 1);
}

class TopicCompletionReceipt {
  const TopicCompletionReceipt({
    required this.kind,
    required this.awarded,
    required this.before,
    required this.after,
  });
  final TopicCompletionKind kind;
  final int awarded;
  final CompletionProfile before, after;
}

/// Live implementations must atomically commit a unique user/topic grant and
/// return authoritative before/after level snapshots. Screens do not calculate levels.
abstract interface class TopicCompletionGateway {
  Future<TopicCompletionReceipt> complete(
    TopicSetOutcome outcome,
    TopicRewardConfig config,
  );
}
