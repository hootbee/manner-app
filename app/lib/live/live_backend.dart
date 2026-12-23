// 화면 인터페이스의 실제 구현(ADR 0002 §1). 콘텐츠, 엔진, 저장소, 인증을 이어 붙이기만 한다.
// 홈과 스테이터스 값은 기록이 바뀔 때마다 기록 + 콘텐츠 + 오늘로 다시 계산한다(ADR 0004).
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Session;

import '../auth/auth.dart';
import '../auth/offline.dart';
import '../backend.dart';
import '../content/content.dart';
import '../content/wardrobe.dart' as catalog;
import '../engine/areas.dart' as engine;
import '../engine/challenges.dart' as engine;
import '../engine/coins.dart' as engine;
import '../engine/daily.dart' as engine;
import '../engine/engine.dart' as engine;
import '../engine/leitner.dart' as engine;
import '../engine/practice.dart' as engine;
import '../sync/store.dart';
import 'content_update.dart';
import 'question.dart';

/// 공개 식별자다. publishable 키는 RLS를 거치는 클라이언트용 키다. service role·secret 키는 앱에 넣지 않는다.
const supabaseUrl = 'https://zyjrygavqubomqgojavw.supabase.co';
const publishableKey = 'sb_publishable_EbqpO11yypaObh3k_vREFQ_XWUaEh3F';

/// 분석 이벤트 하나를 보낸다(ADR 0006 §2). 값은 String이나 int만 넣는다.
typedef LogEvent = void Function(String name, Map<String, Object> params);

class LiveBackend implements Backend {
  /// 테스트는 자기 저장소, 인증, 콘텐츠, 날짜를 넣는다. 앱은 [start]를 쓴다.
  LiveBackend({
    required Content content,
    required Store store,
    required Auth auth,
    required SupabaseClient client,
    DateTime Function() now = DateTime.now,
    required void Function(Object, StackTrace) report,
    required LogEvent log,
  })  : _content = content,
        _report = report,
        _log = log,
        _store = store,
        _auth = auth,
        _client = client,
        _now = now,
        _account = ValueNotifier(_accountOf(client.auth.currentUser)) {
    _refresh();
  }

  /// ADR 0003 §5, ADR 0005 §4: 콘텐츠 고르기 → 저장소 → 인증. 새 콘텐츠 받기와 시작 sync는 기다리지 않는다.
  /// [report]는 잡은 실패를 non-fatal로 보낸다(ADR 0007 §3). main.dart가 스택을 `trimStack`으로 자른 뒤 `recordError`로 보내는 람다를 넘긴다.
  static Future<LiveBackend> start({required void Function(Object, StackTrace) report}) async {
    await Supabase.initialize(url: supabaseUrl, publishableKey: publishableKey);
    final client = Supabase.instance.client;
    final dir = await getApplicationSupportDirectory();
    final content =
        pickContent(dir, parseContent(await rootBundle.loadString('assets/content.json')), report: report);
    final store = Store(File('${dir.path}/records.json'), client);
    final b = LiveBackend(
      content: content,
      store: store,
      client: client,
      auth: await Auth.google(client, clearLocal: store.clear, report: report),
      report: report,
      // 기다리지 않고 오류도 버린다. 빠진 이벤트는 받아들이고(ADR 0006 결과), 분석은 ADR 0007 §3 보고 대상이 아니다
      log: (name, params) => FirebaseAnalytics.instance.logEvent(name: name, parameters: params).ignore(),
    );
    unawaited(fetchContent(supabaseUrl, dir, content, report: report)); // 받은 것은 다음 시작부터 쓴다
    unawaited(b.sync());
    AppLifecycleListener(onResume: b.onResume);
    return b;
  }

  final Content _content;
  final Store _store;
  final Auth _auth;
  final SupabaseClient _client;
  final DateTime Function() _now;
  final void Function(Object, StackTrace) _report;
  final LogEvent _log;
  final _rng = Random();

  final _home = ValueNotifier(const Home(today: null, streak: 0, reviewsDue: 0, xp: 0, level: 1, levelProgress: 0, coins: 0));
  final _stats = ValueNotifier(const <AreaStat>[]);
  final _challenges = ValueNotifier(const Challenges(daily: [], weekly: [], achievements: [], todayXp: 0, weekXp: 0));
  final _topics = ValueNotifier(const <Topic>[]);
  final ValueNotifier<Account?> _account;
  final _online = ValueNotifier(true); // 게스트는 항상 true. 로그인하면 마지막 Supabase 요청이 서버에 닿았는가
  var _deleting = false;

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
  final _partner = ValueNotifier<String?>(null); // 생성자의 _refresh()가 Store에서 채운다
  /// ADR 0014: 기기 기록 파일에만 둔다. Store.clear(로그아웃·탈퇴) 뒤 _refresh()가 null로 돌린다.
  @override
  void choosePartner(String name) {
    _store.setPartner(name);
    _partner.value = _store.partner;
  }

