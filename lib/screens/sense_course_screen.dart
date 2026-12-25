import '../services/achievements.dart';
import '../core/level_label.dart';
import '../services/usage_pages.dart';
import 'dart:convert';

import 'package:flutter/material.dart' hide Text;
import '../services/script_sync.dart';
import 'package:http/http.dart' as http;
import 'package:video_player/video_player.dart';

import '../core/l10n.dart';
import '../core/ui_lang.dart';
import '../core/pane.dart';
import '../core/platform.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import '../services/ko_reading.dart';
import '../services/tts_service.dart';
import '../widgets/selectable_ja_text.dart';
import 'gairaigo_screen.dart';
import '../services/paywall_gate.dart';
import '../core/tr_text.dart';

/// 언어감각 익히기 — 정규과정(2026-11-11 사용자 지시). L1~L10, 급마다 외울 대화 1회 + 참고(2026-11-17 전면 수정).
/// 회차 = 문법 짧은 설명(points.tip) → 감 익히는 문장(points.sentences). 데이터 `assets/data/grammar/sense_course.json`.
/// 내용은 간단하게 시작해 차차 늘린다 — 회차를 늘리려면 JSON 에 lessons 만 더하면 된다.
const _kDoneKey = 'sense_course_done';
const _kAsset = 'assets/data/grammar/sense_course.json';

class SenseCourse {
  static Map<String, dynamic>? _cache;
  static int _at = -1; // 읽었을 때의 서버 원고 판 — 늦게 새 판이 오면 다시 읽는다
  static Future<Map<String, dynamic>> load() async {
    final v = ScriptSync.applied.value;
    final old = _cache;
    if (old != null && _at == v) return old;
    // loadString 은 큰 파일을 다른 isolate 에서 풀어 위젯 테스트가 멈춘다 — 바이트로 읽어 여기서 푼다.
    final j = json.decode(await ScriptSync.instance.load(_kAsset.substring('assets/data/'.length))) as Map<String, dynamic>;
    _at = v;
    return _cache = j;
  }

  static Future<Set<String>> done() async => ((await Prefs.getInstance()).getStringList(_kDoneKey) ?? const []).toSet();

  static Future<void> markDone(String id) async {
    final p = await Prefs.getInstance();
    final s = (p.getStringList(_kDoneKey) ?? <String>[]).toSet()..add(id);
    await p.setStringList(_kDoneKey, s.toList());
    Achieve.touch(); // 달성률·공부한 날
  }

  /// 서버 원고가 새로 받아졌으면 다시 읽게 캐시를 비운다(바뀌었으면 true). 문법 내용은 심사 없이 서버에서 고친다(사용자 지시 11-23).
  static Future<bool> refresh() async {
    await ScriptSync.instance.refresh();
    return _at != ScriptSync.applied.value; // 켤 때 시작한 받기가 이미 끝났어도 놓치지 않는다
  }

  /// 회차 영상 주소 — 앱 표시 언어별 칸 `video_<언어>` 가 먼저(ko·en·ja·zh), 없으면 한국어가 아닌 화면은 `video_en`, 마지막으로 `video`(2026-11-26: 한국어 화자에게 영어 설명 영상이 나오던 것).
  /// 회차에 `lang` 이 있으면 그 화면 언어에서만 영상이 나온다. 영어 설명판은 `video_en` 에만 두면 한국어 화면에서는 안 보이고, 이 칸을 모르는 옛 빌드에서도 영상 없는 회차라 숨는다.
  static String videoOf(Map<String, dynamic> ls, [String? lang]) {
    final l = lang ?? UiLang.code;
    if (ls['lang'] is String && ls['lang'] != l) return ''; // 한 언어 화자용 회차(`lang: ko` = 한국어 설명판) — 옛 빌드는 이 칸을 몰라 `video` 를 그대로 보여 줌
    String? at(String k) => (ls[k] is String && (ls[k] as String).isNotEmpty) ? ls[k] as String : null;
    return at('video_$l') ?? (l == 'ko' ? null : at('video_en')) ?? at('video') ?? '';
  }

