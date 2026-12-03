import 'package:flutter/material.dart' hide Text;

import '../core/l10n.dart';
import '../core/pane.dart';
import '../core/platform.dart';
import '../core/theme.dart';
import '../services/learner_prefs.dart';
import '../services/paywall_gate.dart';
import '../services/tts_service.dart';
import '../services/word_service.dart';
import '../widgets/furigana_toggle.dart';
import '../widgets/word_card.dart';
import '../widgets/word_sheet.dart';
import 'kana_keyboard_screen.dart';
import 'word_unit_flash_screen.dart';
import '../core/tr_text.dart';

/// 부록 — 정규과정 밖의 자료 모음(vi 체크리스트 2-13, 사용자 2026-12-03).
/// ① JLPT 어휘(급수별 20낱말 묶음 · 그림 단어 카드 · 플래시카드) ② 가나 키보드 연습.
class AppendixScreen extends StatelessWidget {
  const AppendixScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.washiDeep,
        appBar: AppBar(title: Text(tr('부록'), style: const TextStyle(color: AppColors.sumi, fontSize: 17, fontWeight: FontWeight.w800))),
        body: ListView(padding: EdgeInsets.fromLTRB(16, 12, 16, 24 + bottomInset(context)), children: [
          _tile(context, '📝', tr('JLPT 어휘'), tr('급수별 그림 단어 카드 · 20낱말 묶음 · 플래시카드'), const ValueKey('appendix-jlpt'), (_) => const JlptVocabScreen()),
          const SizedBox(height: 10),
          _tile(context, '⌨️', tr('가나 키보드 연습'), tr('낱말과 문장을 보고 가나로 따라 쓰기'), const ValueKey('appendix-keyboard'), (_) => const KanaKeyboardScreen()),
        ]),
      );

  Widget _tile(BuildContext context, String emoji, String title, String sub, Key key, WidgetBuilder to) => Material(
        color: AppColors.washi,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: AppColors.line)),
        child: ListTile(
          key: key,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          leading: Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: AppColors.beni.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
            child: Text(emoji, style: const TextStyle(fontSize: 22)),
          ),
          title: Text(title, style: const TextStyle(color: AppColors.sumi, fontSize: 15.5, fontWeight: FontWeight.w800)),
          subtitle: Text(sub, style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
          trailing: const Icon(Icons.chevron_right, color: AppColors.muted),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: to)),
        ),
      );
}

/// JLPT 어휘 — 급수(N5~N1)를 고르고 20낱말 묶음으로 본다. 묶음 = 그림 단어 카드 + 플래시카드.
/// N2·N1 은 시험 이용권으로 연다(JLPT 단어 화면과 같은 규칙).
class JlptVocabScreen extends StatefulWidget {
  final int initialLevel;
  const JlptVocabScreen({super.key, this.initialLevel = 5});

  @override
  State<JlptVocabScreen> createState() => _JlptVocabScreenState();
}

