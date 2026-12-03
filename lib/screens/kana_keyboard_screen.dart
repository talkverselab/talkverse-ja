import 'package:flutter/material.dart' hide Text;

import '../core/l10n.dart';
import '../core/pane.dart';
import '../core/platform.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import '../services/romaji.dart';
import '../services/tts_service.dart';
import '../services/word_service.dart';
import 'l0_course_screen.dart' show L0Data;
import '../core/tr_text.dart';

/// 가나 키보드 연습(vi 키보드 연습을 일본어로, 사용자 2026-12-03 vi 체크리스트 2-13).
/// 첫 화면 = 가나 넣는 법(로마자 입력·12키 플릭) 한 장 + 「낱말 따라 쓰기」「문장 따라 쓰기」 묶음.
/// 따라 쓰기 = 보이는 낱말·문장을 가나로(한자로 바꿔 써도 맞음) 친다. 맞은 글자까지 초록, 다 맞으면 다음으로. 틀렸다는 표시는 하지 않는다.
/// 자료: 낱말 = JLPT N5 낱말 앞 100개, 문장 = L0 자주 쓰는 문장 200(서버 원고가 있으면 그것).
class TypeItem {
  final String ja, kana, ko;
  const TypeItem(this.ja, this.kana, this.ko);
}

class TypeSet {
  final String id, title, sub;
  final List<TypeItem> items;
  const TypeSet(this.id, this.title, this.sub, this.items);
}

/// 맞춰 보기 — 띄어쓰기·문장부호를 빼고, 가타카나는 히라가나로 바꿔 견준다.
class KanaTyping {
  static final _skip = RegExp(r'[\s。、．，,.!?！？「」『』（）()・…〜~"]');

  static String norm(String s) => String.fromCharCodes(s.replaceAll(_skip, '').runes.map((c) => c >= 0x30A1 && c <= 0x30F6 ? c - 0x60 : c));

  /// 다 맞았나 — 가나 읽기 또는 한자 섞인 표기 그대로.
  static bool done(String typed, TypeItem it) {
    final t = norm(typed);
    return t.isNotEmpty && (t == norm(it.kana) || t == norm(it.ja));
  }

  /// 가나 읽기에서 앞에서부터 맞은 글자 수(문장부호 빼고 센다).
  static int matched(String typed, String kana) {
    final t = norm(typed), k = norm(kana);
    var i = 0;
    while (i < t.length && i < k.length && t[i] == k[i]) {
      i++;
    }
    return i;
  }
}

class KanaKeyboardData {
  static const _chunk = 20;
  static Future<List<TypeSet>>? _f;
  static Future<List<TypeSet>> load() => _f ??= _load();

  static Future<List<TypeSet>> _load() async {
    final out = <TypeSet>[];
    try {
      final ws = await WordService.instance.byLevel(5, limit: 100);
      final items = [for (final w in ws) if (w.kana.isNotEmpty) TypeItem(w.surface, w.kana, w.gloss)];
      out.addAll(_chunks('w', tr('낱말'), items));
    } catch (_) {}
    try {
      final ss = await L0Data.load();
      out.addAll(_chunks('s', tr('L0 문장'), [for (final s in ss) if (s.kana.isNotEmpty) TypeItem(s.ja, s.kana, s.ko)]));
    } catch (_) {}
    return out;
  }

  static List<TypeSet> _chunks(String id, String title, List<TypeItem> all) => [
        for (var i = 0; i < all.length; i += _chunk)
          () {
            final part = all.sublist(i, i + _chunk > all.length ? all.length : i + _chunk);
            return TypeSet('$id${i ~/ _chunk + 1}', '$title · ${i ~/ _chunk + 1}', part.first.ja, part);
          }(),
      ];
}

/// 다 쳐 본 묶음(묶음 id).
class KanaKeyboardProgress {
  static const _key = 'kana_keyboard_done_v1';
  static Future<Set<String>> done() async => ((await Prefs.getInstance()).getStringList(_key) ?? const []).toSet();
  static Future<void> mark(String id) async {
    final p = await Prefs.getInstance();
    await p.setStringList(_key, ({...?p.getStringList(_key), id}).toList());
  }
}

class KanaKeyboardScreen extends StatefulWidget {
  const KanaKeyboardScreen({super.key});

  @override
  State<KanaKeyboardScreen> createState() => _KanaKeyboardScreenState();
}

