import 'package:flutter/material.dart' hide Text;

import 'word_card.dart';
import '../core/prefs.dart';

import '../core/l10n.dart';
import '../core/platform.dart';
import '../core/theme.dart';
import '../screens/jlpt_patterns_screen.dart' show JlptPatterns;
import '../services/cum_words.dart';
import '../services/dialogue_audio.dart';
import '../services/dialogue_service.dart';
import '../services/learner_prefs.dart';
import '../services/tts_service.dart';
import '../services/word_service.dart';
import 'japanese_decor.dart';
import 'word_sheet.dart';
import '../core/tr_text.dart';

/// 회화 앞의 「새 단어」 → 「문법 한 장」 → 회화(vi 체크리스트 2-4·2-5, 2026-12-03 — 베트남어 앱 episode_word_intro·episode_grammar_intro 를 옮김).
/// 처음 만든 것(2026-11-08): 편을 처음 열면 「새 단어·문법」 목록을 바닥 시트로 한 번 띄움 → 이제는 편을 열 때마다
/// 새 단어를 **한 칸씩** 보여 주며 소리를 자동으로 들려주고(소리 끄기·건너뛰기), 이어서 그 편의 문법 사항 한 장 + 「외우지 마세요」.
/// 재료: 턴 note 의 「표현 = 뜻」 쌍(〜 로 시작하면 문법) + 턴 new 단어(note 에 없으면 단어 DB 뜻) + 턴 태그 form:/particle:/ending:/keigo:.
/// 문법 뜻풀이는 JLPT 문형(assets/data/jlpt/patterns.json) → 그 턴 note → 절벽 분류표(조사 뜻) 순. 하나도 없으면 문형과 예문만 보인다.
class PreviewItem {
  final String term, reading, meaning;
  final bool grammar;
  final WordEntry? entry;
  const PreviewItem(this.term, this.reading, this.meaning, this.grammar, this.entry);
}

final _kanji = RegExp(r'[一-龥々〆]');
final _pairRe = RegExp(r'^(.+?)\s*=\s*(.+)$');

/// 턴 note 의 「표현 = 뜻」 쌍(차례대로).
List<(String, String)> _notePairs(String note) {
  final out = <(String, String)>[];
  for (final part in LearnerPrefs.fill(tr(note)).split(RegExp(r'\s*·\s*'))) {
    final m = _pairRe.firstMatch(part.trim());
    if (m == null) continue;
    final term = m.group(1)!.trim();
    final mean = m.group(2)!.split(RegExp(r'\s+—\s+')).first.trim(); // 「— 반전」 같은 연출 메모는 뗀다
    if (term.isEmpty || term.length > 16) continue;
    out.add((term, mean));
  }
  return out;
}

bool _isGrammarTerm(String term) => term.startsWith('〜') || term.startsWith('~');

/// 새 단어(낱말·표현, grammar=false) + 〜 문형(grammar=true). 새 단어(new)를 앞으로.
Future<List<PreviewItem>> buildPreview(Dialogue d) async {
  final pairs = <String, String>{}; // term → meaning (등장 순)
  for (final t in d.turns) {
    for (final (term, mean) in _notePairs(t.note)) {
      pairs.putIfAbsent(term, () => mean);
    }
  }
  final news = <String>[for (final t in d.turns) ...t.newWords];
  final lemmaRd = <String, String>{};
  for (final t in d.turns) {
    for (final l in t.lemmas) {
      if (l.reading.isEmpty) continue;
      lemmaRd.putIfAbsent(l.surface, () => l.reading);
      lemmaRd.putIfAbsent(l.base, () => l.reading);
    }
  }
  final terms = <String>{...pairs.keys, ...news};
  final db = await WordService.instance.byLemmas(terms.where((x) => !_isGrammarTerm(x)), readings: lemmaRd);
  final words = <PreviewItem>[], grammar = <PreviewItem>[];
  for (final term in terms) {
    // 〜 문형 = 「문법」, 나머지(낱말·짧은 표현) = 「새 단어」. new 단어는 항상 단어.
    final g = !news.contains(term) && _isGrammarTerm(term);
    final e = db[term];
    final mean = pairs[term] == null ? (e?.gloss ?? '') : UiLang.trWord(pairs[term]!);
    if (mean.isEmpty) continue;
    var rd = lemmaRd[term] ?? e?.kana ?? '';
    if (!_kanji.hasMatch(term) || rd == term) rd = '';
    (g ? grammar : words).add(PreviewItem(term, rd, mean, g, e));
  }
  words.sort((a, b) => (news.contains(b.term) ? 1 : 0).compareTo(news.contains(a.term) ? 1 : 0));
  return [...words, ...grammar];
}

