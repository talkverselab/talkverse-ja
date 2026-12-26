import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show debugPrint;
import '../core/prefs.dart';

import 'content_sync.dart';
import 'learner_prefs.dart';

/// 단어 그림(talkverse.uk 공용 그림 저장소) — 2026-11-03.
///
/// talkverse.uk 세션이 Cloudflare 에 올린 공개 API(인증 없음):
/// - 목록 `GET https://auth.talkverse.uk/art/ja/manifest?level=R1` (level 생략 = 전체)
///   → `{lang, level, count, base, items:[{id, rank, level, word, reading, ko, en, pos, key_1024, key_512}]}`
/// - 그림 = `base + key` (512·1024 webp, 1년 캐시). 한·중·일은 같은 그림을 쓰고 앱이 톤만 바꾼다.
/// 매니페스트는 Prefs 에 하루 캐시하고, 없으면 그림 없이 카드가 그대로 나온다(실패해도 화면은 멀쩡해야 한다).
class ArtService {
  ArtService._();
  static final ArtService instance = ArtService._();

  static const manifestUrl = 'https://auth.talkverse.uk/art/ja/manifest';
  /// 회화 장면 컷(uk 세션 2026-11-02 개통): `GET …/art/ja/scene/manifest?episode=<편id>` → items[{episode,cut,key_1168,key_584,w,h}], 그림 = base+key.
  /// 컷 번호 N = A·B 대화 한 쌍(턴 2개)당 1장(N 은 1부터). 그림에는 말풍선·글자가 없고 앱이 얹는다.
  static const sceneManifestUrl = 'https://auth.talkverse.uk/art/ja/scene/manifest';
  final Map<String, Map<int, String>> _scene = {}; // 편id → {컷번호 → URL(584폭)}
  final Map<String, Future<void>> _sceneLoading = {};
  static const _prefKey = 'art_manifest_ja_v1';
  static const _prefAt = 'art_manifest_ja_at';
  static const _ttl = Duration(hours: 24);

  String _base = '';
  final Map<String, String> _byWord = {}; // word → key_512
  final Map<String, int> _rankByWord = {}; // word → rank(한자 팝업에서 여러 낱말 중 고를 때만)
  Future<void>? _loading;
  bool get isLoaded => _byWord.isNotEmpty;

  /// 단어(표제어)의 512px 그림 주소. 낱말이 정확히 맞을 때만 — 순위로 찾으면 남의 그림이 붙는다(2026-12-26, 124개). 없으면 null.
  Future<String?> urlFor(String word) async {
    await _ensure();
    final key = _byWord[word];
    if (key == null || _base.isEmpty) return null;
    return _base.endsWith('/') ? '$_base$key' : '$_base/$key';
  }

  /// 이 한자를 품은 단어의 그림(한자 팝업용): 빈도 순위가 가장 높은 단어 하나. 없으면 null.
  Future<MapEntry<String, String>?> wordArtForKanji(String ch) async {
    await _ensure();
    if (_base.isEmpty) return null;
    String? bestWord;
    int bestRank = 1 << 30;
    for (final e in _byWord.entries) {
      if (!e.key.contains(ch)) continue;
      final r = _rankByWord[e.key] ?? (1 << 29);
      if (r < bestRank) {
        bestRank = r;
        bestWord = e.key;
      }
    }
    if (bestWord == null) return null;
    final key = _byWord[bestWord]!;
    return MapEntry(bestWord, _base.endsWith('/') ? '$_base$key' : '$_base/$key');
  }

  /// 문장 속 낱말 자리(시작 글자, 글자 수, 낱말) 가운데 그림이 있는 것 — L0 문장 카드. 글자만 견주면 「ありますか」에 「はあ」 그림이 붙는다(2026-12-26).
  Future<List<(int, int, String, String)>> picturesOf(List<(int, int, String)> words) async {
    await _ensure();
    return [
      for (final (at, n, w) in words)
        if (urlForSync(w) case final String u) (at, n, w, u),
    ];
  }

  /// 대사의 낱말(표면형·기본형) 가운데 그림이 있는 가장 긴 것(2자 이상). 새 단어·핵심 표현에 그림이 없을 때의 보조.
  /// 문장 글자와 견주지 않는다 — 쪼갠 낱말과 같을 때만(NOTICES 12-26 00:40). 기본형은 한자·가타카나가 있을 때만(する·ある 그림은 뜻이 없다).
  Future<MapEntry<String, String>?> urlForLemmas(Iterable<(String, String)> lemmas) async {
    await _ensure();
    String? best;
    for (final (surface, base) in lemmas) {
      for (final w in [surface, if (RegExp(r'[一-龥ァ-ヶ]').hasMatch(base)) base]) {
        if (w.length >= 2 && _byWord.containsKey(w) && (best == null || w.length > best.length)) best = w;
      }
    }
    final u = best == null ? null : urlForSync(best);
    return u == null ? null : MapEntry(best!, u);
  }

  /// 줄 [turnNum](1부터)·전체 [total]줄·컷 [cuts]장 → 컷 번호(1부터). 대화를 컷 수로 고르게 나눈다 — 두 줄에 한 컷으로 넘기면
  /// 9줄이 넘는 편은 8줄 만에 마지막 그림까지 가 버린다(2026-12-26, 56편). 한 편은 네 부분으로 그리므로 아직 덜 그린 편도 4장으로 센다.
  static int cutNo(int turnNum, int total, int cuts) {
    if (total <= 0) return 1;
    final plan = (total + 1) ~/ 2;
    final c = math.max(cuts, math.min(4, plan));
    return (turnNum - 1).clamp(0, total - 1) * c ~/ total + 1;
  }