class _KanaKeyboardScreenState extends State<KanaKeyboardScreen> {
  List<TypeSet>? _sets;
  Set<String> _done = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await KanaKeyboardData.load();
    final d = await KanaKeyboardProgress.done();
    if (mounted) {
      setState(() {
        _sets = s;
        _done = d;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final sets = _sets;
    return Scaffold(
      backgroundColor: AppColors.washiDeep,
      appBar: AppBar(title: Text(tr('가나 키보드 연습'), style: const TextStyle(color: AppColors.sumi, fontSize: 17, fontWeight: FontWeight.w800))),
      body: sets == null
          ? const Center(child: CircularProgressIndicator(color: AppColors.beni))
          : ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + bottomInset(context)), children: [
              const _HowToCard(),
              _head(tr('낱말 따라 쓰기')),
              for (final s in sets.where((s) => s.id.startsWith('w'))) _tile(s),
              _head(tr('문장 따라 쓰기')),
              for (final s in sets.where((s) => s.id.startsWith('s'))) _tile(s),
            ]),
    );
  }

  Widget _head(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 18, 2, 6),
        child: Text(t, style: const TextStyle(color: AppColors.sumi, fontSize: 14, fontWeight: FontWeight.w800)),
      );

  Widget _tile(TypeSet s) {
    final done = _done.contains(s.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.washi,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.line)),
        child: ListTile(
          key: ValueKey('kana-kbd-${s.id}'),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          onTap: () async {
            await openFull(context, (_) => KanaTypingScreen(set: s));
            _load();
          },
          title: Text(trf('{0} · {1}개', [s.title, s.items.length]), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.sumi)),
          subtitle: Text(s.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          trailing: Icon(done ? Icons.check_circle_rounded : Icons.chevron_right_rounded, color: done ? AppColors.matcha : AppColors.muted),
        ),
      ),
    );
  }
}

/// 가나 넣는 법 — 한 장. 설명은 이것뿐.
class _HowToCard extends StatelessWidget {
  const _HowToCard();

  static const _keys = [('ka', 'か'), ('shi', 'し'), ('tsu', 'つ'), ('nn', 'ん'), ('kya', 'きゃ'), ('kka', 'っか'), ('xa', 'ぁ'), ('-', 'ー')];

  @override
  Widget build(BuildContext context) {
    Widget key(String k) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: AppColors.washi, borderRadius: BorderRadius.circular(6), border: Border.all(color: AppColors.sumi.withValues(alpha: 0.25))),
          child: Text(k, style: const TextStyle(fontSize: 14, color: AppColors.sumi, fontWeight: FontWeight.w800, fontFamily: 'monospace')),
        );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.washi, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr('가나 넣는 법'), style: const TextStyle(color: AppColors.sumi, fontSize: 15, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(tr('휴대폰 키보드에 「일본어」를 추가하세요. 로마자 자판에서는 소리대로 치면 가나가 되고, 가나 자판(12키)에서는 글쇠를 길게 누르거나 밀어서 같은 행의 글자를 고릅니다.'),
            style: const TextStyle(color: AppColors.sumiLight, fontSize: 12.5, height: 1.5)),
        const SizedBox(height: 10),
        Wrap(spacing: 14, runSpacing: 8, children: [
          for (final k in _keys)
            Row(mainAxisSize: MainAxisSize.min, children: [
              key(k.$1),
              const SizedBox(width: 6),
              Text(k.$2, style: const TextStyle(color: AppColors.sumi, fontSize: 15, fontWeight: FontWeight.w700)),
            ]),
        ]),
        const SizedBox(height: 10),
        Text(tr('가타카나는 히라가나로 친 뒤 변환 줄에서 고릅니다. 한자로 바꿔 써도 맞은 것으로 봅니다.'),
            style: const TextStyle(color: AppColors.ai, fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.5)),
      ]),
    );
  }
}

/// 따라 쓰기 — 보이는 글을 가나로 친다. 맞은 글자까지 초록. 다 맞으면 다음 글로.
class KanaTypingScreen extends StatefulWidget {
  final TypeSet set;
  const KanaTypingScreen({super.key, required this.set});

  /// 테스트에서 소리 재생을 끈다.
  @visibleForTesting
  static bool muted = false;

  @override
  State<KanaTypingScreen> createState() => _KanaTypingScreenState();
}

class _KanaTypingScreenState extends State<KanaTypingScreen> {
  final _c = TextEditingController();
  final _focus = FocusNode();
  int _i = 0;
  bool _hint = true;
  bool _ok = false;
  bool _finished = false;

  TypeItem get _it => widget.set.items[_i];

  @override
  void initState() {
    super.initState();
    _c.addListener(_check);
    // 글이 나오면 바로 들려준다(vi 와 같이) — 첫 글은 화면이 뜬 뒤에.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _say();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    if (!KanaTypingScreen.muted) TtsService.instance.stop();
    super.dispose();
  }

  void _say() {
    if (KanaTypingScreen.muted) return;
    TtsService.instance.speak(_it.kana).catchError((_) {});
  }

