import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/backend.dart';
import 'package:mannerfit/fake/fake_backend.dart';
import 'package:mannerfit/screens/partner_selection_screen.dart';
import 'package:mannerfit/screens/settings_screen.dart';
import 'package:mannerfit/screens/welcome_screen.dart';

class PendingDelete extends FakeBackend {
  PendingDelete()
    : super(
        account: const Account(name: 'test', email: 'test@example.com'),
      );
  final result = Completer<DeleteResult>();
  int calls = 0;
  @override
  Future<DeleteResult> deleteAccount() {
    calls++;
    return result.future;
  }
}

/// ADR 0014 작업 5: 로그인했고 파트너를 고른 사용자. signIn 호출 수를 센다.
class SignedInWithPartner extends FakeBackend {
  SignedInWithPartner()
    : super(
        account: const Account(name: 'test', email: 'test@example.com'),
        partner: 'dog',
      );
  int signIns = 0;
  @override
  Future<SignInResult> signIn() {
    signIns++;
    return super.signIn();
  }
}

void main() {
  setUp(() => backend = FakeBackend.preset('signedIn'));
  Future<void> mount(WidgetTester tester, {bool coins = false}) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(home: SettingsScreen(includeWardrobeCoins: coins)),
    );
  }

  Future<void> confirmDelete(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const Key('delete-account')));
    await tester.tap(find.byKey(const Key('delete-account')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('탈퇴하기'));
    await tester.pump();
  }

  testWidgets('guest hides account actions and notifications are disabled', (
    tester,
  ) async {
    backend = FakeBackend();
    await mount(tester);
    expect(find.byKey(const Key('delete-account')), findsNothing);
    expect(find.byKey(const Key('sign-out')), findsNothing);
    expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);
    expect(find.text('캐릭터 변경'), findsNothing);
    expect(find.text('오류 제보'), findsNothing);
  });
  testWidgets('offline prevents deletion', (tester) async {
    backend = FakeBackend.preset('offline');
    await mount(tester);
    await tester.ensureVisible(find.byKey(const Key('delete-account')));
    expect(
      tester
          .widget<TextButton>(find.byKey(const Key('delete-account')))
          .onPressed,
      isNull,
    );
  });
  testWidgets('failed deletion keeps account and explains reauthentication', (
    tester,
  ) async {
    backend = FakeBackend.preset('deleteFails');
    await mount(tester);
    await confirmDelete(tester);
    await tester.pumpAndSettle();
    expect(backend.account.value, isNotNull);
    expect(find.text('다시 로그인한 뒤 탈퇴해 주세요'), findsOneWidget);
  });
  testWidgets('successful deletion clears account and previous routes', (
    tester,
  ) async {
    await mount(tester);
    expect(find.text('manner@example.com'), findsOneWidget);
    await confirmDelete(tester);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 3));
    expect(backend.account.value, isNull);
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.byType(SettingsScreen), findsNothing);
    expect(
      Navigator.of(tester.element(find.byType(WelcomeScreen))).canPop(),
      isFalse,
    );
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('pending deletion cannot be submitted twice', (tester) async {
    final pending = PendingDelete();
    backend = pending;
    await mount(tester);
    await confirmDelete(tester);
    await tester.pump();
    expect(pending.calls, 1);
    expect(
      tester
          .widget<TextButton>(find.byKey(const Key('delete-account')))
          .onPressed,
      isNull,
    );
    pending.result.complete(DeleteResult.failed);
    await tester.pumpAndSettle();
  });
  testWidgets('offline result after submission keeps account', (tester) async {
    final pending = PendingDelete();
    backend = pending;
    await mount(tester);
    await confirmDelete(tester);
    pending.result.complete(DeleteResult.offline);
    await tester.pumpAndSettle();
    expect(find.text('연결된 뒤 다시 눌러 주세요'), findsOneWidget);
    expect(backend.account.value, isNotNull);
  });
  testWidgets('signout warns about unsynced records; cancel keeps account', (
    tester,
  ) async {
    backend = FakeBackend.preset('wouldLose');
    await mount(tester);
    await tester.tap(find.byKey(const Key('sign-out')));
    await tester.pumpAndSettle();
    expect(find.text('기기에만 있는 기록 3개가 사라져요'), findsOneWidget);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(backend.account.value, isNotNull);
    await tester.tap(find.byKey(const Key('sign-out')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('로그아웃하기'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 3));
    expect(backend.account.value, isNull);
    expect(find.byType(WelcomeScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('개인정보 처리방침을 누르면 공개 페이지가 열린다(ADR 0001 §6, ADR 0008 G2-6)', (
    tester,
  ) async {
    final opened = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        home: SettingsScreen(
          openUrl: (url) async {
            opened.add(url);
            return true;
          },
        ),
      ),
    );
    await tester.ensureVisible(find.text('개인정보 처리방침'));
    await tester.tap(find.text('개인정보 처리방침'));
    await tester.pumpAndSettle();
    expect(opened, [Uri.parse('https://hootbee.github.io/manner-app/privacy/')]);
    expect(find.byType(SnackBar), findsNothing);
  });
  for (final (name, openUrl) in <(String, Future<bool> Function(Uri))>[
    ('false면', (_) async => false),
    ('던지면', (_) async => throw PlatformException(code: 'x')),
  ]) {
    testWidgets('처리방침 열기가 $name 안내를 띄운다', (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: SettingsScreen(openUrl: openUrl)),
      );
      await tester.ensureVisible(find.text('개인정보 처리방침'));
      await tester.tap(find.text('개인정보 처리방침'));
      await tester.pump();
      expect(find.text('페이지를 열지 못했어요. 잠시 후 다시 시도해 주세요.'), findsOneWidget);
    });
  }
  testWidgets('coin deletion wording is restricted to wardrobe preview', (
    tester,
  ) async {
    await mount(tester, coins: true);
    await tester.ensureVisible(find.byKey(const Key('delete-account')));
    await tester.tap(find.byKey(const Key('delete-account')));
    await tester.pumpAndSettle();
    expect(find.textContaining('보유한 코인'), findsOneWidget);
  });

  // ADR 0014 §3, 작업 5: 로그아웃·탈퇴 뒤 환영 화면은 main.dart와 같은 WelcomeRoute다.
  group('로그아웃·탈퇴 뒤 환영 화면', () {
    Future<SignedInWithPartner> mountPhone(WidgetTester t) async {
      final fake = SignedInWithPartner();
      backend = fake;
      t.view.physicalSize = const Size(1080, 2340);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(const MaterialApp(home: SettingsScreen()));
      return fake;
    }

    // 환영 화면은 그림을 읽은 뒤 등장 애니메이션이 끝나야 버튼을 받는다.
    Future<void> settleWelcome(WidgetTester t) async {
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(milliseconds: 600));
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 1800));
    }

    Future<void> google(WidgetTester t, SignedInWithPartner fake) async {
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(fake.partner.value, isNull);
      await t.ensureVisible(find.text('구글로 계속하기'));
      await t.tap(find.text('구글로 계속하기'));
      for (
        var i = 0;
        i < 20 && find.byType(PartnerSelectionScreen).evaluate().isEmpty;
        i++
      ) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(fake.signIns, 1);
      expect(find.byType(PartnerSelectionScreen), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    }

    testWidgets('로그아웃 뒤 구글로 계속하기는 로그인하고 파트너 고르기로 간다', (t) async {
      final fake = await mountPhone(t);
      await t.tap(find.byKey(const Key('sign-out')));
      await settleWelcome(t);
      await google(t, fake);
    });

    testWidgets('탈퇴 뒤 구글로 계속하기는 로그인하고 파트너 고르기로 간다', (t) async {
      final fake = await mountPhone(t);
      await confirmDelete(t);
      await settleWelcome(t);
      await google(t, fake);
    });
  });
}
