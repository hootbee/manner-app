import 'package:flutter/material.dart';

import 'choice_lesson_screen.dart';
import 'digital02_data.dart';
import 'digital02_application_screen.dart';
import 'topic_completion.dart';
import 'partner_selection_screen.dart';

class Digital02Screen extends StatelessWidget {
  const Digital02Screen({super.key, required this.partner});

  final MannerPartner partner;

  @override
  Widget build(BuildContext context) => ChoiceLessonScreen(
    partner: partner,
    number: 2,
    keyPrefix: 'digital02-basic',
    assetRoot: digital02Root,
    progressHeader: digital02Progress(),
    enhancedFeedback: true,
    filledHints: true,
    fitLongestHint: true,
    dataLoader: () async => (await Digital02Content.load()).basic,
    applicationBuilder: (_, revealed) => Digital02ApplicationScreen(
      partner: partner,
      basicOutcome: revealed
          ? LearningEnd.answerRevealed
          : LearningEnd.directCorrect,
    ),
  );
}
