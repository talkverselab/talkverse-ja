import 'dart:math';

import 'package:flutter/material.dart' hide Text;

import '../core/l10n.dart';
import '../core/pane.dart';
import '../core/platform.dart';
import '../core/theme.dart';
import '../services/curriculum_service.dart';
import '../services/dialogue_service.dart';
import '../services/jlpt_plan.dart';
import '../services/paywall_gate.dart';
import '../services/usage_pages.dart';
import '../widgets/japanese_decor.dart';
import 'dialogue_screen.dart';
import 'jlpt_course_screen.dart';
import 'jlpt_patterns_screen.dart';
import 'word_unit_flash_screen.dart';
import '../core/tr_text.dart';

const _kSet = 20;

/// 과정 자료를 모두 읽는다(급별 JLPT·문형·커리큘럼의 급수별 회화).
Future<(PlanProgress, Map<String, Map<String, dynamic>>)> loadJlptPlan(JlptPlan plan) async {
  final course = await JlptCourse.load();
  final pats = {for (final p in await JlptPatterns.load()) '${p['id']}': p};
  final talks = <int, List<String>>{};
  if (plan == JlptPlan.step) {
    try {
      final svc = CurriculumService.instance;
      await svc.ensureLoaded();
      for (final p in svc.plan.prep.where((p) => p.id == 'jlpt')) {
        for (final l in p.levels) {
          final lv = l.jlptLevel;
          if (lv != null) talks[lv] = [for (final id in l.dialogueIds) if (DialogueService.instance.byId(id) != null) id];
        }
      }
    } catch (_) {} // 회화를 못 읽어도 낱말·문형은 할 수 있게
  }
  final pr = PlanProgress(plan, plan.build(course, talks: talks));
  await pr.load();
  return (pr, pats);
}

Widget _box({required Widget child, VoidCallback? onTap, Color? border, Key? key}) => Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: border ?? AppColors.line, width: border == null ? 1 : 1.6)),
      child: Material(
        color: Colors.transparent,
        child: InkWell(key: key, borderRadius: BorderRadius.circular(12), onTap: onTap, child: Padding(padding: const EdgeInsets.all(12), child: child)),
      ),
    );

/// 홈·커리큘럼 화면의 과정 카드.
class JlptPlanCard extends StatelessWidget {
  final JlptPlan plan;
  const JlptPlanCard({super.key, required this.plan});

  @override
  Widget build(BuildContext context) => _box(
        key: ValueKey('plan-card-${plan.id}'),
        onTap: () => openPane(context, (_) => JlptPlanScreen(plan: plan)),
        child: Row(children: [
          SealStamp(text: plan == JlptPlan.n1 ? 'N1' : 'N5', size: 40, color: plan == JlptPlan.n1 ? AppColors.beniDeep : AppColors.matcha),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('JLPT ${tr(plan.title)}', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: AppColors.sumi)),
              const SizedBox(height: 2),
              Text(plan == JlptPlan.n1 ? tr('N1 낱말·문형·대화를 90일로') : tr('N5부터 N1까지 차례로 150일'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
            ]),
          ),
          const Icon(Icons.chevron_right, color: AppColors.muted),
        ]),
      );
}

/// 일차 목록 — 지금 할 일차가 맨 위에 보이게 연다.
class JlptPlanScreen extends StatefulWidget {
  final JlptPlan plan;
  const JlptPlanScreen({super.key, required this.plan});
  @override
  State<JlptPlanScreen> createState() => _JlptPlanScreenState();
}

class _JlptPlanScreenState extends State<JlptPlanScreen> {
  static const _row = 72.0;
  PlanProgress? _pr;
  Map<String, Map<String, dynamic>> _pats = {};
  ScrollController? _scroll;

