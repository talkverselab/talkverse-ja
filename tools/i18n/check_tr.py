#!/usr/bin/env python3
"""뜻풀이 번역 한 언어 검사·자동 고침. 쓰기: check_tr.py <코드> [--fix]
① 빠진 줄 ② 영어판엔 있는데 빈 줄 ③ 낱말 메모(「일본어 = 뜻」) 짝 수·머리말 ④ 「일본어 문장 — 문형」 앞부분이 원문과 같은지
⑤ 대사에 메모 머리말이 붙었는지. --fix 는 ③④ 중 기계로 되는 것만 고친다."""
import glob, json, re, sys
from pathlib import Path
R = Path(__file__).resolve().parents[2] / 'data/i18n'
HAN = re.compile('[가-힣ㄱ-ㅎㅏ-ㅣ]'); JP = re.compile(r'[぀-ヿ一-鿿]'); N = str.maketrans('？！', '?!')
code, fix = sys.argv[1], '--fix' in sys.argv
load = lambda c: {p: json.loads(Path(p).read_text(encoding='utf-8')) for p in sorted(glob.glob(str(R / f'content_tr/{c}/*.json')))}
files = load(code); T = {k: v for d in files.values() for k, v in d.items()}; E = {k: v for d in load('en').values() for k, v in d.items()}
src = [x['ko'] for p in sorted(glob.glob(str(R / 'content_chunks/t*.json'))) for x in json.loads(Path(p).read_text(encoding='utf-8')) if x['ko']]
miss = [k for k in src if k not in T and HAN.search(k)]
empty = [k for k in src if k in T and not T[k] and E.get(k)]
auto, rest = 0, []
for p, d in files.items():
    for ko, v in list(d.items()):
        if not v: continue
        if ' — ' in ko and ' — ' in v:
            h = ko.split(' — ')[0]
            if JP.search(h) and not HAN.search(h) and v.split(' — ')[0] != h:
                d[ko] = v = h + ' — ' + v.split(' — ', 1)[1]; auto += 1
        if ' = ' in ko:
            h = ko.split(' = ')[0].strip(); jp = h and not HAN.search(h)
            if jp and ko.count(' = ') == 1 and '=' not in v: d[ko] = f'{h} = {v}'; auto += 1
            elif jp and not v.startswith(h) and v.translate(N).startswith(h.translate(N)): d[ko] = h + v[len(h):]; auto += 1
            elif v.count('=') < ko.count(' = ') or (jp and not v.strip().startswith(h)): rest.append((ko, v))
        elif '=' not in ko and ' = ' in v and p.endswith('dialogues.json'): rest.append((ko, v))
    if fix: Path(p).write_text(json.dumps(d, ensure_ascii=False, indent=0) + '\n', encoding='utf-8')
print(f'{code}: 줄 {len(T)} · 빠짐 {len(miss)} · 영어판엔 있는데 빔 {len(empty)} · 자동 고침 {auto}{"" if fix else "(안 씀)"} · 손볼 것 {len(rest)}')
for k in miss[:10]: print('  빠짐:', k[:70])
for k in empty[:20]: print('  빔:', k[:60], '| en:', E[k][:50])
for k, v in rest[:60]: print('  손:', k[:70], '→', v[:90])
