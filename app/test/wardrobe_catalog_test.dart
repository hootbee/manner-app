// ADR 0012 §7: 꾸미기 카탈로그. 구매·장착 기록이 id를 가리킨다.
import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/content/wardrobe.dart';

void main() {
  test('id는 모두 다르고 데일리 id 형식이다', () {
    final ids = [for (final i in wardrobe) i.id];
    expect(ids.toSet(), hasLength(ids.length));
    for (final id in ids) {
      expect(id, matches(RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$')));
      expect(id.length, lessThanOrEqualTo(40), reason: id);
    }
  });

  test('slot은 slots 안에 있고, 이름이 있고, 가격은 0 이상이다', () {
    for (final i in wardrobe) {
      expect(slots, contains(i.slot), reason: i.id);
      expect(i.name.trim(), isNotEmpty, reason: i.id);
      expect(i.price, greaterThanOrEqualTo(0), reason: i.id);
    }
  });

  test('슬롯마다 가격 0 아이템이 정확히 하나다', () {
    for (final s in slots) {
      expect(wardrobe.where((i) => i.slot == s && i.price == 0), hasLength(1), reason: s);
    }
  });
}
