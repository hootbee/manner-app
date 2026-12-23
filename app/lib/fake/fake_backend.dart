// 가짜 구현(ADR 0002 §3). 메모리에만 상태를 둔다. 화면을 만들 때 경계 상태를 재현하는 도구다.
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../backend.dart';
import 'samples.dart' as data;

const _dayCoins = 10; // 가짜는 연속 7째 날 보너스를 주지 않는다(ADR 0012 §8)

class FakeBackend implements Backend {
  FakeBackend({
    bool online = true,
    Account? account,
    bool doneToday = false,
    bool noDay = false,
    int? streak,
    SignInResult signIn = SignInResult.ok,
    int unsynced = 0,
    DeleteResult delete = DeleteResult.ok,
    int coins = 150,
    Duration delay = const Duration(milliseconds: 300),
    String? partner,
  })  : _online = ValueNotifier(online),
        _partner = ValueNotifier(partner),
        _account = ValueNotifier(account),
        _done = doneToday,
        _streak = streak ?? (doneToday ? 1 : 0),
        _solves = doneToday ? data.samples.length : 0,
        _todayXp = doneToday ? data.samples.length * 10 : 0,
        _xp = doneToday ? data.samples.length * 10 : 0,
        _best = {if (doneToday) for (final s in data.samples) s.q.scenario},
        _noDay = noDay,
        _signIn = signIn,
        _unsynced = unsynced,
        _delete = delete,
        _coins = coins,
        _delay = delay;

  /// `flutter run --dart-define=FAKE=<이름>`으로 고르는 묶음.
  factory FakeBackend.preset(String name) => switch (name) {
        'guest' => FakeBackend(),
        'signedIn' => FakeBackend(account: _me),
        'doneToday' => FakeBackend(doneToday: true),
        'noDay' => FakeBackend(noDay: true),
        'offline' => FakeBackend(online: false, account: _me), // 탈퇴 버튼이 막힌다. 게스트 오프라인은 FakeBackend(online: false)
        'signInFails' => FakeBackend(signIn: SignInResult.failed),
        'wouldLose' => FakeBackend(account: _me, unsynced: 3),
        'deleteFails' => FakeBackend(account: _me, delete: DeleteResult.failed),
        _ => throw ArgumentError.value(name, 'FAKE', '프리셋 이름이 아니다'),
      };

  static const _me = Account(name: '김매너', email: 'manner@example.com');

  final ValueNotifier<bool> _online;
  final ValueNotifier<Account?> _account;
  final ValueNotifier<String?> _partner;
  final bool _noDay;
  final SignInResult _signIn;
  final int _unsynced;
  final DeleteResult _delete;
  final Duration _delay;
  bool _done;
  int _streak, _xp, _coins;
  final _bought = <String>{};
  final _equipped = <String, String>{}; // 화면이 정한 슬롯 키 → 아이템 id
  int _solves, _todayXp; // 도전과제 일일: 오늘 풀이 수(다시 풀기 포함), 오늘 XP
  final Set<String> _best; // best로 푼 적 있는 문제(scenario). 데일리와 연습을 같이 센다

  late final _challenges = ValueNotifier(_buildChallenges());

  late final _home = ValueNotifier(_build());
  late final _topics = ValueNotifier(_buildTopics());
  late final _activity = ValueNotifier(_buildActivity());
  late final _wardrobe = ValueNotifier(_buildWardrobe());
  final _stats = ValueNotifier(data.stats);

  @override
  ValueListenable<Home> get home => _home;
  @override
  ValueListenable<List<AreaStat>> get stats => _stats;
  @override
  ValueListenable<Account?> get account => _account;
  @override
  ValueListenable<bool> get online => _online;
  @override
  ValueListenable<Challenges> get challenges => _challenges;
  @override
  ValueListenable<List<Topic>> get topics => _topics;
  @override
  ValueListenable<String?> get partner => _partner;
  @override
  void choosePartner(String name) => _partner.value = name;
  @override
  ValueListenable<Activity> get activity => _activity;
  @override
  ValueListenable<Wardrobe> get wardrobe => _wardrobe;

  @override
  BuyResult buy(String itemId) {
    if (_wardrobe.value.owned.contains(itemId)) return BuyResult.owned;
    final price = data.items.firstWhere((i) => i.id == itemId).price;
    if (_coins < price) return BuyResult.notEnough;
    _coins -= price;
    _bought.add(itemId);
    _home.value = _build();
    _wardrobe.value = _buildWardrobe();
    return BuyResult.ok;
  }

