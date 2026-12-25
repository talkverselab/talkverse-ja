// ignore_for_file: curly_braces_in_flow_control_structures
import '../services/achievements.dart';
import 'dart:convert';

import 'package:flutter/material.dart' hide Text;

import '../core/l10n.dart';
import '../core/pane.dart';
import '../core/platform.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import '../services/script_sync.dart';
import '../services/learner_prefs.dart';
import '../services/ko_reading.dart';
import '../services/dialogue_audio.dart';
import '../services/tts_service.dart';
import '../services/usage_pages.dart';
import '../core/tr_text.dart';
import '../widgets/l0_map.dart';
import 'package:flutter/material.dart' as m show Text;
import '../services/art_service.dart';
import '../services/word_service.dart';
import '../widgets/word_sheet.dart';
import '../services/content_sync.dart' show artProvider;
import '../widgets/selectable_ja_text.dart' show showKanjiSheet;
import '../services/hanja_family_service.dart';
import '../services/kanji_index_service.dart';
import 'hanja_family_screen.dart' show openHanjaFamily;

/// 토크버스 커리큘럼 L0 — 자주 쓰는 문장 200개와 한자 160자, 하루 40문장 × 5일(사용자 2026-12-02 「160자를 5일 안에 … 50 40 30 20 20 누적복습 … L0도 5일기준」).
/// 한자는 문장에 나오는 차례로 하루 50·40·30·20·18자(巨·殺 는 뺌). 베트남어 과정이 본보기.
/// 2일차부터 맨 위에 누적 복습(플래시카드: 한국어를 보고 말해 본 뒤 뒤집고, 아는 문장만 체크). 달성률은 낮아도 그대로 보여 주고 칭찬만 한다.
/// 자료 `assets/data/sentences/ja_l0_sentences.json`: {sets:[{id, kanji:[{c, ko, on, kun}], sentences:[{id, ja, kana, ko}]}]}. 무료.
class L0Item {
  final String id, ja, kana, ko;
  /// 낱말 자리(시작 글자, 글자 수, 낱말) — tools/freq/l0_words.py 가 넣는다.
  final List<(int, int, String)> words;
  const L0Item(this.id, this.ja, this.kana, this.ko, [this.words = const []]);
  String get reading => LearnerPrefs.readingLine(KoReading.convert(kana), kana);
}

/// 녹음이 서버 목록에 있으면 녹음, 없으면 기기 음성.
Future<void> speakL0(String ja) async {
  if (await DialogueAudio.instance.playText(ja)) return;
  await TtsService.instance.speak(ja);
}

class L0Kanji {
  final String c, ko, on, kun;
  const L0Kanji(this.c, this.ko, this.on, this.kun);
}

class L0Data {
  static const perDay = 40;
  static List<List<L0Kanji>> kanji = const [];

  /// 그날 새로 나오는 한자.
  static List<L0Kanji> kanjiOf(int day) => day >= 1 && day <= kanji.length ? kanji[day - 1] : const [];
  static List<List<L0Kanji>> parseKanji(String raw) => [
        for (final s in (jsonDecode(raw) as Map<String, dynamic>)['sets'] as List)
          [for (final k in (s as Map<String, dynamic>)['kanji'] as List? ?? const []) L0Kanji('${k['c']}', '${k['ko'] ?? ''}', '${k['on'] ?? ''}', '${k['kun'] ?? ''}')],
      ];
  static const asset = 'assets/data/sentences/ja_l0_sentences.json';
  static Future<List<L0Item>>? _f;
  static int _at = -1; // 읽었을 때의 서버 원고 판 — 늦게 새 판이 오면 다시 읽는다
  /// 서버 원고(ScriptSync)에 새 판이 있으면 그것, 없으면 앱 안 자료(2026-12-03 vi 체크리스트 1-3 — 문장을 빌드 없이 고칠 수 있게).
  static Future<List<L0Item>> load() {
    final v = ScriptSync.applied.value;
    if (_f == null || _at != v) {
      _at = v;
      _f = _read();
    }
    return _f!;
  }

  static Future<List<L0Item>> _read() => ScriptSync.instance.load(asset.substring('assets/data/'.length)).then((raw) {
        kanji = parseKanji(raw);
        return parse(raw);
      });

