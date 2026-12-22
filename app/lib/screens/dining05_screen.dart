import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'action_drag_state.dart';
import 'choice_lesson_screen.dart';
import 'common_result_popup.dart';
import 'dining05_data.dart';
import 'lesson_explanation_content.dart';
import 'lesson_explanation_screen.dart';
import 'lesson_feedback_sound.dart';
import 'manners_hint_bubble.dart';
import 'manners_learning_header.dart';
import 'manners_lesson_progress.dart';
import 'partner_selection_screen.dart';
import 'result_feedback_overlay.dart';
import 'topic_completion.dart';
import 'topic_completion_screen.dart';
import 'transport_progress.dart';

Widget _progress(bool application) => MannersLessonProgress(
  number: 5,
  application: application,
  categoryName: '식사 매너',
  categoryIcon: Icons.restaurant,
  basicLabel: '기본 05/20 · 1/2',
);

String _profile(MannerPartner partner) =>
    'assets/subway01/${dining05Characters[partner]!.$1}_thinking.webp';

class Dining05Screen extends StatefulWidget {
  const Dining05Screen({super.key, required this.partner});
  final MannerPartner partner;

  @override
  State<Dining05Screen> createState() => _Dining05ScreenState();
}

class _Dining05ScreenState extends State<Dining05Screen>
    with TickerProviderStateMixin {
  Dining05Data? _data;
  ActionDragState? _drag;
  late Dining05Scene _scene;
  bool _receive = false, _locked = false, _revealed = false;
  bool _failedLoad = false, _viewHint = false, _opening = false;
  String? _pose;
  Offset _press = Offset.zero, _returnFrom = Offset.zero;
  bool _moved = false, _returning = false;
  final _popup = LessonResultPresenter();
  late final _effect = AnimationController(
    vsync: this,
    duration: ResultFeedbackOverlay.duration,
  );
  late final _return = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );

  String get _stage => _receive ? 'receive' : 'pour';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final data = await Dining05Data.load();
      if (!mounted) return;
      final paths = {
        ...data.scene(widget.partner, 'pour').assets,
        ...data.scene(widget.partner, 'receive').assets,
        _profile(widget.partner),
      };
      await Future.wait([
        for (final path in paths)
          precacheImage(
            AssetImage(
              path.startsWith('assets/subway01/') ? path : '$dining05Root$path',
            ),
            context,
          ),
      ]);
      if (!mounted) return;
      setState(() {
        _data = data;
        _startStage(receive: false, wrong: 0);
      });
    } catch (error, stack) {
      debugPrint('Dining05 assets: $error\n$stack');
      if (mounted) setState(() => _failedLoad = true);
    }
  }

  void _startStage({required bool receive, required int wrong}) {
    _receive = receive;
    _scene = _data!.scene(widget.partner, _stage);
    _drag?.dispose();
    _drag = ActionDragState.withPlacement(
      initial: _scene.paw,
      anchor: _scene.anchor,
      drop: _scene.judge,
      maxAttempts: 4,
    )..wrongAttempts = wrong;
    _pose = null;
    _viewHint = false;
  }

  @override
  void dispose() {
    _popup.dispose();
    _effect.dispose();
    _return.dispose();
    _drag?.dispose();
    super.dispose();
  }

  void _down(PointerDownEvent event) {
    final drag = _drag!;
    if (_locked ||
        _revealed ||
        !drag.begin(
          event.pointer,
          event.localPosition,
          _scene.paw.inflate(18).contains(event.localPosition),
        )) {
      return;
    }
    _press = event.position;
    _moved = false;
    setState(() {});
  }

  void _move(PointerMoveEvent event) {
    final drag = _drag!;
    if (drag.pointer != event.pointer) return;
    _moved |=
        (event.position - _press).distance >=
        (event.kind == PointerDeviceKind.mouse ? 1 : kTouchSlop);
    if (_moved) setState(() => drag.move(event.pointer, event.localPosition));
  }

  Future<void> _release(PointerEvent event, {bool cancelled = false}) async {
    final drag = _drag!;
    if (drag.pointer != event.pointer) return;
    final previous = drag.delta;
    if (cancelled || !_moved) {
      drag.cancel(event.pointer);
    } else {
      drag.release(event.pointer, event.localPosition);
    }
    setState(() {
      _locked = true;
      if (drag.success) {
        _pose = drag.dropReason;
        _viewHint = false;
      } else {
        _returnFrom = drag.busy ? drag.delta : previous;
        _returning = _returnFrom != Offset.zero;
        if (drag.busy) _viewHint = false;
      }
    });
    try {
      final reduced = MediaQuery.disableAnimationsOf(context);
      if (drag.success) {
        unawaited(
          playLessonFeedbackSound(
            ResultPopupAudioScope.of(context),
            LessonFeedbackSound.correct,
            muted: false,
          ),
        );
        await _effect.forward(from: 0).orCancel;
        if (!mounted) return;
        setState(() {
          drag.settle();
          if (!_receive) _startStage(receive: true, wrong: drag.wrongAttempts);
          _locked = false;
        });
        return;
      }

      if (drag.busy &&
          !kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)) {
        unawaited(HapticFeedback.lightImpact().catchError((Object _) {}));
      }
      if (_returning && !reduced) {
        final restore = _return.forward(from: 0).orCancel.then((_) {
          if (mounted) setState(() => _returning = false);
        });
        await Future.wait<void>([
          restore,
          if (drag.busy) _effect.forward(from: 0).orCancel,
        ]);
      } else if (drag.busy && !reduced) {
        await _effect.forward(from: 0).orCancel;
      }
      if (!mounted) return;
      setState(() {
        _returning = false;
        if (drag.busy) drag.settle();
      });
      if (drag.phase == ActionPhase.wrongComplete ||
          drag.phase == ActionPhase.finalFailure) {
        await _popup.show(
          context,
          partner: widget.partner,
          correct: false,
          finalFailure: drag.phase == ActionPhase.finalFailure,
          muted: false,
        );
      }
      if (mounted) setState(() => _locked = false);
    } on TickerCanceled {
      // Leaving the screen cancels the active animation and stage transition.
    }
  }

  Future<void> _reveal() async {
    setState(() {
      _locked = true;
      _revealed = true;
      _pose = _scene.demonstration;
    });
    try {
      if (!_receive) {
        await _effect.forward(from: 0).orCancel;
        if (!mounted) return;
        setState(() {
          _startStage(receive: true, wrong: 4);
          _pose = _scene.demonstration;
        });
      }
      if (mounted) setState(() => _locked = false);
    } on TickerCanceled {
      // Leaving the screen cancels the demonstration.
    }
  }

  Future<void> _explain() async {
    if (_opening) return;
    _opening = true;
    final outcome = _revealed
        ? LearningEnd.answerRevealed
        : LearningEnd.directCorrect;
    try {
      final result = await Navigator.of(context).push<ExplanationAction>(
        MaterialPageRoute(
          builder: (_) => LessonExplanationScreen(
            partner: widget.partner,
            progressHeader: _progress(false),
            profileAsset: _profile(widget.partner),
            content: LessonExplanationContent.fromJson(
              _data!.education('basic'),
            ),
            answerRevealed: _revealed,
            hasNextProblem: true,
            nextLabel: '응용 문제로 이동',
          ),
        ),
      );
      if (!mounted) return;
      if (result == ExplanationAction.replay) {
        setState(() {
          _revealed = false;
          _startStage(receive: false, wrong: 0);
        });
      } else if (result == ExplanationAction.next) {
        final progress = TransportProgress.instance;
        final record = progress.session(dining05Id);
        if (record.phase != 'complete') {
          record.phase = 'basic_complete';
          progress.changed();
        }
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => _Dining05Application(
              partner: widget.partner,
              outcome: outcome,
              data: _data!,
            ),
          ),
        );
      }
    } finally {
      _opening = false;
    }
  }

  Widget _image(String asset, String key) => Image.asset(
    '$dining05Root$asset',
    key: Key(key),
    fit: BoxFit.contain,
    excludeFromSemantics: true,
    gaplessPlayback: true,
  );

  Widget _art(ActionDragState drag) => AspectRatio(
    aspectRatio: dining05Canvas.aspectRatio,
    child: Stack(
      fit: StackFit.expand,
      children: [
        FittedBox(
          fit: BoxFit.contain,
          child: SizedBox.fromSize(
            size: dining05Canvas,
            child: Listener(
              key: const Key('dining05-drag-scene'),
              behavior: HitTestBehavior.opaque,
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _release,
              onPointerCancel: (event) => _release(event, cancelled: true),
              child: Semantics(
                image: true,
                label: _receive ? '술을 받는 장면' : '술을 따르는 장면',
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _image(
                      _pose == null ? _scene.base : _scene.correctAsset(_pose!),
                      'dining05-scene-image',
                    ),
                    if (_pose == null && (_returning || drag.pointer != null))
                      AnimatedBuilder(
                        animation: _return,
                        builder: (_, child) => Positioned.fromRect(
                          rect: _scene.paw.shift(
                            _returning
                                ? _returnFrom *
                                      (1 -
                                          Curves.easeOutCubic.transform(
                                            _return.value,
                                          ))
                                : drag.delta,
                          ),
                          child: child!,
                        ),
                        child: _image(_scene.movingPaw, 'dining05-moving-paw'),
                      )
                    else if (_pose == null)
                      Positioned.fromRect(
                        rect: _scene.patch,
                        child: _image(
                          _scene.initialPatch,
                          'dining05-static-patch',
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (_locked && drag.busy && !MediaQuery.disableAnimationsOf(context))
          IgnorePointer(
            child: LayoutBuilder(
              builder: (context, box) => Stack(
                children: [
                  ResultFeedbackOverlay(
                    correct: drag.success,
                    animation: _effect,
                    bounds: Offset.zero & box.biggest,
                    reduceMotion: MediaQuery.disableAnimationsOf(context),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final drag = _drag;
    if (drag == null) {
      return Scaffold(
        appBar: _failedLoad ? AppBar() : null,
        body: Center(
          child: _failedLoad
              ? TextButton(
                  onPressed: () {
                    setState(() => _failedLoad = false);
                    unawaited(_load());
                  },
                  child: const Text('학습 자료 다시 불러오기'),
                )
              : const CircularProgressIndicator(),
        ),
      );
    }
    final copy = _data!.copy[_stage] as Map;
    String character(Object text) =>
        (text as String).replaceAll('{characterName}', widget.partner.name);
    final finalFailure = drag.phase == ActionPhase.finalFailure;
    final wrong =
        drag.phase == ActionPhase.wrongComplete ||
        finalFailure ||
        drag.phase == ActionPhase.wrongJustJudged;
    final message = _revealed
        ? '정답을 확인했어요. 성공으로 기록되지 않아요.'
        : drag.success
        ? copy['correct']
        : wrong
        ? copy['wrong']
        : null;
    return Scaffold(
      key: const Key('dining05-basic-ready'),
      backgroundColor: Colors.white,
      body: SafeArea(
        child: ListView(
          physics: drag.pointer == null
              ? null
              : const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
          children: [
            const MannersLearningHeader(),
            const SizedBox(height: 12),
            _progress(false),
            const Divider(height: 28, color: Color(0xFFEEEEEE)),
            Text(
              copy['title'],
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              character(copy['situation']),
              style: const TextStyle(
                fontSize: 14,
                height: 1.5,
                color: Colors.black54,
              ),
            ),
            const SizedBox(height: 12),
            Center(
              child: Chip(
                avatar: const Icon(Icons.touch_app_outlined, size: 19),
                label: Text(character(_data!.copy['instruction'])),
                side: BorderSide.none,
                backgroundColor: const Color(0xFFF4F4F4),
              ),
            ),
            const SizedBox(height: 8),
            _art(drag),
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: Text('남은 기회 ${4 - drag.wrongAttempts}회'),
            ),
            if (_viewHint)
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 319),
                  child: MannersHintBubble(
                    partner: widget.partner,
                    stage: drag.hint,
                    hintMessages: (copy['hints'] as List).cast<String>(),
                    profileAsset: _profile(widget.partner),
                    fitLongestMessage: true,
                  ),
                ),
              )
            else if (message != null)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF4F4F4),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Semantics(liveRegion: true, child: Text(message)),
              ),
            const SizedBox(height: 8),
            if ((_receive && drag.success) || _revealed)
              _button('다음', _locked ? null : _explain)
            else if (finalFailure)
              _button('정답 확인', _locked ? null : _reveal)
            else if (!drag.success) ...[
              if (drag.phase == ActionPhase.wrongComplete)
                _button('다시 시도하기', _locked ? null : () => setState(drag.retry)),
              if (drag.hint < 2)
                _button(
                  drag.hint == 0 ? '힌트 보기' : '다음 힌트 보기',
                  _locked || drag.pointer != null
                      ? null
                      : () {
                          setState(() {
                            drag.showHint();
                            _viewHint = true;
                          });
                        },
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _button(String title, VoidCallback? action) => FilledButton(
    onPressed: action,
    style: FilledButton.styleFrom(
      backgroundColor: const Color(0xFF191D1A),
      minimumSize: const Size.fromHeight(48),
    ),
    child: Text(title),
  );
}

class _Dining05Application extends StatefulWidget {
  const _Dining05Application({
    required this.partner,
    required this.outcome,
    required this.data,
  });
  final MannerPartner partner;
  final LearningEnd outcome;
  final Dining05Data data;

  @override
  State<_Dining05Application> createState() => _Dining05ApplicationState();
}

class _Dining05ApplicationState extends State<_Dining05Application> {
  bool _completing = false;

  Future<void> _complete(bool revealed) async {
    if (_completing) return;
    final gateway = TopicCompletionBinding.of(context);
    if (gateway == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('학습 완료 서비스를 연결해 주세요.')));
      return;
    }
    _completing = true;
    try {
      final files = await Future.wait([
        dining05Json('assets/application01/completion_screen_spec.json'),
        dining05Json('assets/application05/content/reward_policy.json'),
      ]);
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => TopicCompletionScreen(
            partner: widget.partner,
            topicTitle: dining05Title,
            spec: files.first,
            onNext: null,
            complete: () async {
              final receipt = await gateway.complete(
                TopicSetOutcome(
                  topicId: 'dining_05',
                  basic: widget.outcome,
                  application: revealed
                      ? LearningEnd.answerRevealed
                      : LearningEnd.directCorrect,
                ),
                TopicRewardConfig.fromJson(files.last),
              );
              final progress = TransportProgress.instance;
              final record = progress.session(dining05Id);
              if (record.phase != 'complete') {
                record.hasFailed =
                    revealed || widget.outcome == LearningEnd.answerRevealed;
                record.phase = 'complete';
                record.firstCompletedAt ??= DateTime.now();
                progress.changed();
              }
              return receipt;
            },
          ),
        ),
      );
    } finally {
      _completing = false;
    }
  }

  @override
  Widget build(BuildContext context) => ChoiceLessonScreen(
    partner: widget.partner,
    application: true,
    number: 5,
    assetRoot: dining05Root,
    keyPrefix: 'dining05-application',
    progressHeader: _progress(true),
    enhancedFeedback: true,
    filledHints: true,
    fitLongestHint: true,
    inlineExplanation: true,
    shortDetails: LessonExplanationContent.fromJson(
      widget.data.education('application'),
    ).reasons,
    dataLoader: () async => widget.data.application(widget.partner),
    onLearningComplete: _complete,
  );
}
