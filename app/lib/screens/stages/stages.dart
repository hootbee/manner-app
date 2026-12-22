// 연출 목록과 답 자리(ADR 0011 §3). 목록에 없거나 형식이 다르면 기본 위젯을 그린다.
import 'package:flutter/material.dart';

import '../../backend.dart';
import '../keep_words.dart';

typedef StageBuilder = Widget Function(Question q, Explanation? e, void Function(Answer) answer); // e는 답한 뒤에만 있다

class Stage {
  const Stage(this.format, this.ids, this.build);
  final Type format; // ChoiceQuestion, OrderQuestion, PositionQuestion, OxQuestion 중 하나
  final Set<String> ids; // 이 연출이 낼 수 있는 답 id. 검사용
  final StageBuilder build;
}

const stages = <String, Stage>{};

/// 공통 문제 화면이 부른다. 목록에 없거나 형식이 다르면 기본 위젯이다.
Widget answerArea(Question q, Explanation? e, void Function(Answer) answer) {
  final s = stages[q.scenario];
  return s != null && s.format == q.runtimeType ? s.build(q, e, answer) : defaultAnswer(q, e, answer);
}

/// 4형식 기본 위젯. e가 있으면 정답을 표시하고 더 받지 않는다.
Widget defaultAnswer(Question q, Explanation? e, void Function(Answer) answer) => switch (q) {
      PositionQuestion(:final spots) => _Buttons(
          [for (final s in spots) (s.id, s.label)],
          e,
          (id) => answer(PickSpot(id)),
        ),
      ChoiceQuestion(:final options) => _Buttons(
          [for (final o in options) (o.id, o.text)],
          e,
          (id) => answer(PickOption(id)),
        ),
      OxQuestion() => _Buttons(const [('o', 'O'), ('x', 'X')], e, (id) => answer(PickOx(id == 'o'))),
      OrderQuestion(:final cards) => _Order(cards, e, answer),
    };

class _Buttons extends StatelessWidget {
  const _Buttons(this.items, this.e, this.pick);
  final List<(String, String)> items; // (답 id, 글자)
  final Explanation? e;
  final void Function(String id) pick;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (id, text) in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton.icon(
                onPressed: e == null ? () => pick(id) : null,
                icon: e != null && e!.correct.contains(id) ? const Icon(Icons.check_circle, color: Colors.green) : null,
                label: Text(keepWords(text), semanticsLabel: text),
              ),
            ),
        ],
      );
}

/// 카드를 맞는 순서대로 누른 뒤 확정한다. 누른 카드를 다시 누르면 뺀다.
class _Order extends StatefulWidget {
  const _Order(this.cards, this.e, this.answer);
  final List<Option> cards;
  final Explanation? e;
  final void Function(Answer) answer;

  @override
  State<_Order> createState() => _OrderState();
}

class _OrderState extends State<_Order> {
  final _picked = <String>[];

  @override
  Widget build(BuildContext context) {
    final e = widget.e;
    if (e != null) {
      final text = {for (final c in widget.cards) c.id: c.text};
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, id) in e.correct.indexed)
            ListTile(leading: CircleAvatar(child: Text('${i + 1}')), title: Text(keepWords(text[id] ?? id), semanticsLabel: text[id] ?? id)),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final c in widget.cards)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OutlinedButton.icon(
              onPressed: () => setState(() => _picked.contains(c.id) ? _picked.remove(c.id) : _picked.add(c.id)),
              icon: _picked.contains(c.id) ? CircleAvatar(radius: 12, child: Text('${_picked.indexOf(c.id) + 1}')) : null,
              label: Text(keepWords(c.text), semanticsLabel: c.text),
            ),
          ),
        FilledButton(
          onPressed: _picked.length == widget.cards.length ? () => widget.answer(PlaceOrder(List.of(_picked))) : null,
          child: const Text('순서 확정'),
        ),
      ],
    );
  }
}