  /// 내용이 있는 회차인가 — 외울 문장·참고 항목·다른 메뉴 버튼 중 하나라도 있어야 보인다.
  static bool hasContent(Map<String, dynamic> ls) =>
      ls['open'] != null ||
      ((ls['sentences'] as List?)?.isNotEmpty ?? false) ||
      ((ls['points'] as List?)?.isNotEmpty ?? false) ||
      videoOf(ls).isNotEmpty; // 영상만 있는 회차(문법 애니, 2026-11-24) — 이 화면 언어의 영상이 있을 때만

  /// 이용권 판정용 급 순번 — `free: true` 인 급(영상 소개 급)은 -1(늘 열림)이고 무료 급 수를 쓰지 않는다. 그 밖은 나머지 급 안에서 0부터.
  static int lockIndex(Map<String, dynamic> d, Object? levelId) {
    var i = 0;
    for (final lv in levels(d)) {
      final free = lv['free'] == true;
      if (lv['id'] == levelId) return free ? -1 : i;
      if (!free) i++;
    }
    return i;
  }

  /// 보일 급: 스텝 1~10 의 틀은 데이터(서버 파일)에 두고, 내용이 있는 회차가 하나도 없는 급은 숨긴다 — 서버에 내용이 올라오면 저절로 나타난다(11-23).
  static List<Map<String, dynamic>> levels(Map<String, dynamic> d) => [
        for (final lv in ((d['levels'] as List?) ?? const []).cast<Map<String, dynamic>>())
          if (((lv['lessons'] as List?) ?? const []).cast<Map<String, dynamic>>().any(hasContent))
            {...lv, 'lessons': (lv['lessons'] as List).cast<Map<String, dynamic>>().where(hasContent).toList()},
      ];

  /// 모든 회차를 순서대로 (레벨, 회차) 쌍으로 — 보이는 급·회차만.
  static List<(Map<String, dynamic>, Map<String, dynamic>)> flat(Map<String, dynamic> d) => [
        for (final lv in levels(d))
          for (final ls in (lv['lessons'] as List).cast<Map<String, dynamic>>()) (lv, ls),
      ];
}

class SenseCourseScreen extends StatefulWidget {
  const SenseCourseScreen({super.key});

  @override
  State<SenseCourseScreen> createState() => _SenseCourseScreenState();
}

