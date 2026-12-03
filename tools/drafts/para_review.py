#!/usr/bin/env python3
"""젬마 변형 1차 자동 검토 → data/drafts/para/<편id>.json (원문 + 턴마다 변형과 판정).
  ~/.venvs/ja-corpus/bin/python tools/drafts/para_review.py [편id...]   (없으면 받은 것 전부)
버리는 조건: 한글·로마자 섞임, {name} 빠짐/추가, 원문과 같은 문장, 말투 바뀜(です・ます 유무), 레벨 밖 낱말이 원문보다 2개 넘게 늘어남, 빈 문장.
Claude 가 이 결과를 읽고 뜻·문법을 보고 손으로 고치거나 버린다(review 열 "claude")."""
import glob, json, os, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import level_check as LC
R = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
RAW, OUT = f'{R}/data/drafts/para_raw', f'{R}/data/drafts/para'; os.makedirs(OUT, exist_ok=True)
POL = re.compile(r'(です|ます|でした|ました|ません|ましょう|ください|でしょう)')
norm = lambda s: re.sub(r'[\s、。！？!?…〜~ー]', '', s)


def outside(text, end):
    return {s for k, s in LC.words(text) if (0 if k in LC.POOL else LC.RANK.get(k, 10**6)) > end}


def judge(orig, p, end):
    if not p or not p.strip():
        return '빈 문장'
    if re.search(r'[가-힣A-Za-z]', re.sub(r'\{name\}', '', p)) and not re.search(r'[A-Za-z]', re.sub(r'\{name\}', '', orig)):
        return '다른 글자'
    if ('{name}' in orig) != ('{name}' in p):
        return '{name} 바뀜'
    if norm(p) == norm(orig):
        return '원문과 같음'
    if bool(POL.search(orig)) != bool(POL.search(p)):
        return '말투 바뀜'
    if len(outside(p, end) - outside(orig, end)) > 2:
        return '레벨 밖 낱말 늘어남'
    return ''


def run(eid):
    src = glob.glob(f'{R}/data/drafts/dialogues/*/{eid}.json')[0]
    ep = json.load(open(src, encoding='utf-8')); raw = json.load(open(f'{RAW}/{eid}.json', encoding='utf-8'))
    got = {int(x['num']): x.get('para', []) for x in raw['lines'] if isinstance(x, dict) and 'num' in x}
    end = LC.END[ep['level']]; ok = bad = 0
    for t in ep['turns']:
        t['para'] = []
        for p in (got.get(t['num']) or [])[:2]:
            why = judge(t['ja'], p, end); t['para'].append({'ja': p, 'ok': not why, 'why': why})
            ok += not why; bad += bool(why)
    ep['para_src'] = 'gemma4:31b-it-qat (GB10), 1차 자동 검토'
    json.dump(ep, open(f'{OUT}/{eid}.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    return ok, bad


if __name__ == '__main__':
    ids = sys.argv[1:] or sorted(os.path.basename(p)[:-5] for p in glob.glob(f'{RAW}/*.json'))
    T = [0, 0]
    for i in ids:
        a, b = run(i); T[0] += a; T[1] += b; print(i, '통과', a, '버림', b)
    print('합계 통과', T[0], '버림', T[1])
