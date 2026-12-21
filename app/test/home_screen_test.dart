import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mannerfit/backend.dart';
import 'package:mannerfit/fake/fake_backend.dart';
import 'package:mannerfit/screens/home_screen.dart';
import 'package:mannerfit/screens/partner_selection_screen.dart';

void main() {
  Future<void> mount(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: const HomeScreen(partner: MannerPartner.dog),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('signed in: name, streak, level and XP come from backend', (
    tester,
  ) async {
    final fake = FakeBackend(
      account: const Account(name: '지수', email: 'jisu@example.com'),
      streak: 3,
    )..setPreviewTopicXp(250); // 레벨 3, 총 250 XP
    backend = fake;
    await mount(tester);
    expect(find.text('안녕하세요, 지수님!'), findsOneWidget);
    expect(find.text('3일 연속 학습'), findsOneWidget);
    expect(find.text('Lv. 3'), findsOneWidget);
    expect(find.text('250 XP'), findsOneWidget);

    fake.setPreviewTopicXp(320);
    await tester.pump();
    expect(find.text('Lv. 4'), findsOneWidget);
    expect(find.text('320 XP'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('guest: plain greeting, then name after sign-in', (tester) async {
    final fake = FakeBackend(delay: Duration.zero);
    backend = fake;
    await mount(tester);
    expect(find.text('안녕하세요!'), findsOneWidget);
    expect(find.textContaining('준님'), findsNothing);
    expect(find.text('0일 연속 학습'), findsOneWidget);
    expect(find.text('Lv. 1'), findsOneWidget);
    expect(find.text('0 XP'), findsOneWidget);

    await tester.runAsync(fake.signIn);
    await tester.pump();
    expect(find.text('안녕하세요, 김매너님!'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
