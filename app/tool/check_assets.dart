// 에셋 검사 (ADR 0011 §5). 사용법: dart run tool/check_assets.dart assets
// 1. 그림은 .webp만. 2. webp는 긴 변 1536px, 307,200바이트 이하. 3. stages/는 평평하고 webp·json만, json에 한글 없음.
// 오류를 한 줄씩 찍고 종료 코드 1, 없으면 0. dart:io만 쓴다(새 패키지 없음).
import 'dart:io';
import 'dart:typed_data';

const maxSide = 1536, maxBytes = 307200;
final _otherImage = RegExp(r'\.(png|jpe?g|gif|bmp)$', caseSensitive: false);
final _hangul = RegExp('[가-힣]');

/// [root] 아래 파일을 검사해 "상대 경로: 이유"를 돌려준다.
List<String> checkAssets(String root) {
  final out = <String>[];
  final base = Directory(root).absolute.path;
  for (final e in Directory(root).listSync(recursive: true)) {
    final path = e.absolute.path.substring(base.length + 1).replaceAll(r'\', '/');
    final inStages = path.startsWith('stages/');
    if (e is Directory) {
      if (inStages) out.add('$path: stages/에 하위 폴더');
      continue;
    }
    if (e is! File) continue;
    if (inStages && path.indexOf('/', 'stages/'.length) >= 0) continue; // 하위 폴더는 위에서 알렸다
    if (_otherImage.hasMatch(path)) {
      out.add('$path: webp가 아닌 그림');
    } else if (path.endsWith('.webp')) {
      final bytes = e.readAsBytesSync();
      final size = webpSize(bytes);
      if (size == null) {
        out.add('$path: webp 머리를 읽지 못함');
      } else if (size.w > maxSide || size.h > maxSide) {
        out.add('$path: ${size.w}×${size.h}, 긴 변 ${maxSide}px 초과');
      }
      if (bytes.length > maxBytes) out.add('$path: ${bytes.length}바이트, 300KB 초과');
    } else if (inStages && !path.endsWith('.json')) {
      out.add('$path: stages/에는 webp와 json만');
    } else if (inStages && _hangul.hasMatch(e.readAsStringSync())) {
      out.add('$path: 한글이 있음(문장은 content.json에)');
    }
  }
  return out;
}

/// RIFF 머리의 첫 청크(VP8·VP8L·VP8X)에서 가로·세로를 읽는다. 아니면 null.
({int w, int h})? webpSize(Uint8List b) {
  if (b.length < 30 || String.fromCharCodes(b, 0, 4) != 'RIFF' || String.fromCharCodes(b, 8, 12) != 'WEBP') return null;
  final d = ByteData.sublistView(b);
  int u24(int i) => b[i] | b[i + 1] << 8 | b[i + 2] << 16;
  return switch (String.fromCharCodes(b, 12, 16)) {
    'VP8 ' => (w: d.getUint16(26, Endian.little) & 0x3fff, h: d.getUint16(28, Endian.little) & 0x3fff),
    'VP8L' => (w: (d.getUint32(21, Endian.little) & 0x3fff) + 1, h: (d.getUint32(21, Endian.little) >> 14 & 0x3fff) + 1),
    'VP8X' => (w: u24(24) + 1, h: u24(27) + 1),
    _ => null,
  };
}

void main(List<String> args) {
  final issues = checkAssets(args.single);
  issues.forEach(stdout.writeln);
  exitCode = issues.isEmpty ? 0 : 1;
}
