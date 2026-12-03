#!/usr/bin/env python3
"""검수 담당(Fable)이 낸 고침 {한국어 원문: 새 번역}을 번역 원고에 넣는다.

  python3 tools/i18n/apply_fix.py <코드> <고침.json>

자리표({0}…) 집합이 원문과 같고 한글이 남지 않은 것만 넣는다. 원문에 없는 키는 버린다."""
import json, re, sys
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
HAN = re.compile('[가-힣]'); PH = re.compile(r'\{\d+\}')
code, fix = sys.argv[1], json.loads(Path(sys.argv[2]).read_text(encoding='utf-8'))
src = json.loads((ROOT / 'data/i18n/ui_src.json').read_text(encoding='utf-8'))
S, T = set(src['s']), set(src['t'])
p = ROOT / f'data/i18n/tr/{code}.json'; d = json.loads(p.read_text(encoding='utf-8'))
ok = same = 0; bad = []
for k, v in fix.items():
    part = 's' if k in S else 't' if k in T else None
    if not part or not isinstance(v, str) or not v: bad.append((k, '원문에 없음/빈 값')); continue
    if sorted(PH.findall(k)) != sorted(PH.findall(v)): bad.append((k, '자리표')); continue
    if HAN.search(v): bad.append((k, '한글 남음')); continue
    if d[part].get(k) == v: same += 1; continue
    d[part][k] = v; ok += 1
p.write_text(json.dumps(d, ensure_ascii=False, indent=1), encoding='utf-8')
print(f'{code}: 고침 {ok} · 같음 {same} · 버림 {len(bad)}')
for k, w in bad[:20]: print('  ', w, k[:40])
