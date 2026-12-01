// 에셋 검사 (ADR 0011 §5): webp만, 긴 변 1536px·300KB 이하, stages/는 평평하고 한글 없는 json.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import '../tool/check_assets.dart';

/// 머리만 쓴 VP8X webp. 그림 데이터는 없고 [size]바이트가 되게 0으로 채운다.
Uint8List webp(int w, int h, {int size = 30}) {
  final b = Uint8List(size);
  b.setAll(0, 'RIFF'.codeUnits);
  ByteData.sublistView(b).setUint32(4, size - 8, Endian.little);
  b.setAll(8, 'WEBPVP8X'.codeUnits);
  ByteData.sublistView(b).setUint32(16, 10, Endian.little);
  for (var i = 0; i < 3; i++) {
    b[24 + i] = ((w - 1) >> (8 * i)) & 0xff;
    b[27 + i] = ((h - 1) >> (8 * i)) & 0xff;
  }
  return b;
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('assets'));
  tearDown(() => dir.deleteSync(recursive: true));

  void put(String path, List<int> bytes) => (File('${dir.path}/$path')..createSync(recursive: true)).writeAsBytesSync(bytes);
  List<String> check() => checkAssets(dir.path);

  test('규칙에 맞는 파일만 있으면 오류가 없다', () {
    put('content.json', utf8.encode('{"제목": 1}')); // stages/ 밖 json은 한글이 있어도 된다
    put('a/b.webp', webp(1536, 1024));
    put('stages/T-bus.bg.webp', webp(100, 100, size: 307200));
    put('stages/T-bus.json', '{"x": 1}'.codeUnits);
    expect(check(), isEmpty);
  });

  test('webp가 아닌 그림은 오류다', () {
    put('x/a.png', [0]);
    put('b.JPG', [0]);
    expect(check(), unorderedEquals(['x/a.png: webp가 아닌 그림', 'b.JPG: webp가 아닌 그림']));
  });

  test('긴 변이 1536px을 넘으면 오류다 (머리만 읽는다)', () {
    put('wide.webp', webp(1600, 900));
    put('tall.webp', webp(900, 1537));
    expect(check(), unorderedEquals(['wide.webp: 1600×900, 긴 변 1536px 초과', 'tall.webp: 900×1537, 긴 변 1536px 초과']));
  });

  test('300KB(307,200바이트)를 넘으면 오류다', () {
    put('big.webp', webp(100, 100, size: 307201));
    expect(check(), ['big.webp: 307201바이트, 300KB 초과']);
  });

  test('읽을 수 없는 webp 머리는 오류다', () {
    put('bad.webp', 'not a webp'.codeUnits);
    expect(check(), ['bad.webp: webp 머리를 읽지 못함']);
  });

  test('stages/에는 하위 폴더, webp·json이 아닌 파일, 한글이 든 json이 없다', () {
    put('stages/x/T-bus.bg.webp', webp(10, 10));
    put('stages/notes.txt', 'a'.codeUnits);
    put('stages/T-bus.json', utf8.encode('{"label": "버스"}'));
    expect(
      check(),
      unorderedEquals([
        'stages/x: stages/에 하위 폴더',
        'stages/notes.txt: stages/에는 webp와 json만',
        'stages/T-bus.json: 한글이 있음(문장은 content.json에)',
      ]),
    );
  });

  test('지금 assets/에서는 긴 변을 넘는 두 파일만 오류였다(줄인 뒤 0개)', () {
    expect(checkAssets('assets'), isEmpty);
  });

  test('CLI는 오류를 한 줄씩 찍고 1로, 없으면 0으로 끝난다', () async {
    put('a.png', [0]);
    final bad = await Process.run('dart', ['run', 'tool/check_assets.dart', dir.path]);
    expect(bad.exitCode, 1);
    expect((bad.stdout as String).split('\n'), contains(endsWith('a.png: webp가 아닌 그림'))); // 앞에 빌드 훅 출력이 붙을 수 있다
    File('${dir.path}/a.png').deleteSync();
    final ok = await Process.run('dart', ['run', 'tool/check_assets.dart', dir.path]);
    expect(ok.exitCode, 0);
  });
}
