import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/main.dart';
import 'package:mannerfit/backend.dart';
import 'package:mannerfit/fake/fake_backend.dart';
import 'package:mannerfit/logged_backend.dart';
import 'package:mannerfit/screens/activity_screen.dart';
import 'package:mannerfit/screens/partner_selection_screen.dart';
import 'package:mannerfit/screens/topic_completion.dart';
import 'package:mannerfit/screens/wardrobe_screen.dart';
import 'package:mannerfit/screens/welcome_screen.dart';

// main.dart가 띄우는 앱 뿌리. 실제 앱처럼 FakeBackend가 아닌 Backend(LoggedBackend로 감싼 것)로도 첫 화면이 떠야 한다.
void main() {
  // 휴대폰 크기 화면. 기본 800×600에서는 아래쪽 버튼이 화면 밖이다.
  void phone(WidgetTester t) {
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
  }

  testWidgets('LoggedBackend로 감싸도 앱이 환영 화면으로 시작한다', (t) async {
    backend = LoggedBackend(FakeBackend.preset('guest'), log: (_) {});
    await t.pumpWidget(const MannersPrototype());
    await t.pump();
    expect(t.takeException(), isNull);
    expect(find.byType(WelcomeScreen), findsOneWidget);
  });

  testWidgets('스크롤이 끝에 닿아도 화면이 늘어나지 않는다', (t) async {
    phone(t);
    // 홈: 실제로 스크롤되는 화면. 환영 화면도 같은 앱 설정을 쓴다.
    backend = FakeBackend(partner: 'cat');
    await t.pumpWidget(const MannersPrototype(preview: false));
    await t.pump();
    expect(find.byType(Scrollable), findsWidgets);
    expect(find.byType(StretchingOverscrollIndicator), findsNothing);
    expect(find.byType(GlowingOverscrollIndicator), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('구글로 계속하기는 로그인하고 파트너 선택으로 간다', (t) async {
    final fake = FakeBackend.preset('guest');
    backend = fake;
    phone(t);
    await t.pumpWidget(const MannersPrototype(preview: false));
    // 환영 화면은 그림을 읽은 뒤 등장 애니메이션이 끝나야 버튼을 받는다.
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 1800));
    await t.tap(find.text('구글로 계속하기'));
    for (
      var i = 0;
      i < 20 && find.byType(PartnerSelectionScreen).evaluate().isEmpty;
      i++
    ) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(fake.account.value, isNotNull);
    expect(find.byType(PartnerSelectionScreen), findsOneWidget);
  });

  testWidgets('로그인이 실패하면 환영 화면에 남고 알린다', (t) async {
    backend = FakeBackend.preset('signInFails');
    phone(t);
    await t.pumpWidget(const MannersPrototype(preview: false));
    // 환영 화면은 그림을 읽은 뒤 등장 애니메이션이 끝나야 버튼을 받는다.
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 1800));
    await t.tap(find.text('구글로 계속하기'));
    for (var i = 0; i < 20 && find.byType(SnackBar).evaluate().isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('로그인하지 못했어요. 다시 시도해 주세요.'), findsOneWidget);
    expect(find.byType(PartnerSelectionScreen), findsNothing);
  });

  testWidgets('구글 로그인 중 오프라인이면 인터넷 연결을 알린다', (t) async {
    backend = FakeBackend(online: false);
    phone(t);
    await t.pumpWidget(const MannersPrototype(preview: false));
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 1800));
    await t.tap(find.text('구글로 계속하기'));
    for (var i = 0; i < 20 && find.byType(SnackBar).evaluate().isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('인터넷에 연결되지 않았어요.'), findsOneWidget);
    expect(find.byType(PartnerSelectionScreen), findsNothing);
  });

  // ADR 0011 §4: 주제 완료 보상은 들이지 않는다. 활동·옷장 미리보기 값(고정 연속일, 코인)도
  // Backend에 연결하기 전까지 실제 앱에 내보내지 않는다.
  testWidgets('실제 앱은 미리보기 보상·활동·옷장 값을 연결하지 않는다', (t) async {
    backend = LoggedBackend(FakeBackend.preset('guest'), log: (_) {});
    await t.pumpWidget(const MannersPrototype(preview: false));
    await t.pump();
    final c = t.element(find.byType(WelcomeScreen));
    expect(TopicCompletionBinding.of(c), isNull);
    expect(ActivityBinding.maybeOf(c), isNull);
    expect(WardrobeBinding.maybeOf(c), isNull);
  });

  testWidgets('체험 앱은 미리보기 값을 그대로 연결한다', (t) async {
    backend = FakeBackend.preset('guest');
    await t.pumpWidget(const MannersPrototype());
    await t.pump();
    final c = t.element(find.byType(WelcomeScreen));
    expect(TopicCompletionBinding.of(c), isNotNull);
    expect(ActivityBinding.maybeOf(c), isNotNull);
    expect(WardrobeBinding.maybeOf(c), isNotNull);
  });
}
