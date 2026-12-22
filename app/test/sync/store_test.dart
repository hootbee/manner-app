// ADR 0005 §5: Supabase 없이 늘 도는 저장소 테스트.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mannerfit/engine/engine.dart';
import 'package:mannerfit/sync/store.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('newId() 1,000개는 모두 UUID v4 형식이고 서로 다르다', () {
    final v4 = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');
    final ids = List.generate(1000, (_) => newId());
    expect(ids.where((id) => !v4.hasMatch(id)), isEmpty);
    expect(ids.toSet(), hasLength(1000));
  });

  late Directory dir;
  late File file;
  // 닿지 않는 주소. 요청을 보내면 예외가 난다.
  final offline = SupabaseClient('http://127.0.0.1:1', 'x');
  final a = Attempt(id: newId(), scenarioId: 'A-sidewalk~partner.right', grade: Grade.ok, solvedOn: DateTime(2026, 10, 27, 23, 59));
  final d = DayCompletion(id: newId(), dayId: 'day-01', completedOn: DateTime(2026, 10, 26, 8));

  final p = Purchase(id: newId(), itemId: 'hat-beret', price: 80);
  final e = Equip(id: newId(), slot: 'mongmong:hat', itemId: 'hat-beret', equippedAt: DateTime(2026, 12, 23, 9, 30, 15, 123, 456));

  setUp(() {
    dir = Directory.systemTemp.createTempSync('store_test');
    file = File('${dir.path}/records.json');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('파일이 없으면 빈 저장소다', () {
    final s = Store(file, offline);
    expect(s.attempts, isEmpty);
    expect(s.dayCompletions, isEmpty);
    expect(s.purchases, isEmpty);
    expect(s.equips, isEmpty);
    expect(s.unsynced, 0);
  });

  test('같은 id로 addAttempt를 두 번 하면 attempts 1개, unsynced 1', () {
    final s = Store(file, offline);
    s.addAttempt(a);
    s.addAttempt(Attempt(id: a.id, scenarioId: 'other', grade: Grade.best, solvedOn: DateTime(2026, 11, 1)));
    expect(s.attempts, hasLength(1));
    expect(s.attempts.single.scenarioId, a.scenarioId);
    expect(s.unsynced, 1);
  });

  test('같은 id로 addDayCompletion을 두 번 하면 1개', () {
    final s = Store(file, offline);
    s.addDayCompletion(d);
    s.addDayCompletion(d);
    expect(s.dayCompletions, hasLength(1));
    expect(s.unsynced, 1);
  });

  test('같은 파일로 새 Store를 열면 같은 기록이 나온다(날짜는 연월일만)', () {
    Store(file, offline)
      ..addAttempt(a)
      ..addDayCompletion(d);
    final s = Store(file, offline);
    final got = s.attempts.single;
    expect([got.id, got.scenarioId, got.grade, day(got.solvedOn)], [a.id, a.scenarioId, a.grade, DateTime.utc(2026, 10, 27)]);
    final gotD = s.dayCompletions.single;
    expect([gotD.id, gotD.dayId, day(gotD.completedOn)], [d.id, d.dayId, DateTime.utc(2026, 10, 26)]);
    expect(s.unsynced, 2);
  });

  group('꾸미기 기록 (ADR 0012 §5)', () {
    test('같은 id로 addPurchase를 두 번 하면 1개, unsynced 1', () {
      final s = Store(file, offline)
        ..addPurchase(p)
        ..addPurchase(Purchase(id: p.id, itemId: 'hat-cap', price: 0));
      expect([for (final x in s.purchases) (x.id, x.itemId, x.price)], [(p.id, 'hat-beret', 80)]);
      expect(s.unsynced, 1);
    });

    test('같은 id로 addEquip을 두 번 하면 1개, unsynced 1', () {
      final s = Store(file, offline)
        ..addEquip(e)
        ..addEquip(Equip(id: e.id, slot: 'other', itemId: 'hat-cap', equippedAt: DateTime(2027)));
      expect([for (final x in s.equips) (x.id, x.slot, x.itemId)], [(e.id, 'mongmong:hat', 'hat-beret')]);
      expect(s.unsynced, 1);
    });

    test('같은 파일로 새 Store를 열면 같은 기록이고 equippedAt이 마이크로초까지 같다', () {
      Store(file, offline)
        ..addPurchase(p)
        ..addEquip(e);
      final s = Store(file, offline);
      expect([for (final x in s.purchases) (x.id, x.itemId, x.price)], [(p.id, p.itemId, p.price)]);
      expect(s.equips.single.equippedAt.isAtSameMomentAs(e.equippedAt), isTrue);
      expect((s.equips.single.id, s.equips.single.slot, s.equips.single.itemId), (e.id, e.slot, e.itemId));
      expect(s.unsynced, 2);
    });

    test('equipped_at은 Z로 끝나는 UTC 문자열로 저장한다', () {
      Store(file, offline).addEquip(e);
      final row = (jsonDecode(file.readAsStringSync())['equips'] as List).single as Map;
      expect(row['equipped_at'], e.equippedAt.toUtc().toIso8601String());
      expect(row['equipped_at'], endsWith('Z'));
    });
  });

  test('records.json.tmp가 남아 있어도 records.json을 읽는다', () {
    Store(file, offline).addAttempt(a);
    File('${file.path}.tmp').writeAsStringSync('{"attempts": [{"id": "반쯤 쓰다 죽음');
    final s = Store(file, offline);
    expect(s.attempts.single.id, a.id);
  });

  test('records.json을 읽지 못하면 예외를 던진다(지우고 새로 시작하지 않는다)', () {
    file.writeAsStringSync('{"attempts": [');
    expect(() => Store(file, offline), throwsA(isA<FormatException>()));
    expect(file.readAsStringSync(), '{"attempts": [');
  });

  test('로그인 전 sync는 요청 없이 끝나고 unsynced가 그대로다', () async {
    final s = Store(file, offline)..addAttempt(a);
    await s.sync('attempts');
    expect(s.unsynced, 1);
  });

  group('파트너 (ADR 0014)', () {
    test('setPartner 뒤 같은 파일로 새 Store를 열면 partner가 남아 있다', () {
      Store(file, offline).setPartner('cat');
      expect(Store(file, offline).partner, 'cat');
    });

    test('clear() 뒤 partner가 null이고 새 Store도 null이다', () async {
      final s = Store(file, offline)..setPartner('cat');
      await s.clear();
      expect(s.partner, isNull);
      expect(Store(file, offline).partner, isNull);
    });

    test('partner 키가 없는 기존 형식 파일은 null이다', () {
      file.writeAsStringSync('{"attempts": [], "cursors": {}}');
      expect(Store(file, offline).partner, isNull);
    });

    test('"partner": 123이면 null이다', () {
      file.writeAsStringSync('{"partner": 123}');
      expect(Store(file, offline).partner, isNull);
    });

    test('setPartner 뒤 unsynced는 그대로이고 push 요청에 partner가 없다', () async {
      final bodies = <String>[];
      final client = SupabaseClient(
        'http://sb.test',
        'anon',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((r) async {
          if (r.method == 'POST') bodies.add(r.body);
          final res = r.method == 'GET'
              ? http.Response('[]', 200, headers: {'content-type': 'application/json'})
              : http.Response('', 201);
          return http.Response.bytes(res.bodyBytes, res.statusCode, headers: res.headers, request: r); // postgrest는 응답의 request를 읽는다
        }),
      );
      await client.auth.recoverSession(jsonEncode({
        'access_token': 't',
        'token_type': 'bearer',
        'expires_in': 3600,
        'refresh_token': 'r',
        'user': {'id': 'u1', 'aud': 'authenticated', 'created_at': '2026-10-27T00:00:00Z', 'app_metadata': {}, 'user_metadata': {}},
      }));
      final s = Store(file, client)..addAttempt(a);
      s.setPartner('cat');
      expect(s.unsynced, 1);
      for (final t in tables) {
        await s.sync(t);
      }
      expect(bodies, hasLength(1));
      final rows = (jsonDecode(bodies.single) as List).cast<Map<String, dynamic>>();
      expect(rows.single.keys, unorderedEquals(['id', 'scenario_id', 'grade', 'solved_on'])); // partner 키 없음
      expect(rows.single['id'], a.id);
      await client.dispose();
    });
  });
}
