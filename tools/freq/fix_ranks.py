#!/usr/bin/env python3
"""낱말 자료의 회화 순위를 절벽 단어표(lang_ja_with_regions.csv)에 맞춘다 — 2026-12-25.

옛 표(2026-08)는 소리가 같은 문법어를 한자 낱말로 적어(ます→増す, た→田, てる→照る) 엉뚱한 낱말이 앞 순위에 있었다.
  python3 tools/freq/fix_ranks.py          # words_jlpt.json · kanji_index.json 을 고친다(여러 번 돌려도 같다)

- 표기가 표에 있으면 그 순위. 표에 가나로 있는 낱말(可愛い=かわいい)은 읽기가 3자 이상이고 같은 소리 낱말이 없을 때만 그 순위.
- 표에 없지만 옛 순위가 있던 낱말(お母さん)은 LATER + 옛 순위 — 차례에서 순위 있는 낱말 바로 뒤, 화면에는 번호를 보이지 않는다.
- 같은 소리 때문에 붙은 순위(읽기 2자 이하·표의 가나 낱말과 같은 소리·WRONG)는 뺀다. 낱말을 표에 새로 더할 때도 이 도구를 돌릴 것.
"""
import collections
import csv
import json
from pathlib import Path

D = Path(__file__).resolve().parents[2] / 'assets/data'
LATER = 10000
WRONG = {'老いる', '担う', '閉まる', '一同', '医院', '茣蓙', '積もる', '然う言う'}
NOT_KANA = {'杉'}  # すぎ(過ぎ)


def main():
    N = {}
    for r in csv.DictReader(open(D / 'freq/lang_ja_with_regions.csv', encoding='utf-8-sig')):
        N.setdefault(r['word'], int(r['rank']))
    p = D / 'words/words_jlpt.json'
    raw = p.read_text(encoding='utf-8')
    d = json.loads(raw)
    same = collections.defaultdict(set)
    kana = collections.defaultdict(set)
    for e in d['entries']:
        same[e['kana']].add(e['surface'])
        kana[e['surface']].add(e['kana'])

    def rank(w, reads, old):
        if w in N:
            return N[w]
        old = old - LATER if old and old > LATER else old
        for k in reads:
            if k in N:
                return N[k] if len(k) >= 3 and len(same[k]) == 1 and w not in NOT_KANA else None
        if not old or w in WRONG or any(len(k) <= 2 for k in reads):
            return None
        return LATER + old

    for e in d['entries']:
        r = rank(e['surface'], {e['kana']}, e.get('rank'))
        if r is None:
            e.pop('rank', None)
        else:
            e['rank'] = r
    p.write_text(dump(d, raw), encoding='utf-8')

    p = D / 'kanji/kanji_index.json'
    raw = p.read_text(encoding='utf-8')
    d = json.loads(raw)
    for k in d['entries']:
        for w in k['words']:
            w['rank'] = rank(w['word'], kana.get(w['word'], set()), w['rank'] if w['rank'] < 99999 else None) or 99999
        k['words'].sort(key=lambda w: w['rank'])
    p.write_text(dump(d, raw), encoding='utf-8')


def dump(d, raw):
    """원래 파일과 같은 꼴로."""
    end = '\n' if raw.endswith('\n') else ''
    src = json.loads(raw)
    for kw in ({'separators': (',', ':')}, {}, {'indent': 0}, {'indent': 1}, {'indent': 2}):
        if json.dumps(src, ensure_ascii=False, **kw) + end == raw:
            return json.dumps(d, ensure_ascii=False, **kw) + end
    raise SystemExit('원래 파일 꼴을 모르겠음')


if __name__ == '__main__':
    main()
