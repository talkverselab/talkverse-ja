import 'package:flutter/material.dart' hide Text;
import '../services/content_sync.dart';

import '../core/theme.dart';
import '../services/art_service.dart';
import '../services/achievement_service.dart';
import '../services/hanja_shared_service.dart';
import 'morph_player.dart';
import '../services/kanji_index_service.dart';
import '../services/tts_service.dart';
import '../services/word_service.dart';
import '../services/dialogue_service.dart' show Lemma;
import '../services/learner_prefs.dart';
import 'furigana_text.dart';
import 'japanese_decor.dart';
import 'word_sheet.dart';
import 'word_card.dart';
import '../services/cum_words.dart';
import '../core/platform.dart';
import '../core/l10n.dart';
import '../core/tr_text.dart';

/// 문장 본문 — 레마(내용어)마다 **탭하면 단어창**, 한자는 길게 누르면(레마 밖 한자는 탭으로) 한자 시트. 후리가나는 레마 읽기로 얹는다
/// (전역 설정 `LearnerPrefs.furigana`, 기본 미표시). 사용자 지시 2026-11-07 "문장 레마별로 단어창 바로 뜨게 … 한자도 되고 레마가 되는 경우".
/// 규칙: 레마 안의 글자 = 탭 → 단어창(단어장에 없으면 그 글자가 한자일 때 한자 시트) · 길게 → 한자 시트. 레마 밖 한자 = 탭 → 한자 시트.
class SelectableJaText extends StatefulWidget {
  final String text;
  final TextStyle? style;
  final String? highlightText;
  final List<Lemma> lemmas;
  /// 회화 문장 — 「누적 단어 포함」(LearnerPrefs.cumWords)이 켜지면 레마 밖 가나 낱말에도 노란 줄·단어 카드(2026-12-03).
  final bool cum;

  const SelectableJaText({super.key, required this.text, this.style, this.highlightText, this.lemmas = const [], this.cum = false});

  @override
  State<SelectableJaText> createState() => _SelectableJaTextState();
}

class _Span {
  final String text;
  final Lemma? lemma;
  const _Span(this.text, this.lemma);
}

class _SelectableJaTextState extends State<SelectableJaText> {
  int? _focused;
  Map<String, WordEntry> _words = const {};
  String _loadedFor = '';

  @override
  void initState() {
    super.initState();
    _loadWords();
    if (widget.cum && !CumWords.instance.ready) {
      CumWords.instance.ensureLoaded().then((_) { if (mounted) setState(() {}); });
    }
  }

  static final _kanaChar = RegExp(r'^[\u3041-\u309F\u30A0-\u30FF]$');

  /// [k] 자리에서 시작하는 누적 단어(레마 밖 가나 글자를 길게 먼저) — (낱말, 글자 수), 없으면 null.
  (String, int)? _cumAt(List<_Span> spans, int k) {
    for (var n = CumWords.maxLen; n >= 1; n--) {
      if (k + n > spans.length) continue;
      final buf = StringBuffer();
      var ok = true;
      for (var j = k; j < k + n; j++) {
        if (spans[j].lemma != null || !_kanaChar.hasMatch(spans[j].text)) { ok = false; break; }
        buf.write(spans[j].text);
      }
      if (ok && CumWords.instance.has(buf.toString())) return (buf.toString(), n);
    }
    return null;
  }

  Future<void> _openCum(String w) async {
    final found = await WordService.instance.byLemmas([w]);
    if (!mounted) return;
    final e = found[w];
    if (e != null) {
      await showWordSheet(context, e);
    } else {
      await showCumWordCard(context, w, CumWords.instance.ko(w));
    }
    if (mounted) setState(() => _focused = null);
  }

