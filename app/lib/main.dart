import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'backend.dart';
import 'fake/fake_backend.dart';
import 'fake/preview_topic_completion.dart';
import 'fake/topic_reward_storage.dart';
import 'firebase_options.dart';
import 'live/live_backend.dart';
import 'logged_backend.dart';
import 'screens/activity_preview.dart';
import 'screens/activity_screen.dart';
import 'screens/common_result_popup.dart';
import 'screens/home_screen.dart';
import 'screens/lesson_result_audio.dart';
import 'screens/partner_selection_screen.dart';
import 'screens/topic_completion.dart';
import 'screens/transport_progress.dart';
import 'screens/wardrobe_preview.dart';
import 'screens/wardrobe_screen.dart';
import 'screens/welcome_screen.dart';

// ADR 0002 §3. FAKE를 주면 가짜(묶음 이름은 FakeBackend.preset), 아니면 실제. 릴리스는 항상 실제다.
const fake = String.fromEnvironment('FAKE');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  ); // ADR 0006 §2
  // ADR 0007 §1: 잡지 않은 오류는 fatal. LiveBackend.start()보다 먼저 건다.
  final crashlytics = FirebaseCrashlytics.instance;
  // Crashlytics로 가는 스택은 모두 trimStack을 지난다(ADR 0007 §1 "스택은 앞 50줄만 보낸다").
  FlutterError.onError = (details) => crashlytics.recordFlutterFatalError(
    details.copyWith(stack: trimStack(details.stack)),
  );
  PlatformDispatcher.instance.onError = (error, stack) {
    crashlytics.recordError(error, trimStack(stack), fatal: true);
    return true;
  };
  final inner = (kReleaseMode || fake.isEmpty)
      ? await LiveBackend.start(
          report: (e, s) => crashlytics.recordError(e, trimStack(s)),
        ) // ADR 0007 §3: 잡은 실패는 non-fatal(fatal을 쓰지 않는다)
      : FakeBackend.preset(fake);
  backend = LoggedBackend(
    inner,
    log: crashlytics.log,
  ); // ADR 0007 §4: 가짜도 언제나 감싼다
  await prepareApp();
  runApp(
    ResultPopupAudioScope(
      play: playBundledResultSound,
      child: const MannersPrototype(preview: false),
    ),
  );
}

/// ADR 0007 §1. Crashlytics는 깊은 스택(812줄)을 받고도 이슈로 만들지 않았다. 앞 50줄만 보낸다.
/// 스택이 없으면 플러그인처럼 지금 스택을 쓰되, 그것도 깊을 수 있어 같이 자른다.
StackTrace trimStack(StackTrace? stack) {
  final text = stack?.toString() ?? '';
  final lines = (text.isEmpty ? StackTrace.current.toString() : text).split(
    '\n',
  );
  return StackTrace.fromString(lines.take(50).join('\n'));
}

// 앱 화면 뿌리. main_prototype.dart(가짜 데이터)도 같이 쓴다.
/// 화면을 띄우기 전 준비. 상태 표시줄 색과 대중교통 진행 기록을 읽는다.
Future<void> prepareApp() async {
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFFF8F8F8),
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );
  await TransportProgress.instance.load();
}

class MannersPrototype extends StatefulWidget {
  const MannersPrototype({super.key, this.preview = true});

  /// true면 화면에 미리보기 표시를 한다. 실제 앱(main.dart)은 false.
  final bool preview;
  @override
  State<MannersPrototype> createState() => _MannersPrototypeState();
}

class _MannersPrototypeState extends State<MannersPrototype> {
  final _wardrobe = WardrobePreview();
  final _activity = ActivityPreview();
  PreviewTopicCompletion? _topicRewards;

  // ADR 0014 §3. 시작할 때 한 번만 읽는다. MaterialApp은 다시 그릴 때 home을 다시 읽어
  // 맨 아래 경로를 바꾸므로(테스트로 확인) build에서 읽지 않는다.
  late final _partner = MannerPartner.values.asNameMap()[backend.partner.value];
  @override
  void initState() {
    super.initState();
    // ADR 0011 §4: 주제 완료 보상은 실제 앱에 들이지 않는다. 체험 앱(main_prototype.dart)에서만 쓴다.
    if (!widget.preview) return;
    final b = backend;
    final rewards = _topicRewards = PreviewTopicCompletion(
      userId: 'prototype:${b.account.value?.email ?? 'guest'}',
      read: readTopicRewards,
      write: writeTopicRewards,
      applyTotal: b is FakeBackend ? b.setPreviewTopicXp : (_) {},
      profile: () {
        final h = b.home.value;
        // FakeBackend's existing 100-XP level policy. Live supplies its own snapshots.
        return CompletionProfile(
          totalXp: h.xp,
          level: h.level,
          levelXp: (h.levelProgress * 100).round(),
          levelMax: 100,
        );
      },
    );
    unawaited(
      rewards.restore().catchError((Object error) {
        debugPrint('Prototype reward restore failed: $error');
      }),
    );
  }

  @override
  void dispose() {
    _wardrobe.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = MaterialApp(
      title: '매너스',
      debugShowCheckedModeBanner: false,
      builder: (context, child) {
        // Desktop browsers preview the same 360 x 780 mobile canvas.
        final page = kIsWeb
            ? Center(child: SizedBox(width: 360, height: 780, child: child))
            : child!;
        // ponytail: 활동·옷장은 아직 미리보기 값뿐이라 실제 앱에서는 빼 둔다(화면은 binding이 없으면 숨기거나 준비 중으로 보인다). Backend에 연결할 때 여기서 넣는다.
        if (!widget.preview) return page;
        return ActivityBinding(
          days: _activity.days,
          today: _activity.today,
          attendanceStreak: 4,
          learningStreak: 7,
          totalLearningDays: 12,
          totalProblems: 48,
          rewardDay: 4,
          rewardCoins: 30,
          claimAutomaticPopup: _activity.claimAutomaticPopup,
          child: WardrobeBinding(
            state: _wardrobe.state,
            catalog: WardrobePreview.catalog,
            purchase: _wardrobe.purchase,
            equip: _wardrobe.equip,
            child: page,
          ),
        );
      },
      theme: ThemeData(
        brightness: Brightness.light,
        scaffoldBackgroundColor: const Color(0xFFF8F8F8),
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF191D1A)),
        fontFamily: 'Pretendard',
        splashFactory: InkRipple.splashFactory,
      ),
      home: switch (_partner) {
        final p? => HomeScreen(partner: p, preview: widget.preview),
        null => _WelcomeRoute(preview: widget.preview),
      },
    );
    final rewards = _topicRewards;
    return rewards == null
        ? app
        : TopicCompletionBinding(gateway: rewards, child: app);
  }
}

class _WelcomeRoute extends StatelessWidget {
  const _WelcomeRoute({required this.preview});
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
