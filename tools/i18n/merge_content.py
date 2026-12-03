#!/usr/bin/env python3
"""뜻풀이 번역 답을 원고에 합친다.

  python3 tools/i18n/merge_content.py <코드> <묶음 id(c00…)> <답 파일.json>

답 = data/i18n/content_chunks/<묶음>.json 과 같은 길이·순서의 번역 문자열 배열. 번역하지 않을 항목은 "".
검사: {name}·{0} 자리표 그대로, 중괄호 강조 {…} 개수 같음, 한글(가-힣·자모) 남지 않음. 어긋난 번호는 넣지 않고 알린다.
합친 곳 = data/i18n/content_tr/<코드>/<갈래>.json
"""
import fcntl, json, re, sys
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
HAN = re.compile('[가-힣ㄱ-ㅎㅏ-ㅣ]'); FIX = re.compile(r'\{(?:name|\d+)\}'); BR = re.compile(r'\{[^{}]*\}')
code, cid, ansf = sys.argv[1:4]
rows = json.loads((ROOT / f'data/i18n/content_chunks/{cid}.json').read_text(encoding='utf-8'))
ans = json.loads(Path(ansf).read_text(encoding='utf-8'))
if len(ans) != len(rows): sys.exit(f'길이가 다름: 답 {len(ans)} · 묶음 {len(rows)}')
lock = open(ROOT / 'data/i18n/content_tr/.lock', 'w'); fcntl.flock(lock, fcntl.LOCK_EX)  # 두 담당이 같은 갈래 파일을 동시에 쓰지 않게
files, bad = {}, []
for i, (r, v) in enumerate(zip(rows, ans)):
    k = r['ko']
    if not isinstance(v, str): bad.append((i, '문자열 아님')); continue
    if v:
        if sorted(FIX.findall(k)) != sorted(FIX.findall(v)): bad.append((i, '자리표')); continue
        if len(BR.findall(k)) != len(BR.findall(v)): bad.append((i, '중괄호 수')); continue
        if HAN.search(v): bad.append((i, '한글 남음')); continue
    a = r['area']
    if a not in files:
        p = ROOT / f'data/i18n/content_tr/{code}/{a}.json'
        files[a] = (p, json.loads(p.read_text(encoding='utf-8')) if p.exists() else {})
    files[a][1][k] = v
for p, d in files.values():
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(json.dumps(d, ensure_ascii=False, indent=0) + '\n', encoding='utf-8')
print(f'{code} {cid}: 넣음 {len(rows) - len(bad)} · 빈 값 {sum(1 for v in ans if v == "")} · 어긋남 {len(bad)}', bad[:20])
