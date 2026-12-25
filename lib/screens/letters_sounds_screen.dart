import 'dart:convert';

import 'package:csv/csv.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart' show rootBundle;

import '../core/embed_env.dart';
import '../core/hidden_words.dart';
import '../core/l10n.dart';
import '../core/platform.dart';
import '../core/theme.dart';
import '../services/kana_phonetics.dart';
import '../services/tts_service.dart';
import '../services/word_service.dart';
import '../core/tr_text.dart';

/// 글자와 발음(사용자 2026-12-03, vi 체크리스트 2-14) — 위쪽 글자 띠에서 가나를 고르면 아래 칸이 바뀐다.
/// 아래 칸: 글자·소리(IPA·비슷한 한국어 소리) · 입 단면 조음도(분홍 = 혀, 빨간 점 = 소리 나는 곳) · 한국어와 다른 점 · 예시 낱말(L0·L1 낱말).
/// 조음도는 CC0 입 단면 그림을 PNG 로 옮긴 것(assets/images/articulation/). 발음 설명은 [kanaPhoneticsOf] 를 그대로 쓴다.
class LettersSoundsScreen extends StatefulWidget {
  /// true 면 가타카나 띠로 연다.
  final bool katakana;
  const LettersSoundsScreen({super.key, this.katakana = false});

  /// 테스트에서 소리 재생을 끈다(소리 플러그인이 없음).
  @visibleForTesting
  static bool muted = false;

  @override
  State<LettersSoundsScreen> createState() => _LettersSoundsScreenState();
}

/// 가나 한 칸 — 히라가나·가타카나·로마자.
class KanaCell {
  final String hira, kata, romaji;
  const KanaCell(this.hira, this.kata, this.romaji);
}

/// 띠에 올리는 묶음 — 청음·탁음·요음. 행마다 칸 목록.
class KanaStrip {
  static const _seion = [
    ['あいうえお', 'アイウエオ', 'a i u e o'],
    ['かきくけこ', 'カキクケコ', 'ka ki ku ke ko'],
    ['さしすせそ', 'サシスセソ', 'sa shi su se so'],
    ['たちつてと', 'タチツテト', 'ta chi tsu te to'],
    ['なにぬねの', 'ナニヌネノ', 'na ni nu ne no'],
    ['はひふへほ', 'ハヒフヘホ', 'ha hi fu he ho'],
    ['まみむめも', 'マミムメモ', 'ma mi mu me mo'],
    ['やゆよ', 'ヤユヨ', 'ya yu yo'],
    ['らりるれろ', 'ラリルレロ', 'ra ri ru re ro'],
    ['わを', 'ワヲ', 'wa o'],
    ['ん', 'ン', 'n'],
  ];
  static const _daku = [
    ['がぎぐげご', 'ガギグゲゴ', 'ga gi gu ge go'],
    ['ざじずぜぞ', 'ザジズゼゾ', 'za ji zu ze zo'],
    ['だぢづでど', 'ダヂヅデド', 'da ji zu de do'],
    ['ばびぶべぼ', 'バビブベボ', 'ba bi bu be bo'],
    ['ぱぴぷぺぽ', 'パピプペポ', 'pa pi pu pe po'],
  ];
  static const _you = [
    ['きゃ きゅ きょ', 'キャ キュ キョ', 'kya kyu kyo'],
    ['しゃ しゅ しょ', 'シャ シュ ショ', 'sha shu sho'],
    ['ちゃ ちゅ ちょ', 'チャ チュ チョ', 'cha chu cho'],
    ['にゃ にゅ にょ', 'ニャ ニュ ニョ', 'nya nyu nyo'],
    ['ひゃ ひゅ ひょ', 'ヒャ ヒュ ヒョ', 'hya hyu hyo'],
    ['みゃ みゅ みょ', 'ミャ ミュ ミョ', 'mya myu myo'],
    ['りゃ りゅ りょ', 'リャ リュ リョ', 'rya ryu ryo'],
    ['ぎゃ ぎゅ ぎょ', 'ギャ ギュ ギョ', 'gya gyu gyo'],
    ['じゃ じゅ じょ', 'ジャ ジュ ジョ', 'ja ju jo'],
    ['びゃ びゅ びょ', 'ビャ ビュ ビョ', 'bya byu byo'],
    ['ぴゃ ぴゅ ぴょ', 'ピャ ピュ ピョ', 'pya pyu pyo'],
  ];

