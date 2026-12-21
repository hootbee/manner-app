import 'package:flutter/widgets.dart';

/// 한글이 어절 중간에서 줄바꿈되지 않게, 어절 안 글자 사이에 word joiner(U+2060)를 넣는다.
/// Flutter `Text`에는 CSS `word-break: keep-all` 같은 옵션이 없다. 화면 읽기용 원문은 `semanticsLabel`로 넘긴다.
String keepWords(String text) =>
    text.split(' ').map((w) => w.characters.join('\u2060')).join(' ');