class _SenseCourseScreenState extends State<SenseCourseScreen> {
  Map<String, dynamic>? _data;
  Set<String> _done = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool check = true}) async {
    final d = await SenseCourse.load();
    final done = await SenseCourse.done();
    if (!mounted) return;
    setState(() {
      _data = d;
      _done = done;
    });
    // 서버에 더 새 문법 원고가 있으면 받아서 다시 그린다
    if (check && await SenseCourse.refresh() && mounted) _load(check: false);
  }

  /// 회차가 든 급 순번(0부터) — 언어감각 2급부터 이용권(freeSenseLevels, PAYWALL_SPEC).
  int _levelIndex(int index) {
    final lv = SenseCourse.flat(_data!)[index].$1;
    return SenseCourse.lockIndex(_data!, lv['id']);
  }

  Future<void> _open(int index) async {
    if (!await PaywallGate.pass(context, PaywallGate.senseLevelFree(_levelIndex(index))) || !mounted) return;
    final ls = SenseCourse.flat(_data!)[index].$2;
    UsagePages.view(UsagePages.sense('${ls['id']}'));
    if (ls['open'] == 'gairaigo') {
      await openPane(context, (_) => const GairaigoScreen(rulesFirst: true)); // 참고 = 외국어 발음 규칙 화면
      return;
    }
    await openFull(context, (_) => SenseLessonScreen(index: index));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Scaffold(
      backgroundColor: AppColors.washi,
      appBar: AppBar(title: Text(tr('언어감각 익히기'))),
      body: d == null ? const Center(child: CircularProgressIndicator()) : _body(d),
    );
  }

  Widget _body(Map<String, dynamic> d) {
    final all = SenseCourse.flat(d);
    bool isRef(Map<String, dynamic> l) => l['kind'] == 'ref';
    final next = all.indexWhere((e) => !isRef(e.$2) && !_done.contains(e.$2['id']));
    final real = all.where((e) => !isRef(e.$2)).toList();
    final children = <Widget>[
      Text(tr('영상을 보고, 대화를 통째로 외워요. 규칙은 참고에만 있어요.'),
          style: const TextStyle(fontSize: 13, color: AppColors.sumiLight)),
      const SizedBox(height: 4),
      Text(trf('{0}/{1}회 마침', [real.where((e) => _done.contains(e.$2['id'])).length, real.length]),
          style: const TextStyle(fontSize: 12, color: AppColors.muted)),
    ];
    var i = 0;
    for (final lv in SenseCourse.levels(d)) {
      final locked = !PaywallGate.premium && !PaywallGate.senseLevelFree(SenseCourse.lockIndex(d, lv['id']));
      children.add(Padding(
        padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
        child: Text('${senseLabel('${lv['id']}')}  ${tr('${lv['title']}')}',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.sumi)),
      ));
      var n = 1;
      for (final ls in (lv['lessons'] as List).cast<Map<String, dynamic>>()) {
        final idx = i;
        final isDone = _done.contains(ls['id']);
        final isNext = idx == next;
        if (ls['open'] != null) {
          // 다른 메뉴로 가는 버튼(회차 아님)
          children.add(Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OutlinedButton.icon(
              key: ValueKey('sense-${ls['id']}'),
              style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.ai, side: const BorderSide(color: AppColors.ai), minimumSize: const Size.fromHeight(46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              onPressed: () => _open(idx),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: Text(tr(ls['title'] as String), style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          ));
          i++;
          continue;
        }
        children.add(Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: isNext ? AppColors.washiDeep : AppColors.washi,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: isNext ? AppColors.ai : AppColors.line, width: isNext ? 1.4 : 1),
            ),
            child: InkWell(
              key: ValueKey('sense-${ls['id']}'),
              borderRadius: BorderRadius.circular(12),
              onTap: () => _open(idx),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                child: Row(children: [
                  Container(
                    constraints: const BoxConstraints(minWidth: 44),
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(isRef(ls) ? tr('참고') : trf('{0}회', [n]),
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.ai)),
                  ),
                  Expanded(
                    child: Text(tr(ls['title'] as String),
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.sumi)),
                  ),
                  if (locked)
                    const LockBadge()
                  else if (isDone)
                    const Icon(Icons.check_circle, color: AppColors.matcha, size: 20)
                  else if (isNext)
                    Text(tr('다음'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.ai)),
                ]),
              ),
            ),
          ),
        ));
        i++;
        if (!isRef(ls)) n++;
      }
    }
    return ListView(padding: EdgeInsets.fromLTRB(16, 12, 16, 24 + bottomInset(context)), children: children);
  }
}

/// 한 회차 — 문법 설명 → 문장. 아래 「마침 · 다음 회」 버튼.
class SenseLessonScreen extends StatefulWidget {
  final int index;
  const SenseLessonScreen({super.key, required this.index});

  @override
  State<SenseLessonScreen> createState() => _SenseLessonScreenState();
}

class _SenseLessonScreenState extends State<SenseLessonScreen> {
  List<(Map<String, dynamic>, Map<String, dynamic>)>? _all;

  @override
  void initState() {
    super.initState();
    SenseCourse.load().then((d) {
      if (!mounted) return;
      final all = SenseCourse.flat(d);
      if (widget.index < all.length) UsagePages.view(UsagePages.sense('${all[widget.index].$2['id']}')); // 「다음 회차」로 넘어온 경우도
      setState(() => _all = all);
    });
  }

