import 'dart:convert';

import 'package:flutter/services.dart';

import 'action_drag_state.dart';
import 'choice_lesson_screen.dart';
import 'partner_selection_screen.dart';

const dining05Root = 'assets/dining05/';
const dining05Id = 'dining-5';
const dining05Title = '술을 따르고 받고 마시는 예절';
const dining05Canvas = Size(902, 507);

const dining05Characters = {
  MannerPartner.dog: ('dog', 'dang'),
  MannerPartner.cat: ('cat', 'nyang'),
  MannerPartner.monkey: ('monkey', 'mong'),
};

Offset _point(List values) =>
    Offset((values[0] as num).toDouble(), (values[1] as num).toDouble());

Future<Map<String, dynamic>> dining05Json(String asset) async =>
    jsonDecode(await rootBundle.loadString(asset)) as Map<String, dynamic>;

class Dining05Scene {
  Dining05Scene(this.config);
  final Map config;

  Rect _rect(String position, String size) {
    final dimensions = _point(config[size]);
    return _point(config[position]) & Size(dimensions.dx, dimensions.dy);
  }

  Rect get paw => _rect('pawOrigin', 'pawSize');
  Rect get patch => _rect('patchOrigin', 'patchSize');
  Offset get anchor => _point(config['anchor']);
  String get base => config['base'];
  String get initialPatch => config['patch'];
  String get movingPaw => config['paw'];
  Iterable<Map> get regions => (config['regions'] as List).cast<Map>();
  String get demonstration =>
      regions.firstWhere((r) => r['status'] == 'correct')['result'];
  String correctAsset(String state) => config['correct'][state];
  Iterable<String> get assets => [
    base,
    initialPatch,
    movingPaw,
    ...(config['correct'] as Map).values.cast<String>(),
  ];

  ActionDrop judge(Offset pointer, Offset at) {
    final bounds = Offset.zero & dining05Canvas;
    if (!bounds.contains(pointer) || !bounds.contains(at)) {
      return (phase: ActionPhase.initial, reason: 'outside', anchor: at);
    }
    Map? best;
    var bestDistance = double.infinity;
    var incorrect = false;
    for (final region in regions) {
      final delta = at - _point(region['center']);
      final radii = _point(region['radii']);
      final dx = delta.dx / radii.dx;
      final dy = delta.dy / radii.dy;
      final distance = dx * dx + dy * dy;
      if (distance > 1) continue;
      if (region['status'] == 'correct' && distance < bestDistance) {
        best = region;
        bestDistance = distance;
      }
      if (region['status'] == 'confirmed_incorrect') incorrect = true;
    }
    if (best != null) {
      return (
        phase: ActionPhase.correctJustJudged,
        reason: best['result'],
        anchor: at,
      );
    }
    return (
      phase: incorrect ? ActionPhase.wrongJustJudged : ActionPhase.initial,
      reason: incorrect ? 'chin' : 'unclassified',
      anchor: at,
    );
  }
}

class Dining05Data {
  const Dining05Data(this.copy, this.scenes);
  final Map<String, dynamic> copy, scenes;

  static Future<Dining05Data> load() async {
    final files = await Future.wait([
      dining05Json('${dining05Root}content.json'),
      dining05Json('${dining05Root}scenes.json'),
    ]);
    return Dining05Data(files[0], files[1]);
  }

  Dining05Scene scene(MannerPartner partner, String stage) =>
      Dining05Scene(scenes[dining05Characters[partner]!.$2][stage]);

  Map<String, dynamic> education(String stage) => {
    ...copy['education'][stage],
    'sources': copy['sources'],
  };

  ChoiceLessonData application(MannerPartner partner) {
    Map<String, dynamic> mapped(String state) => {
      for (final entry in dining05Characters.entries)
        entry.value.$1: scenes[entry.value.$2]['application'][state],
    };
    final info = copy['application'] as Map;
    return ChoiceLessonData(
      {
        ...info,
        'situation': (info['situation'] as String).replaceAll(
          '{characterName}',
          partner.name,
        ),
      },
      education('application'),
      {
        'canvasSize': [904, 516],
        'sceneKey': 'dining05-application-scene',
        'sceneDescription': '선배와 같은 식탁에 앉아 술잔을 든 장면',
        'completedScenes': mapped('initial'),
        'correctSequence': [
          {
            'scenes': mapped('correct'),
            'description': '선배에게서 고개를 살짝 돌려 술잔을 든 장면',
          },
        ],
        'profiles': {
          for (final value in dining05Characters.values)
            value.$1: 'assets/subway01/${value.$1}_thinking.webp',
        },
      },
    );
  }
}