/// 그 편의 문법 사항 하나 + 그 말이 든 대사.
class GrammarHit {
  final String title, meaning, conn, mark;
  final DialogueTurn turn;
  const GrammarHit(this.title, this.meaning, this.conn, this.turn, this.mark);
}

const int kGrammarMax = 5;

/// 문형 비교용 — 〜·물음표·공백 뒤 한국어 꼬리(「から 이유」)를 뗀다.
String _gKey(String s) => s.split(RegExp(r'\s+')).first.replaceAll(RegExp(r'[〜~?？]'), '');

/// 이 편의 문법 사항(대사에 나오는 차례, 겹침 없이, 많아야 [kGrammarMax]개).
Future<List<GrammarHit>> buildGrammar(Dialogue d) async {
  final byHead = <String, Map<String, dynamic>>{};
  try {
    for (final p in await JlptPatterns.load()) {
      byHead.putIfAbsent(_gKey(p['head'] as String? ?? ''), () => p);
    }
  } catch (_) {}
  await CumWords.instance.ensureLoaded();
  final hits = <GrammarHit>[];
  final seen = <String>{};
  final tagRe = RegExp(r'^(form|particle|ending|keigo):(.+)$');
  for (final t in d.turns) {
    final pairs = _notePairs(t.note);
    final cands = <(String, String)>[]; // (표시 이름, note 뜻 — 없으면 '')
    for (final tag in t.tags) {
      final m = tagRe.firstMatch(tag);
      if (m != null) cands.add((m.group(2)!.trim(), ''));
    }
    for (final (term, mean) in pairs) {
      if (_isGrammarTerm(term)) cands.add((term, mean));
    }
    for (final (label, noteMean) in cands) {
      final parts = label.split(RegExp(r'\s+'));
      final head = parts.first;
      final hint = parts.skip(1).join(' '); // 「から 이유」의 「이유」
      final key = _gKey(head);
      if (key.isEmpty || !seen.add(key)) continue;
      final p = byHead[key];
      // 뜻: 그 턴 note(이 대사에서의 뜻) → JLPT 문형 → 절벽 분류표(조사 뜻) → 태그의 한국어 꼬리
      var mean = noteMean;
      if (mean.isEmpty) {
        for (final (term, m) in pairs) {
          if (term.replaceAll(RegExp(r'[〜~]'), '').contains(key)) {
            mean = m;
            break;
          }
        }
      }
      var conn = '';
      if (mean.isEmpty && p != null) {
        mean = p['mean'] as String? ?? '';
        conn = p['conn'] as String? ?? ''; // 문형에서 뜻을 가져왔을 때만 접속 방법도
      }
      if (mean.isEmpty) mean = CumWords.instance.ko(key);
      if (mean.isEmpty) mean = hint;
      final first = head.isEmpty ? '' : head.characters.first;
      final title = RegExp(r'[ぁ-ゖ]').hasMatch(first) && !head.contains('〜') ? '〜$head' : head;
      // 예문에서 칠할 조각 — 〜 로 나뉜 조각 중 대사에 든 가장 긴 것
      final pieces = head.replaceAll(RegExp(r'[?？]'), '').split(RegExp(r'[〜~]')).where((x) => x.isNotEmpty && t.ja.contains(x)).toList()
        ..sort((a, b) => b.length.compareTo(a.length));
      // 뜻도 없고 대사에도 안 보이면(태그가 어긋난 줄) 빼고, 같은 문형이 뒤에 다시 나오면 그때 쓴다
      if (mean.isEmpty && pieces.isEmpty) {
        seen.remove(key);
        continue;
      }
      hits.add(GrammarHit(title, mean, conn, t, pieces.isEmpty ? '' : pieces.first));
      if (hits.length >= kGrammarMax) return hits;
    }
  }
  return hits;
}

/// 회화 앞 「새 단어」 → 「문법 한 장」. 둘 다 없으면 바로 [onDone]. 편 화면 안(인라인)과 앱바 버튼(전체 화면) 둘 다 이것을 쓴다.
class DialogueIntro extends StatefulWidget {
  final Dialogue dialogue;
  final VoidCallback onDone;
  const DialogueIntro({super.key, required this.dialogue, required this.onDone});

  static const soundKey = 'word_intro_sound';

  @override
  State<DialogueIntro> createState() => _DialogueIntroState();
}

