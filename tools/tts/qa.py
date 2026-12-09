#!/usr/bin/env python3
"""생성된 문장 조각을 받아쓰기로 검사하고, 나쁜 조각의 재생성 작업을 만든다(mlx-whisper·pykakasi 필요).
  python qa.py <wav폴더> <편id>... [--jobs <moss_jobs.json>]   결과는 <wav폴더>/qa.json 에 쌓인다(조각 → sim·dur·tries·ok)
읽기를 가나로 바꿔 견주므로 한자 표기 차이는 무시된다. 나쁨 = 비슷함 0.72 미만 또는 길이가 글자 수에 견줘 지나치게 길거나 짧음.
재생성본은 PC 의 out/retake/<편>/<조각>.t<N>.wav — 받아 온 뒤 다시 돌리면 가장 잘 나온 판을 본 파일로 고른다. 세 번 해도 나쁘면 가장 나은 판을 쓰고 qa.json 에 ok=false 로 남긴다."""
import difflib, glob, json, os, re, shutil, subprocess, sys
import mlx_whisper, pykakasi
import ttslib as L
KK = pykakasi.kakasi(); M = 'mlx-community/whisper-large-v3-turbo'
norm = lambda s: re.sub(r'[^ぁ-んー]', '', ''.join(x['hira'] for x in KK.convert(s)))

# 숫자 읽기 후보(NOTICES 12-09 14:20 숫자 고침판, en b5f184f·ko 116039f 와 같은 생각): 받아쓰기는 「18時」처럼 숫자로, 대사는 「十八時」나 가나로
# 적어 숫자 든 줄이 거짓 미달이 됐다 → 양쪽 숫자를 가나 읽기 후보 여러 개로 펼쳐 서로 가장 가까운 쌍으로 점수.
_D = ['', 'いち', 'に', 'さん', 'よん', 'ご', 'ろく', 'なな', 'はち', 'きゅう']
_D2 = {4: ['よん', 'し'], 7: ['なな', 'しち'], 9: ['きゅう', 'く']}
_H = {1: 'ひゃく', 3: 'さんびゃく', 6: 'ろっぴゃく', 8: 'はっぴゃく'}
_S = {1: 'せん', 3: 'さんぜん', 8: 'はっせん'}


def _ja(n):
    if n == 0:
        return ['ぜろ', 'れい']
    if n >= 100000000:
        return [str(n)]
    out = ['']
    if n >= 10000:
        man = n // 10000; out = [a + 'まん' for a in _ja(man)]; n %= 10000
        if n == 0:
            return out
    parts = []
    s, n = divmod(n, 1000)
    if s:
        parts.append([_S.get(s, _D[s] + 'せん')])
    h, n = divmod(n, 100)
    if h:
        parts.append([_H.get(h, _D[h] + 'ひゃく')])
    t, o = divmod(n, 10)
    if t:
        parts.append([('' if t == 1 else x) + 'じゅう' for x in _D2.get(t, [_D[t]])])
    if o:
        parts.append(_D2.get(o, [_D[o]]))
    for c in parts:
        out = [a + b for a in out for b in c]
    return out