  Future<void> _finish() async {
    final all = _all!;
    if (all[widget.index].$2['kind'] == 'ref') {
      Navigator.of(context).pop(); // 참고는 기록하지 않는다
      return;
    }
    await SenseCourse.markDone(all[widget.index].$2['id'] as String);
    if (!mounted) return;
    var nextIdx = widget.index + 1;
    while (nextIdx < all.length && all[nextIdx].$2['kind'] == 'ref') {
      nextIdx++;
    }
    if (nextIdx < all.length) {
      // 다음 회차가 잠긴 급(2급~)이면 결제 화면 먼저 — 안 사면 목록으로
      final d = await SenseCourse.load();
      final li = SenseCourse.lockIndex(d, all[nextIdx].$1['id']);
      if (!mounted) return;
      if (!await PaywallGate.pass(context, PaywallGate.senseLevelFree(li))) {
        if (mounted) Navigator.of(context).pop();
        return;
      }
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => SenseLessonScreen(index: nextIdx)));
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    if (all == null) {
      return const Scaffold(backgroundColor: AppColors.washi, body: Center(child: CircularProgressIndicator()));
    }
    final (lv, ls) = all[widget.index];
    final lessons = (lv['lessons'] as List);
    final isRef = ls['kind'] == 'ref';
    final n = lessons.take(lessons.indexOf(ls) + 1).where((l) => (l as Map)['kind'] != 'ref').length;
    final points = ((ls['points'] as List?) ?? const []).cast<Map<String, dynamic>>();
    final memorize = ls['kind'] == 'memorize';
    final last = !all.skip(widget.index + 1).any((e) => e.$2['kind'] != 'ref');
    return Scaffold(
      backgroundColor: AppColors.washi,
      appBar: AppBar(
        title: Text('${senseLabel('${lv['id']}')} · ${isRef ? tr('참고') : trf('{0}회', [n])}  ${tr(ls['title'] as String)}', overflow: TextOverflow.ellipsis),
        actions: const [KoReadingToggleAction()],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        children: memorize ? [_Memorize(lesson: ls)] : [for (final p in points) _Point(point: p)],
      ),
      bottomNavigationBar: Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + bottomInset(context)),
        child: FilledButton(
          key: const ValueKey('sense-finish'),
          style: FilledButton.styleFrom(backgroundColor: AppColors.ai, minimumSize: const Size.fromHeight(48)),
          onPressed: _finish,
          child: Text(isRef ? tr('닫기') : (last ? tr('마침') : tr('마침 · 다음 회'))),
        ),
      ),
    );
  }
}

class _Point extends StatelessWidget {
  final Map<String, dynamic> point;
  const _Point({required this.point});

  @override
  Widget build(BuildContext context) {
    final sentences = (point['sentences'] as List).cast<Map<String, dynamic>>();
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: AppColors.washi,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
        boxShadow: kCardShadow,
      ),
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr(point['head'] as String),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.ai)),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: AppColors.washiDeep, borderRadius: BorderRadius.circular(8)),
          child: Text('💡 ${tr('${point['tip']}')}', style: const TextStyle(fontSize: 13, color: AppColors.sumi, height: 1.45)),
        ),
        const SizedBox(height: 6),
        for (final s in sentences)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SelectableJaText(
                    text: s['ja'] as String,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.sumi, height: 1.35),
                  ),
                  if (s['kana'] != null && s['kana'] != s['ja'])
                    Text(s['kana'] as String, style: const TextStyle(fontSize: 11.5, color: AppColors.sumiLight)),
                  if (s['kana'] != null)
                    KoReadingText(s['kana'] as String, style: const TextStyle(fontSize: 11.5, color: AppColors.sumiLight)),
                  Text(tr(s['ko'] as String),
                      style: const TextStyle(fontSize: 13, color: AppColors.ai, fontWeight: FontWeight.w600)),
                ]),
              ),
              IconButton(
                tooltip: tr('듣기'),
                icon: const Icon(Icons.volume_up, color: AppColors.beni, size: 22),
                onPressed: () => TtsService.instance.speak(s['ja'] as String),
              ),
            ]),
          ),
      ]),
    );
  }
}

/// 「5문장을 암기하세요」 회차 — 영상 → 안내 한 줄 → 문장만(조사 설명 없음).
/// 문장 표시 `{글자|번호}` = 조사·て형 자리. 같은 번호는 일본어·한국어에서 같은 색 — 두 말의 조사를 견줘 보게(사용자 지시 2026-11-11).
const _kMarkColors = [
  Color(0xFFD83A3A), Color(0xFF2F6FDB), Color(0xFF1E9E5A), Color(0xFFE08A00), Color(0xFF8E44AD),
  Color(0xFF00897B), Color(0xFFC2185B), Color(0xFF5D4037), Color(0xFF3949AB), Color(0xFF7CB342),
];

