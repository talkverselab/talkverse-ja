#!/usr/bin/env python3
"""새 회화 초안 레벨 검사 — 낱말(레마+lForm)이 그 레벨까지 누적 안에 드는지.
  ~/.venvs/ja-corpus/bin/python tools/drafts/level_check.py <편.json>...
빈도표는 저장소 밖 ~/corpus/ja/freq_lemma_pop.csv(줄 순서 = 순위, 공개 저장소에 말뭉치 자료를 두지 않음).
통과 조건(docs/DIALOGUE_PROMPT_JA.md §3): 아는 낱말 ≥ 90%, 레벨 밖 낱말 ≤ 4종류. 고유명사·숫자·기호·{name} 은 뺀다."""
import csv, json, os, re, sys
import fugashi, unidic
END = {'L1': 416, 'L2': 1533, 'L3': 1975, 'L4': 5000}
T = fugashi.Tagger('-d "%s"' % unidic.DICDIR)
RANK = {}
for i, r in enumerate(csv.DictReader(open(os.path.expanduser('~/corpus/ja/freq_lemma_pop.csv'), encoding='utf-8')), 1):
    RANK.setdefault(r['key'], i)
SKIP_POS = ('補助記号', '空白', '記号')
# 표현 풀(data/expressions/top_expressions.csv)에 든 낱말은 셈에서 뺀다 — 규칙 §3
POOL = set()
for r in csv.DictReader(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../data/expressions/top_expressions.csv'), encoding='utf-8')):
    for w in T(re.sub(r'[〜~]', '', r['expr'])):
        if w.feature.lemma:
            POOL.add(w.feature.lemma + '|' + (w.feature.lForm or ''))


NAMES = {'ユカ', 'サクラ', 'ケン', 'リク', 'ミオ', 'ミナト', 'アレックス', 'ステラ'}   # 고정 인물 이름은 고유명사로 뺀다


def words(text, names=()):
    text = re.sub(r'\{\w+\}', ' ', text)
    for n in sorted(NAMES | set(names), key=len, reverse=True):
        text = text.replace(n, ' ')
    for w in T(text):
        f = w.feature
        if f.pos1 in SKIP_POS or f.pos2 in ('固有名詞', '数詞') or w.is_unk or not f.lemma:
            continue
        if re.fullmatch(r'[\dA-Za-z０-９ｗw笑…ー～〜!?！？]+', w.surface):
            continue
        k = f.lemma + '|' + (f.lForm or '')
        yield k, w.surface


def check(path):
    d = json.load(open(path, encoding='utf-8')); lv = d['level']; end = END[lv]
    tot = known = 0; out = {}
    for t in d['turns']:
        for k, s in words(t['ja'], [v for v in d.get('speakers', {}).values() if not v.startswith('{')]):
            tot += 1; r = 0 if k in POOL else RANK.get(k, 10**6)
            if r <= end:
                known += 1
            else:
                out.setdefault(s, r)
    pct = known / tot * 100 if tot else 100
    ok = pct >= 90 and len(out) <= 4
    return ok, pct, out


if __name__ == '__main__':
    bad = 0
    for p in sys.argv[1:]:
        ok, pct, out = check(p); bad += not ok
        print(('OK ' if ok else 'NG ') + os.path.basename(p), f'{pct:.0f}%', '밖', len(out), ' '.join(f'{w}({r if r < 10**6 else "-"})' for w, r in sorted(out.items(), key=lambda x: x[1])))
    sys.exit(1 if bad else 0)
