import 'package:flutter/material.dart';

import 'main.dart' show MannersPrototype, prepareApp;
import 'backend.dart';
import 'fake/fake_backend.dart';
import 'screens/common_result_popup.dart';
import 'screens/lesson_result_audio.dart';

export 'main.dart' show MannersPrototype;

/// UI preview: fake backend only; no login or live service initialization.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await prepareApp();
  backend = FakeBackend.preset(
    const String.fromEnvironment('FAKE', defaultValue: 'guest'),
  );
  runApp(
    ResultPopupAudioScope(
      play: playBundledResultSound,
      child: const MannersPrototype(),
    ),
  );
}
