import '../core/prefs.dart';
import '../core/ui_lang.dart';
import '../screens/jlpt_course_screen.dart';
import '../screens/word_unit_flash_screen.dart';

/// 일본어 커리큘럼 = JLPT 두 과정(사용자 2026-11-30 「하나는 1급만 하나는 차근차근 1급까지 1급만은 90일 차근차근은 150일」).
/// N1만 = 급별 JLPT 의 N1 과정 하나, 차근차근 = N5~N1 다섯 과정을 이어 붙인 것. 규격 `~/talkverse/CURRICULUM_SPEC.md` §13.
/// 하루치는 따로 저장하지 않고 급별 JLPT 자료(course.json)를 날 수로 나눠 만든다 — 급별 일수·시험 날·복습 간격은 초안의 정함.
class JlptPlan {
  final String id, title;
  final List<(int level, int days)> spans;

  /// 급 안의 시험 날(없으면 급의 마지막 날).
  final Map<int, List<int>> tests;
  const JlptPlan(this.id, this.title, this.spans, {this.tests = const {}});

  static const n1 = JlptPlan('n1_90', 'N1만 90일', [(1, 90)], tests: {1: [30, 60, 90]});
  static const step = JlptPlan('step_150', '차근차근 150일', [(5, 15), (4, 21), (3, 36), (2, 33), (1, 45)]);
  static const all = [n1, step];
  static const pass = 80;

  int get total => spans.fold(0, (a, s) => a + s.$2);

  /// 무료는 첫날(N1·N2 는 시험 권한, N3 이하는 프로).
  static bool dayFree(int day) => day <= 1;

  /// 차례를 지켜 [n] 덩이로 고르게.
  static List<List<T>> split<T>(List<T> items, int n) {
    final k = items.length ~/ n, r = items.length % n;
    final out = <List<T>>[];
    var i = 0;
    for (var d = 0; d < n; d++) {
      final j = i + k + (d < r ? 1 : 0);
      out.add(items.sublist(i, j));
      i = j;
    }
    return out;
  }

  /// [talks] = 급 → 회화 편 id(차근차근에만 쓴다).
  List<PlanDay> build(List<Map<String, dynamic>> course, {Map<int, List<String>> talks = const {}}) {
    final out = <PlanDay>[];
    for (final (lv, n) in spans) {
      final chs = JlptCourse.chapters(course, lv);
      final exam = tests[lv] ?? [n];
      final study = n - exam.length;
      final flat = [
        for (final ch in chs)
          for (final g in (ch['words'] as List))
            for (final w in (g['w'] as List)) (ch['n'] as int, g as Map<String, dynamic>, w as List),
      ];
      final ws = split(flat, study);
      final ps = split([for (final ch in chs) ...(ch['patterns'] as List).map((e) => '$e')], study);
      final end = <int, int>{for (var d = 0; d < study; d++) for (final w in ws[d]) w.$1: d}; // 장이 끝나는 날
      var d = 0;
      for (var k = 1; k <= n; k++) {
        final day = out.length + 1;
        final isTest = exam.contains(k);
        final groups = <Map<String, dynamic>>[];
        if (!isTest) {
          Map<String, dynamic>? last;
          for (final (_, g, w) in ws[d]) {
            if (!identical(g, last)) groups.add({...g, 'w': <List>[]});
            last = g;
            (groups.last['w'] as List<List>).add(w);
          }
        }
        out.add(PlanDay(
          day: day,
          level: lv,
          test: isTest,
          groups: groups,
          patterns: isTest ? const [] : ps[d],
          chapters: isTest ? const [] : [for (final ch in chs) if (end[ch['n']] == d) ch],
          review: [for (final b in const [1, 3, 7]) if (day - b >= 1) day - b],
        ));
        if (!isTest) d++;
      }
    }
    final dia = [for (final (lv, _) in spans) ...(talks[lv] ?? const <String>[])];
    if (dia.isNotEmpty) {
      final sd = [for (final x in out) if (!x.test) x];
      final parts = split(dia, sd.length);
      for (var i = 0; i < sd.length; i++) {
        sd[i].talks = parts[i];
      }
    }
    return out;
  }
}