  @override
  ValueListenable<Activity> get activity => _activity;
  final _activity = ValueNotifier(const Activity(days: [], board: 0));
  @override
  ValueListenable<Wardrobe> get wardrobe => _wardrobe;
  final _wardrobe = ValueNotifier(const Wardrobe(items: [], owned: {}, equipped: {}));
  /// ADR 0012 §8: 가진 아이템 → 잔액 → 구매 행 쓰기 순서로 본다.
  @override
  BuyResult buy(String itemId) {
    _refresh(); // sync나 로그아웃 도중에는 Store가 화면 값보다 새것이다
    if (_wardrobe.value.owned.contains(itemId)) return BuyResult.owned;
    final price = catalog.wardrobe.firstWhere((i) => i.id == itemId).price;
    if (_home.value.coins < price) return BuyResult.notEnough;
    _store.addPurchase(engine.Purchase(id: newId(), itemId: itemId, price: price));
    _refresh();
    _push('purchases');
    return BuyResult.ok;
  }

  @override
  void equip(String slot, String itemId) {
    _refresh(); // buy와 같다
    final w = _wardrobe.value;
    if (!w.owned.contains(itemId) || w.equipped[slot] == itemId) return;
    _store.addEquip(engine.Equip(id: newId(), slot: slot, itemId: itemId, equippedAt: _now()));
    _refresh();
    _push('equips');
  }

  /// 방금 쓴 테이블만 올리고 받는다. 실패는 무시한다. 다음 [sync]가 다시 하고 보고한다(ADR 0012 §5).
  void _push(String table) {
    if (!_deleting) _store.sync(table).then((_) => _refresh()).ignore();
  }

  void _refresh() {
    _partner.value = _store.partner;
    final today = _now(), attempts = _store.attempts, done = _store.dayCompletions, purchases = _store.purchases;
    final boxes = engine.boxes(_content, attempts);
    final pos = engine.dailyPosition(_content, done, today);
    final xp = engine.xp(attempts);
    _home.value = Home(
      today: pos == null
          ? null
          : DayCard(
              number: pos.number,
              title: pos.day['title'] as String,
              scenes: [for (final s in _scenes(pos.day)) _card(s)],
              doneToday: pos.doneToday,
              nextTitle: pos.doneToday ? (pos.next?['title'] as String?) : null,
            ),
      streak: engine.streak(done, today),
      reviewsDue: engine.reviewsDue(_content, boxes, today),
      xp: xp,
      level: engine.level(xp),
      levelProgress: engine.levelProgress(xp),
      coins: engine.earned(done) - engine.spent(purchases),
    );
    _stats.value = [for (final (area, value) in engine.areaStats(_content, attempts, boxes, today)) AreaStat(area, value)];
    final c = engine.challenges(_content, attempts, done, today);
    List<Mission> missions(List<engine.Row> rows) =>
        [for (final r in rows) Mission(MissionId.values.byName(r.id), r.value, r.goal, category: r.category)];
    _challenges.value = Challenges(
      daily: missions(c.daily),
      weekly: missions(c.weekly),
      achievements: missions(c.achievements),
      todayXp: c.todayXp,
      weekXp: c.weekXp,
    );
    _topics.value = [
      for (final t in engine.topics(_content, attempts))
        Topic(category: t.category, manner: t.manner, title: t.title, solved: t.solved, total: t.total),
    ];
    final problems = <DateTime, int>{};
    for (final a in attempts) {
      problems.update(engine.day(a.solvedOn), (n) => n + 1, ifAbsent: () => 1);
    }
    final attended = {for (final d in done) engine.day(d.completedOn)};
    _activity.value = Activity(
      days: [
        for (final d in {...problems.keys, ...attended}.toList()..sort())
          ActivityDay(date: d, problems: problems[d] ?? 0, attended: attended.contains(d)),
      ],
      board: engine.board(done, today),
    );
    // 카탈로그에 없는 구매는 쓴 코인에만 들어간다. 가지지 않은 장착은 빼서 기본 아이템으로 그리게 한다(ADR 0012 §4·§7).
    final bought = {for (final p in purchases) p.itemId};
    final owned = {for (final i in catalog.wardrobe) if (i.price == 0 || bought.contains(i.id)) i.id};
    _wardrobe.value = Wardrobe(
      items: _items,
      owned: owned,
      equipped: engine.equipped(_store.equips)..removeWhere((_, id) => !owned.contains(id)),
    );
  }

