import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:japanese_universe/screens/jlpt_plan_screen.dart';
import 'package:japanese_universe/screens/jlpt_course_screen.dart';
import 'package:japanese_universe/services/jlpt_plan.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final course = (json.decode(File('assets/data/jlpt/course.json').readAsStringSync()) as List).cast<Map<String, dynamic>>();
  final cat = {
    for (final p in (jsonDecode(File('tool/usage_catalog.json').readAsStringSync())['pages'] as List)) p['page'] as String: p['tier'] as String,
  };

  test('두 과정: 90일·150일, 낱말·문형·읽기·듣기가 빠짐없이 한 번씩', () {
    for (final plan in JlptPlan.all) {
      final days = plan.build(course, talks: {5: ['a', 'b', 'c']});
      expect(days.length, plan.total);
      expect([for (final d in days) d.day], [for (var i = 1; i <= plan.total; i++) i]);
      for (final (lv, _) in plan.spans) {
        final chs = JlptCourse.chapters(course, lv);
        final mine = days.where((d) => d.level == lv).toList();
        expect([for (final d in mine) ...d.words.map((w) => w.word)], [for (final c in chs) ...JlptCourse.words(c).map((w) => w.word)]);
        expect([for (final d in mine) ...d.patterns], [for (final c in chs) ...(c['patterns'] as List)]);
        expect([for (final d in mine) ...d.chapters.map((c) => c['n'])], [for (final c in chs) c['n']]);
        expect(mine.last.test, isTrue);
        for (final d in mine.where((d) => !d.test)) {
          expect(d.words, isNotEmpty);
          expect(d.parts.last, 'q');
        }
      }
    }
    final n1 = JlptPlan.n1.build(course);
    expect([for (final d in n1) if (d.test) d.day], [30, 60, 90]);
    expect(n1[9].review, [9, 7, 3]);
    final step = JlptPlan.step.build(course, talks: {5: ['a', 'b', 'c']});
    expect([for (final d in step) if (d.test) d.day], [15, 36, 72, 105, 150]);
    expect([for (final d in step) ...d.talks], ['a', 'b', 'c']);
    expect(step.first.parts, ['w', 'g', 't:a', 'q']);
  });

  test('진도: 하루치를 다 하면 다음 일차가 열리고 하루에 여러 일차', () async {
    SharedPreferences.setMockInitialValues({});
    final pr = PlanProgress(JlptPlan.n1, JlptPlan.n1.build(course));
    await pr.load();
    final d1 = pr.days[0], d2 = pr.days[1];
    expect(pr.current, d1);
    expect(pr.open(d2), isFalse);
    final now = DateTime(2026, 12, 1);
    for (final p in d1.parts) {
      await pr.mark(d1, p, now: now);
    }
    expect(pr.closed(d1), isTrue);
    expect(pr.current, d2);
    for (final p in d2.parts) {
      await pr.mark(d2, p, now: now);
    }
    expect(pr.finishedOn(now), 2);
    final again = PlanProgress(JlptPlan.n1, pr.days);
    await again.load();
    expect(again.finished, 2);
    await again.mark(d2, d2.parts.first, on: false);
    expect(again.current, d2);
  });

  test('화면 목록: 첫날과 N5·N4 무료, N3 프로, N1·N2 는 시험 권한', () {
    expect(cat['plan/n1_90/1'], 'free');
    expect(cat['plan/n1_90/2'], 'exam');
    expect(cat['plan/n1_90/90'], 'exam');
    expect(cat['plan/step_150/1'], 'free');
    expect(cat['plan/step_150/2'], 'free');
    expect(cat['plan/step_150/36'], 'free');
    expect(cat['plan/step_150/37'], 'pro');
    expect(cat['plan/step_150/72'], 'pro');
    expect(cat['plan/step_150/73'], 'exam');
    expect(cat.keys.where((k) => k.startsWith('plan/')).length, 240);
  });

  testWidgets('하루치 화면: 칸이 보이고 마침 표시를 다 하면 다음 일차 버튼', (t) async {
    SharedPreferences.setMockInitialValues({});
    final pr = PlanProgress(JlptPlan.n1, JlptPlan.n1.build(course));
    await pr.load();
    pr.done.clear(); // 앞 시험이 같은 저장소에 남긴 표시
    pr.date.clear();
    for (final w in [320.0, 900.0]) {
      await t.binding.setSurfaceSize(Size(w, 800));
      await t.pumpWidget(MaterialApp(home: JlptPlanDayScreen(progress: pr, day: pr.days[0], patterns: const {})));
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.byKey(const ValueKey('plan-task-w')), findsOneWidget);
      expect(find.byKey(const ValueKey('plan-task-q')), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('plan-next')), findsNothing);
    for (final p in pr.days[0].parts) {
      await t.runAsync(() => pr.mark(pr.days[0], p));
    }
    await t.pumpWidget(MaterialApp(home: JlptPlanDayScreen(key: UniqueKey(), progress: pr, day: pr.days[0], patterns: const {})));
    await t.pump();
    expect(find.byKey(const ValueKey('plan-next')), findsOneWidget);
    await t.pumpWidget(MaterialApp(home: JlptPlanDayScreen(key: UniqueKey(), progress: pr, day: pr.days[29], patterns: const {})));
    await t.pump();
    expect(find.byKey(const ValueKey('plan-task-x')), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.binding.setSurfaceSize(null);
  });
}
