#!/usr/bin/env python3
"""할 일 목록(뜻풀이+화면 문구가 섞인 것)의 답을 번역 원고에 합친다.

  python3 tools/i18n/merge_todo.py <목록 이름> <코드> [--check]

목록 = data/i18n/todo/<이름>.json  [{"id","area","ko","ja"}, …]  (area = sentences·dialogues·… 또는 ui)
답   = data/i18n/todo/<이름>_<코드>.json  같은 길이·순서의 번역 문자열 배열
검사: 길이, 빈 값, 한글 남음, 자리표 {0}, 「일본어 = 뜻」 메모의 일본어 머리, 원문에 있는 일본어 조각(「…」 안·제목 뒤쪽)이 그대로인지.
어긋난 것이 하나라도 있으면 아무것도 넣지 않는다. --check 는 검사만.
"""
import json, re, sys
from pathlib import Path
R = Path(__file__).resolve().parents[2] / 'data/i18n'
HAN = re.compile('[가-힣ㄱ-ㅎㅏ-ㅣ]'); JP = re.compile(r'[ぁ-んァ-ヶ一-龯]+[ぁ-んァ-ヶ一-龯〜ー!?・()]*'); PH = re.compile(r'\{\d+\}')
name, code = sys.argv[1], sys.argv[2]
todo = json.loads((R / f'todo/{name}.json').read_text(encoding='utf-8'))
ans = json.loads((R / f'todo/{name}_{code}.json').read_text(encoding='utf-8'))
if len(ans) != len(todo): sys.exit(f'길이가 다름: 답 {len(ans)} · 할 일 {len(todo)}')
bad = []
for i, (t, v) in enumerate(zip(todo, ans)):
    k = t['ko']
    if not isinstance(v, str) or not v.strip(): bad.append((i, '빈 값')); continue
    if HAN.search(v): bad.append((i, '한글 남음', v)); continue
    if sorted(PH.findall(k)) != sorted(PH.findall(v)): bad.append((i, '자리표', v)); continue
    lost = [j for j in JP.findall(k) if j not in v and code != 'zh-Hant']
    if lost: bad.append((i, '일본어 조각 빠짐 ' + ' '.join(lost), v))
print(f'{code}: 줄 {len(todo)} · 어긋남 {len(bad)}')
for b in bad: print('  ', b)
if bad or '--check' in sys.argv: sys.exit(1 if bad else 0)
ui = json.loads((R / f'tr/{code}.json').read_text(encoding='utf-8')); files = {}
for t, v in zip(todo, ans):
    if t['area'] == 'ui': ui['s'][t['ko']] = v; continue
    p = R / f'content_tr/{code}/{t["area"]}.json'
    files.setdefault(p, json.loads(p.read_text(encoding='utf-8')))[t['ko']] = v
(R / f'tr/{code}.json').write_text(json.dumps(ui, ensure_ascii=False, indent=0) + '\n', encoding='utf-8')
for p, d in files.items(): p.write_text(json.dumps(d, ensure_ascii=False, indent=0) + '\n', encoding='utf-8')
print(f'{code}: 넣음 {len(todo)}')