  static List<List<KanaCell>> _rows(List<List<String>> src) => [
        for (final r in src)
          () {
            final rom = r[2].split(' ');
            final h = r[0].contains(' ') ? r[0].split(' ') : r[0].split('');
            final k = r[1].contains(' ') ? r[1].split(' ') : r[1].split('');
            return [for (var i = 0; i < rom.length; i++) KanaCell(h[i], k[i], rom[i])];
          }(),
      ];

  /// 0 청음 · 1 탁음·반탁음 · 2 요음
  static List<List<KanaCell>> rows(int set) => _rows(switch (set) { 1 => _daku, 2 => _you, _ => _seion });
}

/// 조음도 한 장 — 그림 이름, 소리 나는 곳, 딱 그 소리의 그림이 아니면 approx.
class Articulation {
  final String image; // assets/images/articulation/<image>.png
  final String place; // bilabial · alveolar · palatal · velar · uvular · glottal · vowel
  final bool approx;
  const Articulation(this.image, this.place, {this.approx = false});

  String get asset => 'assets/images/articulation/$image.png';
}

/// 로마자 → 조음도. 요음(kya·sha…)은 첫소리로 고른다. 모르는 값은 null.
Articulation? articulationOf(String romaji) {
  const vowels = {
    'a': Articulation('a_vowel', 'vowel'),
    'i': Articulation('i_vowel', 'vowel'),
    'u': Articulation('u', 'vowel', approx: true), // 일본어 う는 입술을 내밀지 않는다
    'e': Articulation('eh_vowel', 'vowel'),
    'o': Articulation('uh_vowel', 'vowel', approx: true),
  };
  if (vowels.containsKey(romaji)) return vowels[romaji];
  if (romaji == 'n') return const Articulation('ng', 'uvular', approx: true);
  const special = {
    'shi': Articulation('sh_apical', 'palatal', approx: true),
    'chi': Articulation('c', 'palatal', approx: true),
    'tsu': Articulation('t', 'alveolar', approx: true),
    'fu': Articulation('p', 'bilabial', approx: true),
    'hi': Articulation('j_fric', 'palatal', approx: true),
    'ni': Articulation('nj', 'palatal'),
    'ji': Articulation('c', 'palatal', approx: true),
  };
  if (special.containsKey(romaji)) return special[romaji];
  final onset = romaji.substring(0, romaji.length - 1);
  const byOnset = {
    'k': Articulation('k', 'velar'),
    'ky': Articulation('k', 'velar'),
    'g': Articulation('g', 'velar'),
    'gy': Articulation('g', 'velar'),
    's': Articulation('s_laminal', 'alveolar'),
    'sh': Articulation('sh_apical', 'palatal', approx: true),
    'z': Articulation('z_laminal', 'alveolar'),
    'j': Articulation('c', 'palatal', approx: true),
    't': Articulation('t', 'alveolar'),
    'ch': Articulation('c', 'palatal', approx: true),
    'd': Articulation('d', 'alveolar'),
    'n': Articulation('n', 'alveolar'),
    'ny': Articulation('nj', 'palatal'),
    'h': Articulation('neutral', 'glottal'),
    'hy': Articulation('j_fric', 'palatal', approx: true),
    'b': Articulation('b', 'bilabial'),
    'by': Articulation('b', 'bilabial'),
    'p': Articulation('p', 'bilabial'),
    'py': Articulation('p', 'bilabial'),
    'm': Articulation('m', 'bilabial'),
    'my': Articulation('m', 'bilabial'),
    'y': Articulation('j_fric', 'palatal', approx: true),
    'r': Articulation('d', 'alveolar', approx: true),
    'ry': Articulation('d', 'alveolar', approx: true),
    'w': Articulation('u', 'velar', approx: true),
  };
  return byOnset[onset];
}

