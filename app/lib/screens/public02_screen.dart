import 'package:flutter/material.dart';

import 'choice_lesson_screen.dart';
import 'partner_selection_screen.dart';
import 'public02_application_screen.dart';
import 'public02_placement.dart';
import 'topic_completion.dart';

class Public02Screen extends StatelessWidget {
  const Public02Screen({super.key, required this.partner});
  final MannerPartner partner;

  @override
  Widget build(BuildContext context) => ChoiceLessonScreen(
    partner: partner,
    number: 2,
    keyPrefix: 'public02',
    assetRoot: public02Root,
    progressHeader: public02Progress(),
    enhancedFeedback: true,
    filledHints: true,
    fitLongestHint: true,
    dataLoader: () async {
      final content = await loadPublic02Json('${public02Root}content.json');
      return ChoiceLessonData(content['basic'], content['education']['basic'], {
        'canvasSize': [880, 528],
        'sceneFrame': true,
        'sceneDescription': '친구들과 좁은 인도를 나란히 걷는 장면',
        'completedScenes': {
          for (final entry in public02Characters.entries)
            public02Species(entry.key):
                'assets/basic/basic_${entry.value}_scene.webp',
        },
        'profiles': {
          for (final partner in MannerPartner.values)
            public02Species(partner): public02Profile(partner),
        },
      });
    },
    applicationBuilder: (_, revealed) => Public02ApplicationScreen(
      partner: partner,
      basicOutcome: revealed
          ? LearningEnd.answerRevealed
          : LearningEnd.directCorrect,
    ),
  );
}