def _kan(n):
    """18 → 十八, 3500 → 三千五百, 20000 → 二万 (만 단위까지)."""
    K = '〇一二三四五六七八九'
    if n == 0:
        return '〇'
    if n >= 100000000:
        return str(n)
    out = ''
    if n >= 10000:
        out = _kan(n // 10000) + '万'; n %= 10000
    for u, c in ((1000, '千'), (100, '百'), (10, '十')):
        q, n = divmod(n, u)
        if q:
            out += ('' if q == 1 else K[q]) + c
    return out + (K[n] if n else '')


def variants(s, cap=24):
    """숫자마다 가나 읽기 후보를 펼친 글 목록(조합 cap 개까지). 숫자가 없으면 그대로 하나. 원래 숫자(빠짐)도 후보로 둔다."""
    s = re.sub(r'(?<=\d),(?=\d{3})', '', s.translate(str.maketrans('０１２３４５６７８９', '0123456789')))
    outs = ['']; pos = 0
    for m in re.finditer(r'\d+', s):
        rs = [_kan(int(m.group(0)))] + _ja(int(m.group(0))) + ['']   # 한자 숫자(七時 처럼 뒤 한자와 함께 읽히게) + 가나 + 빠짐
        outs = [o + s[pos:m.start()] + r for o in outs for r in rs][:cap]
        pos = m.end()
    return [o + s[pos:] for o in outs]


def best(text, raw):
    """대사·받아쓰기 숫자 후보 중 가장 가까운 쌍의 유사도."""
    top = 0.0
    for t in {norm(x) for x in variants(text)}:
        for r in {norm(x) for x in variants(raw)}:
            top = max(top, difflib.SequenceMatcher(None, t, r).ratio())
    return top


def dur(f):
    return float(subprocess.run(['ffprobe', '-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', f], capture_output=True, text=True).stdout or 0)


def peak(f):
    o = subprocess.run(['ffmpeg', '-hide_banner', '-i', f, '-af', 'volumedetect', '-f', 'null', '-'], capture_output=True, text=True).stderr
    m = re.search(r'max_volume: (-?[\d.]+) dB', o)
    return float(m.group(1)) if m else -99.0


def score(f, text):
    w = norm(text); d = dur(f)
    if d <= 0 or peak(f) < -30:            # 거의 무음으로 나온 조각(생성 실패)
        return 0.0, d
    if d > 2.2 + 0.42 * len(w) or d < 0.05 * len(w):
        return 0.0, d
    if len(w) <= 2:                       # 한두 글자는 받아쓰기를 믿을 수 없다 — 길이만 본다
        return (1.0 if d <= 2.0 else 0.0), d
    raw = mlx_whisper.transcribe(f, path_or_hf_repo=M, language='ja', condition_on_previous_text=False)['text']
    return best(text, raw), d


def main():
    a = sys.argv[1:]; jobs_out = None
    if '--jobs' in a:
        i = a.index('--jobs'); jobs_out = a[i + 1]; a = a[:i] + a[i + 2:]
    wav, eps = a[0], a[1:]
    qf = f'{wav}/qa.json'; Q = json.load(open(qf, encoding='utf-8')) if os.path.exists(qf) else {}
    jobs = []; bad = 0
    for ep in eps:
        for name, voice, emo, text in L.seg_files(ep):
            k = f'{ep}/{name}'; f = f'{wav}/{k}'; q = Q.setdefault(k, {'tries': 0})
            if not os.path.exists(f):
                q.update(sim=0.0, ok=False); bad += 1; continue
            sig = f'{os.path.getsize(f)}:{int(os.path.getmtime(f))}'   # 같은 이름으로 다시 만든 조각에 옛 점수가 남지 않게 — 파일 크기·시각이 바뀌면 다시 채점(ko 11-23 발견)
            if 'sim' not in q or q.get('sig') != sig:
                q['sim'], q['dur'] = score(f, text)
            for c in sorted(glob.glob(f'{wav}/retake/{k[:-4]}.t*.wav')):          # 받아 온 재생성본 중 더 나은 것을 본 파일로
                s, d = score(c, text)
                if s > q['sim']:
                    shutil.copy(c, f); q['sim'], q['dur'] = s, d
                    sig = f'{os.path.getsize(f)}:{int(os.path.getmtime(f))}'
                os.remove(c)
            q['sig'] = sig
            q['ok'] = q['sim'] >= 0.72
            if not q['ok']:
                bad += 1
                if q['tries'] < int(os.environ.get('TTS_TRIES', '3')):   # 끝 재생성은 tries 를 되돌리지 말고 이 값을 올린다 — PC 는 있는 파일을 건너뛰므로 새 이름(t4…)이어야 새로 만든다(uk 11-24)
                    q['tries'] += 1
                    jobs.append({'out': f"{os.environ.get('TTS_PCDIR', '')}retake/{k[:-4]}.t{q['tries']}.wav", 'text': text, 'language': 'Japanese', 'reference': f'out/ref/{voice}_{emo}.wav', 'seed': 42 + 97 * q['tries']})
    json.dump(Q, open(qf, 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
    if jobs_out:
        json.dump(jobs, open(jobs_out, 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
    print(f'QA 편 {len(eps)} 나쁨 {bad} 재생성 {len(jobs)}')


if __name__ == '__main__':
    main()