  @override
  void equip(String slot, String itemId) {
    if (!_wardrobe.value.owned.contains(itemId) || _equipped[slot] == itemId) return;
    _equipped[slot] = itemId;
    _wardrobe.value = _buildWardrobe();
  }

  void setOnline(bool v) => _online.value = v;

  Home _build() => Home(
        today: _noDay
            ? null
            : DayCard(
                number: 1,
                title: data.dayTitle,
                scenes: [for (final s in data.scenes) s.$1],
                doneToday: _done,
                nextTitle: _done ? data.nextDayTitle : null,
              ),
        streak: _streak,
        reviewsDue: _done ? 0 : 1, // 횡단보도 문제가 복습 자리에 있다
        xp: _xp,
        level: _xp ~/ 100 + 1,
        levelProgress: _xp % 100 / 100,
        coins: _coins,
      );

  Wardrobe _buildWardrobe() => Wardrobe(
        items: data.items,
        owned: {for (final i in data.items) if (i.price == 0) i.id, ..._bought},
        equipped: {..._equipped},
      );

  /// 연속 학습일만큼 지난 날을 출석으로 채운다. 오늘 문제만 풀고 데일리를 안 마쳤으면 출석이 아닌 오늘이 붙는다.
  Activity _buildActivity() {
    final now = DateTime.now();
    DateTime ago(int n) => DateTime.utc(now.year, now.month, now.day - n);
    return Activity(
      days: [
        for (var n = _done ? _streak - 1 : _streak; n > 0; n--)
          ActivityDay(date: ago(n), problems: data.samples.length, attended: true),
        if (_done || _solves > 0) ActivityDay(date: ago(0), problems: _solves, attended: _done),
      ],
      board: _streak == 0 ? 0 : (_streak - 1) % 7 + 1,
    );
  }

  Challenges _buildChallenges() => Challenges(
        daily: [
          Mission(MissionId.todayStart, min(_solves, 1), 1),
          Mission(MissionId.todayHalf, min(_solves, 3), 3),
          Mission(MissionId.todayDone, _done ? 1 : 0, 1),
        ],
        weekly: data.weekly,
        achievements: data.achievements,
        todayXp: _todayXp,
        weekXp: data.weekXp + _todayXp,
      );

  /// samples에서 처음 나온 (category, mannerId) 순서.
  List<Topic> _buildTopics() => [
        for (final (category, manner) in {for (final s in data.samples) (s.category, s.mannerId)})
          if (data.samples.where((s) => s.category == category && s.mannerId == manner) case final qs)
            Topic(
              category: category,
              manner: manner,
              title: qs.first.manner,
              solved: qs.where((s) => _best.contains(s.q.scenario)).length,
              total: qs.length,
            ),
      ];

  int _previewTopicXp = 0;
  /// Isolated prototype topic rewards; does not change the live backend.
  void setPreviewTopicXp(int total) {
    _xp += total - _previewTopicXp;
    _previewTopicXp = total;
    _home.value = _build();
  }

  void _addXp(int xp, {String? best}) {
    if (best != null && _best.add(best)) _topics.value = _buildTopics();
    _xp += xp;
    _solves++;
    _todayXp += xp;
    _home.value = _build();
    _challenges.value = _buildChallenges();
    _activity.value = _buildActivity();
  }

  /// 실제 구현은 로그아웃·탈퇴 때 로컬 기록을 지운다(ADR 0001 §3·§5-3). 기록이 없으면 처음 상태다.
  void _signedOut() {
    _account.value = null;
    _partner.value = null;
    _xp = 0;
    _previewTopicXp = 0;
    _streak = 0;
    _done = false;
    _solves = 0;
    _todayXp = 0;
    _best.clear();
    _coins = 0;
    _bought.clear();
    _equipped.clear();
    _topics.value = _buildTopics();
    _home.value = _build();
    _challenges.value = _buildChallenges();
    _activity.value = _buildActivity();
    _wardrobe.value = _buildWardrobe();
  }

  void _finishDay() {
    _streak++;
    _done = true;
    _coins += _dayCoins;
    _home.value = _build();
    _challenges.value = _buildChallenges();
    _activity.value = _buildActivity();
  }

  @override
  Session startDaily() {
    if (_noDay || _done) throw StateError('준비된 하루가 없거나 오늘 이미 마쳤다');
    return _FakeSession(this);
  }

  @override
  Session startPractice(Topic topic) => _FakeSession(this, topic);

