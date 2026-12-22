import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/backend.dart';
import 'package:mannerfit/fake/fake_backend.dart';
import 'package:mannerfit/screens/partner_growth_screen.dart';
import 'package:mannerfit/screens/partner_selection_screen.dart';

// 16:9 작은 화면(1080×1920 기기)에서도 아래 버튼은 스크롤 없이 보이고 눌려야 한다.
void main() {
  const screen = Size(360, 640);

  void small(WidgetTester t) {
    t.view.physicalSize = screen;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  void expectOnScreen(WidgetTester t, String label) {
    final rect = t.getRect(find.text(label));
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(screen.height));
  }

  testWidgets('파트너 선택 화면의 이 캐릭터로 시작하기가 스크롤 없이 보이고 눌린다', (t) async {
    small(t);
    final selected = <MannerPartner>[];
    await t.pumpWidget(
      MaterialApp(home: PartnerSelectionScreen(onConfirm: selected.add)),
    );
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await t.pump();
    expectOnScreen(t, '이 캐릭터로 시작하기');
    await t.tap(find.text('이 캐릭터로 시작하기'));
    expect(selected, [MannerPartner.dog]);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('성장 미리보기 화면의 이 파트너 선택하기가 스크롤 없이 보이고 눌린다', (t) async {
    small(t);
    final fake = FakeBackend();
    backend = fake;
    await t.pumpWidget(
      const MaterialApp(home: PartnerGrowthScreen(partner: MannerPartner.dog)),
    );
    await t.pump();
    expectOnScreen(t, '이 파트너 선택하기');
    await t.tap(find.text('이 파트너 선택하기'));
    expect(fake.partner.value, 'dog');
    await t.pumpWidget(const SizedBox());
  });
}
