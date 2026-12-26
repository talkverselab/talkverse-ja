#!/usr/bin/env python3
"""회화 메모·새 단어 가운데 그 줄에 없는 말을 빼거나 그 말이 나오는 줄로 옮긴다 — 2026-12-26(WORDCHECK2 바·사). 여러 번 돌려도 같다.

메모를 줄이면 20개 언어 번역도 같은 조각만 남겨 새 열쇠로 더한다(옛 열쇠는 깔린 앱이 쓰니 둔다)."""
import glob
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DROP = {('r0_friends_a5', 6): '会えてうれしい', ('r0_friends_a7', 4): 'おじさん', ('r0_culture_c4', 6): '持ってく', ('r1_friends_b4', 6): '呼び方'}
NEW = {('r1_travel_b5', 3, 'エビ'): 6, ('r2_life_b4', 2, '既往症'): 5, ('r3_life_b6', 12, '名物'): None, ('r3_life_b1', 1, '大家'): None,
       ('r2_study_b1', 9, '禁止'): None, ('r2_travel_b6', 10, 'お願い事'): None, ('r1_friends_b4', 6, '呼び方'): None}
# 학습자에게 보일 말이 아닌 제작 메모(「S1 3턴 역전」「변수」) — 메모를 비운다
BLANK = [('r3_travel_b3', n) for n in (1, 6, 8, 11, 12)] + [('r2_work_b8', 5), ('r3_friends_b5', 2), ('r3_friends_b6', 5), ('r3_friends_b3', 12), ('r1_friends_a3', 4), ('r3_love_b3', 2),
         ('r3_love_b5', 5), ('r2_love_b7', 6), ('r2_love_b8', 5), ('r2_love_b5', 4), ('r2_love_b3', 5), ('r2_life_b6', 9), ('r0_friends_a6', 4)]
# 뒤에 붙은 제작 메모만 뗀다: 「 — 6턴 …로 이어짐」 · 「(변수: …)」
TAIL = {('r0_friends_a2', 5): r'\s*(?:—|–|--?).*$', ('r2_love_b7', 4): r'\s*[(（][^()（）]*[)）]$', ('r1_culture_a5', 1): r'\s*[(（][^()（）]*[)）]$', ('r3_friends_b5', 12): r'\s*[(（][^()（）]*[)）]$'}
P = {Path(p).stem: Path(p) for p in glob.glob(str(ROOT / 'assets/data/dialogues/R*/*/*.json'))}
TR = {p: json.loads(p.read_text(encoding='utf-8')) for p in (ROOT / 'data/i18n/content_tr').glob('*/dialogues.json')}
EP, touched = {}, set()


def turn(e, n):
    raw = EP.setdefault(e, json.loads(P[e].read_text(encoding='utf-8')))
    return next(t for t in raw['turns'] if t['num'] == n)


for (e, n), term in DROP.items():
    t = turn(e, n)
    old = t['note'].split(' · ')
    keep = [i for i, s in enumerate(old) if not s.startswith(term + ' =')]
    if len(keep) == len(old): continue
    new = ' · '.join(old[i] for i in keep)
    for p, tr in TR.items():
        x = tr.get(t['note'], '').split(' · ')
        if len(x) != len(old): print('번역 조각 수 다름', p.parent.name, t['note'], tr.get(t['note'])); continue
        tr.setdefault(new, ' · '.join(x[i] for i in keep))
    print(e, n, t['note'], '→', new)
    t['note'] = new; touched.add(e)
for e, n in BLANK:
    t = turn(e, n)
    if t.get('note'): print(e, n, t['note'], '→ 비움'); t['note'] = ''; touched.add(e)
for (e, n), rx in TAIL.items():
    t = turn(e, n)
    new = re.sub(rx, '', t['note'])
    if new == t['note'] or not re.search('변수|이어짐', t['note']): continue
    for p, tr in TR.items():
        x = tr.get(t['note'], '')
        y = re.sub(rx, '', x)
        if x == y: print('손으로 볼 것', p.parent.name, x)
        tr.setdefault(new, y)
        print('  ', p.parent.name, x, '→', tr[new])
    print(e, n, t['note'], '→', new)
    t['note'] = new; touched.add(e)
for (e, n, w), to in NEW.items():
    t = turn(e, n)
    if w not in t['new']: continue
    t['new'].remove(w); touched.add(e)
    if to and w not in turn(e, to)['new']: turn(e, to)['new'].append(w)
    print(e, n, w, '→', to or '뺌')
for e in touched:
    raw = P[e].read_text(encoding='utf-8')
    P[e].write_text(json.dumps(EP[e], ensure_ascii=False, indent=2 if raw.startswith('{\n  ') else 1 if raw.startswith('{\n ') else None) + ('\n' if raw.endswith('\n') else ''), encoding='utf-8')
if touched:
    for p, tr in TR.items():
        raw = p.read_text(encoding='utf-8')
        p.write_text(json.dumps(tr, ensure_ascii=False, indent=1 if raw.startswith('{\n "') else 2 if raw.startswith('{\n  "') else 0 if raw.startswith('{\n') else None) + ('\n' if raw.endswith('\n') else ''), encoding='utf-8')
