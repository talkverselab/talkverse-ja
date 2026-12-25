import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:japanese_universe/services/curriculum_plan.dart';
import 'package:japanese_universe/services/entitlement.dart';
import 'package:japanese_universe/services/paywall_gate.dart';
import 'package:japanese_universe/services/purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 이용권 잠금 경계 — 1단계 열림 · 2단계 잠김 · 이용권 있으면 열림(PAYWALL_SPEC §5).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late CurriculumPlan plan;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    plan = CurriculumPlan.fromJson(json.decode(File('assets/curriculum_ja.json').readAsStringSync()) as Map);
    Purchase.owned.value = const {};
  });

  test('묶은 JSON — 1단계만 무료, JLPT 준비는 N5·N4 무료, 언어감각 무료 5급(S0 영상 급 + S1~S5, 사용자 11-29 전 언어 통일)', () {
    expect(plan.rev, greaterThanOrEqualTo(2));
    expect(plan.stages.first.free, isTrue);
    expect(plan.stages.skip(1).every((s) => !s.free), isTrue);
    // JLPT 준비는 N5·N4 만 무료(사용자 2026-11-30 「N4까지는 무료」)
    expect([for (final l in plan.prep.expand((p) => p.levels)) if (l.free) l.key], ['jlpt:N5', 'jlpt:N4']);
    expect(plan.rev, greaterThanOrEqualTo(6)); // 서버 rev 보다 높게
    expect(plan.freeSenseLevels, 5);
  });

  test('free 값이 없으면 1단계만 무료', () {
    final p = CurriculumPlan.fromJson({
      'stages': [
        {'n': 1, 'dialogueIds': []},
        {'n': 2, 'dialogueIds': []},
      ],
      'prep': [
        {'id': 'jlpt', 'levels': [{'id': 'N5', 'dialogueIds': []}]}
      ],
    });
    expect(p.stages.map((s) => s.free), [true, false]);
    expect(p.byKey('jlpt:N5')!.free, isFalse);
  });

  test('회화 편 기본 규칙(편 파일에 free 가 없을 때) — R0 은 열림, R1 이상은 무료 단계 편만', () {
    expect(isDialogueFree('r0_x', 'R0', plan), isTrue);
    expect(isDialogueFree('r1_x', 'R1', null), isFalse);
    final r2 = plan.stages[1].dialogueIds.first;
    expect(isDialogueFree(r2, 'R2', plan), isFalse);
    expect(isDialogueFree(r2, 'R2', null), isFalse);
  });

  test('무료 범위(편 파일 free, 2026-12-03) — L0 전부 · L1 주제마다 절반 · L2~L4 다섯 편씩', () {
    final byReg = <String, List<bool>>{};
    for (final f in Directory('assets/data/dialogues').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.json'))) {
      final j = jsonDecode(f.readAsStringSync());
      if (j is! Map || j['free'] is! bool) continue;
      if ((j['series'] as String? ?? '').isNotEmpty) {
        expect(j['free'], isTrue, reason: '필수 회화 ${j['id']} 는 모두 무료'); // 절반 규칙과 따로 센다
        continue;
      }
      byReg.putIfAbsent(j['region'] as String, () => []).add(j['free'] as bool);
    }
    int n(String r) => byReg[r]!.where((x) => x).length;
    expect(byReg['R0']!.every((x) => x), isTrue);
    expect(n('R1'), inInclusiveRange(byReg['R1']!.length ~/ 2, byReg['R1']!.length ~/ 2 + 6)); // 주제마다 절반(올림)
    for (final r in ['R2', 'R3', 'R4']) {
      expect(n(r), 5, reason: r);
    }
  });

  test('이용권 — 그 언어 상품이나 종합이 유효하면 열림, 다른 언어·끝난 구독은 아님', () async {
    await Entitlement.set(false);
    expect(PaywallGate.premium, isFalse);
    final later = DateTime.now().add(const Duration(days: 30)).millisecondsSinceEpoch;
    final past = DateTime.now().subtract(const Duration(days: 1)).millisecondsSinceEpoch;
    Purchase.owned.value = {'lang_zh_1y': later};
    expect(PaywallGate.premium, isFalse);
    Purchase.owned.value = {'lang_ja_1m': past};
    expect(PaywallGate.premium, isFalse);
    Purchase.owned.value = {'lang_ja_1m': later};
    expect(PaywallGate.premium, isTrue);
    Purchase.owned.value = {'all_life': 0};
    expect(PaywallGate.premium, isTrue);
  });

  test('언어감각 — 1급 무료, 2급부터 잠김', () {
    expect(PaywallGate.senseLevelFree(0), isTrue);
    expect(PaywallGate.senseLevelFree(1), isFalse);
  });
}
