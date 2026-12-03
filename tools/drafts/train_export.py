#!/usr/bin/env python3
"""젬마 바꿔쓰기 학습셋 — data/drafts/para/*.json(검토 결과) → data/train/paraphrase/ja.jsonl + ~/talkverse/train/paraphrase/ja.jsonl
(사용자 12-03 「페러프레이징한거 학습셋으로 남겨놓아줘」, 규격 uk NOTICES 172447bd). 검토 배치를 마칠 때마다 다시 돌린다(전부 새로 씀).
한 줄 = 회화 한 턴: lang·dialogue·turn·level·speaker·base(Claude 밑글)·ko·variants(젬마 변형들)·final(확정)·source(g=젬마 그대로 · gc=젬마+Claude 고침 · d=밑글 그대로)
·dropped([{text,why}])·review(검수로 고치기 전 문장)·model·date. 젬마 지시문은 PROMPT_ja.md 에 한 번."""
import glob, json, os, re, shutil, sys
R = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
OUT = f'{R}/data/train/paraphrase'; os.makedirs(OUT, exist_ok=True)
COPY = os.path.expanduser('~/talkverse/train/paraphrase')
SRC = {'gemma': 'g', 'gemma+claude': 'gc', 'claude': 'd'}
dates = {}
for line in open(f'{R}/data/drafts/para_raw/run.log', encoding='utf-8'):
    m = re.match(r'(\d\d:\d\d:\d\d) 받음 (\S+)', line)
    if m: dates[m[2]] = '2026-12-03'  # 로그에는 시각만 — 모두 12-03 에 받음
rows, n = [], {'g': 0, 'gc': 0, 'd': 0, 'drop': 0}
for p in sorted(glob.glob(f'{R}/data/drafts/para/*.json')):
    ep = json.load(open(p, encoding='utf-8'))
    if not ep.get('para_src', '').startswith('gemma'): continue   # 밑글만 확정한 편은 학습셋에 넣지 않음(바꿔쓰기 멈춤, uk 12-03)
    for t in ep['turns']:
        para = t.get('para')
        src = SRC.get(t.get('src'), t.get('src'))
        ok = [v['ja'] for v in para or [] if v.get('ok')]
        dropped = [{'text': v['ja'], 'why': v.get('why', '')} for v in para or [] if not v.get('ok')]
        n[src] = n.get(src, 0) + 1; n['drop'] += len(dropped)
        rows.append({'lang': 'ja', 'dialogue': ep['id'], 'turn': t['num'], 'level': ep.get('level'), 'speaker': t['speaker'],
                     'base': t.get('base', t['ja']), 'ko': t.get('ko', ''),
                     'variants': [v['ja'] for v in para] if para is not None else None,
                     'final': t['ja'], 'source': src, 'dropped': dropped,
                     'review': ok[0] if src == 'gc' and ok else None,
                     'model': 'gemma4:31b-it-qat', 'date': dates.get(ep['id'], '2026-12-03')})
f = f'{OUT}/ja.jsonl'
with open(f, 'w', encoding='utf-8') as w:
    for r in rows: w.write(json.dumps(r, ensure_ascii=False) + '\n')
from gemma_para import SYS
open(f'{OUT}/PROMPT_ja.md', 'w', encoding='utf-8').write(
    '# 젬마 바꿔쓰기 지시문 (ja, gemma4:31b-it-qat @ GB10, temperature 0.7, format json)\n\n## system\n\n' + SYS +
    '\n\n## user (편마다)\n\nScene: <장면>\\nSpeech level: <말투>\\n\\n<번호>. <화자>: <일본어 밑글> …\n')
os.makedirs(COPY, exist_ok=True)
for x in ('ja.jsonl', 'PROMPT_ja.md'): shutil.copy(f'{OUT}/{x}', f'{COPY}/{x}')
print(f'바꿔쓰기 학습셋 — {len(rows)}줄(g {n["g"]}·gc {n["gc"]}·d {n["d"]}·버린 변형 {n["drop"]})')
