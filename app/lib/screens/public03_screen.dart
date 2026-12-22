import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'choice_lesson_screen.dart';
import 'choice_lesson_state.dart';
import 'common_result_popup.dart';
import 'lesson_explanation_content.dart';
import 'lesson_explanation_screen.dart';
import 'manners_hint_bubble.dart';
import 'manners_learning_header.dart';
import 'manners_lesson_progress.dart';
import 'partner_selection_screen.dart';
import 'public03_touch.dart';
import 'result_feedback_overlay.dart';
import 'topic_completion.dart';
import 'topic_completion_screen.dart';
import 'transport_progress.dart';

const public03Root = 'assets/public03/';
const public03Id = 'public-3';
const public03Title = '엘리베이터 이용 예절';
const _characters = {
  MannerPartner.dog: ('dog', 'dang'),
  MannerPartner.cat: ('cat', 'nyang'),
  MannerPartner.monkey: ('monkey', 'mong'),
};

Future<Map<String, dynamic>> _read(String path) async =>
    jsonDecode(await rootBundle.loadString(path)) as Map<String, dynamic>;

Map<String, dynamic> _education(Map data, String stage) => {
  ...data['education'][stage],
  'sources': data['sources'],
};

String _profile(MannerPartner partner) =>
    'assets/subway01/${_characters[partner]!.$1}_thinking.webp';

Widget _progress(bool application) => MannersLessonProgress(
  number: 3,
  application: application,
  categoryName: '공공장소 매너',
  categoryIcon: Icons.people_outline,
  basicLabel: '기본 03/20 · 1/2',
);

class Public03Screen extends StatefulWidget {
  const Public03Screen({super.key, required this.partner});
  final MannerPartner partner;

  @override
  State<Public03Screen> createState() => _Public03ScreenState();
}