class _DialogueIntroState extends State<DialogueIntro> {
  List<PreviewItem>? _words;
  List<GrammarHit> _grammar = const [];
  int _stage = 0; // 0 새 단어 → 1 문법 한 장
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var words = <PreviewItem>[];
    var grammar = <GrammarHit>[];
    try {
      words = (await buildPreview(widget.dialogue)).where((x) => !x.grammar).toList();
    } catch (_) {}
    try {
      grammar = await buildGrammar(widget.dialogue);
    } catch (_) {}
    if (!mounted) return;
    if (words.isEmpty && grammar.isEmpty) return _finish();
    setState(() {
      _words = words;
      _grammar = grammar;
      _stage = words.isEmpty ? 1 : 0;
    });
  }

  void _finish() {
    if (_done) return;
    _done = true;
    TtsService.instance.stop();
    widget.onDone();
  }

  void _afterWords() {
    TtsService.instance.stop();
    if (_grammar.isEmpty) return _finish();
    setState(() => _stage = 1);
  }

  @override
  Widget build(BuildContext context) {
    final words = _words;
    if (words == null) return const Center(child: CircularProgressIndicator(color: AppColors.beni));
    return _stage == 0
        ? _WordIntro(key: const ValueKey('word-intro'), dialogue: widget.dialogue, words: words, hasGrammar: _grammar.isNotEmpty, onDone: _afterWords)
        : _GrammarIntro(key: const ValueKey('grammar-intro'), dialogue: widget.dialogue, hits: _grammar, onDone: _finish);
  }
}

/// 새 단어 한 칸씩 — 넘길 때마다 소리를 자동으로(끌 수 있음, 설정은 기억).
class _WordIntro extends StatefulWidget {
  final Dialogue dialogue;
  final List<PreviewItem> words;
  final bool hasGrammar;
  final VoidCallback onDone;
  const _WordIntro({super.key, required this.dialogue, required this.words, required this.hasGrammar, required this.onDone});
  @override
  State<_WordIntro> createState() => _WordIntroState();
}

class _WordIntroState extends State<_WordIntro> {
  final _page = PageController();
  int _i = 0;
  bool _sound = true;

  @override
  void initState() {
    super.initState();
    Prefs.getInstance().then((p) {
      if (!mounted) return;
      setState(() => _sound = p.getBool(DialogueIntro.soundKey) ?? true);
      _say(0);
    });
  }

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  static String _spoken(String term) => term.replaceAll(RegExp(r'^[〜~]'), '');

  void _say(int i) {
    if (_sound && i < widget.words.length) TtsService.instance.speak(_spoken(widget.words[i].term));
  }

  Future<void> _toggleSound() async {
    setState(() => _sound = !_sound);
    (await Prefs.getInstance()).setBool(DialogueIntro.soundKey, _sound);
    if (_sound) {
      _say(_i);
    } else {
      TtsService.instance.stop();
    }
  }

  void _next() {
    if (_i >= widget.words.length - 1) {
      widget.onDone();
    } else {
      _page.nextPage(duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final words = widget.words;
    final last = _i >= words.length - 1;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 10, 8, 0),
        child: Row(children: [
          Text(trf(words[_i].entry == null ? '새 표현 {0} / {1}' : '새 단어 {0} / {1}', [_i + 1, words.length]),
              key: const ValueKey('word-intro-count'), style: const TextStyle(color: AppColors.sumi, fontSize: 14, fontWeight: FontWeight.w800)),
          const Spacer(),
          IconButton(
            key: const ValueKey('word-intro-sound'),
            tooltip: _sound ? tr('소리 끄기') : tr('소리 켜기'),
            onPressed: _toggleSound,
            icon: Icon(_sound ? Icons.volume_up_rounded : Icons.volume_off_rounded, color: _sound ? AppColors.beni : AppColors.muted),
          ),
          TextButton(
            key: const ValueKey('word-intro-skip'),
            onPressed: widget.onDone,
            child: Text(tr('건너뛰기'), style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700)),
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 2, 18, 0),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(value: (_i + 1) / words.length, minHeight: 5, backgroundColor: AppColors.line, color: AppColors.beni),
        ),
      ),
      Expanded(
        child: PageView.builder(
          controller: _page,
          itemCount: words.length,
          onPageChanged: (i) {
            setState(() => _i = i);
            _say(i);
          },
          itemBuilder: (context, i) {
            final w = words[i];
            void speak() => TtsService.instance.speak(_spoken(w.term));
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  SizedBox(
                    width: 280,
                    height: w.entry == null ? 190 : 340, // 낱말 DB 에 없는 표현·문장은 그림이 없다 — 빈 그림 칸을 접는다
                    child: ValueListenableBuilder<bool>(
                      valueListenable: LearnerPrefs.furigana,
                      builder: (context, furi, _) => WordCard(
                        word: w.term,
                        segs: w.entry?.segs,
                        kana: w.reading,
                        gloss: w.meaning,
                        showRuby: furi,
                        onTap: speak,
                        onSpeak: speak,
                        onLongPress: w.entry == null ? null : () => showWordSheet(context, w.entry!),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.touch_app_rounded, size: 14, color: AppColors.muted),
                    const SizedBox(width: 4),
                    Text(tr('누르면 다시 들려줘요'), style: const TextStyle(color: AppColors.muted, fontSize: 11.5)),
                  ]),
                ]),
              ),
            );
          },
        ),
      ),
      Padding(
        padding: EdgeInsets.fromLTRB(18, 0, 18, 16 + bottomInset(context)),
        child: SizedBox(
          width: double.infinity,
          height: 50,
          child: FilledButton(
            key: const ValueKey('word-intro-next'),
            onPressed: _next,
            style: FilledButton.styleFrom(backgroundColor: AppColors.sumi, foregroundColor: Colors.white, shape: const StadiumBorder()),
            child: Text(!last ? tr('다음') : (widget.hasGrammar ? tr('문법 보기') : tr('회화 시작')), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          ),
        ),
      ),
    ]);
  }
}

