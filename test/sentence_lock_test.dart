import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:japanese_universe/screens/dialogue_screen.dart';
import 'package:japanese_universe/screens/sentence_units_screen.dart';
import 'package:japanese_universe/services/dialogue_service.dart';
import 'package:japanese_universe/services/paywall_gate.dart';
import 'package:japanese_universe/services/purchase.dart';
import 'package:japanese_universe/services/word_examples.dart';
import 'package:japanese_universe/widgets/episode_play_pane.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 잠긴 회화의 문장이 목록 밖의 길(문장 단원·낱말 예문·「이 회화로」)로 새지 않는지(2026-12-29).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final pass = {'lang_ja_1m': DateTime.now().add(const Duration(days: 30)).millisecondsSinceEpoch};
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Purchase.owned.value = const {};
  });
  tearDown(() => Purchase.owned.value = const {});

  test('문장 단원 — 이용권이 없으면 열린 편의 줄만, 있으면 모두', () async {
    await Future.wait([DialogueService.instance.ensureLoaded(), PaywallGate.ensure()]);
    for (final r in ['R1', 'R2', 'R3', 'R4']) {
      Purchase.owned.value = const {};
      final free = sentenceUnits(r).expand((u) => u).toList();
      expect(free, isNotEmpty, reason: r);
      expect(free.every((c) => PaywallGate.dialogueFree(c.d)), isTrue, reason: r);
      Purchase.owned.value = pass;
      final all = sentenceUnits(r).expand((u) => u).toList();
      expect(all.length, greaterThan(free.length), reason: r);
      expect(all.any((c) => !PaywallGate.dialogueFree(c.d)), isTrue, reason: r);
    }
  });

  test('낱말 예문 — 잠긴 편에만 있는 낱말은 문장 대신 이용권 안내', () async {
    await WordExamples.instance.ensureLoaded();
    final locked = DialogueService.instance.all.where((d) => !PaywallGate.dialogueFree(d));
    final words = {for (final d in locked) for (final t in d.turns) for (final l in t.lemmas) l.base}..removeWhere((w) => w.isEmpty || w.contains(RegExp('[～〜~]'))); // 「～君」 꼴은 찾기에서 물결표를 떼므로 뺀다
    var only = 0;
    for (final w in words) {
      final ex = WordExamples.instance.find(w, max: 12);
      expect(ex.every((e) => PaywallGate.dialogueFree(e.dialogue)), isTrue, reason: w);
      if (WordExamples.instance.onlyLocked(w)) {
        only++;
        expect(ex, isEmpty, reason: w);
      }
    }
    expect(only, greaterThan(0));
    Purchase.owned.value = pass;
    expect(words.where((w) => WordExamples.instance.find(w).isEmpty), isEmpty);
    expect(words.where(WordExamples.instance.onlyLocked), isEmpty);
  });

  test('회화 첫 화면 카드 — 마지막으로 연 편이 잠겼으면 열린 첫 편', () async {
    await Future.wait([DialogueService.instance.ensureLoaded(), PaywallGate.ensure()]);
    final list = DialogueService.instance.list(region: 'R2');
    final locked = list.firstWhere((d) => !PaywallGate.dialogueFree(d));
    final open = list.firstWhere(PaywallGate.dialogueFree);
    expect(PaywallGate.cardDialogue(locked, list), open);
    expect(PaywallGate.cardDialogue(null, [locked]), isNull);
    expect(PaywallGate.cardDialogue(open, const []), open);
    Purchase.owned.value = pass;
    expect(PaywallGate.cardDialogue(locked, list), locked);
  });

  testWidgets('「이 회화로」 — 잠긴 편은 본문 대신 안내', (t) async {
    await t.runAsync(() => Future.wait([DialogueService.instance.ensureLoaded(), PaywallGate.ensure()]));
    final d = DialogueService.instance.all.firstWhere((d) => !PaywallGate.dialogueFree(d));
    await t.pumpWidget(MaterialApp(
      home: Builder(builder: (c) => TextButton(onPressed: () => openDialogueAt(c, d, 2), child: const Text('go'))),
    ));
    await t.tap(find.text('go'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.text('이용권이 있으면 이 편을 볼 수 있어요'), findsOneWidget);
    expect(find.byType(EpisodePlayPane), findsNothing);
  });
}
