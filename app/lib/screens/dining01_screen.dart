import 'dining02_screen.dart';
import 'package:flutter/gestures.dart';
import 'transport_progress.dart';
import 'manners_lesson_progress.dart';
import 'result_feedback_overlay.dart';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dining01_state.dart';
import 'partner_selection_screen.dart';
import 'manners_learning_header.dart';
import 'manners_hint_bubble.dart';
import 'common_result_popup.dart';
import 'lesson_explanation_content.dart';
import 'lesson_explanation_screen.dart';
import 'topic_completion.dart';
import 'topic_completion_screen.dart';

const diningRoot = 'assets/dining01/';

class Dining01Screen extends StatefulWidget {
  const Dining01Screen({
    super.key,
    required this.partner,
    this.startWithApplication = false,
  });
  final MannerPartner partner;
  final bool startWithApplication;
  @override
  State<Dining01Screen> createState() => _Dining01ScreenState();
}

class _Dining01ScreenState extends State<Dining01Screen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final AnimationController shake;
  Widget shaken(Widget child) => AnimatedBuilder(
    animation: shake,
    builder: (_, child) => Transform.translate(
      offset: Offset(
        feedback == false
            ? math.sin(shake.value * math.pi * 6) * (1 - shake.value) * 7
            : 0,
        0,
      ),
      child: child,
    ),
    child: child,
  );
  @override
  void initState() {
    super.initState();
    shake = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeMetrics() {
    cancel();
  }

  @override
  void didUpdateWidget(Dining01Screen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.partner != widget.partner ||
        oldWidget.startWithApplication != widget.startWithApplication) {
      cancel();
      application = widget.startWithApplication;
      hint = 0;
      loading = load();
    }
  }

  late Future<void> loading = load();
  late DiningRound state;
  late Map<String, dynamic> mapping;
  late LessonExplanationContent content;
  Map<String, dynamic>? completionSpec;
  TopicRewardConfig? rewards;
  late bool application = widget.startWithApplication;
  bool busy = false, completing = false;
  LearningEnd? basic;
  int hint = 0;
  bool? feedback;
  final sceneKey = GlobalKey();
  final bodyScroll = ScrollController();
  final presenter = LessonResultPresenter();
  OverlayEntry? overlay;
  Offset dragCenter = Offset.zero;
  Offset fingerOffset = Offset.zero;
  Map<String, dynamic>? dragging;
  double dragScale = 1;
  String get folder => application ? '02_application' : '01_basic';
  String get species => switch (widget.partner) {
    MannerPartner.dog => 'dog',
    MannerPartner.cat => 'cat',
    MannerPartner.monkey => 'monkey',
  };
  String get character =>
      {'dog': 'dangdang', 'cat': 'nyangnyang', 'monkey': 'mongmong'}[species]!;
  static const basicHints = [
    '밥과 국은 식사하는 사람의 앞쪽에 놓아요. 어느 쪽에 놓는지 생각해 보세요.',
    '밥은 왼쪽, 국은 오른쪽이에요. 수저는 오른쪽, 반찬은 밥과 국 뒤쪽에 놓아 보세요.',
  ];
  static const appHints = [
    '이미 준비된 식기와 빠진 식기를 비교해 보세요.',
    '선배 A에게는 수저 한 벌이, 선배 B에게는 물컵이 부족해요.',
  ];
  Future<void> load() async {
    if (bodyScroll.hasClients) bodyScroll.jumpTo(0);
    final spec =
        jsonDecode(
              await rootBundle.loadString(
                '$diningRoot$folder/spec/${application ? 'application' : 'basic'}_drag_zones.json',
              ),
            )
            as Map<String, dynamic>;
    state = DiningRound(spec);

    mapping = jsonDecode(
      await rootBundle.loadString('${diningRoot}scene_asset_mapping.json'),
    );
    content = LessonExplanationContent.fromJson(
      jsonDecode(
        await rootBundle.loadString(
          '$diningRoot${application ? 'application' : 'basic'}_content.json',
        ),
      ),
    );
    completionSpec ??= jsonDecode(
      await rootBundle.loadString(
        'assets/application01/completion_screen_spec.json',
      ),
    );
    final policy =
        jsonDecode(
              await rootBundle.loadString(
                'assets/application05/content/reward_policy.json',
              ),
            )
            as Map<String, dynamic>;
    rewards ??= TopicRewardConfig.fromJson({
      ...policy,
      'allow_success_after_reveal': true,
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    overlay?.remove();
    presenter.dispose();
    shake.dispose();
    bodyScroll.dispose();
    super.dispose();
  }

  List get canvas => state.spec['coordinate_system']['scene_size_px'];
  Widget progress() => MannersLessonProgress(
    number: 1,
    application: application,
    categoryName: '식사 매너',
    categoryIcon: Icons.restaurant,
    basicLabel: '기본 01/20 · 1/2',
  );
  final imageKeys = <String, GlobalKey>{};
  String? activeId;
  static const labels = {
    'rice_bowl': '밥',
    'soup_bowl': '국',
    'side_dish': '반찬',
    'spoon': '숟가락',
    'chopsticks': '젓가락',
    'cutlery_set': '수저 한 벌',
    'water_cup': '물컵',
  };
  double get scale =>
      (sceneKey.currentContext!.findRenderObject()! as RenderBox).size.width /
      (canvas[0] as num);
  Widget itemImage(
    Map<String, dynamic> item,
    double s, {
    bool finalPosition = false,
  }) {
    final placement = item['final_placement'];
    final size = finalPosition
        ? placement['size_px_before_rotation']
        : item['drag_display_size_px'];
    return Transform.rotate(
      angle: finalPosition
          ? (placement['rotation_deg_clockwise'] as num) * math.pi / 180
          : 0,
      child: Image.asset(
        '$diningRoot${item['png_path']}',
        width: (size[0] as num) * s,
        height: (size[1] as num) * s,
        fit: BoxFit.contain,
      ),
    );
  }

  void start(Map<String, dynamic> item, DragStartDetails d, BuildContext card) {
    if (busy || dragging != null || !state.enabled(item['asset_id'])) return;
    final box =
        imageKeys[item['asset_id']]!.currentContext!.findRenderObject()!
            as RenderBox;
    dragScale = scale;
    final png = item['png_size_px'];
    final fitted = applyBoxFit(
      BoxFit.contain,
      Size((png[0] as num).toDouble(), (png[1] as num).toDouble()),
      box.size,
    ).destination;
    final origin = box.localToGlobal(
      Offset(
        (box.size.width - fitted.width) / 2,
        (box.size.height - fitted.height) / 2,
      ),
    );
    final grabbed = d.globalPosition - origin;
    final size = item['drag_display_size_px'];
    fingerOffset = Offset(
      (.5 - (grabbed.dx / fitted.width).clamp(0.0, 1.0)) *
          (size[0] as num) *
          dragScale,
      (.5 - (grabbed.dy / fitted.height).clamp(0.0, 1.0)) *
          (size[1] as num) *
          dragScale,
    );
    dragCenter = d.globalPosition + fingerOffset;
    setState(() => activeId = item['asset_id']);
    final overlayBox =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    dragging = item;
    overlay = OverlayEntry(
      builder: (_) {
        final size = item['drag_display_size_px'];
        final localCenter = overlayBox.globalToLocal(dragCenter);
        return Positioned(
          key: const Key('dining-drag-feedback'),
          left: localCenter.dx - (size[0] as num) * dragScale / 2,
          top: localCenter.dy - (size[1] as num) * dragScale / 2,
          child: IgnorePointer(child: itemImage(item, dragScale)),
        );
      },
    );
    Overlay.of(context).insert(overlay!);
  }

  void cancel() {
    overlay?.remove();
    overlay = null;
    dragging = null;
  }

  Future<void> end() async {
    final item = dragging;
    if (item == null) return;
    final box = sceneKey.currentContext!.findRenderObject()! as RenderBox;
    final local = box.globalToLocal(dragCenter) / scale;
    cancel();
    final result = state.drop(item['asset_id'], local);
    if (result == DiningDrop.invalid || result == DiningDrop.ignored) return;
    setState(() {
      busy = true;
      feedback = result == DiningDrop.correct;
    });
    if (feedback!) {
      HapticFeedback.lightImpact();
    } else {
      HapticFeedback.mediumImpact();
      if (!MediaQuery.disableAnimationsOf(context)) {
        shake.forward(from: 0);
      }
    }
    await Future<void>.delayed(const Duration(milliseconds: 850));
    if (!mounted) return;
    await presenter.show(
      context,
      partner: widget.partner,
      correct: feedback! && !state.failed,
      finalFailure: state.failed,
      muted: false,
    );
    if (!mounted) return;
    setState(() {
      busy = false;
      feedback = null;
    });
  }

  Future<void> next() async {
    if (busy || completing) return;
    if (state.failed && !state.revealed) {
      setState(state.reveal);
      return;
    }
    if (!state.success && !state.revealed) return;
    setState(() => busy = true);
    final outcome = state.revealed
        ? LearningEnd.answerRevealed
        : LearningEnd.directCorrect;
    final action = await Navigator.of(context).push<ExplanationAction>(
      MaterialPageRoute(
        builder: (_) => LessonExplanationScreen(
          content: content,
          partner: widget.partner,
          progressHeader: progress(),
          hasNextProblem: true,
          answerRevealed: state.revealed,
          nextLabel: application ? '학습 완료' : '응용 문제로 이동',
          profileAsset: 'assets/subway01/${species}_thinking.webp',
          inlineDetails: application,
          shortDetails: application
              ? [...content.reasons, ...content.extraSections]
              : null,
        ),
      ),
    );
    if (!mounted) return;
    if (action == ExplanationAction.replay) {
      hint = 0;
      activeId = null;
      setState(() => loading = load());
    }
    if (action == ExplanationAction.next) {
      if (!application) {
        basic = outcome;
        setState(() {
          application = true;
          hint = 0;
          loading = load();
        });
      } else {
        await complete(outcome);
      }
    }
    if (mounted) {
      setState(() => busy = false);
    }
  }

  Future<void> complete(LearningEnd outcome) async {
    final gateway = TopicCompletionBinding.of(context);
    if (gateway == null || basic == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('학습 완료 서비스를 연결해 주세요.')));
      return;
    }
    completing = true;
    try {
      final next = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (c) => TopicCompletionScreen(
            complete: () async {
              final receipt = await gateway.complete(
                TopicSetOutcome(
                  topicId: 'dining_01',
                  basic: basic,
                  application: outcome,
                ),
                rewards!,
              );
              final record = TransportProgress.instance.session('dining-1');
              final wasComplete = record.phase == 'complete';
              record.phase = 'complete';
              if (!wasComplete) {
                record.hasFailed =
                    record.hasFailed ||
                    basic == LearningEnd.answerRevealed ||
                    outcome == LearningEnd.answerRevealed;
              }
              TransportProgress.instance.changed();
              return receipt;
            },
            partner: widget.partner,
            topicTitle: content.learningPlain,
            spec: completionSpec!,
            onNext: () => Navigator.of(c).pop(true),
          ),
        ),
      );
      if (mounted && next == true) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => Dining02Screen(partner: widget.partner),
          ),
        );
      }
    } finally {
      completing = false;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: loading,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Scaffold(
          appBar: AppBar(),
          body: Center(
            child: TextButton(
              onPressed: () => setState(() => loading = load()),
              child: const Text('자료 다시 불러오기'),
            ),
          ),
        );
      }
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      final all = state.success || state.revealed;
      return Scaffold(
        backgroundColor: Colors.white,
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF191D1A),
                      foregroundColor: Colors.white,
                    ),
                    onPressed: busy || all
                        ? null
                        : () => setState(() => hint = hint == 0 ? 1 : hint),
                    child: const Text('힌트 보기'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF191D1A),
                      foregroundColor: Colors.white,
                    ),
                    onPressed: busy
                        ? null
                        : all || state.failed
                        ? next
                        : null,
                    child: Text(
                      state.failed && !state.revealed
                          ? '정답 확인'
                          : state.revealed
                          ? '해설 보기'
                          : '다음으로',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        body: SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            controller: bodyScroll,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const MannersLearningHeader(),
                progress(),
                const SizedBox(height: 20),
                Text(
                  application
                      ? '함께 식사하는 사람을 위해 무엇을 챙기면 좋을까요?'
                      : '한국식 밥상, 어떻게 차려야 할까요?',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  application
                      ? '${widget.partner.name}는 학과 선배 두 명과 함께 식당에 왔어요.\n\n음식이 나오기 전 식탁을 둘러보니, 아직 준비가 덜 된 자리가 보여요.\n\n선배들이 부탁하기 전에 필요한 물건을 살펴 챙겨 볼까요?'
                      : '${widget.partner.name}는 친구와 함께 식사하기 위해 밥상을 준비하고 있어요.\n\n친구는 화면 아래쪽, ${widget.partner.name}의 맞은편 자리에 앉을 예정이에요.\n\n친구가 앉는 방향을 기준으로 한국식 밥상을 완성해 보세요!',
                ),
                const SizedBox(height: 16),
                LayoutBuilder(
                  builder: (c, b) {
                    final s = b.maxWidth / (canvas[0] as num);
                    return SizedBox(
                      key: sceneKey,
                      width: b.maxWidth,
                      height: (canvas[1] as num) * s,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fill(
                            child: shaken(
                              Image.asset(
                                '$diningRoot${mapping[application ? 'application' : 'basic'][character]['scene']}',
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                          if (!application)
                            Positioned(
                              left:
                                  (state.spec['fixed_no_place_rects_px']['friend_seat_label'][0]
                                      as num) *
                                  s,
                              top:
                                  (state.spec['fixed_no_place_rects_px']['friend_seat_label'][1]
                                      as num) *
                                  s,
                              width: 273 * s,
                              height: 52 * s,
                              child: Container(
                                color: const Color(0xFFD2D2D2),
                                alignment: Alignment.center,
                                child: const FittedBox(
                                  child: Text(
                                    '↓ 친구가 앉을 자리 (화면 아래쪽)',
                                    style: TextStyle(fontSize: 13),
                                  ),
                                ),
                              ),
                            ),
                          for (final item in state.items)
                            if (state.placed.contains(item['asset_id']) ||
                                state.revealed)
                              Positioned(
                                left:
                                    ((item['final_placement']['center_px'][0]
                                            as num) -
                                        (item['final_placement']['size_px_before_rotation'][0]
                                                as num) /
                                            2) *
                                    s,
                                top:
                                    ((item['final_placement']['center_px'][1]
                                            as num) -
                                        (item['final_placement']['size_px_before_rotation'][1]
                                                as num) /
                                            2) *
                                    s,
                                child: itemImage(item, s, finalPosition: true),
                              ),
                          if (feedback != null)
                            Positioned.fill(
                              child: IgnorePointer(
                                child: Center(
                                  child: ResultFeedbackSymbol(
                                    correct: feedback! && !state.failed,
                                    size: 112,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                Text(
                  application
                      ? '부족한 식기를 찾아 알맞은 자리에 놓아 보세요.'
                      : '화면 아래쪽 친구를 기준으로 음식과 식기를 배치해 보세요.',
                ),
                Text('배치 완료 ${state.placed.length}/${state.items.length}'),
                if (activeId != null)
                  Text(
                    '${labels[activeId]} · 남은 시도 ${(4 - (state.attempts[activeId] ?? 0)).clamp(0, 4)}회',
                  ),
                if (hint > 0) ...[
                  MannersHintBubble(
                    partner: widget.partner,
                    stage: hint,
                    hintMessages: application ? appHints : basicHints,
                    fitLongestMessage: true,
                    profileAsset: 'assets/subway01/${species}_thinking.webp',
                  ),
                  if (hint == 1)
                    TextButton(
                      onPressed: () => setState(() => hint = 2),
                      child: const Text('다음 힌트 보기'),
                    ),
                ],
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, bounds) => SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final item in state.items)
                          SizedBox(
                            width: (bounds.maxWidth / state.items.length).clamp(
                              56.0,
                              132.0,
                            ),
                            child: Builder(
                              builder: (card) => GestureDetector(
                                key: ValueKey(item['asset_id']),
                                behavior: HitTestBehavior.opaque,
                                dragStartBehavior: DragStartBehavior.down,
                                onPanStart: (d) => start(item, d, card),
                                onPanUpdate: (d) {
                                  if (dragging?['asset_id'] ==
                                      item['asset_id']) {
                                    dragCenter =
                                        d.globalPosition + fingerOffset;
                                    overlay?.markNeedsBuild();
                                  }
                                },
                                onPanEnd: (_) {
                                  if (dragging?['asset_id'] ==
                                      item['asset_id']) {
                                    end();
                                  }
                                },
                                onPanCancel: cancel,
                                child: Opacity(
                                  opacity: state.enabled(item['asset_id'])
                                      ? 1
                                      : .35,
                                  child: Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      border: Border.all(color: Colors.grey),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Column(
                                      children: [
                                        SizedBox(
                                          key: imageKeys.putIfAbsent(
                                            item['asset_id'],
                                            () => GlobalKey(),
                                          ),
                                          height: 54,
                                          child: Image.asset(
                                            '$diningRoot${item['png_path']}',
                                            fit: BoxFit.contain,
                                          ),
                                        ),
                                        Text(
                                          const {
                                            'rice_bowl': '밥',
                                            'soup_bowl': '국',
                                            'side_dish': '반찬',
                                            'spoon': '숟가락',
                                            'chopsticks': '젓가락',
                                            'cutlery_set': '수저 한 벌',
                                            'water_cup': '물컵',
                                          }[item['asset_id']]!,
                                          textAlign: TextAlign.center,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                if (state.failed)
                  const Text('정답을 함께 확인해 볼까요? 정답 공개는 성공으로 기록되지 않아요.'),
              ],
            ),
          ),
        ),
      );
    },
  );
}