  @override
  Future<SignInResult> signIn() async {
    await Future.delayed(_delay);
    if (!_online.value) return SignInResult.offline;
    if (_signIn == SignInResult.ok) _account.value = _me;
    return _signIn;
  }

  @override
  Future<SignOutResult> signOut({bool discardUnsynced = false}) async {
    await Future.delayed(_delay);
    if (_unsynced > 0 && !discardUnsynced) return WouldLose(_unsynced);
    _signedOut();
    return const SignedOut();
  }

  @override
  Future<DeleteResult> deleteAccount() async {
    await Future.delayed(_delay);
    if (!_online.value) return DeleteResult.offline;
    if (_delete == DeleteResult.ok) _signedOut();
    return _delete;
  }
}

/// topic이 null이면 day-01 세트, 아니면 그 주제의 연습 세트(장면·Intro 없음, 하루 완료 없음, ADR 0013 §2).
/// best가 아닌 문제는 같은 문제를 맨 뒤에 retry로 다시 넣는다(ADR 0004 §4).
class _FakeSession implements Session {
  _FakeSession(this._b, [this._topic]);
  final FakeBackend _b;
  final Topic? _topic;

  late final _queue = [
    for (final s in data.samples)
      if (_topic == null || (s.category == _topic.category && s.mannerId == _topic.manner)) (s: s, retry: false),
  ];
  var _i = 0;
  int _xp = 0, _combo = 0, _bestCombo = 0, _firstTry = 0;
  final _missed = <String>{}; // 처음 나온 순서

  late final _phase = ValueNotifier<Phase>(_topic == null ? _intro(0) : _asking());
  @override
  ValueListenable<Phase> get phase => _phase;

  Intro _intro(int scene) => Intro(_i / _queue.length,
      dayTitle: data.dayTitle, intro: data.scenes[scene].$2, scene: data.scenes[scene].$1);

  Asking _asking() => Asking(_i / _queue.length, q: _queue[_i].s.q, retry: _queue[_i].retry);

  @override
  void answer(Answer a) {
    if (_phase.value is! Asking) return;
    final (:s, :retry) = _queue[_i];
    final c = s.e.correct;
    final grade = switch (a) {
      PickOption(:final id) => s.e.options[id]?.grade ?? Grade.avoid,
      PickSpot(:final id) => listEquals([id], c) ? Grade.best : Grade.avoid,
      PickOx(:final o) => listEquals([o ? 'o' : 'x'], c) ? Grade.best : Grade.avoid,
      PlaceOrder(:final ids) => listEquals(ids, c) ? Grade.best : Grade.avoid,
    };
    final xp = switch (grade) { Grade.best => 10, Grade.ok => 5, Grade.avoid => 0 };
    _combo = grade == Grade.best ? _combo + 1 : 0;
    _bestCombo = max(_bestCombo, _combo);
    _xp += xp;
    if (!retry && grade == Grade.best) _firstTry++;
    if (grade != Grade.best) {
      _queue.add((s: s, retry: true));
      _missed.add(s.manner);
    }
    _b._addXp(xp, best: grade == Grade.best ? s.q.scenario : null);

    final last = _i + 1 == _queue.length;
    final n = last ? null : _queue[_i + 1];
    _phase.value = Answered(
      (_i + 1) / _queue.length,
      q: s.q,
      e: Explanation(
        grade: grade,
        xp: xp,
        combo: _combo,
        title: s.e.title,
        why: s.e.why,
        correct: c,
        options: s.e.options,
        evidence: s.e.evidence,
      ),
      nextScene: _topic == null && n != null && !n.retry && n.s.scene != s.scene ? data.scenes[n.s.scene].$1 : null,
      last: last,
    );
  }

  @override
  void next() {
    switch (_phase.value) {
      case Intro():
        _phase.value = _asking();
      case Answered(last: true):
        if (_topic == null) _b._finishDay();
        _phase.value = Finished(
          xpGained: _xp,
          firstTry: _firstTry,
          total: _queue.where((x) => !x.retry).length,
          bestCombo: _bestCombo,
          streak: _topic == null ? _b._streak : null,
          coinsGained: _topic == null ? _dayCoins : null,
          retryTomorrow: _missed.toList(),
        );
      case Answered():
        final scene = _queue[_i].s.scene;
        _i++;
        final n = _queue[_i];
        _phase.value = _topic == null && !n.retry && n.s.scene != scene ? _intro(n.s.scene) : _asking();
      case Asking() || Finished():
        return;
    }
  }

  @override
  void quit() {} // 답한 XP는 answer에서 이미 home에 들어갔다
}
