#!/usr/bin/env python3
"""절벽 구간별 커버률 — 구간 낱말(레마+lForm) 가운데 회화에 한 번이라도 나온 수 ÷ 구간 낱말 수.
  ~/.venvs/ja-corpus/bin/python tools/drafts/coverage.py [--json]
모집단 = 빈도표(~/corpus/ja/freq_lemma_pop.csv, 저장소 밖) 상위 5,000, 구간 끝 = 진행률 페이지와 같은 계산(55·60% / 나머지 55% / 나머지 60·70%).
세는 회화: ① 새 초안(data/drafts — 젬마 본문이 있으면 그것, 없으면 밑글) ② 앱 회화(assets/data/dialogues) + L0 문장 ③ 둘을 합친 것."""
import csv, glob, json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import level_check as LC
R = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
rows = list(csv.DictReader(open(os.path.expanduser('~/corpus/ja/freq_lemma_pop.csv'), encoding='utf-8')))[:5000]
f = [int(r['freq']) for r in rows]


def ends(start, targets):
    base, s, out, ti = sum(f[start:]), 0, [], 0
    for i in range(start, len(f)):
        s += f[i]
        while ti < len(targets) and s / base * 100 >= targets[ti]:
            out.append(i); ti += 1
    return out


a, b = ends(0, [55, 60]); (l1,) = ends(b, [55]); l2, l3 = ends(l1, [60, 70])
EN = [a, b, l1, l2, l3, len(f) - 1]; NM = ['L0A', 'L0B', 'L1', 'L2', 'L3', 'L4']
BAND = {}
for i, r in enumerate(rows):
    BAND.setdefault(r['key'], next(n for n, e in zip(NM, EN) if i <= e))


def keys(texts):
    return {k for t in texts for k, _ in LC.words(t)}


def drafts():
    out = []
    for p in glob.glob(f'{R}/data/drafts/dialogues/*/*.json'):
        q = f"{R}/data/drafts/para/{os.path.basename(p)}"
        out += [t['ja'] for t in json.load(open(q if os.path.exists(q) else p, encoding='utf-8'))['turns']]
    return out


def app():
    out = []
    for p in glob.glob(f'{R}/assets/data/dialogues/*/*/*.json'):
        try:
            out += [t.get('ja', '') for t in json.load(open(p, encoding='utf-8')).get('turns', [])]
        except Exception:
            pass
    for s in json.load(open(f'{R}/assets/data/sentences/ja_l0_sentences.json', encoding='utf-8'))['sets']:
        out += [x['ja'] for x in s['sentences']]
    return out


def table(ks):
    res = []
    for n in NM:
        tot = sum(1 for v in BAND.values() if v == n); hit = sum(1 for k in ks if BAND.get(k) == n)
        res.append((n, tot, hit, round(hit / tot * 100, 1)))
    return res


if __name__ == '__main__':
    d, a_ = keys(drafts()), keys(app())
    T = {'new': table(d), 'app': table(a_), 'all': table(d | a_), 'ends': [e + 1 for e in EN]}
    if '--json' in sys.argv:
        print(json.dumps(T, ensure_ascii=False))
    else:
        print('구간 끝', T['ends'])
        for nm, lab in (('new', '새 초안'), ('app', '앱 회화+L0'), ('all', '합계')):
            print(lab, ' · '.join(f'{n} {h}/{t} {p}%' for n, t, h, p in T[nm]))