  @override
  void didUpdateWidget(covariant SelectableJaText old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text || old.lemmas.length != widget.lemmas.length) _loadWords();
  }

  Future<void> _loadWords() async {
    if (widget.lemmas.isEmpty) return;
    final key = widget.lemmas.map((l) => l.base).join('|');
    if (key == _loadedFor) return;
    _loadedFor = key;
    final found = await WordService.instance.byLemmas(widget.lemmas.map((l) => l.base), readings: {for (final l in widget.lemmas) l.base: l.reading});
    if (mounted) setState(() => _words = found);
  }

  Future<void> _openChar(String char) async {
    await KanjiIndexService.instance.ensureLoaded();
    if (!mounted) return;
    final entry = KanjiIndexService.instance.lookup(char);
    await showKanjiSheet(context, char: char, entry: entry);
    if (mounted) setState(() => _focused = null);
  }

  Future<void> _openLemma(Lemma l, String tappedChar) async {
    final w = _words[l.base];
    if (w != null) {
      await showWordSheet(context, w);
      if (mounted) setState(() => _focused = null);
      return;
    }
    if (KanjiIndexService.isKanji(tappedChar)) {
      await _openChar(tappedChar);
      return;
    }
    if (mounted) setState(() => _focused = null);
  }

  /// 문장을 레마 표면형 단위로 쪼갠다(긴 표면형 우선, 왼쪽부터 탐욕 매칭). 레마에 안 걸리는 글자는 한 글자씩.
  /// 줄 머리에 오면 안 되는 닫는 부호(禁則).
  static const _closing = {'、', '。', '，', '．', '！', '？', '!', '?', '」', '』', '）', ')', '】', '〕', '・', 'ー', '…', 'ゃ', 'ゅ', 'ょ', 'っ', '〜', '：', ':', '；', ','};

  List<_Span> _split() {
    final chars = widget.text.characters.toList();
    final lemmas = [...widget.lemmas.where((l) => l.surface.isNotEmpty)]..sort((a, b) => b.surface.length.compareTo(a.surface.length));
    final out = <_Span>[];
    var i = 0;
    while (i < chars.length) {
      Lemma? hit;
      for (final l in lemmas) {
        final n = l.surface.characters.length;
        if (i + n <= chars.length && chars.sublist(i, i + n).join() == l.surface) { hit = l; break; }
      }
      if (hit != null) {
        out.add(_Span(hit.surface, hit));
        i += hit.surface.characters.length;
      } else {
        out.add(_Span(chars[i], null));
        i++;
      }
    }
    return out;
  }

  /// 레마 표면형의 후리가나 — 앞뒤 가나(접두 お·오쿠리가나)는 읽기에서 떼고, 한자가 든 가운데 토막 위에만 얹는다.
  /// 반환: (앞 가나, 한자 토막, 토막 읽기, 뒤 가나). 읽기가 안 맞으면 토막 읽기 '' (루비 없음).
  static (String, String, String, String) _ruby(String surface, String reading) {
    final sc = surface.characters.toList();
    var a = 0;
    while (a < sc.length && !KanjiIndexService.isKanji(sc[a])) { a++; }
    var b = sc.length;
    while (b > a && !KanjiIndexService.isKanji(sc[b - 1])) { b--; }
    if (a >= b) return (surface, '', '', '');
    final pre = sc.sublist(0, a).join(), mid = sc.sublist(a, b).join(), post = sc.sublist(b).join();
    var r = reading;
    if (pre.isNotEmpty) { if (!r.startsWith(pre)) return (pre, mid, '', post); r = r.substring(pre.length); }
    if (post.isNotEmpty) { if (!r.endsWith(post)) return (pre, mid, '', post); r = r.substring(0, r.length - post.length); }
    return (pre, mid, r, post);
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style ?? const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.sumi, height: 1.3);
    // 후리가나는 본문의 0.6배, 11 밑으로는 줄이지 않는다(외부 리뷰 12-13: 반 크기라 읽기 어려움)
    final rubyStyle = TextStyle(fontSize: ((style.fontSize ?? 20) * 0.6).clamp(11.0, 40.0), color: AppColors.ai, fontWeight: FontWeight.w700, height: 1.0);
    final spans = _split();
    return ListenableBuilder(
      listenable: Listenable.merge([LearnerPrefs.furigana, LearnerPrefs.cumWords]),
      builder: (context, _) {
        final furi = LearnerPrefs.furigana.value;
        final cumOn = widget.cum && LearnerPrefs.cumWords.value && CumWords.instance.ready;
        final children = <Widget>[];
        // 밑줄 없는 글자도 밑줄 칸과 같은 아래 여백(4 + 줄 1)을 줘서 글자 높이를 맞춘다 — 밑줄 그은 낱말만 위로 떠 보였음(사용자 2026-12-23)
        Widget plain(String c) => Padding(padding: const EdgeInsets.only(top: 4, bottom: 5), child: Text(c, style: style));
        for (var k = 0; k < spans.length; k++) {
          final i = k;
          final sp = spans[k];
          final cum = cumOn ? _cumAt(spans, k) : null;
          if (cum != null) {
            final (w, n) = cum;
            k += n - 1;
            children.add(Material(
              key: ValueKey('cum-$i'),
              color: _focused == i ? AppColors.beni.withValues(alpha: 0.18) : Colors.transparent,
              child: InkWell(
                onTap: () { setState(() => _focused = i); _openCum(w); },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4), // 누르는 칸을 넓게(외부 리뷰 12-13)
                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFF5B800), width: 2.4))),
                  child: Text(w, style: style),
                ),
              ),
            ));
            continue;
          }
          if (sp.lemma == null) {
            final c = sp.text;
            if (!KanjiIndexService.isKanji(c)) {
              // 닫는 문장부호는 앞 낱말에 붙여 줄 머리로 넘어가지 않게(외부 리뷰 12-13, 일본어 줄바꿈 규칙)
              if (_closing.contains(c) && children.isNotEmpty) {
                final prev = children.removeLast();
                children.add(Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [prev, plain(c)]));
              } else {
                children.add(plain(c));
              }
              continue;
            }
            final focused = _focused == i;
            final highlighted = widget.highlightText != null && widget.highlightText!.contains(c);
            children.add(Material(
              color: focused ? AppColors.beni.withValues(alpha: 0.18) : (highlighted ? AppColors.kin.withValues(alpha: 0.3) : Colors.transparent),
              child: InkWell(
                onTap: () { setState(() => _focused = i); _openChar(c); },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4), // 누르는 칸을 넓게(외부 리뷰 12-13)
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(color: (style.color ?? AppColors.sumi).withValues(alpha: 0.35), width: 1))),
                  child: Text(c, style: style),
                ),
              ),
            ));
            continue;
          }
          final l = sp.lemma!;
          final inDict = _words.containsKey(l.base);
          final focused = _focused == i;
          final (pre, mid, rd, post) = _ruby(sp.text, l.reading);
          final hasKanji = mid.isNotEmpty;
          final showRuby = furi && hasKanji && rd.isNotEmpty;
          // 한자 글자 탭 → 한자 시트, 가나 부분 탭/아무 데나 길게 → 단어창
          final firstKanji = hasKanji ? mid.characters.firstWhere(KanjiIndexService.isKanji, orElse: () => '') : '';
          Widget piece(String t, {bool kanji = false}) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4), // 누르는 칸을 넓게(외부 리뷰 12-13)
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: (inDict ? AppColors.ai : (style.color ?? AppColors.sumi)).withValues(alpha: kanji ? 0.5 : 0.25), width: inDict ? 1.2 : 1)),
                ),
                child: Text(t, style: style),
              );
          final body = Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
            if (pre.isNotEmpty) piece(pre),
            if (hasKanji)
              Column(mainAxisSize: MainAxisSize.min, children: [
                if (showRuby) Text(rd, style: rubyStyle),
                // 레마 안의 한자도 한 글자씩 탭 → 한자 시트(사용자 지시 2026-11-08 "레마 안에서도 한자는 누를 수 있게")
                Row(mainAxisSize: MainAxisSize.min, children: [
                  for (final ch in mid.characters)
                    if (KanjiIndexService.isKanji(ch))
                      InkWell(onTap: () { setState(() => _focused = i); _openChar(ch); }, child: piece(ch, kanji: true))
                    else
                      piece(ch),
                ]),
              ]),
            if (post.isNotEmpty) piece(post),
          ]);
          children.add(Material(
            color: focused ? AppColors.beni.withValues(alpha: 0.18) : Colors.transparent,
            child: InkWell(
              // 한자 글자는 위에서 한자 시트를 연다. 가나 부분 탭·길게 누르기 → 단어창(단어장에 없으면 첫 한자)
              onTap: () { setState(() => _focused = i); _openLemma(l, firstKanji); },
              onLongPress: () { setState(() => _focused = i); _openLemma(l, firstKanji); },
              child: body,
            ),
          ));
        }
        return Wrap(crossAxisAlignment: WrapCrossAlignment.end, children: children);
      },
    );
  }
}