/// 예시 낱말 하나 — 표기·읽기·뜻·단계(L0·L1, 모자라면 N5).
class SoundExample {
  final String word, kana, ko, level;
  final int rank;
  const SoundExample(this.word, this.kana, this.ko, this.level, this.rank);
}

/// 가타카나 → 히라가나(맞춰 보기용).
String kanaToHira(String s) => String.fromCharCodes(s.runes.map((c) => c >= 0x30A1 && c <= 0x30F6 ? c - 0x60 : c));

/// 예시 낱말 — 절벽 단어 L0(1~96위)·L1(97~251위)에서 그 글자가 든 낱말. 처음 한 번만 읽는다.
class SoundExamples {
  static const l0Max = 96, l1Max = 251;
  static Future<List<SoundExample>>? _cliff;
  static Future<List<SoundExample>>? _n5;

  static Future<List<SoundExample>> cliff() => _cliff ??= _loadCliff();

  static Future<List<SoundExample>> _loadCliff() async {
    final raw = await rootBundle.loadString(assetPath('assets/data/freq/lang_ja_with_regions.csv'));
    final rows = const CsvToListConverter(eol: '\n').convert(raw);
    final ranked = <(int, String)>[];
    for (var i = 1; i < rows.length; i++) {
      final r = rows[i];
      if (r.length < 2) continue;
      final rank = int.tryParse('${r[0]}') ?? 0;
      if (rank < 1 || rank > l1Max || kHiddenWords.contains('${r[1]}'.trim())) continue;
      ranked.add((rank, '${r[1]}'.trim()));
    }
    Map<String, dynamic> notes = const {};
    try {
      notes = ((json.decode(await rootBundle.loadString(assetPath('assets/data/freq/cliff_notes_ja.json'))) as Map<String, dynamic>)['words'] as Map).cast<String, dynamic>();
    } catch (_) {}
    Map<String, WordEntry> found = const {};
    try {
      found = await WordService.instance.byLemmas(ranked.map((e) => e.$2));
    } catch (_) {}
    final out = <SoundExample>[];
    for (final (rank, word) in ranked) {
      final n = notes[word] as Map<String, dynamic>?;
      if (n != null && n['g'] == 1) continue; // 조사·조동사 같은 문법 조각은 예시로 쓰지 않는다
      final w = found[word];
      var kana = w?.kana ?? (n?['k'] as String?) ?? '';
      if (kana.isEmpty && _allKana(word)) kana = word;
      if (kana.isEmpty) continue;
      final ko = (w?.hasKo ?? false) ? w!.gloss : (n?['ko'] is String ? UiLang.trWord(n!['ko'] as String) : w?.gloss ?? '');
      out.add(SoundExample(word, kana, ko, rank <= l0Max ? 'L0' : 'L1', rank));
    }
    return out;
  }

  static Future<List<SoundExample>> n5() => _n5 ??= () async {
        try {
          final ws = await WordService.instance.byLevel(5, limit: 1200);
          return [for (final w in ws) SoundExample(w.surface, w.kana, w.gloss, 'N5', 100000 + (w.row.rank ?? 99999))];
        } catch (_) {
          return <SoundExample>[];
        }
      }();

  static bool _allKana(String s) => s.isNotEmpty && s.runes.every((c) => (c >= 0x3041 && c <= 0x30FF));

  /// [pool] 에서 [cell] 소리가 든 낱말을 고른다 — 그 글자로 시작하는 낱말 먼저, 가타카나 칸이면 가타카나 표기 먼저.
  static List<SoundExample> pick(List<SoundExample> pool, KanaCell cell, {bool katakana = false, int max = 6}) {
    final h = cell.hira;
    final hits = [for (final e in pool) if (kanaToHira(e.kana).contains(h)) e];
    int score(SoundExample e) {
      var s = 0;
      if (katakana && (e.word.contains(cell.kata) || e.kana.contains(cell.kata))) s -= 2;
      if (kanaToHira(e.kana).startsWith(h)) s -= 1;
      return s;
    }

    hits.sort((a, b) {
      final c = score(a).compareTo(score(b));
      return c != 0 ? c : a.rank.compareTo(b.rank);
    });
    // 요음이 아닌 칸(き)에서 요음(きゃ)만 든 낱말은 뒤로 — 같은 소리가 아니다.
    if (h.length == 1) {
      bool youOnly(SoundExample e) {
        final k = kanaToHira(e.kana);
        for (var i = k.indexOf(h); i >= 0; i = k.indexOf(h, i + 1)) {
          final nx = i + 1 < k.length ? k[i + 1] : '';
          if (!'ゃゅょ'.contains(nx) || nx.isEmpty) return false;
        }
        return true;
      }

      hits.sort((a, b) => (youOnly(a) ? 1 : 0).compareTo(youOnly(b) ? 1 : 0));
    }
    return hits.take(max).toList();
  }
}