  @override
  Session startDaily() {
    final today = _now(), attempts = _store.attempts;
    final pos = engine.dailyPosition(_content, _store.dayCompletions, today);
    if (pos == null || pos.doneToday) throw StateError('준비된 하루가 없거나 오늘 이미 마쳤다');
    final plan = engine.planDay(_content, pos.day, attempts, engine.boxes(_content, attempts), today, _rng);
    _log('daily_start', {'day_id': pos.day['id'] as String});
    return _LiveSession(this, pos.day, plan);
  }

  /// 연습 세트(ADR 0013 §2): 하루가 없는 장면 하나짜리 세트. 시작·완료 이벤트는 보내지 않는다.
  @override
  Session startPractice(Topic topic) =>
      _LiveSession(this, null, [engine.planPractice(_content, topic.category, topic.manner, _store.attempts, _rng)]);

  /// 앱이 앞으로 올 때. sync가 끝나면 다시 계산하므로 자정을 넘겨 켜 둔 앱도 새 날짜로 보인다. 게스트는 요청을 보내지 않는다.
  void onResume() => unawaited(sync());

  /// 앱 시작, 세트 끝, 로그인 뒤에 부른다. 실패하면 다음 호출에서 다시 한다(ADR 0001 §3).
  /// 23503(다른 기기에서 탈퇴)이거나, 세션이 없는데 synced=true 행이 있으면(갱신 실패) 로컬을 지우고 로그아웃한다(ADR 0001 §5-5).
  Future<void> sync() async {
    if (_deleting) return; // ADR 0001 §5-2: 탈퇴 중에는 sync를 멈춘다
    Object? error;
    try {
      for (final t in tables) {
        await _store.sync(t);
      }
    } catch (e, s) {
      error = e;
      if (!isOffline(e)) _report(e, s); // 서버가 응답한 오류와 코드 버그(ADR 0007 §3)
    }
    _online.value = error == null || !isOffline(error); // 게스트는 요청을 보내지 않으므로 늘 true다
    final gone = error is PostgrestException && error.code == '23503';
    // 세션이 없는데 서버에서 온 행(synced=true)이 있으면 세션이 사라진 것이다. 게스트 행은 synced가 될 수 없다.
    final lost = _client.auth.currentUser == null && _store.hasSynced;
    if (lost) _report(StateError('session lost with synced rows'), StackTrace.current);
    if (gone || lost) {
      await _forget();
    } else {
      _account.value = _accountOf(_client.auth.currentUser); // 세션이 사라졌으면 게스트로 보인다
      _refresh();
    }
  }

  /// 로컬 기록·커서와 Supabase 세션을 지우고(`Store.clear`) Google에서도 로그아웃한다.
  Future<void> _forget() async {
    await _store.clear();
    await _auth.signOut();
    _account.value = null;
    _online.value = true;
    _refresh();
  }

  @override
  Future<SignInResult> signIn() async {
    final r = await _auth.signIn();
    if (r == SignInStatus.ok) {
      _account.value = _accountOf(_client.auth.currentUser);
      _log('login', {'method': 'google'});
      await sync(); // 게스트 기록을 올리고 다른 기기 기록을 받는다(ADR 0001 §3)
    }
    return SignInResult.values.byName(r.name);
  }

  /// ADR 0005 §4: sync → 못 올린 행이 있으면 확인 → Store.clear → Google 로그아웃.
  @override
  Future<SignOutResult> signOut({bool discardUnsynced = false}) async {
    await sync();
    if (_store.unsynced > 0 && !discardUnsynced) return WouldLose(_store.unsynced);
    await _forget();
    return const SignedOut();
  }

  /// ADR 0001 §5-2~4. 로컬을 지울지는 auth/가 정한다(clearLocal = Store.clear).
  @override
  Future<DeleteResult> deleteAccount() async {
    _deleting = true;
    final DeleteStatus r;
    try {
      r = await _auth.deleteAccount();
    } finally {
      _deleting = false;
    }
    _account.value = _accountOf(_client.auth.currentUser);
    _online.value = r != DeleteStatus.offline;
    _refresh();
    return DeleteResult.values.byName(r.name);
  }
}

Account? _accountOf(User? u) => u == null
    ? null
    : Account(name: (u.userMetadata?['full_name'] ?? u.userMetadata?['name'] ?? '') as String, email: u.email ?? '');

final _items = [for (final i in catalog.wardrobe) Item(id: i.id, slot: i.slot, name: i.name, price: i.price)];

List<Json> _scenes(Json day) => (day['scenes'] as List).cast<Json>();

SceneCard _card(Json s) => SceneCard(time: s['time'] as String, title: s['title'] as String, short: s['short'] as String);

