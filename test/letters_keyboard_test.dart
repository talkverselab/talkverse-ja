import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:japanese_universe/screens/kana_keyboard_screen.dart';
import 'package:japanese_universe/screens/letters_sounds_screen.dart';

/// 글자와 발음 조음도·예시 고르기, 가나 키보드 맞춰 보기.
void main() {
  test('every kana in the strip has an articulation picture that exists', () {
    for (var set = 0; set < 3; set++) {
      for (final row in KanaStrip.rows(set)) {
        for (final k in row) {
          final a = articulationOf(k.romaji);
          expect(a, isNotNull, reason: k.romaji);
          expect(File(a!.asset).existsSync(), isTrue, reason: a.asset);
        }
      }
    }
  });

  test('examples: starts-with first, katakana prefers katakana words', () {
    const pool = [
      SoundExample('今日', 'きょう', '오늘', 'L0', 1),
      SoundExample('行く', 'いく', '가다', 'L0', 2),
      SoundExample('聞く', 'きく', '듣다', 'L1', 120),
      SoundExample('ケーキ', 'ケーキ', '케이크', 'L1', 200),
    ];
    const ki = KanaCell('き', 'キ', 'ki');
    expect(SoundExamples.pick(pool, ki).map((e) => e.word), ['聞く', 'ケーキ', '今日']);
    expect(SoundExamples.pick(pool, ki, katakana: true).first.word, 'ケーキ');
  });

  test('kana typing accepts kana, katakana-as-hiragana and kanji spelling', () {
    const it = TypeItem('大丈夫です。', 'だいじょうぶです。', '괜찮아요.');
    expect(KanaTyping.done('だいじょうぶです', it), isTrue);
    expect(KanaTyping.done('大丈夫です', it), isTrue);
    expect(KanaTyping.done('だいじょうぶ', it), isFalse);
    expect(KanaTyping.matched('だいじ', it.kana), 3);
    expect(KanaTyping.done('コーヒー', const TypeItem('コーヒー', 'コーヒー', '커피')), isTrue);
  });

  testWidgets('letters screen: choosing a letter changes the panel', (tester) async {
    LettersSoundsScreen.muted = true;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: LettersSoundsScreen()));
    await tester.pump(const Duration(seconds: 2));
    expect(find.byKey(const ValueKey('articulation-a_vowel')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('letters-cell-ka-10')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('articulation-k')), findsOneWidget);
    expect(find.byKey(const ValueKey('articulation-spot')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
