#!/usr/bin/env python3
"""밑글 확정 — 바꿔쓰기를 거치지 않은 편은 Claude 밑글이 곧 본문(uk 12-03 04695661).
한 번 더 읽어 고친 줄은 data/drafts/base_edits.json {편id:{턴:{ja?,ko?}}} 에 적고, 이 도구가 초안에 넣은 뒤(읽기 다시 계산)
data/drafts/para/<편id>.json 을 src=claude 로 쓴다. 이미 para 가 있는 편(바꿔쓰기 검토한 편)은 건드리지 않는다.

  ~/.venvs/ja-corpus/bin/python tools/drafts/base_confirm.py"""
import glob, json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import para_review as P
R = P.R
ED = json.load(open(f'{R}/data/drafts/base_edits.json', encoding='utf-8'))
n = fixed = 0
for src in sorted(glob.glob(f'{R}/data/drafts/dialogues/*/*.json')):
    eid = os.path.basename(src)[:-5]; out = f'{P.OUT}/{eid}.json'
    if os.path.exists(out) and json.load(open(out, encoding='utf-8')).get('para_src', '').startswith('gemma'):
        continue
    ep = json.load(open(src, encoding='utf-8')); ch = False
    for t in ep['turns']:
        e = ED.get(eid, {}).get(str(t['num']))
        if e:
            if e.get('ja') and e['ja'] != t['ja']: t['ja'] = e['ja']; t['kana'] = P.kana(e['ja']); ch = True; fixed += 1
            if e.get('ko') and e['ko'] != t['ko']: t['ko'] = e['ko']; ch = True
    if ch: json.dump(ep, open(src, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    for t in ep['turns']:
        t['base'] = t['ja']; t['para'] = []; t['src'] = 'claude'
    body = P.norm(''.join(t['ja'] for t in ep['turns']))
    for k in ep.get('key', []): k['in_text'] = P.norm(k['ja']) in body
    ep['para_src'] = '밑글 확정(바꿔쓰기 없음)'
    json.dump(ep, open(out, 'w', encoding='utf-8'), ensure_ascii=False, indent=1); n += 1
print(f'밑글 확정 {n}편 · 고친 줄 {fixed}')
