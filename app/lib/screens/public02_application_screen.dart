import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'action_drag_state.dart';
import 'common_result_popup.dart';
import 'lesson_explanation_content.dart';
import 'lesson_explanation_screen.dart';
import 'manners_hint_bubble.dart';
import 'manners_learning_header.dart';
import 'manners_lesson_progress.dart';
import 'partner_selection_screen.dart';
import 'public02_placement.dart';
import 'result_feedback_overlay.dart';
import 'topic_completion.dart';
import 'topic_completion_screen.dart';
import 'transport_progress.dart';

const public02Id = 'public-2';
const public02Title = '보행 공간 배려';

String public02Species(MannerPartner partner) => switch (partner) {
  MannerPartner.dog => 'dog',
  MannerPartner.cat => 'cat',
  MannerPartner.monkey => 'monkey',
};

String public02Profile(MannerPartner partner) =>
    'assets/subway01/${public02Species(partner)}_thinking.webp';

Widget public02Progress({bool application = false}) => MannersLessonProgress(
  number: 2,
  application: application,
  categoryName: '공공장소 매너',
  categoryIcon: Icons.people_outline,
  basicLabel: '기본 02/20 · 1/2',
);

Future<Map<String, dynamic>> loadPublic02Json(String path) async =>
    jsonDecode(await rootBundle.loadString(path)) as Map<String, dynamic>;

class Public02ApplicationScreen extends StatefulWidget {
  const Public02ApplicationScreen({
    super.key,
    required this.partner,
    required this.basicOutcome,
  });
  final MannerPartner partner;
  final LearningEnd basicOutcome;
  @override
  State<Public02ApplicationScreen> createState() =>
      _Public02ApplicationScreenState();
}

