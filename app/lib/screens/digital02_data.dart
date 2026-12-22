import 'dart:convert';

import 'package:flutter/services.dart';

import 'choice_lesson_screen.dart';
import 'partner_selection_screen.dart';

const digital02Root = 'assets/digital02/';
const digital02Id = 'digital-2';
const digital02Title = '타인의 사생활 존중';

const digital02Characters = {
  MannerPartner.dog: ('dog', 'dangdang'),
  MannerPartner.cat: ('cat', 'nyangnyang'),
  MannerPartner.monkey: ('monkey', 'mongmong'),
};

String digital02Profile(MannerPartner partner) =>
    'assets/subway01/${digital02Characters[partner]!.$1}_thinking.webp';

Rect digital02Rect(List<dynamic> values) => Rect.fromLTWH(
  (values[0] as num).toDouble(),
  (values[1] as num).toDouble(),
  (values[2] as num).toDouble(),
  (values[3] as num).toDouble(),
);

Future<Map<String, dynamic>> readDigital02(String file) async =>
    jsonDecode(await rootBundle.loadString('$digital02Root$file'))
        as Map<String, dynamic>;

class Digital02Content {
  const Digital02Content(this.copy, this.mapping);
  final Map<String, dynamic> copy, mapping;

  static Future<Digital02Content> load() async {
    final files = await Future.wait([
      readDigital02('content.json'),
      readDigital02('asset_mapping.json'),
    ]);
    return Digital02Content(files[0], files[1]);
  }

  Map scene(String stage, MannerPartner partner) =>
      (mapping['assets'] as List).cast<Map>().singleWhere(
        (entry) =>
            entry['stage'] == stage &&
            entry['character_id'] == digital02Characters[partner]!.$2,
      );

  Map<String, dynamic> education(String stage) {
    final education = copy['education'][stage] as Map<String, dynamic>;
    return {
      ...education,
      'sources': [for (final id in education['sourceIds']) copy['sources'][id]],
    };
  }

  ChoiceLessonData get basic {
    final asset = scene('basic', MannerPartner.dog);
    return ChoiceLessonData(copy['basic'], education('basic'), {
      'canvasSize': [asset['width'], asset['height']],
      'sceneDescription': '카페에서 친구들과 찍은 단체 사진을 전체 공개로 게시하기 전의 화면',
      'completedScenes': {
        for (final entry in digital02Characters.entries)
          entry.value.$1: scene('basic', entry.key)['path'],
      },
      'profiles': {
        for (final entry in digital02Characters.entries)
          entry.value.$1: digital02Profile(entry.key),
      },
    });
  }
}
