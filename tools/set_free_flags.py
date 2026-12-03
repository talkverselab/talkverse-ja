#!/usr/bin/env python3
"""회화 편 파일에 무료 표시(`free`)를 적는다 — 무료 범위(사용자 2026-12-03, 베트남어와 같게):
L0(R0) 전부 · L1(R1) 주제마다 앞 절반(올림) · L2~L4(R2~R4) 다섯 편씩(여행·생활·사랑·친구·문화 주제의 첫 편).
편 순서는 앱과 같은 orderKey(서바이벌 → a → b → c, 번호 순). 앱에 실은 폴더만(pubspec). 바꾼 뒤 `tools/script_publish.py --publish`.
  python3 tools/set_free_flags.py [--dry]"""
import glob, json, math, os, re, sys
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
dirs = sorted(set(re.findall(r'-\s*assets/data/(dialogues/R\d/[^/\s]+)/', open(f'{R}/pubspec.yaml').read())))
O = {'s': 0, 'a': 1, 'b': 2, 'c': 3}
def okey(i):
    m = re.search(r'_([abcs])(\d+)$', i); return (O[m.group(1)], int(m.group(2))) if m else (9, 0)
TOP5 = ['travel', 'life', 'love', 'friends', 'culture', 'study', 'work']
free = {}
by = {}
for d in dirs:
    reg, top = d.split('/')[1:3]
    ids = sorted((os.path.basename(p)[:-5] for p in glob.glob(f'{R}/assets/data/{d}/*.json')), key=okey)
    by.setdefault(reg, {})[top] = ids
for reg, tops in by.items():
    for top, ids in tops.items():
        for k, i in enumerate(ids):
            free[i] = reg == 'R0' or (reg == 'R1' and k < math.ceil(len(ids) / 2))
    if reg in ('R2', 'R3', 'R4'):
        picked = [tops[t][0] for t in TOP5 if t in tops][:5]
        for i in picked:
            free[i] = True
n = 0
for d in dirs:
    for p in glob.glob(f'{R}/assets/data/{d}/*.json'):
        i = os.path.basename(p)[:-5]; j = json.load(open(p, encoding='utf-8'))
        if j.get('free') != free[i]:
            n += 1
            if '--dry' not in sys.argv:
                s = open(p, encoding='utf-8').read(); v = 'true' if free[i] else 'false'
                if re.search(r'"free":\s*(true|false)', s):   # 글 모양은 건드리지 않고 값만
                    s = re.sub(r'"free":\s*(true|false)', f'"free": {v}', s, count=1)
                else:
                    s = re.sub(r'("region":\s*"R\d",)(\s*)', lambda m: f'{m.group(1)}{m.group(2)}"free": {v},{m.group(2)}', s, count=1)
                assert json.loads(s)['free'] == free[i], p
                open(p, 'w', encoding='utf-8').write(s)
for reg in sorted(by):
    ids = [i for t in by[reg].values() for i in t]
    print(reg, '무료', sum(free[i] for i in ids), '/', len(ids))
print('바뀐 파일', n)