  static List<L0Item> parse(String raw) => [
        for (final s in (jsonDecode(raw) as Map<String, dynamic>)['sets'] as List)
          for (final x in (s as Map<String, dynamic>)['sentences'] as List) L0Item('${x['id']}', '${x['ja']}', '${x['kana'] ?? ''}', '${x['ko'] ?? ''}', [
              for (final w in (x['w'] as List? ?? const [])) if (w is List && w.length == 3) (w[0] as int, w[1] as int, '${w[2]}'),
            ]),
      ];

  static int dayCount(List<L0Item> all) => (all.length / perDay).ceil();
  static List<L0Item> newOf(List<L0Item> all, int day) => all.skip((day - 1) * perDay).take(perDay).toList();
  static List<L0Item> reviewOf(List<L0Item> all, int day) => all.take((day - 1) * perDay).toList();
  static int rate(Set<String> known, List<L0Item> items) => items.isEmpty ? 0 : (items.where((x) => known.contains(x.id)).length * 100 / items.length).round();

  static String message(int day) {
    if (day >= 7) return tr('7일째예요. 누적 복습을 마치면 280문장과 한자 160자를 한 바퀴 돈 거예요.');
    if (day >= 4) return tr('절반을 넘었어요. 달성률은 복습할수록 올라가요.');
    return tr('달성률이 10%가 나와도 괜찮아요. 믿고 7일만 누적 복습해 보세요.');
  }
}

/// 칭찬 — 꾸짖는 말은 없다. 얼마 만에 오든, 몇 %든 칭찬한다.
class L0Cheer {
  static int step(int pct) => pct ~/ 10 * 10;
  static String? rate(int best, int pct) {
    final s = step(pct);
    if (s <= best || s == 0) return null;
    if (s >= 100) return tr('🏆 달성률 100%! 전부 말했어요. 정말 대단해요!');
    if (s >= 80) return trf('🎉 달성률 {0}% 달성! 목표였던 80%를 넘었어요!', [s]);
    if (s >= 50) return trf('🎉 달성률 {0}% 달성! 절반을 넘었어요. 입에 붙기 시작했어요.', [s]);
    if (s >= 20) return trf('👏 달성률 {0}% 달성! 지난번보다 더 많이 말했어요.', [s]);
    return tr('👏 달성률 10% 달성! 첫 고지를 넘었어요. 이대로만 하면 돼요.');
  }

  static String gap(int? gap, int streak) {
    if (gap == null) return tr('🌱 첫 복습을 해냈어요. 시작이 제일 어려운 거예요!');
    if (gap <= 0) return tr('💪 오늘 또 했어요! 한 번 더 한 만큼 입에 더 붙어요.');
    if (gap == 1) return trf('🔥 {0}일째 매일 하고 있어요. 최고예요!', [streak]);
    if (gap <= 3) return tr('👍 3일 안에 돌아왔어요. 잊기 전에 딱 맞춰 왔어요!');
    if (gap <= 7) return tr('😊 일주일 안에 돌아왔어요. 다시 온 게 제일 잘한 거예요!');
    return tr('🤗 다시 돌아왔어요! 돌아온 것만으로 충분히 잘했어요.');
  }

  static String _day(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// 복습 한 번을 기록하고 칭찬 줄들을 돌려준다.
  static Future<List<String>> record(int pct, {DateTime? now}) async {
    final p = await Prefs.getInstance();
    final today = now ?? DateTime.now();
    final last = DateTime.tryParse(p.getString('l0_last_v1') ?? '');
    final g = last == null ? null : DateTime(today.year, today.month, today.day).difference(DateTime(last.year, last.month, last.day)).inDays;
    var streak = p.getInt('l0_streak_v1') ?? 0;
    streak = g == null ? 1 : g == 0 ? (streak < 1 ? 1 : streak) : g == 1 ? streak + 1 : 1;
    final best = p.getInt('l0_best_v1') ?? 0;
    final r = rate(best, pct);
    await p.setString('l0_last_v1', _day(today));
    await p.setInt('l0_streak_v1', streak);
    if (step(pct) > best) await p.setInt('l0_best_v1', step(pct));
    return [?r, gap(g, streak)];
  }
}

/// 기록 — 말할 수 있는 문장(문장 번호), 새 문장을 본 날, 누적 복습을 마친 날.
class L0Progress {
  static const _known = 'l0_known_v2', _days = 'l0_days_v2', _reviewed = 'l0_reviewed_v2'; // v2 = 5일 판(문장 번호가 바뀜)
  static Future<Set<String>> _get(String k) async => ((await Prefs.getInstance()).getStringList(k) ?? const []).toSet();
  static Future<Set<String>> known() => _get(_known);
  static Future<Set<String>> days() => _get(_days);
  static Future<Set<String>> reviewed() => _get(_reviewed);
  static Future<void> _add(String k, String v) async {
    final p = await Prefs.getInstance();
    await p.setStringList(k, ({...?p.getStringList(k), v}).toList());
    Achieve.touch(); // 달성률·공부한 날
  }