/// 단어 DB 에 없는 누적 단어(조사·조동사 등) — 단어 카드 한 장을 바닥 시트로(「누적 단어 포함」, 2026-12-03).
Future<void> showCumWordCard(BuildContext context, String word, String ko) {
  void speak() => TtsService.instance.speak(word);
  speak();
  return showModalBottomSheet(
    context: context,
    backgroundColor: AppColors.washi,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        child: Center(
          heightFactor: 1,
          child: SizedBox(
            width: 220,
            height: 260,
            child: WordCard(word: word, gloss: ko.isEmpty ? tr('(뜻 정보 없음)') : ko, dimGloss: ko.isEmpty, badge: tr('누적'), badgeColor: const Color(0xFFD49A00), onSpeak: speak),
          ),
        ),
      ),
    ),
  );
}

/// 한자 정보 바텀시트 열기
Future<void> showKanjiSheet(BuildContext context, {required String char, KanjiEntry? entry}) {
  AchievementService.instance.markKanjiSeen(char); // 성과: 팝업으로 본 글자
  return showModalBottomSheet(
    context: context,
    backgroundColor: AppColors.washi,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(2))),
    builder: (_) => KanjiInfoSheet(char: char, entry: entry),
  );
}

/// 한자 1자 정보 시트 — 훈음·JLPT·음독·훈독·읽기별 단어(DB)·예시 단어.
/// 한자 팝업(바닥 시트). 내용은 [KanjiInfoBody] — 「한자 배우기」 화면이 같은 내용을 페이지로 쓴다(2026-11-02).
class KanjiInfoSheet extends StatelessWidget {
  final String char;
  final KanjiEntry? entry;
  const KanjiInfoSheet({super.key, required this.char, this.entry});

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.fromLTRB(20, 14, 20, 24 + bottomInset(context)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.8),
        child: SingleChildScrollView(
          child: KanjiInfoBody(char: char, entry: entry),
        ),
      ),
    ),
  );
}