final _kMark = RegExp(r'\{([^|}]+)\|(\d+)\}');

/// 표시 없앤 본문(듣기용).
String plainMarked(String s) => s.replaceAllMapped(_kMark, (m) => m.group(1)!);

List<InlineSpan> markedSpans(String s, TextStyle base) {
  final out = <InlineSpan>[];
  var i = 0;
  for (final m in _kMark.allMatches(s)) {
    if (m.start > i) out.add(TextSpan(text: s.substring(i, m.start)));
    final c = _kMarkColors[(int.parse(m.group(2)!) - 1) % _kMarkColors.length];
    out.add(TextSpan(
        text: m.group(1),
        style: TextStyle(color: c, fontWeight: FontWeight.w900, decoration: TextDecoration.underline, decorationColor: c.withValues(alpha: 0.5), decorationThickness: 2)));
    i = m.end;
  }
  if (i < s.length) out.add(TextSpan(text: s.substring(i)));
  return out;
}

class _Memorize extends StatelessWidget {
  final Map<String, dynamic> lesson;
  const _Memorize({required this.lesson});

  @override
  Widget build(BuildContext context) {
    final sentences = (lesson['sentences'] as List).cast<Map<String, dynamic>>();
    final video = SenseCourse.videoOf(lesson);
    const jaStyle = TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.sumi, height: 1.45);
    const koStyle = TextStyle(fontSize: 14, color: AppColors.sumi, height: 1.45);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // 영상이 없는 회차는 칸을 두지 않는다(스토어 심사 — 「영상 준비 중」 자리표시 금지, 2026-11-22). 주소가 생기면 서버 원고로 바로 보임.
      if (video.isNotEmpty) ...[
        LessonVideo(url: video),
        // 영상 자막이 한국어로 박혀 있다 — 다른 화면 언어에선 한 줄 안내(uk 12-10, 사용자 결정 전까지)
        if (!AppLangPrefs.isKo) Padding(padding: const EdgeInsets.only(top: 4), child: Text(tr('영상은 한국어 자막으로 되어 있어요'), style: const TextStyle(fontSize: 11.5, color: AppColors.muted))),
        const SizedBox(height: 12),
      ],
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: AppColors.washiDeep, borderRadius: BorderRadius.circular(10)),
        child: Text('💡 ${tr('${lesson['note'] ?? ''}')}', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppColors.sumi, height: 1.45)),
      ),
      const SizedBox(height: 6),
      for (var i = 0; i < sentences.length; i++)
        Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          decoration: BoxDecoration(color: AppColors.washi, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.line), boxShadow: kCardShadow),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${i + 1}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.ai)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (sentences[i]['who'] != null) Text(tr(sentences[i]['who'] as String), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.sumiLight)),
                Text.rich(TextSpan(style: jaStyle, children: markedSpans(sentences[i]['ja'] as String, jaStyle))),
                if (sentences[i]['kana'] != null)
                  Text(sentences[i]['kana'] as String, style: const TextStyle(fontSize: 11.5, color: AppColors.sumiLight)),
                const SizedBox(height: 4),
                Text.rich(TextSpan(style: koStyle, children: markedSpans(tr(sentences[i]['ko'] as String), koStyle))),
              ]),
            ),
            IconButton(
              tooltip: tr('듣기'),
              icon: const Icon(Icons.volume_up, color: AppColors.beni, size: 22),
              onPressed: () => TtsService.instance.speak(plainMarked(sentences[i]['ja'] as String)),
            ),
          ]),
        ),
      if ((lesson['footnotes'] as List?)?.isNotEmpty ?? false) ...[
        const SizedBox(height: 16),
        Text(tr('한국어와 다른 곳만 잠깐'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.sumiLight)),
        const SizedBox(height: 4),
        for (final f in (lesson['footnotes'] as List).cast<String>())
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text('· ${tr(f)}', style: const TextStyle(fontSize: 11.5, color: AppColors.sumiLight, height: 1.45)),
          ),
      ],
      if (lesson['link'] == 'gairaigo') ...[
        const SizedBox(height: 16),
        OutlinedButton.icon(
          key: const ValueKey('memorize-link'),
          style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.ai, side: const BorderSide(color: AppColors.ai), minimumSize: const Size.fromHeight(46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
          onPressed: () => openPane(context, (_) => const GairaigoScreen(rulesFirst: true)),
          icon: const Icon(Icons.open_in_new, size: 18),
          label: Text(tr('외국어 단어 익히기 메뉴 열기'), style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
      ],
    ]);
  }
}