  static Future<void> markDay(int day) => _add(_days, '$day');
  static Future<void> markReviewed(int day) => _add(_reviewed, '$day');
  static Future<void> setKnown(String id, bool ok) async {
    final p = await Prefs.getInstance();
    final s = (p.getStringList(_known) ?? const []).toSet();
    ok ? s.add(id) : s.remove(id);
    await p.setStringList(_known, s.toList());
    Achieve.touch();
  }
}

class L0Meter extends StatelessWidget {
  final int pct;
  const L0Meter(this.pct, {super.key});
  @override
  Widget build(BuildContext context) => Row(children: [
        Text(tr('달성률'), style: const TextStyle(fontSize: 12.5, color: AppColors.muted, fontWeight: FontWeight.w700)),
        const SizedBox(width: 10),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(value: pct / 100, minHeight: 10, backgroundColor: AppColors.line, color: AppColors.matcha),
          ),
        ),
        const SizedBox(width: 10),
        Text('$pct%', key: const ValueKey('l0-rate'), style: const TextStyle(fontSize: 14, color: AppColors.sumi, fontWeight: FontWeight.w800)),
      ]);
}

/// 커리큘럼 메뉴에 놓는 카드.
class L0CourseCard extends StatelessWidget {
  const L0CourseCard({super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: AppColors.washi,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.line)),
          child: ListTile(
            key: const ValueKey('l0-card'),
            leading: const CircleAvatar(backgroundColor: AppColors.washiDeep, child: Text('L0', style: TextStyle(color: AppColors.sumi, fontWeight: FontWeight.w800, fontSize: 13))),
            title: Text(tr('자주 쓰는 문장 280'), style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.sumi)),
            subtitle: Text(tr('7일 · 하루 40문장 · 한자 160자 · 무료')),
            trailing: const Icon(Icons.chevron_right, color: AppColors.muted),
            onTap: () => openPane(context, (_) => const L0CourseScreen()),
          ),
        ),
      );
}

/// 첫 화면 — 날짜 목록.
class L0CourseScreen extends StatefulWidget {
  const L0CourseScreen({super.key});
  @override
  State<L0CourseScreen> createState() => _L0CourseScreenState();
}

