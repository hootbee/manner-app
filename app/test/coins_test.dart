// ADR 0012 §2·§4·§6: 번 코인, 쓴 코인, 보상판, 지금 장착은 기록 집합만으로 계산한다.
import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/engine/coins.dart';
import 'package:mannerfit/engine/engine.dart';

DateTime d(int day) => DateTime.utc(2026, 11, day);

/// 11월 [days]에 데일리를 마친 기록.
List<DayCompletion> done(Iterable<int> days) =>
    [for (final x in days) DayCompletion(id: '$x', dayId: 'day-01', completedOn: d(x))];

Iterable<int> range(int from, int to) => [for (var i = from; i <= to; i++) i];

Equip e(String id, String slot, String item, int minute) =>
    Equip(id: id, slot: slot, itemId: item, equippedAt: DateTime.utc(2026, 11, 1, 9, minute));

void main() {
  group('earned', () {
    test('기록이 없으면 0', () => expect(earned([]), 0));
    test('6일 연속은 60', () => expect(earned(done(range(1, 6))), 60));
    test('7일 연속은 90 (7째 날 30)', () => expect(earned(done(range(1, 7))), 90));
    test('8일 연속은 100', () => expect(earned(done(range(1, 8))), 100));
    test('7째 날이 빠지면 보너스가 없다: 11-01~06과 11-08은 70', () {
      expect(earned(done([...range(1, 6), 8])), 70);
    });
    test('끊긴 연속은 따로 센다: 11-01~05와 11-07~13은 140', () {
      expect(earned(done([...range(1, 5), ...range(7, 13)])), 140);
    });
    test('14일 연속은 180 (7째·14째 날 보너스)', () => expect(earned(done(range(1, 14))), 180));
    test('같은 날 기록 둘은 하루다', () {
      expect(earned([...done([1]), DayCompletion(id: 'x', dayId: 'day-02', completedOn: DateTime.utc(2026, 11, 1, 23))]), 10);
    });
    test('빠진 날이 나중에 들어와도 줄지 않는다: 70에 11-04를 더하면 100', () {
      final before = done([...range(1, 3), ...range(5, 8)]);
      expect(earned(before), 70);
      expect(earned([...before, ...done([4])]), 100);
    });
    test('순서를 섞어도 같다', () => expect(earned(done([7, 1, 3, 2, 6, 5, 4])), 90));
  });

  group('board', () {
    test('11-01~07을 하고 오늘이 11-07이면 7칸', () => expect(board(done(range(1, 7)), d(7)), 7));
    test('오늘 11-08에 아직 안 했으면 어제까지의 7칸', () => expect(board(done(range(1, 7)), d(8)), 7));
    test('8일째를 하면 1칸부터 다시', () => expect(board(done(range(1, 8)), d(8)), 1));
    test('하루 빠지면 1칸부터: 11-07을 빼고 오늘 11-08', () {
      expect(board(done([...range(1, 6), 8]), d(8)), 1);
    });
    test('마지막 출석이 11-08이고 오늘이 11-10이면 0칸', () => expect(board(done(range(1, 8)), d(10)), 0));
  });

  test('spent는 산 가격의 합', () {
    expect(spent(const [Purchase(id: 'a', itemId: 'hat', price: 80), Purchase(id: 'b', itemId: 'tie', price: 50)]), 130);
  });

  group('equipped', () {
    test('같은 슬롯은 장착 시각이 늦은 기록이 이긴다', () {
      expect(equipped([e('1', 'hat', 'red', 2), e('2', 'hat', 'blue', 1), e('3', 'tie', 'dots', 0)]),
          {'hat': 'red', 'tie': 'dots'});
    });
    test('시각이 같으면 id가 큰 기록이다', () {
      expect(equipped([e('a', 'hat', 'red', 1), e('b', 'hat', 'blue', 1)]), {'hat': 'blue'});
    });
    test('넣는 순서와 상관없다', () {
      final rows = [e('a', 'hat', 'red', 1), e('b', 'hat', 'blue', 1), e('c', 'hat', 'green', 0)];
      expect(equipped(rows.reversed), equipped(rows));
    });
    test('기록이 없으면 빈 맵', () => expect(equipped([]), isEmpty));
  });
}