/// 문법 한 장 — 이 편 대사에 나오는 문법 사항 + 「외우지 마세요」.
class _GrammarIntro extends StatelessWidget {
  final Dialogue dialogue;
  final List<GrammarHit> hits;
  final VoidCallback onDone;
  const _GrammarIntro({super.key, required this.dialogue, required this.hits, required this.onDone});

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 8), children: [
          GradText(tr('이 회화의 문법'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          for (final h in hits) _card(h),
          Container(
            key: const ValueKey('grammar-note'),
            margin: const EdgeInsets.only(top: 4),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFFFFF3C4), borderRadius: BorderRadius.circular(12)),
            child: Text(tr('외우지 마세요. 문법 사항은 읽고 넘어가세요. 계속 반복해서 나올 거예요. 그러다 보면 외워질 거예요.'),
                style: const TextStyle(fontSize: 13.5, height: 1.55, fontWeight: FontWeight.w700, color: AppColors.sumi)),
          ),
        ]),
      ),
      Padding(
        padding: EdgeInsets.fromLTRB(16, 6, 16, 12 + bottomInset(context)),
        child: SizedBox(
          width: double.infinity,
          height: 50,
          child: FilledButton.icon(
            key: const ValueKey('grammar-next'),
            onPressed: onDone,
            style: FilledButton.styleFrom(backgroundColor: AppColors.beni, foregroundColor: Colors.white, shape: const StadiumBorder()),
            icon: const Icon(Icons.chat_bubble_outline, size: 18),
            label: Text(tr('회화 시작'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          ),
        ),
      ),
    ]);
  }

  Widget _card(GrammarHit h) {
    final t = dialogue.view(h.turn);
    final ja = LearnerPrefs.fill(t.ja);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.washi, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.ai.withValues(alpha: 0.35))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(h.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.ai)),
        if (h.meaning.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(h.meaning, style: const TextStyle(fontSize: 13.5, height: 1.5, color: AppColors.sumi, fontWeight: FontWeight.w600)),
        ],
        if (h.conn.isNotEmpty) Text(h.conn, style: const TextStyle(fontSize: 12, height: 1.45, color: AppColors.muted)),
        const SizedBox(height: 8),
        InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => speakTurn(dialogue, t),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(color: AppColors.washiDeep, borderRadius: BorderRadius.circular(10)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Padding(padding: EdgeInsets.only(top: 2, right: 6), child: Icon(Icons.volume_up, size: 16, color: AppColors.beni)),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _marked(ja, h.mark),
                  Text(LearnerPrefs.fill(t.ko, ko: true), style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
                ]),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  /// 예문에서 그 말만 굵게·색으로.
  Widget _marked(String ja, String mark) {
    const base = TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.sumi, height: 1.4);
    final at = mark.isEmpty ? -1 : ja.indexOf(mark);
    if (at < 0) return Text(ja, style: base);
    return Text.rich(TextSpan(style: base, children: [
      TextSpan(text: ja.substring(0, at)),
      TextSpan(text: mark, style: const TextStyle(color: AppColors.ai, fontWeight: FontWeight.w900, backgroundColor: Color(0x22635BFF))),
      TextSpan(text: ja.substring(at + mark.length)),
    ]));
  }
}

/// 앱바 버튼 — 새 단어·문법을 언제든 다시 본다(전체 화면).
Future<void> showDialoguePreview(BuildContext context, Dialogue d) => Navigator.of(context).push(MaterialPageRoute(
      builder: (ctx) => Scaffold(
        backgroundColor: AppColors.washi,
        appBar: AppBar(title: Text('${d.emoji} ${d.title}', style: const TextStyle(color: AppColors.sumi, fontWeight: FontWeight.w800, fontSize: 15))),
        body: DialogueIntro(dialogue: d, onDone: () => Navigator.of(ctx).pop()),
      ),
    ));