/// 한자 한 글자의 전체 정보: 글자·훈음·태그 → 음독/훈독 → 한자유니버스 공용 DB(글자 형성·팁·어원·구성·소리 가족·그림) → 대표 단어 → 읽기별 단어.
class KanjiInfoBody extends StatefulWidget {
  final String char;
  final KanjiEntry? entry;
  const KanjiInfoBody({super.key, required this.char, this.entry});

  @override
  State<KanjiInfoBody> createState() => _KanjiInfoBodyState();
}

class _KanjiInfoBodyState extends State<KanjiInfoBody> {
  List<ReadingGroup>? _groups;

  @override
  void initState() {
    super.initState();
    WordService.instance
        .wordsForKanji(widget.char)
        .then((g) {
          if (mounted) setState(() => _groups = g);
        })
        .catchError((_) {
          if (mounted) setState(() => _groups = const []);
        });
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.entry;
    final char = widget.char;
    final groups = _groups;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              children: [
                Container(
                  width: 92,
                  height: 92,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.washiDeep,
                    border: Border.all(color: AppColors.kin, width: 1.5),
                  ),
                  child: Text(
                    char,
                    style: const TextStyle(fontSize: 60, fontWeight: FontWeight.w900, color: AppColors.beni, height: 1),
                  ),
                ),
                // 한국 한자 훈음 — 한자 바로 밑
                if (e != null && e.meanings.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: SizedBox(
                      width: 92,
                      child: Text(
                        e.meaningJoined,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.sumi, height: 1.25),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    e == null || e.meanings.isEmpty ? (e != null && e.meaningsEn.isNotEmpty ? e.meaningsEn : tr('(뜻 정보 없음)')) : e.meaningJoined,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.sumi, height: 1.2),
                  ),
                  if (e != null && e.meanings.isNotEmpty && e.meaningsEn.isNotEmpty) Text(e.meaningsEn, style: const TextStyle(fontSize: 11, color: AppColors.sumiLight)),
                  const SizedBox(height: 6),
                  if (e != null)
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (e.jlpt != null) _Tag('JLPT N${e.jlpt}', AppColors.ai),
                        if (e.rank < 9999) _Tag(trf('회화 #{0}', [e.rank]), AppColors.beni),
                        if (e.strokes != null) _Tag(trf('{0}획', [e.strokes]), AppColors.kinDeep),
                        if (e.grade != null) _Tag(e.grade! <= 6 ? trf('초{0}', [e.grade]) : tr('중학'), AppColors.matcha),
                      ],
                    ),
                ],
              ),
            ),
            IconButton(tooltip: tr('듣기'), 
              icon: const Icon(Icons.volume_up, color: AppColors.beni),
              onPressed: () {
                final kun = e?.kun;
                final text = (kun != null && kun.isNotEmpty) ? kun.first.reading.replaceAll(RegExp(r'[\-\(\)]'), '') : char;
                TtsService.instance.speak(text);
              },
            ),
          ],
        ),
        if (e != null && e.readings.isNotEmpty) ...[
          const SizedBox(height: 16),
          const AsanohaDivider(height: 8),
          const SizedBox(height: 10),
          if (e.on.isNotEmpty) _ReadingRow(label: tr('음독'), color: AppColors.ai, readings: e.on),
          if (e.kun.isNotEmpty) _ReadingRow(label: tr('훈독'), color: AppColors.matcha, readings: e.kun),
        ],
        // 한자유니버스 공용 DB — 그림(승인된 것만)·외우는 팁·어원·구성·소리 가족
        HanjaSharedBlock(char: char),
        // 대표 단어 — 회화 빈도순 1~2개
        if (e != null && e.words.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.washiDeep,
              border: Border.all(color: AppColors.beni.withValues(alpha: 0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('대표 단어 (빈도순)'),
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.beni, letterSpacing: 1),
                ),
                const SizedBox(height: 6),
                ...e.words
                    .take(2)
                    .map(
                      (w) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            Text(
                              w.word,
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.sumi),
                            ),
                            const SizedBox(width: 8),
                            if (w.ko.isNotEmpty)
                              Expanded(
                                child: Text(UiLang.trWord(w.ko), style: const TextStyle(fontSize: 13, color: AppColors.sumiLight)),
                              )
                            else
                              const Spacer(),
                            if (w.rank < kNoRank) Text('#${w.rank}', style: const TextStyle(fontSize: 10, color: AppColors.sumiLight)),
                            const SizedBox(width: 6),
                            InkWell(
                              onTap: () => TtsService.instance.speak(w.word),
                              child: const Icon(Icons.volume_up, size: 16, color: AppColors.beni),
                            ),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),
        Row(
          children: [
            const SealStamp(text: '語', size: 20),
            const SizedBox(width: 8),
            Text(
              tr('읽기별 단어'),
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.sumi, letterSpacing: 1.5),
            ),
            const SizedBox(width: 6),
            if (groups != null) Text(trf('{0}어 · {1}읽기', [groups.fold<int>(0, (n, g) => n + g.words.length), groups.length]), style: const TextStyle(fontSize: 10, color: AppColors.sumiLight)),
          ],
        ),
        const SizedBox(height: 8),
        if (groups == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Center(
              child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.beni)),
            ),
          )
        else if (groups.isEmpty)
          Text(tr('연결된 단어가 아직 없어요.'), style: TextStyle(fontSize: 12, color: AppColors.sumiLight))
        else
          ...groups.map((g) => _ReadingGroupBlock(char: char, group: g)),
        if (e != null && e.words.isNotEmpty && (groups == null || groups.isEmpty)) ...[
          const SizedBox(height: 8),
          ...e.words
              .take(6)
              .map(
                (w) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          w.word,
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.sumi),
                        ),
                      ),
                      if (w.ko.isNotEmpty)
                        Expanded(
                          child: Text(UiLang.trWord(w.ko), style: const TextStyle(fontSize: 13, color: AppColors.sumiLight)),
                        ),
                      if (w.rank < kNoRank) Text('#${w.rank}', style: const TextStyle(fontSize: 11, color: AppColors.sumiLight)),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: () => TtsService.instance.speak(w.word),
                        child: const Icon(Icons.volume_up, size: 16, color: AppColors.beni),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ],
    );
  }
}