  void _check() {
    final ok = KanaTyping.done(_c.text, _it);
    if (ok != _ok) {
      setState(() => _ok = ok);
      if (ok) _say();
    } else {
      setState(() {});
    }
  }

  Future<void> _next() async {
    if (_i + 1 >= widget.set.items.length) {
      await KanaKeyboardProgress.mark(widget.set.id);
      if (mounted) setState(() => _finished = true);
      return;
    }
    setState(() {
      _i++;
      _ok = false;
    });
    _c.clear();
    _focus.requestFocus();
    _say();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.set.items.length;
    return Scaffold(
      backgroundColor: AppColors.washiDeep,
      appBar: AppBar(
        title: Text('${widget.set.title} · ${_finished ? n : _i + 1}/$n', style: const TextStyle(color: AppColors.sumi, fontSize: 16, fontWeight: FontWeight.w800)),
      ),
      body: SafeArea(top: false, child: _finished ? _doneView() : _typeView()),
    );
  }

  Widget _doneView() => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.check_circle_rounded, size: 46, color: AppColors.matcha),
            const SizedBox(height: 12),
            Text(trf('{0}개를 다 쳐 봤어요', [widget.set.items.length]), style: const TextStyle(color: AppColors.sumi, fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => Navigator.of(context).maybePop(), child: Text(tr('목록으로'))),
          ]),
        ),
      );

  Widget _typeView() {
    final it = _it;
    final hit = _ok ? 1 << 20 : KanaTyping.matched(_c.text, it.kana);
    // 가나 읽기를 글자마다 — 문장부호는 세지 않고 그대로 둔다.
    final spans = <TextSpan>[];
    var counted = 0;
    for (final ch in it.kana.characters) {
      final skip = KanaTyping.norm(ch).isEmpty;
      final green = !skip && counted < hit;
      if (!skip) counted++;
      spans.add(TextSpan(text: ch, style: TextStyle(color: green ? AppColors.matcha : AppColors.sumi)));
    }
    final big = it.kana.length <= 6;
    return ListView(padding: const EdgeInsets.all(16), children: [
      LinearProgressIndicator(value: _i / widget.set.items.length, backgroundColor: AppColors.line, color: AppColors.matcha, minHeight: 4),
      const SizedBox(height: 18),
      if (it.ja != it.kana)
        Center(child: Text(it.ja, textAlign: TextAlign.center, style: TextStyle(fontSize: big ? 30 : 22, fontWeight: FontWeight.w800, color: AppColors.sumiLight))),
      Center(
        child: Text.rich(
          TextSpan(children: spans),
          key: const ValueKey('kana-kbd-target'),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: big ? 36 : 24, fontWeight: FontWeight.w800, height: 1.4),
        ),
      ),
      const SizedBox(height: 4),
      Center(child: Text(it.ko, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13.5, color: AppColors.sumiLight))),
      const SizedBox(height: 14),
      if (_hint)
        Center(
          child: Text(trf('로마자로 치면  {0}', [Romaji.fromKana(it.kana)]),
              key: const ValueKey('kana-kbd-hint'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: AppColors.muted, fontWeight: FontWeight.w700, fontFamily: 'monospace')),
        ),
      const SizedBox(height: 14),
      TextField(
        key: const ValueKey('kana-kbd-input'),
        controller: _c,
        focusNode: _focus,
        autofocus: true,
        autocorrect: false,
        enableSuggestions: false,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) {
          if (_ok) {
            _next();
          } else {
            _focus.requestFocus();
          }
        },
        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.sumi),
        decoration: InputDecoration(
          hintText: tr('여기에 가나로 따라 쓰세요'),
          filled: true,
          fillColor: AppColors.washi,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppColors.line)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: _ok ? AppColors.matcha : AppColors.line, width: _ok ? 2 : 1)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: _ok ? AppColors.matcha : AppColors.beni, width: 2)),
          suffixIcon: _ok ? const Icon(Icons.check_circle_rounded, color: AppColors.matcha) : null,
        ),
      ),
      const SizedBox(height: 12),
      Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
        TextButton.icon(onPressed: _say, icon: const Icon(Icons.volume_up, size: 18), label: Text(tr('듣기'))),
        TextButton(onPressed: () => setState(() => _hint = !_hint), child: Text(_hint ? tr('로마자 숨기기') : tr('로마자 보기'))),
      ]),
      const SizedBox(height: 4),
      Align(
        alignment: Alignment.centerRight,
        child: FilledButton(
          key: const ValueKey('kana-kbd-next'),
          style: FilledButton.styleFrom(backgroundColor: _ok ? AppColors.matcha : AppColors.beni),
          onPressed: _next,
          child: Text(_ok ? tr('다음') : tr('건너뛰기')),
        ),
      ),
    ]);
  }
}