  @override
  void initState() {
    super.initState();
    loadJlptPlan(widget.plan).then((v) {
      if (!mounted) return;
      final cur = v.$1.current?.day ?? 1;
      setState(() {
        _pr = v.$1;
        _pats = v.$2;
        _scroll = ScrollController(initialScrollOffset: max(0, cur - 2) * _row);
      });
    });
  }

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  Future<void> _open(PlanDay d) async {
    final pr = _pr!;
    if (!pr.open(d)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(trf('{0}일차를 마치면 열려요', [d.day - 1]))));
      return;
    }
    if (!await PaywallGate.passLevel(context, d.level, JlptPlan.dayFree(d.day)) || !mounted) return;
    await openPane(context, (_) => JlptPlanDayScreen(progress: pr, day: d, patterns: _pats));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final pr = _pr;
    return Scaffold(
      backgroundColor: AppColors.washiDeep,
      appBar: AppBar(title: Text('JLPT ${tr(widget.plan.title)}')),
      body: pr == null ? const Center(child: CircularProgressIndicator()) : ListenableBuilder(listenable: PaywallGate.changes, builder: (context, _) => _body(pr)),
    );
  }

  Widget _body(PlanProgress pr) {
    final cur = pr.current;
    final today = pr.finishedOn(DateTime.now());
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${trf('{0}/{1}일차 마침', [pr.finished, pr.days.length])}${today > 0 ? ' · ${trf('오늘 {0}일치', [today])}' : ''}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.sumi)),
          const SizedBox(height: 6),
          ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: pr.finished / pr.days.length, minHeight: 6, backgroundColor: AppColors.line, color: AppColors.beni)),
          const SizedBox(height: 6),
          Text(tr('하루치를 다 하면 다음 일차가 열려요. 하루에 여러 일차를 해도 돼요.'), style: const TextStyle(fontSize: 12, color: AppColors.muted, height: 1.4)),
          const SizedBox(height: 8),
          if (cur != null)
            FilledButton(key: const ValueKey('plan-go'), onPressed: () => _open(cur), child: Text(trf('{0}일차 시작', [cur.day])))
          else
            Text(tr('과정을 모두 마쳤어요'), style: const TextStyle(color: AppColors.matcha, fontWeight: FontWeight.w800)),
        ]),
      ),
      Expanded(
        child: ListView.builder(
          controller: _scroll,
          itemExtent: _row,
          padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + bottomInset(context)),
          itemCount: pr.days.length,
          itemBuilder: (context, i) => _tile(pr, pr.days[i], cur),
        ),
      ),
    ]);
  }

  Widget _tile(PlanProgress pr, PlanDay d, PlanDay? cur) {
    final closed = pr.closed(d), open = pr.open(d);
    final paid = !PaywallGate.openFor(d.level) && !JlptPlan.dayFree(d.day);
    final sub = d.test
        ? trf('시험 · {0}점부터 합격', [JlptPlan.pass])
        : [
            trf('낱말 {0}', [d.words.length]),
            trf('문형 {0}', [d.patterns.length]),
            if (d.talks.isNotEmpty) trf('회화 {0}', [d.talks.length]),
            if (d.chapters.isNotEmpty) tr('읽기·듣기'),
          ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: d == cur ? AppColors.kin : AppColors.line, width: d == cur ? 1.6 : 1)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('plan-day-${d.day}'),
          onTap: () => _open(d),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              SizedBox(width: 30, child: Text('N${d.level}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.ai))),
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(trf('{0}일차', [d.day]), style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: open ? AppColors.sumi : AppColors.muted)),
                  Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                ]),
              ),
              if (closed)
                const Icon(Icons.check_circle, color: AppColors.matcha, size: 20)
              else if (paid)
                const LockBadge()
              else if (!open)
                const Icon(Icons.more_horiz, color: AppColors.muted, size: 20)
              else
                Text('${pr.doneParts(d)}/${d.parts.length}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.kinDeep)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// 하루치 — 낱말 → 문형 → 회화 → 읽기·듣기 → 복습 문제(시험 날은 시험만).
class JlptPlanDayScreen extends StatefulWidget {
  final PlanProgress progress;
  final PlanDay day;
  final Map<String, Map<String, dynamic>> patterns;
  const JlptPlanDayScreen({super.key, required this.progress, required this.day, required this.patterns});
  @override
  State<JlptPlanDayScreen> createState() => _JlptPlanDayScreenState();
}

class _JlptPlanDayScreenState extends State<JlptPlanDayScreen> {
  PlanProgress get pr => widget.progress;
  PlanDay get d => widget.day;
  String get _name => trf('{0}일차', [d.day]);

  @override
  void initState() {
    super.initState();
    UsagePages.view(UsagePages.plan(pr.plan.id, d.day));
  }

  Future<void> _mark(String part, [bool on = true]) async {
    await pr.mark(d, part, on: on);
    if (mounted) setState(() {});
  }

  /// 오늘 것 12문제 + 1·3·7일 전 것 8문제.
  List<CourseQ> _reviewQs() {
    final old = [for (final n in d.review) pr.days[n - 1]].where((x) => !x.test).toList();
    final seen = [d, ...old];
    final pool = [for (final x in pr.days) if (x.level == d.level && x.day <= d.day + 3) ...x.words];
    final ids = [for (final x in pr.days) if (x.level == d.level) ...x.patterns];
    return [
      ...JlptCourse.make(d.words, d.patterns, widget.patterns, 12, pool: pool, pointIds: ids),
      if (old.isNotEmpty)
        ...JlptCourse.make([for (final x in seen.skip(1)) ...x.words], [for (final x in seen.skip(1)) ...x.patterns], widget.patterns, 8, pool: [...pool, for (final x in old) ...x.words], pointIds: [...ids, for (final x in old) ...x.patterns]),
    ];
  }

  /// 시험 30문제 — 이 급에서 지금까지 배운 것 전부에서.
  List<CourseQ> _testQs() {
    final src = [for (final x in pr.days) if (x.level == d.level && x.day < d.day) x];
    final ws = [for (final x in src) ...x.words];
    final ids = [for (final x in src) ...x.patterns];
    return JlptCourse.make(ws, ids, widget.patterns, 30, pool: ws, pointIds: ids)..shuffle();
  }

  Future<void> _quiz(String part, List<CourseQ> qs, {int? pass}) async {
    final ok = await openFull<bool>(context, (_) => CourseQuizScreen(title: '$_name · ${pass == null ? tr('복습') : tr('시험')}', questions: qs, passPct: pass));
    if (ok == true) await _mark(part);
  }

  Widget _task(String part, IconData icon, String title, String sub, VoidCallback onTap) {
    final on = pr.has(d, part);
    return _box(
      key: ValueKey('plan-task-$part'),
      onTap: onTap,
      child: Row(children: [
        Icon(icon, color: AppColors.ai, size: 22),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.sumi)),
            if (sub.isNotEmpty) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          ]),
        ),
        IconButton(
          key: ValueKey('plan-check-$part'),
          tooltip: tr('마침 표시'),
          // 시험은 합격해야 마친다 — 손으로 표시하지 않는다
          onPressed: part == 'x' ? onTap : () => _mark(part, !on),
          icon: Icon(on ? Icons.check_circle : Icons.circle_outlined, color: on ? AppColors.matcha : AppColors.muted),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final next = d.day < pr.days.length ? pr.days[d.day] : null;
    return Scaffold(
      backgroundColor: AppColors.washiDeep,
      appBar: AppBar(title: Text('$_name · N${d.level}')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 24 + bottomInset(context)),
        children: [
          for (final p in d.parts) _part(p),
          if (pr.closed(d)) ...[
            const SizedBox(height: 4),
            Text(trf('{0}일차를 마쳤어요', [d.day]), textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.matcha)),
            const SizedBox(height: 8),
            if (next != null)
              FilledButton(
                key: const ValueKey('plan-next'),
                onPressed: () async {
                  if (!await PaywallGate.passLevel(context, next.level, JlptPlan.dayFree(next.day)) || !context.mounted) return;
                  Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => JlptPlanDayScreen(progress: pr, day: next, patterns: widget.patterns)));
                },
                child: Text(trf('{0}일차 시작', [next.day])),
              ),
          ],
        ],
      ),
    );
  }

  Widget _part(String p) {
    final n = p.contains(':') ? p.substring(2) : '';
    switch (p[0]) {
      case 'w':
        return _task(p, Icons.style_outlined, trf('낱말 {0}개', [d.words.length]), tr('쉬운 한자부터 · 20개씩 카드'), () async {
          await openPane(context, (_) => _PlanWordsScreen(title: '$_name · ${tr('낱말')}', day: d, onDone: () => _mark(p)));
        });
      case 'g':
        return _task(p, Icons.menu_book_outlined, trf('문형 {0}개', [d.patterns.length]), [for (final id in d.patterns) '${widget.patterns[id]?['head'] ?? ''}'].join(' · '), () async {
          await openPane(context, (_) => _PlanPatternsScreen(title: '$_name · ${tr('문형')}', patterns: [for (final id in d.patterns) if (widget.patterns[id] != null) widget.patterns[id]!], onDone: () => _mark(p)));
        });
      case 't':
        final dia = DialogueService.instance.byId(n);
        return _task(p, Icons.forum_outlined, '${tr('회화')} · ${dia?.title ?? n}', dia?.sceneShown ?? '', () async {
          if (dia == null) return _mark(p);
          await openWide(context, (_) => DialogueScreen(dialogue: dia));
        });
      case 'r':
      case 'l':
        final ch = d.chapters.firstWhere((c) => '${c['n']}' == n);
        final s = ch[p[0] == 'r' ? 'read' : 'listen'] as Map<String, dynamic>;
        return _task(p, p[0] == 'r' ? Icons.article_outlined : Icons.headphones_outlined, p[0] == 'r' ? tr('대화 읽기') : tr('대화 듣기'), '${s['title']} · ${s['ko']}', () async {
          await openPane(context, (_) => CourseStoryScreen(title: '$_name · ${p[0] == 'r' ? tr('읽기') : tr('듣기')}', story: s, listen: p[0] == 'l', done: pr.has(d, p), onAllRight: () => _mark(p)));
        });
      case 'x':
        return _task(p, Icons.workspace_premium_outlined, trf('N{0} 시험', [d.level]), trf('지금까지 배운 것에서 30문제 · {0}점부터 합격', [JlptPlan.pass]), () => _quiz(p, _testQs(), pass: JlptPlan.pass));
      default:
        return _task(p, Icons.quiz_outlined, tr('복습 문제'), d.review.isEmpty ? tr('오늘 것에서') : trf('오늘 것 + {0}일차', [d.review.join('·')]), () => _quiz(p, _reviewQs()));
    }
  }
}