/// 읽기 1개 그룹 — 헤더(읽기 + 개수) + 단어 칩(루비)
class _ReadingGroupBlock extends StatelessWidget {
  final String char;
  final ReadingGroup group;
  const _ReadingGroupBlock({required this.char, required this.group});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.washiDeep,
                  border: Border.all(color: AppColors.kin.withValues(alpha: 0.6)),
                ),
                child: Text(
                  '$char = ${group.reading}',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.ai),
                ),
              ),
              const SizedBox(width: 6),
              Text(trf('{0}어', [group.words.length]), style: const TextStyle(fontSize: 10, color: AppColors.sumiLight)),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: group.words
                .map(
                  (w) => InkWell(
                    onTap: () => showWordSheet(context, w),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                      decoration: BoxDecoration(
                        color: AppColors.washi,
                        border: Border.all(color: AppColors.kin.withValues(alpha: 0.5)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FuriganaText(segs: w.segs, fontSize: 17, tappable: false, highlightChar: char),
                          if (w.gloss.isNotEmpty)
                            Text(
                              '${w.jlptLabel} · ${w.gloss}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 10, color: w.hasKo ? AppColors.sumi : AppColors.sumiLight),
                            ),
                        ],
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }
}

class _ReadingRow extends StatelessWidget {
  final String label;
  final Color color;
  final List<KanjiReading> readings;
  const _ReadingRow({required this.label, required this.color, required this.readings});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 2),
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
            child: Text(
              label,
              style: const TextStyle(color: AppColors.washi, fontSize: 10, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Wrap(
              spacing: 10,
              runSpacing: 4,
              children: readings
                  .map(
                    (r) => InkWell(
                      onTap: () => TtsService.instance.speak(r.reading.replaceAll(RegExp(r'[\-\(\)]'), '')),
                      child: RichText(
                        text: TextSpan(
                          style: const TextStyle(color: AppColors.sumi, fontSize: 14),
                          children: [
                            TextSpan(
                              text: r.reading,
                              style: TextStyle(fontWeight: FontWeight.w800, color: color),
                            ),
                            if (r.gloss.isNotEmpty)
                              TextSpan(
                                text: '  ${UiLang.trWord(r.gloss)}',
                                style: const TextStyle(color: AppColors.sumiLight, fontSize: 12),
                              ),
                          ],
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }
}

/// 한자유니버스 공용 DB(hanja-api) 칸 — 그림(GIF, 리뷰 승인된 것만)·외우는 팁·어원·글자 구성·소리 가족.
/// 네트워크가 없거나 자료가 없으면 아무것도 그리지 않는다(번들 데이터만으로 동작).
class HanjaSharedBlock extends StatefulWidget {
  final String char;
  const HanjaSharedBlock({super.key, required this.char});

  @override
  State<HanjaSharedBlock> createState() => _HanjaSharedBlockState();
}

class _HanjaSharedBlockState extends State<HanjaSharedBlock> {
  HanjaInfo? _info;

  @override
  void initState() {
    super.initState();
    HanjaSharedService.instance.info(widget.char).then((i) {
      if (mounted) setState(() => _info = i);
    });
  }

  @override
  Widget build(BuildContext context) {
    final i = _info;
    if (i == null || !i.hasAnything) return const SizedBox.shrink();
    Widget label(String t) => Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 4),
      child: Text(
        t,
        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.muted, letterSpacing: 1),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 14),
        const AsanohaDivider(height: 8),
        Row(
          children: [
            Text(
              tr('한자 풀이'),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.beni, letterSpacing: 1),
            ),
            const SizedBox(width: 8),
            if (i.liushu != null) _Tag(i.liushu!, AppColors.kinDeep),
            if (i.formDiffers) ...[const SizedBox(width: 6), _Tag('${tr('정자')} ${i.kr}', AppColors.muted)],
          ],
        ),
        if (i.components.isNotEmpty) ...[const SizedBox(height: 10), _Formation(info: i)],
        if (i.gifUrl == null) ...[const SizedBox(height: 8), _KanjiWordArt(ch: i.jp.isNotEmpty ? i.jp : i.kr)],
        if (i.gifUrl != null) ...[
          const SizedBox(height: 8),
          // 한자유니버스 모핑 그림(webp 768/1024 → gif, 기기 캐시, 한 번 재생 후 글자에서 멈춤 + ↻) — 한자 세션 지시 2026-11-02
          Builder(builder: (context) {
            final size = (MediaQuery.sizeOf(context).width - 40).clamp(200.0, 320.0);
            return MorphPlayer(morphFile: i.morphFile ?? i.gifUrl!.split('/').last, status: i.morphStatus, glyph: i.jp.isNotEmpty ? i.jp : i.kr, size: size, caption: trf('그림이 글자 {0}로 겹쳐 바뀝니다 · ↻ 다시 보기', [i.jp.isNotEmpty ? i.jp : i.kr]));
          }),
        ],
        if (i.tip != null) ...[
          label(tr('외우는 팁')),
          Text(
            '💡 ${i.tip}',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.beniDeep, height: 1.4),
          ),
        ],
        if (i.origin != null) ...[label(tr('어원')), Text(i.origin!, style: const TextStyle(fontSize: 13, color: AppColors.sumiLight, height: 1.45))],
        if (i.family.isNotEmpty) ...[
          label(trf('소리 가족 · {0}', [i.phonetic ?? ''])),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final f in i.family)
                ActionChip(
                  label: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        f.ch,
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.sumi, height: 1.1),
                      ),
                      Text('${f.hun}${f.on.isNotEmpty ? ' · ${f.on}' : ''}', style: const TextStyle(fontSize: 9.5, color: AppColors.muted)),
                    ],
                  ),
                  onPressed: () => showKanjiSheet(context, char: f.ch, entry: KanjiIndexService.instance.lookup(f.ch)),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Tag extends StatelessWidget {
  final String text;
  final Color color;
  const _Tag(this.text, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        border: Border.all(color: color),
        color: color.withValues(alpha: 0.08),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: color),
      ),
    );
  }
}