class PlanDay {
  final int day, level;
  final bool test;
  final List<Map<String, dynamic>> groups; // 한자 묶음(급별 JLPT 와 같은 꼴)
  final List<String> patterns;
  final List<Map<String, dynamic>> chapters; // 이날 끝나는 장 — 그 장의 대화 읽기·듣기
  final List<int> review; // 복습할 앞 일차
  List<String> talks = const [];
  PlanDay({required this.day, required this.level, required this.test, required this.groups, required this.patterns, required this.chapters, required this.review});

  List<StudyWord> get words => [
    for (final g in groups)
      for (final w in (g['w'] as List)) StudyWord(word: '${w[0]}', kana: '${w[1]}', gloss: UiLang.trWord('${w[2]}')),
  ];

  /// 이날 해야 할 칸. w 낱말 · g 문형 · t:<편> 회화 · r:<장> 읽기 · l:<장> 듣기 · q 복습 문제 · x 시험.
  late final List<String> parts = test
      ? const ['x']
      : [
          if (groups.isNotEmpty) 'w',
          if (patterns.isNotEmpty) 'g',
          for (final id in talks) 't:$id',
          for (final c in chapters) ...[if (c['read'] != null) 'r:${c['n']}', if (c['listen'] != null) 'l:${c['n']}'],
          'q',
        ];
}

/// 진도 — 과정별로 따로. 하루치를 다 하면 다음 일차가 열린다(날짜가 아니라 일차 기준, 하루에 여러 일차 가능).
class PlanProgress {
  final JlptPlan plan;
  final List<PlanDay> days;
  Set<String> done = {}; // '<일차>-<칸>'
  Map<int, String> date = {}; // 마친 일차 → 마친 날
  PlanProgress(this.plan, this.days);

  String get _kDone => 'jlpt_plan_${plan.id}_done';
  String get _kDate => 'jlpt_plan_${plan.id}_date';

  static String ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> load() async {
    final p = await Prefs.getInstance();
    done = (p.getStringList(_kDone) ?? const []).toSet();
    date = {
      for (final e in p.getStringList(_kDate) ?? const <String>[])
        if (e.contains('=') && int.tryParse(e.split('=').first) != null) int.parse(e.split('=').first): e.split('=').last,
    };
  }

  Future<void> mark(PlanDay d, String part, {bool on = true, DateTime? now}) async {
    final was = dayDone(d);
    on ? done.add('${d.day}-$part') : done.remove('${d.day}-$part');
    if (dayDone(d) && !was) date[d.day] ??= ymd(now ?? DateTime.now());
    if (!dayDone(d)) date.remove(d.day);
    final p = await Prefs.getInstance();
    await p.setStringList(_kDone, done.toList());
    await p.setStringList(_kDate, [for (final e in date.entries) '${e.key}=${e.value}']);
  }

  bool has(PlanDay d, String part) => done.contains('${d.day}-$part');
  int doneParts(PlanDay d) => d.parts.where((p) => has(d, p)).length;

  /// 한번 마친 날은 자료가 늘어 칸이 더 생겨도 마친 것으로 둔다.
  bool dayDone(PlanDay d) => d.parts.every((p) => has(d, p));
  bool closed(PlanDay d) => date.containsKey(d.day) || dayDone(d);

  /// 지금 할 일차(모두 마쳤으면 null).
  PlanDay? get current {
    for (final d in days) {
      if (!closed(d)) return d;
    }
    return null;
  }

  bool open(PlanDay d) => closed(d) || d.day <= (current?.day ?? days.length);
  int get finished => days.where(closed).length;
  int finishedOn(DateTime now) => date.values.where((v) => v == ymd(now)).length;
}