/// 회차 영상 — 주소가 비었으면 「영상 준비 중」 칸, 있으면 서버에서 바로 틀기(앱에 넣지 않는다). 탭 = 재생/멈춤.
class LessonVideo extends StatefulWidget {
  final String url;
  const LessonVideo({super.key, required this.url});
  @override
  State<LessonVideo> createState() => _LessonVideoState();
}

class _LessonVideoState extends State<LessonVideo> with WidgetsBindingObserver {
  VideoPlayerController? _c;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.url.isEmpty) return;
    _start();
  }

  /// 앱이 뒤로 가면 영상을 멈춘다(외부 리뷰 12-13).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _c?.pause();
  }

  /// 서버가 영상을 오래 캐시하므로, 물어볼 때는 시각을 붙여 캐시를 피하고 재생 주소에는 파일 지문(etag)을 붙인다
  /// — 서버에서 같은 이름으로 영상을 바꿔 올려도 옛 영상이 남지 않는다(vi c6d3623, 2026-12-03). 못 물어보면 원래 주소.
  Future<void> _start() async {
    var url = widget.url;
    try {
      final r = await http.head(Uri.parse('$url${url.contains('?') ? '&' : '?'}t=${DateTime.now().millisecondsSinceEpoch ~/ 60000}')).timeout(const Duration(seconds: 6));
      final tag = (r.headers['etag'] ?? r.headers['content-length'] ?? '').replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
      if (r.statusCode == 200 && tag.isNotEmpty && !url.contains('?')) url = '$url?v=${tag.length > 12 ? tag.substring(0, 12) : tag}';
    } catch (_) {}
    if (!mounted) return;
    final c = VideoPlayerController.networkUrl(Uri.parse(url));
    _c = c;
    c.initialize().then((_) {
      if (mounted) setState(() {});
    }).catchError((Object e) {
      debugPrint('LessonVideo: $e');
      if (mounted) setState(() => _failed = true);
    });
    c.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _c?.dispose();
    super.dispose();
  }

  Widget _box(Widget child) => Container(
        key: const ValueKey('memorize-video'),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: AppColors.washiDeep, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.line)),
        alignment: Alignment.center,
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (c == null || _failed) {
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: _box(Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('🎬', style: TextStyle(fontSize: 36)),
          const SizedBox(height: 6),
          Text(_failed ? tr('영상을 불러오지 못했어요') : tr('영상 준비 중'), style: const TextStyle(fontSize: 12, color: AppColors.sumiLight)),
        ])),
      );
    }
    final v = c.value;
    if (!v.isInitialized) return AspectRatio(aspectRatio: 16 / 9, child: _box(const CircularProgressIndicator()));
    return AspectRatio(
      aspectRatio: v.aspectRatio,
      child: GestureDetector(
        onTap: () {
          if (v.position >= v.duration) c.seekTo(Duration.zero);
          v.isPlaying ? c.pause() : c.play();
        },
        child: _box(Stack(fit: StackFit.expand, children: [
          VideoPlayer(c),
          if (!v.isPlaying) const Center(child: Icon(Icons.play_circle_fill, size: 64, color: Colors.white70)),
          Align(alignment: Alignment.bottomCenter, child: VideoProgressIndicator(c, allowScrubbing: true)),
        ])),
      ),
    );
  }
}
