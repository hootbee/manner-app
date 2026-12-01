// 출석 코인과 꾸미기 장착 (ADR 0012 §2·§4·§6). 기록 집합만 받아 값을 돌려준다. 잔액(earned − spent)은 live/가 계산한다.
import 'engine.dart';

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

/// 보상판 칸 0~7. 연속 학습일 기준이라 하루 빠지면 1칸부터 다시 간다.
int board(Iterable<DayCompletion> done, DateTime today) {
  final s = streak(done, today);
  return s == 0 ? 0 : (s - 1) % 7 + 1;
}

/// 슬롯 → 아이템 id. 슬롯마다 equippedAt이 가장 늦은 기록, 같으면 id가 큰 것.
Map<String, String> equipped(Iterable<Equip> equips) {
  final last = <String, Equip>{};
  for (final e in equips) {
    final now = last[e.slot];
    final c = now == null ? 1 : e.equippedAt.compareTo(now.equippedAt);
    if (c > 0 || (c == 0 && e.id.compareTo(now!.id) > 0)) last[e.slot] = e;
  }
  return {for (final MapEntry(:key, :value) in last.entries) key: value.itemId};
}
