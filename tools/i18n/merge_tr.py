#!/usr/bin/env python3
"""번역 담당이 쓴 답을 번역 원고에 합친다.

  python3 tools/i18n/merge_tr.py <코드> <답 파일.json>

답 파일 = data/i18n/todo/<코드>.json 과 같은 순서·같은 길이의 번역 문자열 목록(JSON 배열). 번역하지 않을 항목은 "".
합친 뒤 검사: 자리표 집합이 원문과 같은지, 한글이 남지 않았는지 — 어긋난 번호를 알리고 그 항목은 넣지 않는다.
"""
import json, re, sys
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
HAN = re.compile('[가-힣]'); PH = re.compile(r'\{\d+\}')
code, ans = sys.argv[1], json.loads(Path(sys.argv[2]).read_text(encoding='utf-8'))
todo = json.loads((ROOT / f'data/i18n/todo/{code}.json').read_text(encoding='utf-8'))
if len(ans) != len(todo):
    sys.exit(f'길이가 다름: 답 {len(ans)} · 할 일 {len(todo)}')
src = json.loads((ROOT / 'data/i18n/ui_src.json').read_text(encoding='utf-8'))
T = set(src['t'])
p = ROOT / f'data/i18n/tr/{code}.json'
d = json.loads(p.read_text(encoding='utf-8'))
bad = []
for i, (k, v) in enumerate(zip(todo, ans)):
    if not isinstance(v, str): bad.append((i, '문자열 아님')); continue
    if v and (sorted(PH.findall(k)) != sorted(PH.findall(v))): bad.append((i, '자리표')); continue
    if v and HAN.search(v): bad.append((i, '한글 남음')); continue
    d['t' if k in T else 's'][k] = v
p.write_text(json.dumps(d, ensure_ascii=False, indent=0) + '\n', encoding='utf-8')
print(f'{code}: 넣음 {len(todo) - len(bad)} · 빈 값 {sum(1 for v in ans if v == "")} · 어긋남 {len(bad)}', bad[:20])