class _JlptVocabScreenState extends State<JlptVocabScreen> {
  static const unit = 20;
  static const _levels = [5, 4, 3, 2, 1];
  late int _level = widget.initialLevel;
  final Map<int, List<WordEntry>> _words = {};
  final Map<int, int> _counts = {};

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    for (final lv in _levels) {
      try {
        _counts[lv] = await WordService.instance.countLevel(lv);
      } catch (_) {}
    }
    if (mounted) setState(() {});
    await _load(_level);
  }

  Future<void> _load(int lv) async {
    if (_words.containsKey(lv)) return;
    try {
      final total = _counts[lv] ?? await WordService.instance.countLevel(lv);
      final ws = await WordService.instance.byLevel(lv, limit: total == 0 ? WordService.perPage : total);
      if (mounted) setState(() => _words[lv] = ws);
    } catch (_) {
      if (mounted) setState(() => _words[lv] = const []);
    }
  }

  Future<void> _pick(int lv) async {
    if (PaywallGate.examLevel(lv) && !await PaywallGate.passLevel(context, lv, false)) return;
    if (!mounted) return;
    setState(() => _level = lv);
    _load(lv);
  }

  @override
  Widget build(BuildContext context) {
    final words = _words[_level];
    return Scaffold(
      backgroundColor: AppColors.washiDeep,
      appBar: AppBar(title: Text(tr('JLPT 어휘'), style: const TextStyle(color: AppColors.sumi, fontSize: 17, fontWeight: FontWeight.w800))),
      body: Column(children: [
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            children: [
              for (final lv in _levels)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    key: ValueKey('appendix-jlpt-n$lv'),
                    label: Text('N$lv · ${_counts[lv] ?? '-'}'),
                    selected: _level == lv,
                    showCheckmark: false,
                    selectedColor: AppColors.beni.withValues(alpha: 0.18),
                    labelStyle: TextStyle(color: _level == lv ? AppColors.beniDeep : AppColors.sumiLight, fontWeight: FontWeight.w800, fontSize: 12.5),
                    onSelected: (_) => _pick(lv),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: words == null
              ? const Center(child: CircularProgressIndicator(color: AppColors.beni))
              : words.isEmpty
                  ? Center(child: Text(tr('결과 없음'), style: const TextStyle(color: AppColors.sumiLight)))
                  : ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + bottomInset(context)), children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                        child: Text(trf('N{0} 낱말 {1}개를 20낱말 묶음으로 나눴어요. 그림이 있는 낱말은 그림 카드로 나와요.', [_level, words.length]),
                            style: const TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.5)),
                      ),
                      for (var i = 0; i * unit < words.length; i++) _unitRow(i + 1, words.sublist(i * unit, ((i + 1) * unit).clamp(0, words.length))),
                    ]),
        ),
      ]),
    );
  }

  Widget _unitRow(int n, List<WordEntry> part) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: AppColors.washi,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: AppColors.line)),
          child: ListTile(
            key: ValueKey('appendix-jlpt-unit-$n'),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            leading: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: AppColors.washiDeep, borderRadius: BorderRadius.circular(12)),
              child: Text('$n', style: const TextStyle(color: AppColors.sumi, fontSize: 15, fontWeight: FontWeight.w800)),
            ),
            title: Text('${part.first.surface} ~ ${part.last.surface}',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.sumi, fontSize: 14.5, fontWeight: FontWeight.w800)),
            subtitle: Text(trf('{0}낱말', [part.length]), style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
            trailing: const Icon(Icons.chevron_right, color: AppColors.muted),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => JlptVocabUnitScreen(title: trf('N{0} · {1}묶음', [_level, n]), level: _level, words: part)),
            ),
          ),
        ),
      );
}

/// 낱말 묶음 하나 — 그림 단어 카드 격자(그림이 있으면 그림 카드) + 플래시카드.
class JlptVocabUnitScreen extends StatefulWidget {
  final String title;
  final int level;
  final List<WordEntry> words;
  const JlptVocabUnitScreen({super.key, required this.title, required this.level, required this.words});

  @override
  State<JlptVocabUnitScreen> createState() => _JlptVocabUnitScreenState();
}

class _JlptVocabUnitScreenState extends State<JlptVocabUnitScreen> {
  @override
  void initState() {
    super.initState();
    LearnerPrefs.furigana.addListener(_onFuri);
  }

  void _onFuri() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    LearnerPrefs.furigana.removeListener(_onFuri);
    TtsService.instance.stop().catchError((_) {});
    super.dispose();
  }

  static Color _levelColor(int level) => switch (level) {
        5 => AppColors.matcha,
        4 => AppColors.ai,
        3 => AppColors.kinDeep,
        2 => AppColors.beniLight,
        _ => AppColors.beniDeep,
      };

  @override
  Widget build(BuildContext context) {
    final words = widget.words;
    final showRuby = LearnerPrefs.furigana.value;
    return Scaffold(
      backgroundColor: AppColors.washi,
      appBar: AppBar(
        title: Text(widget.title, style: const TextStyle(color: AppColors.sumi, fontSize: 16, fontWeight: FontWeight.w800)),
        actions: const [FuriganaToggleAction()],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
        children: [
          WordCardGrid(
            key: const ValueKey('appendix-jlpt-cards'),
            cards: [
              for (final w in words)
                WordCard(
                  word: w.surface,
                  segs: w.segs,
                  kana: w.kana,
                  gloss: w.gloss,
                  dimGloss: !w.hasKo,
                  badge: 'N${widget.level}',
                  badgeColor: _levelColor(widget.level),
                  showRuby: showRuby,
                  onTap: () => showWordSheet(context, w),
                  onSpeak: () => TtsService.instance.speak(w.kana),
                ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
          child: SizedBox(
            height: 50,
            child: FilledButton.icon(
              key: const ValueKey('appendix-jlpt-flash'),
              style: FilledButton.styleFrom(backgroundColor: AppColors.beni),
              icon: const Icon(Icons.style, size: 18),
              label: Text(trf('플래시카드 {0}낱말', [words.length])),
              onPressed: () => openFull(
                context,
                (_) => WordUnitFlashScreen(
                  title: widget.title,
                  words: [for (final w in words) StudyWord(word: w.surface, kana: w.kana == w.surface ? '' : w.kana, gloss: w.gloss)],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