class _Public02ApplicationScreenState extends State<Public02ApplicationScreen>
    with SingleTickerProviderStateMixin {
  ActionDragState? _drag;
  late Public02Placement _placement;
  late Public02Sprite _sprite;
  late DragStartMask _mask;
  late Map<String, dynamic> _content;
  bool _loadFailed = false;
  bool _viewHint = false;
  bool _opening = false;
  bool _moved = false;
  Offset _press = Offset.zero;
  final _popup = LessonResultPresenter();
  late final _effect = AnimationController(
    vsync: this,
    duration: ResultFeedbackOverlay.duration,
  );

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final progress = TransportProgress.instance;
      final record = progress.session(public02Id);
      if (record.phase == 'complete') return;
      record.phase = 'basic_complete';
      progress.changed();
    });
  }

  Future<void> _load() async {
    try {
      final data = await Future.wait([
        loadPublic02Json('${public02Root}config/application_drag_zones.json'),
        loadPublic02Json('${public02Root}content.json'),
      ]);
      final config = data.first;
      final sprites = await Future.wait([
        for (final id in public02Characters.values)
          Public02Sprite.load(config['characters'][id]),
      ]);
      if (!mounted) return;
      final placement = Public02Placement(config, {
        for (final (index, partner) in public02Characters.keys.indexed)
          partner: sprites[index],
      });
      final sprite = placement.sprites[widget.partner]!;
      final assets = [
        sprite.asset,
        '${public02Root}assets/application/application_background.webp',
        '$public02Root${config['shadow_asset']}',
        '$public02Root${config['message_asset']}',
      ];
      await Future.wait([
        for (final path in assets) precacheImage(AssetImage(path), context),
      ]);
      if (!mounted) return;
      setState(() {
        _content = data.last;
        _sprite = sprite;
        _placement = placement;
        _mask = DragStartMask(
          rgba: sprite.pixels,
          width: sprite.size.width.toInt(),
          height: sprite.size.height.toInt(),
          bounds: Offset.zero & sprite.size,
          channel: 3,
        );
        _drag = ActionDragState.withPlacement(
          initial: sprite.body(sprite.initial),
          anchor: sprite.initial,
          maxAttempts: config['max_attempts'],
          drop: (pointer, foot) =>
              placement.judge(widget.partner, pointer, foot),
        );
      });
    } catch (error, stack) {
      debugPrint('Public02 assets: $error\n$stack');
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  @override
  void dispose() {
    _popup.dispose();
    _effect.dispose();
    _drag?.dispose();
    super.dispose();
  }

  void _down(PointerDownEvent event, ActionDragState drag) {
    final point = event.localPosition - drag.initial.topLeft;
    if (!drag.begin(event.pointer, event.localPosition, _mask.hit(point, 0))) {
      return;
    }
    _press = event.position;
    _moved = false;
  }

  void _move(PointerMoveEvent event, ActionDragState drag) {
    if (drag.pointer != event.pointer) return;
    // Use logical screen pixels for touch slop, not source-image pixels.
    final slop = event.kind == PointerDeviceKind.mouse ? 1.0 : kTouchSlop;
    _moved |= (event.position - _press).distance >= slop;
    if (_moved) drag.move(event.pointer, event.localPosition);
  }

  Future<void> _release(PointerUpEvent event, ActionDragState drag) async {
    if (drag.pointer != event.pointer) return;
    if (!_moved) {
      drag.cancel(event.pointer);
      return;
    }
    drag.release(event.pointer, event.localPosition);
    if (!drag.busy) return;
    setState(() => _viewHint = false);
    if (!drag.success &&
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      unawaited(HapticFeedback.lightImpact().catchError((Object _) {}));
    }
    if (!MediaQuery.disableAnimationsOf(context)) {
      await _effect.forward(from: 0).orCancel.catchError((Object error) {
        if (error is! TickerCanceled) throw error;
      });
    }
    if (!mounted) return;
    drag.settle();
    unawaited(
      _popup.show(
        context,
        partner: widget.partner,
        correct: drag.success,
        finalFailure: drag.phase == ActionPhase.finalFailure,
        muted: false,
      ),
    );
  }

  Future<void> _explain(ActionDragState drag) async {
    if (_opening) return;
    _opening = true;
    try {
      final action = await Navigator.of(context).push<ExplanationAction>(
        MaterialPageRoute(
          builder: (_) => LessonExplanationScreen(
            content: LessonExplanationContent.fromJson(
              _content['education']['application'],
            ),
            partner: widget.partner,
            progressHeader: public02Progress(application: true),
            profileAsset: public02Profile(widget.partner),
            inlineDetails: true,
            answerRevealed: drag.revealed,
            hasNextProblem: true,
            nextLabel: '학습 완료',
          ),
        ),
      );
      if (!mounted) return;
      if (action == ExplanationAction.replay) {
        setState(() => _viewHint = false);
        drag.resetAttempt();
      }
      if (action == ExplanationAction.next) await _complete(drag.revealed);
    } finally {
      _opening = false;
    }
  }

  Future<void> _complete(bool revealed) async {
    final gateway = TopicCompletionBinding.of(context);
    if (gateway == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('학습 완료 서비스를 연결해 주세요.')));
      return;
    }
    final resources = await Future.wait([
      loadPublic02Json('assets/application01/completion_screen_spec.json'),
      loadPublic02Json('assets/application05/content/reward_policy.json'),
    ]);
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => TopicCompletionScreen(
          partner: widget.partner,
          topicTitle: public02Title,
          onNext: null,
          spec: resources.first,
          complete: () async {
            final receipt = await gateway.complete(
              TopicSetOutcome(
                topicId: 'public_02',
                basic: widget.basicOutcome,
                application: revealed
                    ? LearningEnd.answerRevealed
                    : LearningEnd.directCorrect,
              ),
              TopicRewardConfig.fromJson(resources.last),
            );
            final progress = TransportProgress.instance;
            final record = progress.session(public02Id);
            if (record.phase != 'complete') {
              record.hasFailed =
                  revealed || widget.basicOutcome == LearningEnd.answerRevealed;
              record.phase = 'complete';
              record.firstCompletedAt ??= DateTime.now();
              progress.changed();
            }
            return receipt;
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final drag = _drag;
    if (drag == null) {
      return Scaffold(
        appBar: _loadFailed ? AppBar() : null,
        body: Center(
          child: _loadFailed
              ? TextButton(
                  onPressed: () {
                    setState(() => _loadFailed = false);
                    unawaited(_load());
                  },
                  child: const Text('학습 자료를 불러오지 못했어요. 다시 불러오기'),
                )
              : const CircularProgressIndicator(),
        ),
      );
    }
    final question = _content['application'] as Map;
    return ListenableBuilder(
      key: const Key('public02-application-ready'),
      listenable: drag,
      builder: (context, _) => Scaffold(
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
              public02Progress(application: true),
              const Divider(height: 28, color: Color(0xFFEEEEEE)),
              Text(
                question['title'],
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                question['situation'],
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: Colors.black54,
                ),
              ),
              const SizedBox(height: 14),
              Center(
                child: Chip(
                  avatar: const Icon(Icons.touch_app_outlined, size: 19),
                  label: Text(question['instruction']),
                  side: BorderSide.none,
                  backgroundColor: const Color(0xFFF4F4F4),
                ),
              ),
              const SizedBox(height: 8),
              _scene(drag),
              const SizedBox(height: 8),
              _feedback(drag, question),
              const SizedBox(height: 8),
              _actions(drag),
            ],
          ),
        ),
      ),
    );
  }

  Widget _scene(ActionDragState drag) {
    final size = _placement.size;
    final config = _placement.config;
    final anchor = drag.revealed ? _sprite.approved : drag.anchor + drag.delta;
    Offset scaled(List values) =>
        Offset(values[0] * size.width, values[1] * size.height);
    Rect layer(List offset, List dimensions) {
      final extent = scaled(dimensions);
      return (anchor + scaled(offset)) & Size(extent.dx, extent.dy);
    }

    Widget image(String key, String asset, Rect rect) => Positioned.fromRect(
      rect: rect,
      child: Image.asset(
        asset,
        key: Key(key),
        fit: BoxFit.contain,
        excludeFromSemantics: true,
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: AspectRatio(
        aspectRatio: size.aspectRatio,
        child: Stack(
          fit: StackFit.expand,
          children: [
            FittedBox(
              fit: BoxFit.contain,
              child: SizedBox.fromSize(
                size: size,
                child: Listener(
                  key: const Key('public02-drag-scene'),
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (event) => _down(event, drag),
                  onPointerMove: (event) => _move(event, drag),
                  onPointerUp: (event) => unawaited(_release(event, drag)),
                  onPointerCancel: (event) => drag.cancel(event.pointer),
                  child: Stack(
                    children: [
                      image(
                        'public02-background',
                        '${public02Root}assets/application/application_background.webp',
                        Offset.zero & size,
                      ),
                      image(
                        'public02-shadow',
                        '$public02Root${config['shadow_asset']}',
                        layer(
                          _sprite.spec['shadow_top_left_relative_normalized'],
                          _sprite.spec['shadow_display_size_normalized'],
                        ),
                      ),
                      image(
                        'public02-character',
                        _sprite.asset,
                        _sprite.body(anchor),
                      ),
                      image(
                        'public02-message',
                        '$public02Root${config['message_asset']}',
                        layer(
                          _sprite.spec['message_top_left_relative_normalized'],
                          config['message_size_normalized'],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (drag.busy)
              IgnorePointer(
                child: LayoutBuilder(
                  builder: (context, bounds) => Stack(
                    children: [
                      ResultFeedbackOverlay(
                        correct: drag.success,
                        animation: _effect,
                        bounds: Offset.zero & bounds.biggest,
                        reduceMotion: MediaQuery.disableAnimationsOf(context),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _feedback(ActionDragState drag, Map question) {
    if (_viewHint && drag.hint > 0) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 319),
          child: MannersHintBubble(
            partner: widget.partner,
            stage: drag.hint,
            hintMessages: (question['hints'] as List).cast<String>(),
            profileAsset: public02Profile(widget.partner),
            fitLongestMessage: true,
          ),
        ),
      );
    }
    if (drag.canDrag || drag.pointer != null) return const SizedBox.shrink();
    final feedback = question['feedback'] as Map;
    final message = drag.revealed
        ? '정답을 확인했어요. 성공으로 기록되지 않아요.\n${feedback['correct']}'
        : feedback[drag.dropReason] ?? feedback['collision'];
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const Key('public02-drag-feedback'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFF4F4F4),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            if (!drag.revealed) ...[
              ResultFeedbackSymbol(correct: drag.success, size: 44),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _actions(ActionDragState drag) {
    Widget button(String label, VoidCallback? onPressed) => FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(backgroundColor: const Color(0xFF191D1A)),
      child: Text(label),
    );
    if (drag.busy) return const SizedBox(height: 48);
    if (drag.success || drag.revealed) {
      return button('해설 보기', () => _explain(drag));
    }
    if (drag.phase == ActionPhase.finalFailure) {
      return button('정답 확인', drag.reveal);
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (drag.hint < 2)
          button(
            drag.hint == 0 ? '힌트 보기' : '다음 힌트 보기',
            drag.pointer != null
                ? null
                : () {
                    setState(() => _viewHint = true);
                    drag.showHint();
                  },
          ),
        if (drag.phase == ActionPhase.wrongComplete)
          button('다시 시도하기', () {
            setState(() => _viewHint = false);
            drag.retry();
          }),
      ],
    );
  }
}
