import 'package:flutter/material.dart';

import '../backend.dart';
import 'partner_selection_screen.dart';
import 'welcome_screen.dart';

/// 환영 화면과 그 뒤 흐름(ADR 0014 §3). 앱 시작(main.dart)과 로그아웃·탈퇴 뒤(설정)가 같이 쓴다.
class WelcomeRoute extends StatelessWidget {
  const WelcomeRoute({super.key, required this.preview});
  final bool preview;

  void _toPartner(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PartnerSelectionScreen(preview: preview),
    ),
  );

  Future<void> _google(BuildContext context) async {
    final r = await backend.signIn();
    if (!context.mounted) return;
    if (r == SignInResult.ok) return _toPartner(context);
    if (r == SignInResult.cancelled) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          r == SignInResult.offline
              ? '인터넷에 연결되지 않았어요.'
              : '로그인하지 못했어요. 다시 시도해 주세요.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => WelcomeScreen(
    onStart: () => _toPartner(context),
    onGoogle: () => _google(context),
  );
}
