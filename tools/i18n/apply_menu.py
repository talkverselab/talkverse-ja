#!/usr/bin/env python3
"""공용 화면 문구 번역표(~/talkverse/_shared/menu)를 번역 원고에 맞춘다.

  python3 tools/i18n/apply_menu.py          # 미리 보기
  python3 tools/i18n/apply_menu.py --write  # data/i18n/tr/<코드>.json 에 쓴다

차례 = shared 먼저, app/ja 가 우선. 값이 "" 인 것은 일부러 비운 것이라 지금 번역을 그대로 둔다.
자리표가 원문과 다르거나 한글이 남은 값은 넣지 않고 알린다(고치지 않고 표 담당에게 알릴 것)."""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MENU = Path.home() / 'talkverse/_shared/menu'
HAN = re.compile('[가-힣]')
PH = re.compile(r'\{(?:name|\d+)\}')
src = json.loads((ROOT / 'data/i18n/ui_src.json').read_text(encoding='utf-8'))
S, T = set(src['s']), set(src['t'])
report = []
for p in sorted((ROOT / 'data/i18n/tr').glob('*.json')):
    code = p.stem
    table = {}
    for f in (MENU / f'shared/{code}.json', MENU / f'app/ja/{code}.json'):
        if f.exists():
            table.update(json.loads(f.read_text(encoding='utf-8')))
    d = json.loads(p.read_text(encoding='utf-8'))
    changed = added = blank = 0
    for k, v in table.items():
        part = 's' if k in S else 't' if k in T else None
        if not part:
            continue
        if not v:
            blank += 1
            continue
        if sorted(PH.findall(k)) != sorted(PH.findall(v)):
            report.append((code, k, v, '자리표'))
            continue
        if HAN.search(v):
            report.append((code, k, v, '한글 남음'))
            continue
        old = d.setdefault(part, {}).get(k)
        if old == v:
            continue
        added += not old
        changed += bool(old)
        d[part][k] = v
    if '--write' in sys.argv:
        p.write_text(json.dumps(d, ensure_ascii=False, indent=1), encoding='utf-8')
    print(f'{code}: 표 {len(table)} · 바꿈 {changed} · 새로 {added} · 비운 값 {blank}')
print('못 넣음', len(report))
for r in report[:60]:
    print('  ', r)