class _L0CourseScreenState extends State<L0CourseScreen> {
  List<L0Item>? _all;
  Set<String> _known = {}, _days = {}, _rev = {};
  List<L0Place> _places = const [];
  List<L0Bundle> _bundles = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final all = await L0Data.load();
    final k = await L0Progress.known(), d = await L0Progress.days(), r = await L0Progress.reviewed();
    final pl = await L0Place.load(), bu = await L0Bundle.load();
    if (mounted)
      setState(() {
        _places = pl;
        _bundles = bu;
        _all = all;
        _known = k;
        _days = d;
        _rev = r;
      });
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    return Scaffold(
      appBar: AppBar(title: Text(tr('자주 쓰는 문장 280'))),
      body: all == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: EdgeInsets.fromLTRB(16, 12, 16, 32 + bottomInset(context)), children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: AppColors.washiDeep, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.line)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('7일 만에 280문장과 한자 160자'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.sumi)),
                  const SizedBox(height: 4),
                  Text(tr('하루 40문장. 한자는 문장에 나오는 차례로 50·40·30·20·18자씩 만납니다. 2일차부터는 누적 복습이 맨 위에 옵니다. 처음엔 달성률이 10%여도 괜찮아요.'),
                      style: const TextStyle(fontSize: 13.5, color: AppColors.sumiLight, height: 1.5)),
                  const SizedBox(height: 10),
                  L0Meter(L0Data.rate(_known, all)),
                ]),
              ),
              if (_places.isNotEmpty && _bundles.isNotEmpty) ...[
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                  child: Text(tr('상황 지도 · 장소를 누르면 그곳에서 쓰는 문장'), style: const TextStyle(color: AppColors.muted, fontSize: 12.5, fontWeight: FontWeight.w700)),
                ),
                L0PlaceMap(
                  key: const ValueKey('l0-map'),
                  places: _places,
                  done: {for (final p in _places) p.id: _bundles.where((b) => b.place == p.id && _bundleDone(b)).length},
                  total: {for (final p in _places) p.id: _bundles.where((b) => b.place == p.id).length},
                  onTap: (p) => _openPlace(all, p),
                ),
                const SizedBox(height: 6),
              ],
              for (var d = 1; d <= L0Data.dayCount(all); d++) ...[
                if (d == 1) const SizedBox(height: 14),
                _dayRow(all, d),
              ],
            ]),
    );
  }

  bool _bundleDone(L0Bundle b) => b.ids.every(_known.contains);

  /// 장소를 누르면 그 장소의 묶음 목록(하나뿐이면 바로 연다).
  Future<void> _openPlace(List<L0Item> all, L0Place p) async {
    final bs = _bundles.where((b) => b.place == p.id).toList();
    if (bs.isEmpty) return;
    L0Bundle? pick = bs.length == 1 ? bs.first : null;
    pick ??= await showModalBottomSheet<L0Bundle>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.washi,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${p.emoji} ${tr(p.name)}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.sumi)),
          const SizedBox(height: 6),
          for (final b in bs)
            ListTile(
              leading: Icon(_bundleDone(b) ? Icons.check_circle : Icons.circle_outlined, color: _bundleDone(b) ? AppColors.matcha : AppColors.muted),
              title: Text(tr(b.title), style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.sumi)),
              subtitle: Text(trf('{0}문장', [b.ids.length])),
              trailing: const Icon(Icons.chevron_right, color: AppColors.muted),
              onTap: () => Navigator.pop(c, b),
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (pick == null || !mounted) return;
    final byId = {for (final x in all) x.id: x};
    final items = [for (final id in pick.ids) ?byId[id]];
    await openFull(context, (_) => L0BundleScreen(place: p, bundle: pick!, items: items));
    _load();
  }

  Widget _dayRow(List<L0Item> all, int d) {
    final done = _days.contains('$d') && (d == 1 || _rev.contains('$d'));
    final items = L0Data.newOf(all, d);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.washi,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.line)),
        child: ListTile(
          key: ValueKey('l0-day-$d'),
          leading: CircleAvatar(
            backgroundColor: done ? AppColors.matcha : AppColors.washiDeep,
            child: done ? const Icon(Icons.check, color: Colors.white, size: 18) : Text('$d', style: const TextStyle(color: AppColors.sumi, fontWeight: FontWeight.w800)),
          ),
          title: Text(trf('{0}일차', [d]), style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.sumi)),
          subtitle: Text(d == 1 ? trf('새 문장 {0}개 · 새 한자 {1}자', [items.length, L0Data.kanjiOf(d).length]) : trf('누적 복습 {0}문장 + 새 문장 {1}개 · 새 한자 {2}자', [(d - 1) * L0Data.perDay, items.length, L0Data.kanjiOf(d).length])),
          trailing: Text('${L0Data.rate(_known, items)}%', style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700)),
          onTap: () async {
            await openFull(context, (_) => L0DayScreen(day: d, all: all));
            _load();
          },
        ),
      ),
    );
  }
}

/// 하루 화면 — (2일차부터) 누적 복습 → 새 문장 20개.
class L0DayScreen extends StatefulWidget {
  final int day;
  final List<L0Item> all;
  const L0DayScreen({super.key, required this.day, required this.all});
  @override
  State<L0DayScreen> createState() => _L0DayScreenState();
}

class _L0DayScreenState extends State<L0DayScreen> {
  bool _reviewed = false;
  Set<String> _known = {};

  @override
  void initState() {
    super.initState();
    UsagePages.view(UsagePages.l0(widget.day));
    L0Progress.markDay(widget.day);
    _load();
  }

  Future<void> _load() async {
    final r = await L0Progress.reviewed(), k = await L0Progress.known();
    if (mounted)
      setState(() {
        _reviewed = r.contains('${widget.day}');
        _known = k;
      });
  }

  final Map<String, GlobalKey> _kanjiKeys = {};
  String? _lit;