class _LettersSoundsScreenState extends State<LettersSoundsScreen> {
  late bool _kata = widget.katakana;
  int _set = 0; // 0 청음 · 1 탁음 · 2 요음
  int _row = 0, _col = 0;
  bool _touched = false;
  List<SoundExample>? _cliff;
  List<SoundExample>? _n5;

  List<List<KanaCell>> get _rows => KanaStrip.rows(_set);
  KanaCell get _cell => _rows[_row][_col];

  @override
  void initState() {
    super.initState();
    SoundExamples.cliff().then((c) {
      if (mounted) setState(() => _cliff = c);
    }).catchError((_) {
      if (mounted) setState(() => _cliff = const []);
    });
    SoundExamples.n5().then((n) {
      if (mounted) setState(() => _n5 = n);
    });
    // 처음 열면 1초 뒤 첫 글자를 읽어 준다(vi 와 같이)
    Future.delayed(const Duration(seconds: 1), () {
      if (mounted && !_touched) _say(_cell.hira);
    });
  }

  @override
  void dispose() {
    if (!LettersSoundsScreen.muted) TtsService.instance.stop();
    super.dispose();
  }

  void _say(String kana) {
    if (LettersSoundsScreen.muted) return;
    TtsService.instance.speak(kanaToHira(kana)).catchError((_) {});
  }

