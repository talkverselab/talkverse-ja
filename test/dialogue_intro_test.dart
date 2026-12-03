import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:japanese_universe/services/cum_words.dart';
import 'package:japanese_universe/services/dialogue_service.dart';
import 'package:japanese_universe/services/learner_prefs.dart';
import 'package:japanese_universe/widgets/dialogue_preview.dart';
import 'package:japanese_universe/widgets/selectable_ja_text.dart';

/// vi 체크리스트 2-5·2-6(2026-12-03): 회화 앞 「문법 한 장」과 「누적 단어 포함」.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('문법 한 장: 우산 편(r0_love_a5)의 태그·note 문형을 대사 차례로 뽑는다', () async {
    final j = jsonDecode(File('assets/data/dialogues/R0/love/r0_love_a5.json').readAsStringSync()) as Map<String, dynamic>;
    final hits = await buildGrammar(Dialogue.fromJson(j));
    final titles = hits.map((h) => h.title).toList();
    expect(titles.length, lessThanOrEqualTo(kGrammarMax));
    expect(titles, containsAll(['〜だけ', '〜てくる']));
    // 「から 이유」의 한국어 꼬리는 이름에서 뗀다
    expect(titles.where((t) => t.contains('이유')), isEmpty);
    for (final h in hits) {
      expect(h.meaning, isNotEmpty, reason: h.title);
    }
  });

  testWidgets('누적 단어 포함: 켜면 레마 밖 가나 낱말(だ·よ)에 노란 줄', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.runAsync(() => CumWords.instance.ensureLoaded());
    expect(CumWords.instance.has('だ'), isTrue);
    expect(CumWords.instance.has('って'), isTrue);
    LearnerPrefs.cumWords.value = false;
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: SelectableJaText(text: '雨だよ', cum: true))));
    await t.pump();
    expect(find.byWidgetPredicate((w) => w.key is ValueKey && '${(w.key as ValueKey).value}'.startsWith('cum-')), findsNothing);
    LearnerPrefs.cumWords.value = true;
    await t.pump();
    final marked = find.byWidgetPredicate((w) => w.key is ValueKey && '${(w.key as ValueKey).value}'.startsWith('cum-'));
    expect(marked, findsWidgets);
    expect(find.descendant(of: marked, matching: find.text('だよ')).evaluate().isNotEmpty || find.descendant(of: marked, matching: find.text('だ')).evaluate().isNotEmpty, isTrue);
    LearnerPrefs.cumWords.value = false;
  });
}