/// 세트 하나. best가 아닌 문제는 같은 문제를 맨 뒤에 retry로 다시 넣는다(ADR 0004 §4).
/// 답은 로컬 기록을 쓴 뒤에 Answered를 낸다. 데일리는 마지막 next에서 하루 완료를 쓰고 Finished를 낸다.
/// day가 null이면 연습 세트다(ADR 0013 §3): 장면이 하나라 Intro가 없고, 하루 완료와 daily_* 이벤트를 쓰지 않으며 streak은 null.
class _LiveSession implements Session {
  _LiveSession(this._b, this._day, List<List<String>> plan) {
    for (final (i, ids) in plan.indexed) {
      for (final id in ids) {
        _queue.add((shown: Shown(_b._content, id, _b._rng), scene: i, retry: false));
      }
    }
    _total = _queue.length;
  }

  final LiveBackend _b;
  final Json? _day;
  final _queue = <({Shown shown, int scene, bool retry})>[];
  late final int _total;
  var _i = 0;
  int _combo = 0, _bestCombo = 0, _firstTry = 0;
  final _attempts = <engine.Attempt>[]; // 이 세트의 기록. retryTomorrow에 쓴다

  late final _phase = ValueNotifier<Phase>(_day == null ? _asking() : _intro(0));
  @override
  ValueListenable<Phase> get phase => _phase;

  Intro _intro(int scene) => Intro(_i / _queue.length,
      dayTitle: _day!['title'] as String, intro: _scenes(_day)[scene]['intro'] as String, scene: _card(_scenes(_day)[scene]));

  Asking _asking() => Asking(_i / _queue.length, q: _queue[_i].shown.q, retry: _queue[_i].retry);

  @override
  void answer(Answer a) {
    if (_phase.value is! Asking) return;
    final (:shown, :scene, :retry) = _queue[_i];
    final grade = shown.grade(a);
    final g = engine.Grade.values.byName(grade.name);
    final attempt = engine.Attempt(id: newId(), scenarioId: shown.id, grade: g, solvedOn: _b._now());
    _b._store.addAttempt(attempt); // 파일에 쓰고 돌아온다
    _b._refresh();
    _attempts.add(attempt);
    _b._log('answer', {'scenario_id': shown.id, 'grade': grade.name, 'retry': retry ? 1 : 0});

    _combo = grade == Grade.best ? _combo + 1 : 0;
    _bestCombo = max(_bestCombo, _combo);
    if (!retry && grade == Grade.best) _firstTry++;
    if (grade != Grade.best) _queue.add((shown: shown, scene: scene, retry: true));

    final last = _i + 1 == _queue.length;
    final n = last ? null : _queue[_i + 1];
    _phase.value = Answered(
      (_i + 1) / _queue.length,
      q: shown.q,
      e: shown.explain(grade, g.xp, _combo),
      nextScene: n != null && !n.retry && n.scene != scene ? _card(_scenes(_day!)[n.scene]) : null,
      last: last,
    );
  }

  @override
  void next() {
    switch (_phase.value) {
      case Intro():
        _phase.value = _asking();
      case Answered(last: true):
        int? coinsGained;
        if (_day case final day?) {
          final before = engine.earned(_b._store.dayCompletions);
          _b._store.addDayCompletion(engine.DayCompletion(id: newId(), dayId: day['id'] as String, completedOn: _b._now()));
          coinsGained = engine.earned(_b._store.dayCompletions) - before;
          _b._log('daily_complete', {'day_id': day['id'] as String});
          _b._refresh();
        }
        _phase.value = Finished(
          xpGained: engine.xp(_attempts),
          firstTry: _firstTry,
          total: _total,
          bestCombo: _bestCombo,
          streak: _day == null ? null : _b._home.value.streak,
          coinsGained: coinsGained,
          retryTomorrow: engine.retryTomorrow(_b._content, _attempts),
        );
        unawaited(_b.sync());
      case Answered():
        final scene = _queue[_i].scene;
        _i++;
        final n = _queue[_i];
        _phase.value = !n.retry && n.scene != scene ? _intro(n.scene) : _asking();
      case Asking() || Finished():
        return;
    }
  }

  /// 중간 저장 없음. 답한 기록은 answer에서 이미 썼다.
  /// scene은 지금 문제가 처음 나온 장면(1부터). Intro에서는 _i가 이미 그 장면의 첫 문제다(ADR 0006 §1).
  /// Finished 뒤에는 세트를 버리므로 보내지 않는다(ADR 0002, ADR 0006 결과 "받아들여진 호출에서만").
  @override
  void quit() {
    if (_phase.value is! Finished && _day != null) {
      _b._log('daily_quit', {'day_id': _day['id'] as String, 'scene': _queue[_i].scene + 1});
    }
    unawaited(_b.sync());
  }
}