  /// 편의 장면 컷 URL([cutNo]). 빠진 컷은 가장 가까운 컷, 그림이 없으면 null. 편당 한 번만 받아 둔다(실패해도 조용히 null).
  Future<String?> sceneCut(String episodeId, int turnNum, {required int total, bool large = false}) async {
    // 학습자가 여자로 설정돼 있으면 여자판 컷(편id + '_f', 2026-11-03)을 먼저 — 없으면 기본 컷
    if (LearnerPrefs.gender.value == 'female') {
      final f = await _sceneCuts('${episodeId}_f', large: large);
      if (f.isNotEmpty) {
        final hit = f[cutNo(turnNum, total, f.keys.reduce(math.max))];
        if (hit != null) return hit;
      }
    }
    final cuts = await _sceneCuts(episodeId, large: large);
    if (cuts.isEmpty) return null;
    final n = cutNo(turnNum, total, cuts.keys.reduce(math.max));
    return cuts[n] ?? cuts[cuts.keys.reduce((a, b) => (a - n).abs() <= (b - n).abs() ? a : b)];
  }

  Future<Map<int, String>> _sceneCuts(String episodeId, {bool large = false}) async {
    final key = '$episodeId${large ? ':L' : ''}';
    if (_scene.containsKey(key)) return _scene[key]!;
    // 시작 때 받아 둔 전체 장면 매니페스트(ContentSync) — 편마다 네트워크를 타지 않는다(2026-11-04)
    final idx = ContentSync.instance.sceneIndex[episodeId];
    if (idx != null && idx.isNotEmpty) {
      final b = ContentSync.instance.base;
      return _scene[key] = {for (final e in idx.entries) e.key: '$b/${e.value}'};
    }
    await (_sceneLoading[key] ??= () async {
      final out = <int, String>{};
      try {
        final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
        final req = await client.getUrl(Uri.parse('$sceneManifestUrl?episode=${Uri.encodeQueryComponent(episodeId)}'));
        req.headers.set(HttpHeaders.userAgentHeader, 'talkverse-ja/0.1');
        final res = await req.close().timeout(const Duration(seconds: 12));
        if (res.statusCode == 200) {
          final j = json.decode(await res.transform(utf8.decoder).join()) as Map<String, dynamic>;
          final base = (j['base'] as String? ?? '').replaceAll(RegExp(r'/$'), '');
          for (final it in (j['items'] as List? ?? const [])) {
            final m = it as Map<String, dynamic>;
            final k = (large ? m['key_1168'] : m['key_584']) as String? ?? m['key_1168'] as String?;
            final cut = m['cut'];
            if (k != null && cut is int && base.isNotEmpty) out[cut] = '$base/$k';
          }
        }
        client.close();
      } catch (e) {
        debugPrint('ArtService: scene manifest 실패 $episodeId $e');
      }
      _scene[key] = out;
    }());
    return _scene[key] ?? const {};
  }

  /// 로드 없이 즉시 조회(이미 받아 둔 경우만).
  String? urlForSync(String word) {
    final key = _byWord[word];
    if (key == null || _base.isEmpty) return null;
    return _base.endsWith('/') ? '$_base$key' : '$_base/$key';
  }

  Future<void> _ensure() => _loading ??= _load();

  /// 단어 그림 목록을 캐시 무시로 새로 받는다(「다시 받기」).
  Future<void> reload() {
    _bust = true;
    return _loading = _load().whenComplete(() => _bust = false);
  }

  bool _bust = false;

  Future<void> _load() async {
    final prefs = await Prefs.getInstance();
    final at = prefs.getInt(_prefAt) ?? 0;
    final cached = prefs.getString(_prefKey);
    final fresh = DateTime.now().millisecondsSinceEpoch - at < _ttl.inMilliseconds;
    if (!_bust && cached != null && fresh && _apply(cached)) return;
    try {
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
      final req = await client.getUrl(Uri.parse(_bust ? '$manifestUrl?t=${DateTime.now().millisecondsSinceEpoch}' : manifestUrl));
      final res = await req.close().timeout(const Duration(seconds: 12));
      if (res.statusCode == 200) {
        final body = await res.transform(utf8.decoder).join();
        if (_apply(body)) {
          await prefs.setString(_prefKey, body);
          await prefs.setInt(_prefAt, DateTime.now().millisecondsSinceEpoch);
          client.close();
          return;
        }
      }
      client.close();
    } catch (e) {
      debugPrint('ArtService: manifest 실패 $e');
    }
    if (cached != null) _apply(cached); // 오래된 캐시라도 쓴다
  }

  bool _apply(String body) {
    try {
      final j = json.decode(body) as Map<String, dynamic>;
      final base = j['base'] as String? ?? '';
      final items = j['items'] as List<dynamic>? ?? const [];
      if (base.isEmpty || items.isEmpty) return false;
      _base = base;
      _byWord.clear();
      _rankByWord.clear();
      for (final it in items) {
        final m = it as Map<String, dynamic>;
        final key = m['key_512'] as String? ?? m['key_1024'] as String?;
        if (key == null) continue;
        final w = m['word'] as String?;
        if (w != null && w.isNotEmpty) _byWord[w] = key;
        final r = m['rank'];
        final rank = r is int ? r : (r is String ? int.tryParse(r) : null);
        if (rank != null && w != null && w.isNotEmpty) _rankByWord[w] = rank;
      }
      return _byWord.isNotEmpty;
    } catch (e) {
      debugPrint('ArtService: manifest 파싱 실패 $e');
      return false;
    }
  }
}
