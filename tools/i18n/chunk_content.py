#!/usr/bin/env python3
"""뜻풀이 번역 묶음 만들기 — content_src 를 번역 담당에게 나눠 줄 크기로 자른다.

  python3 tools/i18n/chunk_content.py all a          # 전부(새 언어용) → content_chunks/a000…
  python3 tools/i18n/chunk_content.py missing:en e   # en 원고에 없는 것만 → content_chunks/e000…

차례 = 회화 → 낱말 → 나머지. 한 묶음 = 350항목 또는 원문 6,000자까지."""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
AREAS = ['dialogues', 'words', 'vocab', 'sentences', 'grammar', 'decks', 'jlpt', 'kanji']
mode, prefix = sys.argv[1:3]
rows = []
for a in AREAS:
    src = json.loads((ROOT / f'data/i18n/content_src/{a}.json').read_text(encoding='utf-8'))
    if mode.startswith('missing:'):
        p = ROOT / f'data/i18n/content_tr/{mode[8:]}/{a}.json'
        have = json.loads(p.read_text(encoding='utf-8')) if p.exists() else {}
        src = [r for r in src if r['ko'] not in have]
    rows += [{**r, 'area': a} for r in src]
out = ROOT / 'data/i18n/content_chunks'
for f in out.glob(f'{prefix}[0-9]*.json'):
    f.unlink()
chunks, cur, n = [], [], 0
for r in rows:
    if cur and (len(cur) >= 350 or n + len(r['ko']) > 6000):
        chunks.append(cur)
        cur, n = [], 0
    cur.append(r)
    n += len(r['ko'])
if cur:
    chunks.append(cur)
for i, c in enumerate(chunks):
    (out / f'{prefix}{i:03d}.json').write_text(json.dumps(c, ensure_ascii=False, indent=0) + '\n', encoding='utf-8')
print(f'{prefix}: {len(rows)}항목 → 묶음 {len(chunks)}')