  void _choose(int row, int col) {
    _touched = true;
    setState(() {
      _row = row;
      _col = col;
    });
    _say(_cell.hira);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.washiDeep,
      appBar: AppBar(
        title: Text(tr('글자와 발음'), style: const TextStyle(color: AppColors.sumi, fontSize: 17, fontWeight: FontWeight.w800)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: SegmentedButton<bool>(
              key: const ValueKey('letters-script'),
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: const [ButtonSegment(value: false, label: Text('ひらがな')), ButtonSegment(value: true, label: Text('カタカナ'))],
              selected: {_kata},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _kata = s.first),
            ),
          ),
        ],
      ),
      body: Column(children: [
        _setChips(),
        _strip(),
        const Divider(height: 1, color: AppColors.line),
        Expanded(child: _panel()),
      ]),
    );
  }

  Widget _setChips() {
    final labels = [tr('청음'), tr('탁음·반탁음'), tr('요음')];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Row(children: [
        for (var i = 0; i < labels.length; i++)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              key: ValueKey('letters-set-$i'),
              label: Text(labels[i]),
              selected: _set == i,
              showCheckmark: false,
              selectedColor: AppColors.beni.withValues(alpha: 0.18),
              labelStyle: TextStyle(color: _set == i ? AppColors.beniDeep : AppColors.sumiLight, fontWeight: FontWeight.w800, fontSize: 12.5),
              onSelected: (_) {
                setState(() {
                  _set = i;
                  _row = 0;
                  _col = 0;
                });
                _say(_cell.hira);
              },
            ),
          ),
      ]),
    );
  }

  /// 맨 위 글자 띠 — 한 줄로 옆으로 넘긴다. 행 사이는 조금 띄운다.
  Widget _strip() {
    final rows = _rows;
    return SizedBox(
      height: 72,
      child: ListView(
        key: const ValueKey('letters-strip'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
        children: [
          for (var r = 0; r < rows.length; r++) ...[
            if (r > 0) const SizedBox(width: 10),
            for (var c = 0; c < rows[r].length; c++) _stripCell(r, c, rows[r][c]),
          ],
        ],
      ),
    );
  }

  Widget _stripCell(int r, int c, KanaCell k) {
    final on = r == _row && c == _col;
    final label = _kata ? k.kata : k.hira;
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: InkWell(
        key: ValueKey('letters-cell-${k.romaji}-$r$c'),
        borderRadius: BorderRadius.circular(10),
        onTap: () => _choose(r, c),
        child: Container(
          width: label.length > 1 ? 64 : 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? AppColors.beni : AppColors.washi,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: on ? AppColors.beniDeep : AppColors.line),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: TextStyle(fontSize: 22, height: 1.1, fontWeight: FontWeight.w800, color: on ? AppColors.washi : AppColors.sumi)),
            Text(k.romaji, style: TextStyle(fontSize: 10, color: on ? AppColors.washi : AppColors.muted)),
          ]),
        ),
      ),
    );
  }

  Widget _panel() {
    final k = _cell;
    final ph = kanaPhoneticsOf(k.romaji);
    final art = articulationOf(k.romaji);
    return ListView(
      key: ValueKey('letters-panel-${k.romaji}-$_kata'),
      padding: EdgeInsets.fromLTRB(16, 12, 16, 24 + bottomInset(context)),
      children: [
        _head(k, ph),
        if (art != null) ...[
          const SizedBox(height: 10),
          _picture(art, ph),
        ],
        if (ph != null && ph.korDiff.isNotEmpty) ...[
          const SizedBox(height: 10),
          _box(Icons.lightbulb_outline, tr('한국어와 다른 점'), [
            Text(ph.korDiff, style: const TextStyle(fontSize: 13.5, height: 1.5, color: AppColors.sumi)),
          ]),
        ],
        const SizedBox(height: 10),
        _examples(k),
      ],
    );
  }

  Widget _head(KanaCell k, KanaPhonetics? ph) {
    final main = _kata ? k.kata : k.hira;
    final other = _kata ? k.hira : k.kata;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.washi, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.line)),
      child: Row(children: [
        Text(main, key: const ValueKey('letters-big'), style: const TextStyle(fontSize: 56, height: 1.1, fontWeight: FontWeight.w800, color: AppColors.sumi)),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$other · ${k.romaji}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.sumiLight)),
            if (ph != null) ...[
              const SizedBox(height: 4),
              Text('IPA [${ph.ipa}]', style: const TextStyle(fontSize: 14, color: AppColors.ai, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(trf('비슷한 한국어 소리: {0}', [ph.korSim]), style: const TextStyle(fontSize: 13, color: AppColors.sumi)),
            ],
          ]),
        ),
        IconButton.filled(
          key: const ValueKey('letters-play'),
          tooltip: tr('듣기'),
          style: IconButton.styleFrom(backgroundColor: AppColors.beni),
          onPressed: () {
            _touched = true;
            _say(k.hira);
          },
          icon: const Icon(Icons.volume_up, color: AppColors.washi),
        ),
      ]),
    );
  }

  static Map<String, String> get _placeKo => {
        'bilabial': tr('두 입술'),
        'alveolar': tr('혀끝 + 윗잇몸'),
        'palatal': tr('혓바닥 + 센입천장'),
        'velar': tr('혀 뒤 + 여린입천장'),
        'uvular': tr('혀 뒤 + 목젖'),
        'glottal': tr('목청'),
      };

  // 소리 나는 곳의 자리 — 그림 좌표(가로 173 × 세로 245, 뒤집기 전 = 오른쪽이 입술)
  static const _spot = {
    'bilabial': Offset(159, 137),
    'alveolar': Offset(143, 127),
    'palatal': Offset(124, 119),
    'velar': Offset(104, 124),
    'uvular': Offset(97, 133),
    'glottal': Offset(107, 203),
  };
  // 모음 그림마다 혀가 가장 높이 올라간 곳(같은 좌표)
  static const _vowelTop = {
    'a_vowel': Offset(120, 135),
    'eh_vowel': Offset(127, 130),
    'i_vowel': Offset(131, 125),
    'u': Offset(108, 126),
    'uh_vowel': Offset(112, 131),
  };

  Widget _picture(Articulation a, KanaPhonetics? ph) {
    final vowel = a.place == 'vowel';
    final spot = vowel ? _vowelTop[a.image] : _spot[a.place];
    final title = vowel ? tr('입 모양과 혀의 자리') : trf('소리 나는 곳 · {0}', [_placeKo[a.place] ?? '']);
    final cap = vowel ? tr('분홍 = 혀 · 빨간 점 = 혀가 가장 높은 곳') : tr('분홍 = 혀 · 빨간 점 = 소리 나는 곳');
    return _box(Icons.place_outlined, title, [
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 170),
          child: AspectRatio(
            aspectRatio: 173 / 245,
            // 얼굴이 왼쪽을 보게 뒤집는다(vi 와 같이). 점도 함께 뒤집힌다.
            child: Transform.flip(
              flipX: true,
              child: LayoutBuilder(
                builder: (context, c) => Stack(children: [
                  Positioned.fill(
                    child: Image.asset(assetPath(a.asset), key: ValueKey('articulation-${a.image}'), fit: BoxFit.contain, errorBuilder: (_, _, _) => const SizedBox()),
                  ),
                  if (spot != null)
                    Positioned(
                      left: spot.dx / 173 * c.maxWidth - 8,
                      top: spot.dy / 245 * c.maxHeight - 8,
                      child: Container(
                        key: const ValueKey('articulation-spot'),
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFFE5282D),
                          border: Border.all(color: Colors.white, width: 2),
                          boxShadow: const [BoxShadow(color: Color(0x66E5282D), blurRadius: 6, spreadRadius: 2)],
                        ),
                      ),
                    ),
                ]),
              ),
            ),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Center(
          child: Text(a.approx ? '$cap · ${tr('가장 가까운 소리의 그림')}' : cap, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
        ),
      ),
      if (ph != null && ph.place.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(ph.place, style: const TextStyle(fontSize: 13, height: 1.5, color: AppColors.sumi)),
      ],
    ]);
  }

  Widget _examples(KanaCell k) {
    final cliff = _cliff;
    if (cliff == null) {
      return _box(Icons.menu_book_outlined, tr('예시 낱말'), const [
        Center(child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator(color: AppColors.beni))),
      ]);
    }
    var list = SoundExamples.pick(cliff, k, katakana: _kata);
    if (list.length < 3 && _n5 != null) {
      final more = SoundExamples.pick(_n5!, k, katakana: _kata, max: 6 - list.length);
      list = [...list, for (final m in more) if (!list.any((x) => x.word == m.word)) m];
    }
    return _box(Icons.menu_book_outlined, tr('예시 낱말 · L0·L1 낱말'), [
      if (list.isEmpty)
        Text(tr('이 글자가 든 쉬운 낱말이 아직 없어요'), style: const TextStyle(fontSize: 13, color: AppColors.muted))
      else
        for (final e in list)
          InkWell(
            key: ValueKey('letters-ex-${e.word}'),
            onTap: () {
              _touched = true;
              _say(e.kana);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: e.level == 'N5' ? AppColors.matcha : (e.level == 'L0' ? AppColors.beni : AppColors.kinDeep), borderRadius: BorderRadius.circular(4)),
                  child: Text(e.level, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: AppColors.washi)),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(text: e.word, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.sumi)),
                      if (e.kana != e.word) TextSpan(text: '  ${e.kana}', style: const TextStyle(fontSize: 13.5, color: AppColors.ai, fontWeight: FontWeight.w700)),
                    ]),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(e.ko, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: AppColors.sumiLight))),
                const Icon(Icons.volume_up_outlined, size: 18, color: AppColors.muted),
              ]),
            ),
          ),
    ]);
  }

  Widget _box(IconData icon, String title, List<Widget> children) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.washi,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.beni.withValues(alpha: 0.25), width: 1.2),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, size: 16, color: AppColors.beni),
            const SizedBox(width: 6),
            Expanded(child: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.beniDeep))),
          ]),
          const SizedBox(height: 8),
          ...children,
        ]),
      );
}