  /// 문장 속 한자를 누르면 이 쪽 아래 「오늘의 한자」의 그 글자로 내려간다 — 오늘 글자가 아니면 바로 패밀리 한자(사용자 2026-12-23).
  Future<void> _toKanji(String c) async {
    final ctx = _kanjiKeys[c]?.currentContext;
    if (ctx == null) return openL0Kanji(context, c);
    setState(() => _lit = c);
    await Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 350), alignment: 0.4);
    await Future<void>.delayed(const Duration(milliseconds: 1400));
    if (mounted && _lit == c) setState(() => _lit = null);
  }

  @override
  void dispose() {
    DialogueAudio.instance.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.day, items = L0Data.newOf(widget.all, d), rev = L0Data.reviewOf(widget.all, d);
    return Scaffold(
      appBar: AppBar(title: Text(trf('{0}일차', [d]))),
      body: SingleChildScrollView(padding: EdgeInsets.fromLTRB(16, 12, 16, 32 + bottomInset(context)), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (d > 1)
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: AppColors.washiDeep, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.line)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_reviewed ? tr('누적 복습 · 오늘 했어요') : tr('누적 복습 · 먼저 해요'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.sumi)),
              const SizedBox(height: 4),
              Text(L0Data.message(d), style: const TextStyle(fontSize: 13.5, color: AppColors.sumiLight, height: 1.5)),
              const SizedBox(height: 10),
              L0Meter(L0Data.rate(_known, rev)),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const ValueKey('l0-review'),
                  onPressed: () async {
                    await openFull(context, (_) => L0ReviewScreen(day: d, items: rev));
                    _load();
                  },
                  icon: const Icon(Icons.style_rounded, size: 18),
                  label: Text(trf('누적 복습 · 플래시카드 {0}문장', [rev.length])),
                ),
              ),
            ]),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Text(trf('새 문장 {0}개 · 누르면 들려요', [items.length]), style: const TextStyle(color: AppColors.muted, fontSize: 12.5, fontWeight: FontWeight.w700)),
        ),
        for (final x in items) _L0SentenceCard(x, onKanji: _toKanji),
        if (L0Data.kanjiOf(d).isNotEmpty) ...[
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text(trf('오늘의 한자 {0}자 · 문장에 나오는 차례', [L0Data.kanjiOf(d).length]), style: const TextStyle(color: AppColors.muted, fontSize: 12.5, fontWeight: FontWeight.w700)),
          ),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final k in L0Data.kanjiOf(d)) _KanjiTile(k, key: _kanjiKeys.putIfAbsent(k.c, () => GlobalKey()), lit: _lit == k.c)]),
        ],
      ])),
    );
  }
}

/// 지도 묶음 화면 — 그 장소에서 쓰는 문장(누르면 들림) + 플래시카드로 확인(아는 문장 체크 = 5일 과정과 같은 기록).
class L0BundleScreen extends StatefulWidget {
  final L0Place place;
  final L0Bundle bundle;
  final List<L0Item> items;
  const L0BundleScreen({super.key, required this.place, required this.bundle, required this.items});
  @override
  State<L0BundleScreen> createState() => _L0BundleScreenState();
}

class _L0BundleScreenState extends State<L0BundleScreen> {
  Set<String> _known = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final k = await L0Progress.known();
    if (mounted) setState(() => _known = k);
  }

  @override
  void dispose() {
    DialogueAudio.instance.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    return Scaffold(
      appBar: AppBar(title: Text('${widget.place.emoji} ${tr(widget.bundle.title)}')),
      body: ListView(padding: EdgeInsets.fromLTRB(16, 12, 16, 32 + bottomInset(context)), children: [
        L0Meter(L0Data.rate(_known, items)),
        const SizedBox(height: 10),
        FilledButton.icon(
          key: const ValueKey('l0-bundle-review'),
          onPressed: () async {
            await openFull(context, (_) => L0ReviewScreen(day: 0, items: items));
            _load();
          },
          icon: const Icon(Icons.style_rounded, size: 18),
          label: Text(trf('플래시카드로 확인 · {0}문장', [items.length])),
        ),
        const SizedBox(height: 14),
        for (final x in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: AppColors.washi,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: _known.contains(x.id) ? AppColors.matcha : AppColors.line)),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => speakL0(x.ja),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(x.ja, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.sumi, height: 1.35)),
                        Text(x.reading, style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
                        const SizedBox(height: 2),
                        Text(x.ko, style: const TextStyle(fontSize: 14, color: AppColors.sumiLight)),
                      ]),
                    ),
                    Icon(_known.contains(x.id) ? Icons.check_circle : Icons.volume_up_rounded, color: _known.contains(x.id) ? AppColors.matcha : AppColors.muted, size: 20),
                  ]),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// 한자 한 글자 — 글자와 훈음, 길게 누르면 읽기.