class _Public03ScreenState extends State<Public03Screen>
    with SingleTickerProviderStateMixin {
  late final _assetPrefix =
      '${public03Root}assets/basic/basic_${_characters[widget.partner]!.$2}';
  String get _initial => '${_assetPrefix}_initial_scene.webp';
  String get _correct => '${_assetPrefix}_correct_scene.webp';
  late Public03Touch _touch;
  late Map<String, dynamic> _data;
  ChoiceLessonState? _state;
  bool _error = false, _viewHint = false, _locked = false;
  bool _zooming = false, _opening = false;
  final _popup = LessonResultPresenter();
  late final _effect = AnimationController(
    vsync: this,
    duration: ResultFeedbackOverlay.duration,
  );

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final files = await Future.wait([
        _read('${public03Root}content.json'),
        _read('${public03Root}touch_zones.json'),
      ]);
      if (!mounted) return;
      await Future.wait([
        for (final path in [_initial, _correct, _profile(widget.partner)])
          precacheImage(AssetImage(path), context),
      ]);
      if (!mounted) return;
      _data = files.first;
      _touch = Public03Touch(files.last);
      final copy = _data['basic'] as Map;
      final feedback = copy['feedback'] as Map;
      setState(
        () => _state = ChoiceLessonState(
          ChoiceProblem.fromJson({
            'problem_id': public03Id,
            'title': copy['title'],
            'situation': copy['situation'],
            'instruction': copy['instruction'],
            'correct_choice_id': _touch.buttons
                .singleWhere((b) => b.correct)
                .id,
            'choices': [
              for (final b in _touch.buttons) {'id': b.id, 'text': b.label},
            ],
            'feedback': {
              for (final b in _touch.buttons)
                b.id: feedback[b.id.startsWith('floor_') ? 'floor' : b.id],
            },
            'hints': [
              for (final text in copy['hints']) {'text': text},
            ],
            'attempts': {'max_valid_submissions': 4},
          }),
        ),
      );
    } catch (error, stack) {
      debugPrint('Public03 assets: $error\n$stack');
      if (mounted) setState(() => _error = true);
    }
  }

  @override
  void dispose() {
    _popup.dispose();
    _effect.dispose();
    _state?.dispose();
    super.dispose();
  }

  Future<void> _judge(Public03Button button) async {
    final state = _state!;
    if (_locked || _zooming || !state.canSelect) return;
    state.select(button.id);
    if (!state.submit()) return;
    setState(() {
      _viewHint = false;
      _locked = true;
    });
    if (!state.success &&
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      unawaited(HapticFeedback.lightImpact().catchError((Object _) {}));
    }
    if (!MediaQuery.disableAnimationsOf(context)) {
      try {
        await _effect.forward(from: 0).orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (!mounted) return;
    setState(state.settle);
    await _popup.show(
      context,
      partner: widget.partner,
      correct: state.success,
      finalFailure: state.phase == ChoicePhase.finalFailure,
      muted: false,
    );
    if (mounted) setState(() => _locked = false);
  }

  Future<void> _zoom() async {
    if (_zooming || _locked || !_state!.canSelect) return;
    _zooming = true;
    final button = await showDialog<Public03Button>(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: LayoutBuilder(
          builder: (context, constraints) => ConstrainedBox(
            constraints: BoxConstraints(maxWidth: _touch.zoomWidth + 24),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('조작 패널 확대'),
                  const SizedBox(height: 8),
                  Flexible(
                    child: SingleChildScrollView(
                      child: SizedBox(
                        width: math.min(
                          _touch.zoomWidth,
                          constraints.maxWidth - 24,
                        ),
                        child: _surface(
                          enlarged: true,
                          correct: false,
                          onButton: (button) =>
                              Navigator.of(context).pop(button),
                        ),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('닫기'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    _zooming = false;
    if (mounted && button != null) await _judge(button);
  }

  Widget _surface({
    required bool enlarged,
    required bool correct,
    required ValueChanged<Public03Button> onButton,
  }) {
    final crop = enlarged ? _touch.zoom : Offset.zero & _touch.size;
    return AspectRatio(
      aspectRatio: crop.size.aspectRatio,
      child: LayoutBuilder(
        builder: (context, box) {
          final viewport = box.biggest;
          return Semantics(
            image: true,
            label: enlarged ? '엘리베이터 조작 패널' : '엘리베이터와 오른쪽 조작 패널',
            child: GestureDetector(
              key: Key(
                enlarged ? 'public03-zoom-surface' : 'public03-basic-surface',
              ),
              behavior: HitTestBehavior.opaque,
              onTapUp: (event) {
                final point = _touch.fromDisplay(
                  event.localPosition,
                  viewport,
                  enlarged: enlarged,
                );
                if (point == null) return;
                final button = _touch.hit(point);
                if (button != null) onButton(button);
              },
              child: FittedBox(
                fit: BoxFit.contain,
                child: SizedBox.fromSize(
                  size: crop.size,
                  child: Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      Positioned(
                        left: -crop.left,
                        top: -crop.top,
                        width: _touch.size.width,
                        height: _touch.size.height,
                        child: Image.asset(
                          correct ? _correct : _initial,
                          key: Key(
                            enlarged
                                ? 'public03-zoom-image'
                                : 'public03-basic-image',
                          ),
                          fit: BoxFit.contain,
                          gaplessPlayback: true,
                          excludeFromSemantics: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _explain() async {
    if (_opening) return;
    _opening = true;
    final revealed = _state!.solutionRevealed;
    try {
      final action = await Navigator.of(context).push<ExplanationAction>(
        MaterialPageRoute(
          builder: (_) => LessonExplanationScreen(
            content: LessonExplanationContent.fromJson(
              _education(_data, 'basic'),
            ),
            partner: widget.partner,
            progressHeader: _progress(false),
            profileAsset: _profile(widget.partner),
            answerRevealed: revealed,
            hasNextProblem: true,
            nextLabel: '응용 문제로 이동',
          ),
        ),
      );
      if (!mounted) return;
      if (action == ExplanationAction.replay) {
        setState(() {
          _state!.resetAttempt();
          _viewHint = false;
        });
      } else if (action == ExplanationAction.next) {
        final progress = TransportProgress.instance;
        final record = progress.session(public03Id);
        if (record.phase != 'complete') {
          record.phase = 'basic_complete';
          progress.changed();
        }
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => _Public03Application(
              partner: widget.partner,
              data: _data,
              basicOutcome: revealed
                  ? LearningEnd.answerRevealed
                  : LearningEnd.directCorrect,
            ),
          ),
        );
      }
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    if (state == null) {
      return Scaffold(
        appBar: _error ? AppBar() : null,
        body: Center(
          child: _error
              ? TextButton(
                  onPressed: () {
                    setState(() => _error = false);
                    unawaited(_load());
                  },
                  child: const Text('학습 자료 다시 불러오기'),
                )
              : const CircularProgressIndicator(),
        ),
      );
    }
    final problem = state.problem;
    final complete = state.success || state.solutionRevealed;
    final failed = state.phase == ChoicePhase.finalFailure;
    return Scaffold(
      key: const Key('public03-basic-ready'),
      backgroundColor: Colors.white,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            const MannersLearningHeader(),
            const SizedBox(height: 12),
            _progress(false),
            const Divider(height: 28, color: Color(0xFFEEEEEE)),
            Text(
              problem.title,
              style: const TextStyle(
                fontSize: 20,
                height: 1.45,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              problem.situation,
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
                label: Text(problem.instruction),
                side: BorderSide.none,
                backgroundColor: const Color(0xFFF4F4F4),
              ),
            ),
            const SizedBox(height: 8),
            Stack(
              children: [
                _surface(enlarged: false, correct: complete, onButton: _judge),
                if (state.busy && !MediaQuery.disableAnimationsOf(context))
                  Positioned.fill(
                    child: IgnorePointer(
                      child: LayoutBuilder(
                        builder: (context, box) => Stack(
                          children: [
                            ResultFeedbackOverlay(
                              correct: state.success,
                              animation: _effect,
                              bounds: Offset.zero & box.biggest,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (state.canSelect)
              TextButton.icon(
                onPressed: _locked ? null : _zoom,
                icon: const Icon(Icons.zoom_in),
                label: const Text('조작 패널 확대'),
              ),
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: Text('남은 기회 ${4 - state.validSubmissions}회'),
            ),
            if (_viewHint)
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 319),
                  child: MannersHintBubble(
                    partner: widget.partner,
                    stage: state.hintStep,
                    hintMessages: problem.hints,
                    profileAsset: _profile(widget.partner),
                    fitLongestMessage: true,
                  ),
                ),
              )
            else if (!state.canSelect)
              Container(
                key: const Key('public03-feedback'),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF4F4F4),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    state.solutionRevealed
                        ? '정답을 확인했어요. 성공으로 기록되지 않아요.'
                        : state.feedback,
                  ),
                ),
              ),
            const SizedBox(height: 8),
            if (complete)
              _button('해설 보기', _locked ? null : _explain)
            else if (failed)
              _button('정답 확인', _locked ? null : () => setState(state.reveal))
            else ...[
              if (state.phase == ChoicePhase.wrongComplete)
                _button(
                  '다시 시도하기',
                  _locked ? null : () => setState(state.retry),
                ),
              if (state.canHint)
                _button(
                  state.hintStep == 0 ? '힌트 보기' : '다음 힌트 보기',
                  _locked
                      ? null
                      : () => setState(() {
                          state.showHint();
                          _viewHint = true;
                        }),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _button(String label, VoidCallback? onPressed) => FilledButton(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: const Color(0xFF191D1A),
      minimumSize: const Size.fromHeight(48),
    ),
    child: Text(label),
  );
}

class _Public03Application extends StatefulWidget {
  const _Public03Application({
    required this.partner,
    required this.basicOutcome,
    required this.data,
  });
  final MannerPartner partner;
  final LearningEnd basicOutcome;
  final Map<String, dynamic> data;

  @override
  State<_Public03Application> createState() => _Public03ApplicationState();
}

class _Public03ApplicationState extends State<_Public03Application> {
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
        _read('assets/application01/completion_screen_spec.json'),
        _read('assets/application05/content/reward_policy.json'),
      ]);
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => TopicCompletionScreen(
            partner: widget.partner,
            topicTitle: public03Title,
            spec: files.first,
            onNext: null,
            complete: () async {
              final receipt = await gateway.complete(
                TopicSetOutcome(
                  topicId: 'public_03',
                  basic: widget.basicOutcome,
                  application: revealed
                      ? LearningEnd.answerRevealed
                      : LearningEnd.directCorrect,
                ),
                TopicRewardConfig.fromJson(files.last),
              );
              final progress = TransportProgress.instance;
              final record = progress.session(public03Id);
              if (record.phase != 'complete') {
                record.hasFailed =
                    revealed ||
                    widget.basicOutcome == LearningEnd.answerRevealed;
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
    number: 3,
    assetRoot: public03Root,
    keyPrefix: 'public03-application',
    progressHeader: _progress(true),
    enhancedFeedback: true,
    filledHints: true,
    fitLongestHint: true,
    inlineExplanation: true,
    dataLoader: () async => ChoiceLessonData(
      widget.data['application'],
      _education(widget.data, 'application'),
      {
        'canvasSize': [960, 522],
        'sceneKey': 'public03-application-image',
        'sceneDescription': '정원 초과 경고가 표시된 엘리베이터',
        'completedScenes': {
          for (final entry in _characters.entries)
            entry.value.$1:
                'assets/application/application_${entry.value.$2}_scene.webp',
        },
        'profiles': {
          for (final entry in _characters.entries)
            entry.value.$1: _profile(entry.key),
        },
      },
    ),
    onLearningComplete: _complete,
  );
}