/// 글자 형성(회의·형성 구조) — 한자유니버스 공용 DB 의 components·liushu·phonetic 그대로(한자앱 `_howBuilt` 과 같은 표시, DB 는 바꾸지 않는다).
/// 부품마다 역할(뜻부분·소리부분)·자형·훈을 보이고, 변형 자형(亻)은 본래 글자(人)를 함께. 부품을 누르면 그 글자 팝업.
class _Formation extends StatelessWidget {
  final HanjaInfo info;
  const _Formation({required this.info});

  @override
  Widget build(BuildContext context) {
    final i = info;
    final ch = i.jp.isNotEmpty ? i.jp : i.kr;
    final hasPhonetic = i.phoneticCode != null && i.phoneticCode!.isNotEmpty;
    final isFamily = i.explain == 'family' || hasPhonetic;
    Widget part(HanjaPart p) {
      final sound = hasPhonetic ? p.code == i.phoneticCode : (i.phonetic != null && (p.ch == i.phonetic || p.baseGlyph == i.phonetic));
      final color = sound ? AppColors.ai : AppColors.sumi;
      final role = isFamily ? (sound ? tr('소리부분') : tr('뜻부분')) : (i.explain == 'compose' ? tr('뜻') : '');
      final sub = p.baseGlyph != p.ch
          ? (p.meaning.isNotEmpty ? '${p.meaning} (${p.baseGlyph})' : '= ${p.baseGlyph}')
          : p.meaning;
      return InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => showKanjiSheet(context, char: p.baseGlyph, entry: KanjiIndexService.instance.lookup(p.baseGlyph)),
        child: Container(
          width: 76,
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          decoration: BoxDecoration(
            color: sound ? AppColors.ai.withValues(alpha: 0.10) : AppColors.washiDeep,
            border: Border.all(color: sound ? AppColors.ai : AppColors.line, width: sound ? 1.6 : 1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(height: 13, child: Text(role, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: color))),
            Text(p.ch, style: TextStyle(fontSize: 30, height: 1.15, fontWeight: FontWeight.w900, color: color)),
            Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, color: AppColors.sumiLight)),
          ]),
        ),
      );
    }
    Widget op(String t) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(t, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.muted)),
    );
    final items = <Widget>[];
    for (var k = 0; k < i.components.length; k++) {
      if (k > 0) items.add(op('+'));
      items.add(part(i.components[k]));
    }
    items.add(op('='));
    items.add(Container(
      width: 76,
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      decoration: BoxDecoration(color: AppColors.sumi, borderRadius: BorderRadius.circular(12)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(height: 13),
        Text(ch, style: const TextStyle(fontSize: 30, height: 1.15, fontWeight: FontWeight.w900, color: Colors.white)),
        Text(i.hun.split(',').first.trim(), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, color: AppColors.kinBright)),
      ]),
    ));
    final note = isFamily && i.phonetic != null
        ? trf('형성자 — 뜻부분이 뜻을, 소리부분 {0}이 읽기를 정합니다. 같은 소리부분 글자는 아래 소리 가족.', [i.phonetic!])
        : (i.explain == 'compose' || i.liushu == '회의')
            ? tr('회의자 — 부품의 뜻을 합쳐 새 뜻을 만든 글자입니다.')
            : tr('부품을 누르면 그 글자를 볼 수 있어요.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr('글자 형성'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.muted, letterSpacing: 1)),
        const SizedBox(height: 6),
        SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: items)),
        const SizedBox(height: 4),
        Text(note, style: const TextStyle(fontSize: 11, color: AppColors.sumiLight, height: 1.4)),
      ],
    );
  }
}
/// 한자 그림이 없을 때: 그 한자를 품은 가장 흔한 단어의 그림(talkverse.uk 공용 단어 그림)으로 대신 보여 준다.
class _KanjiWordArt extends StatelessWidget {
  final String ch;
  const _KanjiWordArt({required this.ch});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<MapEntry<String, String>?>(
      future: ArtService.instance.wordArtForKanji(ch),
      builder: (context, snap) {
        final e = snap.data;
        if (e == null) return const SizedBox.shrink();
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 260, maxHeight: 200),
                  child: Image(image: artProvider(e.value), fit: BoxFit.contain, errorBuilder: (_, _, _) => const SizedBox.shrink()),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                e.key,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.sumi),
              ),
            ],
          ),
        );
      },
    );
  }
}