/// 글자의 패밀리 한자 화면(위에 뒤로 가기) — 가족이 없는 글자는 한자 팝업(사용자 2026-12-23).
Future<void> openL0Kanji(BuildContext context, String c) async {
  await Future.wait([HanjaFamilyService.instance.ensureLoaded(), KanjiIndexService.instance.ensureLoaded()]);
  if (!context.mounted) return;
  final root = HanjaFamilyService.instance.rootOfGlyph(c);
  if (root != null && HanjaFamilyService.instance.familyOf(root.code).isNotEmpty) {
    await openHanjaFamily(context, root);
  } else {
    await showKanjiSheet(context, char: c, entry: KanjiIndexService.instance.lookup(c));
  }
}

class _KanjiTile extends StatelessWidget {
  final L0Kanji k;
  final bool lit;
  const _KanjiTile(this.k, {super.key, this.lit = false});

  @override
  Widget build(BuildContext context) => Material(
        color: lit ? AppColors.washiDeep : AppColors.washi,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: lit ? AppColors.sumi : AppColors.line, width: lit ? 2 : 1)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openL0Kanji(context, k.c),
          child: Container(
            width: 78,
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(k.c, style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w700, color: AppColors.sumi, height: 1.2)),
              Text(k.ko, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            ]),
          ),
        ),
      );
}

/// 문장 카드 — 왼쪽에 정사각형 그림(문장 속 낱말의 그림, 없으면 빈 칸). 카드를 누르면 들린다.
/// 한자 글자를 누르면 [onKanji], 낱말(옅은 바탕)의 가나 부분·그림을 누르거나 낱말을 길게 누르면 낱말 팝업(그림·뜻) — 사용자 2026-12-23.
class _L0SentenceCard extends StatefulWidget {
  final L0Item x;
  final void Function(String c) onKanji;
  const _L0SentenceCard(this.x, {required this.onKanji});
  @override
  State<_L0SentenceCard> createState() => _L0SentenceCardState();
}

class _L0SentenceCardState extends State<_L0SentenceCard> {
  static const _ja = TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.sumi, height: 1.35);
  List<(int, int, String, String)> _words = const [];

  @override
  void initState() {
    super.initState();
    ArtService.instance.picturesOf(widget.x.words).then((w) {
      if (mounted) setState(() => _words = w);
    });
  }

  /// 가장 긴 낱말의 그림을 카드 그림으로.
  (int, int, String, String)? get _main => _words.isEmpty ? null : _words.reduce((a, b) => b.$2 > a.$2 ? b : a);

  Future<void> _openWord((int, int, String, String) w) async {
    final e = (await WordService.instance.byLemmas([w.$3]))[w.$3];
    if (!mounted) return;
    if (e != null) return showWordSheet(context, e);
    // 낱말 표에 없는 낱말 — 그림과 낱말만
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.washi,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ClipRRect(borderRadius: BorderRadius.circular(12), child: Image(image: artProvider(w.$4), width: 220, height: 220, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink())),
            const SizedBox(height: 12),
            m.Text(w.$3, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.sumi)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final x = widget.x, main = _main;
    final cs = x.ja.runes.map(String.fromCharCode).toList();
    (int, int, String, String)? wordAt(int i) {
      for (final w in _words) {
        if (i >= w.$1 && i < w.$1 + w.$2) return w;
      }
      return null;
    }

    Widget ch(int i) {
      final c = cs[i], w = wordAt(i), kanji = KanjiIndexService.isKanji(c);
      final t = m.Text(c,
          style: _ja.copyWith(
            backgroundColor: w == null ? null : AppColors.washiDeep,
            decoration: kanji ? TextDecoration.underline : null,
            decorationStyle: TextDecorationStyle.dotted,
            decorationColor: AppColors.muted,
          ));
      if (!kanji && w == null) return t;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => kanji ? widget.onKanji(c) : _openWord(w!),
        onLongPress: w == null ? null : () => _openWord(w),
        child: t,
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.washi,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.line)),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => speakL0(x.ja),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 8, 10),
            child: Row(children: [
              GestureDetector(
                onTap: main == null ? null : () => _openWord(main),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 72,
                    height: 72,
                    child: main == null
                        ? const ColoredBox(color: AppColors.washiDeep)
                        : Image(image: artProvider(main.$4), fit: BoxFit.cover, errorBuilder: (_, _, _) => const ColoredBox(color: AppColors.washiDeep)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Wrap(children: [for (var i = 0; i < cs.length; i++) ch(i)]),
                  Text(x.reading, style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
                  const SizedBox(height: 2),
                  Text(x.ko, style: const TextStyle(fontSize: 14, color: AppColors.sumiLight)),
                ]),
              ),
              const Icon(Icons.volume_up_rounded, color: AppColors.muted, size: 20),
            ]),
          ),
        ),
      ),
    );
  }
}

