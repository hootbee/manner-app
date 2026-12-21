import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/backend.dart';
import 'package:mannerfit/fake/fake_backend.dart';
import 'package:mannerfit/main.dart';
import 'package:mannerfit/screens/home_screen.dart';
import 'package:mannerfit/screens/partner_growth_screen.dart';
import 'package:mannerfit/screens/partner_selection_screen.dart';
import 'package:mannerfit/screens/welcome_screen.dart';

// ADR 0014 §3, 작업 4: 저장된 파트너가 있으면 홈에서, 없으면 환영 화면에서 시작한다.
void main() {
  void phone(WidgetTester t) {
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
  }

  // 환영 화면은 그림을 읽은 뒤 등장 애니메이션이 끝나야 버튼을 받는다.
  Future<void> start(WidgetTester t) async {
    await t.pumpWidget(const MannersPrototype(preview: false));
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 1800));
  }

  Future<void> tapAndSettle(WidgetTester t, String label) async {
    await t.ensureVisible(find.text(label));
    await t.tap(find.text(label));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
  }

  testWidgets('저장된 파트너가 없으면 환영 화면에서 시작한다', (t) async {
    backend = FakeBackend();
    phone(t);
    await start(t);
    expect(find.text('시작하기'), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('저장된 파트너가 cat이면 그 파트너로 홈에서 시작한다', (t) async {
    backend = FakeBackend(partner: 'cat');
    phone(t);
    await t.pumpWidget(const MannersPrototype(preview: false));
    await t.pump();
    expect(find.byType(WelcomeScreen), findsNothing);
    final home = t.widget<HomeScreen>(find.byType(HomeScreen));
    expect(home.partner, MannerPartner.cat);
    expect(home.preview, isFalse);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('MannerPartner 이름이 아니면 환영 화면에서 시작한다', (t) async {
    backend = FakeBackend(partner: 'rabbit');
    phone(t);
    await start(t);
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('이 파트너 선택하기를 누르면 파트너를 저장하고 홈으로 간다', (t) async {
    final fake = FakeBackend();
    backend = fake;
    phone(t);
    await start(t);
    await tapAndSettle(t, '시작하기');
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await t.pump();
    await tapAndSettle(t, '이 캐릭터로 시작하기'); // 기본 선택은 댕댕이
    expect(find.byType(PartnerGrowthScreen), findsOneWidget);
    await tapAndSettle(t, '이 파트너 선택하기');
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(fake.partner.value, 'dog');
    await t.pumpWidget(const SizedBox());
  });

  // ADR 0014 "확인하지 못한 것": home은 시작할 때 한 번만 고른다.
  // 앱이 떠 있는 동안 파트너가 바뀌고 앱 뿌리가 다시 그려져도 아래 환영 화면이 홈으로 바뀌지 않는다.
  testWidgets('떠 있는 동안 파트너가 저장돼도 시작 화면은 바뀌지 않는다', (t) async {
    final fake = FakeBackend();
    backend = fake;
    phone(t);
    await start(t);
    await tapAndSettle(t, '시작하기');
    expect(find.byType(PartnerSelectionScreen), findsOneWidget);
    fake.choosePartner('cat');
    // 같은 자리에 새 위젯 객체를 넣어 앱 뿌리의 build를 다시 부른다(const면 같은 객체라 건너뛴다).
    // ignore: prefer_const_constructors
    await t.pumpWidget(MannersPrototype(preview: false));
    await t.pump();
    expect(find.byType(PartnerSelectionScreen), findsOneWidget);
    await t.tap(find.byTooltip('뒤로 가기'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
    await t.pumpWidget(const SizedBox());
  });
}