class _PlanWordsScreen extends StatelessWidget {
  final String title;
  final PlanDay day;
  final VoidCallback onDone;
  const _PlanWordsScreen({required this.title, required this.day, required this.onDone});
  @override
  Widget build(BuildContext context) {
    final all = day.words;
    return Scaffold(
      backgroundColor: AppColors.washiDeep,
      appBar: AppBar(title: Text(title)),
      body: ListView(padding: EdgeInsets.fromLTRB(16, 12, 16, 24 + bottomInset(context)), children: [
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (var i = 0; i * _kSet < all.length; i++)
            OutlinedButton(
              onPressed: () => openFull(context, (_) => WordUnitFlashScreen(title: '$title ${i + 1}', words: all.sublist(i * _kSet, min(all.length, (i + 1) * _kSet)))),
              style: OutlinedButton.styleFrom(foregroundColor: AppColors.ai, side: const BorderSide(color: AppColors.line), visualDensity: VisualDensity.compact),
              child: Text(trf('카드 {0}', [i + 1]), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            ),
        ]),
        const SizedBox(height: 10),
        for (final g in day.groups) CourseWordGroup(group: g),
        FilledButton(key: const ValueKey('plan-words-done'), onPressed: () { onDone(); Navigator.of(context).pop(); }, child: Text(tr('낱말을 다 봤어요'))),
      ]),
    );
  }
}

class _PlanPatternsScreen extends StatelessWidget {
  final String title;
  final List<Map<String, dynamic>> patterns;
  final VoidCallback onDone;
  const _PlanPatternsScreen({required this.title, required this.patterns, required this.onDone});
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.washiDeep,
        appBar: AppBar(title: Text(title)),
        body: ListView(padding: EdgeInsets.fromLTRB(16, 12, 16, 24 + bottomInset(context)), children: [
          for (final p in patterns) PatternCard(pattern: p),
          FilledButton(key: const ValueKey('plan-patterns-done'), onPressed: () { onDone(); Navigator.of(context).pop(); }, child: Text(tr('문형을 다 읽었어요'))),
        ]),
      );
}