/// 누적 복습 — 플래시카드. 한국어를 보고 말해 본 뒤 뒤집고, 아는 문장만 체크한다. 「달성률 보기」로 언제든 끝낸다.
class L0ReviewScreen extends StatefulWidget {
  final int day;
  final List<L0Item> items;
  const L0ReviewScreen({super.key, required this.day, required this.items});
  @override
  State<L0ReviewScreen> createState() => _L0ReviewScreenState();
}

class _L0ReviewScreenState extends State<L0ReviewScreen> {
  late final List<L0Item> _q = [...widget.items]..shuffle();
  int _i = 0;
  bool _back = false;
  Set<String> _known = {};
  List<String>? _cheer;

  @override
  void initState() {
    super.initState();
    L0Progress.known().then((k) {
      if (mounted) setState(() => _known = k);
    });
  }

  @override
  void dispose() {
    DialogueAudio.instance.stop();
    super.dispose();
  }

  Future<void> _finish() async {
    final pct = L0Data.rate(_known, widget.items);
    if (widget.day > 0) await L0Progress.markReviewed(widget.day); // 0 = 지도 묶음에서 연 복습(날짜 기록 없음)
    final c = await L0Cheer.record(pct);
    if (mounted) setState(() => _cheer = c);
  }

  void _next(bool ok) {
    final x = _q[_i];
    L0Progress.setKnown(x.id, ok);
    setState(() {
      ok ? _known.add(x.id) : _known.remove(x.id);
      _back = false;
      _i++;
    });
    if (_i >= _q.length) _finish();
  }

  @override
  Widget build(BuildContext context) {
    final pct = L0Data.rate(_known, widget.items);
    if (_cheer != null)
      return Scaffold(
        appBar: AppBar(title: Text(tr('누적 복습'))),
        body: Padding(
          padding: EdgeInsets.fromLTRB(20, 24, 20, 24 + bottomInset(context)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            L0Meter(pct),
            const SizedBox(height: 20),
            for (final c in _cheer!) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(c, key: const ValueKey('l0-cheer'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.sumi, height: 1.45))),
            const Spacer(),
            FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr('마침'))),
          ]),
        ),
      );
    final x = _q[_i];
    return Scaffold(
      appBar: AppBar(title: Text('${_i + 1} / ${_q.length}'), actions: [TextButton(key: const ValueKey('l0-finish'), onPressed: _finish, child: Text(tr('달성률 보기')))]),
      body: Padding(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + bottomInset(context)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          L0Meter(pct),
          const SizedBox(height: 12),
          Expanded(
            child: InkWell(
              key: const ValueKey('l0-flip'),
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                setState(() => _back = !_back);
                if (_back) speakL0(x.ja);
              },
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: AppColors.washi, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.line), boxShadow: kCardShadow),
                child: Center(
                  child: _back
                      ? Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(x.ja, textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.sumi, height: 1.4)),
                          const SizedBox(height: 6),
                          Text(x.reading, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: AppColors.muted)),
                          const SizedBox(height: 12),
                          Text(x.ko, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, color: AppColors.sumiLight)),
                        ])
                      : Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(x.ko, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.sumi, height: 1.4)),
                          const SizedBox(height: 14),
                          Text(tr('일본어로 말해 본 뒤 눌러서 확인'), style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
                        ]),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: OutlinedButton(key: const ValueKey('l0-no'), onPressed: () => _next(false), child: Text(tr('아직')))),
            const SizedBox(width: 10),
            Expanded(child: FilledButton(key: const ValueKey('l0-yes'), onPressed: () => _next(true), child: Text(tr('말할 수 있어요')))),
          ]),
        ]),
      ),
    );
  }
}
