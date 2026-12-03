#!/usr/bin/env python3
"""젬마 변형 1차 자동 검토 → data/drafts/para/<편id>.json (원문 + 턴마다 변형과 판정).
  ~/.venvs/ja-corpus/bin/python tools/drafts/para_review.py [편id...]   (없으면 받은 것 전부)
버리는 조건: 한글·로마자 섞임, {name} 빠짐/추가, 말투 바뀜(です・ます 유무), 레벨 밖 낱말이 원문보다 2개 넘게 늘어남, 빈 문장.
본문 = 젬마 문장(uk 12-03 정정 5821c62c): 통과한 첫 변형을 턴 `ja` 로 쓰고 Claude 밑글은 `base` 에 둔다. 통과한 변형이 없는 줄만 밑글 그대로 + `src: "claude"`.
레벨 밖 낱말을 썼거나 핵심 표현·구간 낱말이 빠진 변형은 Claude 가 젬마 문장 틀을 남기고 고쳐 data/drafts/fixes.json({편id:{턴:문장}})에 적으면 그것이 본문(src gemma+claude).
`kana` 는 새 본문에서 다시 만든다(unidic 읽기, 히라가나). Claude 가 이 결과를 읽고 뜻·문법을 보고 조금 고치거나 버린다."""
import glob, json, os, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import level_check as LC
R = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
RAW, OUT = f'{R}/data/drafts/para_raw', f'{R}/data/drafts/para'; os.makedirs(OUT, exist_ok=True)
POL = re.compile(r'(です|ます|でした|ました|ません|ましょう|ください|でしょう)')
KFIX = [('日本語', 'にほんご'), ('土曜日', 'どようび'), ('乙', 'おつ'), ('開いてた', 'あいてた'), ('十個', 'じゅっこ'), ('五分', 'ごふん'), ('何それ', 'なにそれ'), ('五十冊', 'ごじゅっさつ'), ('一回', 'いっかい'), ('十回', 'じゅっかい'), ('十秒', 'じゅうびょう'), ('貸して', 'かして'), ('中に', 'なかに'), ('階', 'かい'), ('言う', 'いう'), ('言って', 'いって'), ('母さん', 'かあさん'), ('父さん', 'とうさん'), ('誕生日', 'たんじょうび'), ('何時', 'なんじ'), ('何か', 'なにか'), ('何も', 'なにも'), ('何が', 'なにが'), ('何を', 'なにを'),
        ('何し', 'なにし'), ('何て', 'なんて'), ('何で', 'なんで'), ('何の', 'なんの'), ('何人', 'なんにん'), ('私', 'わたし'), ('明日', 'あした'), ('今日', 'きょう'),
        ('昨日', 'きのう'), ('一人', 'ひとり'), ('二人', 'ふたり'), ('上手', 'じょうず'), ('下手', 'へた'), ('大人', 'おとな'), ('七時', 'しちじ'), ('十分', 'じゅっぷん'),
        ('一日', 'いちにち'), ('お母さん', 'おかあさん'), ('お父さん', 'おとうさん'), ('お兄さん', 'おにいさん'), ('お姉さん', 'おねえさん'), ('辛い', 'からい'), ('本当', 'ほんとう')]
hira = lambda s: ''.join(chr(ord(c) - 0x60) if 'ァ' <= c <= 'ヶ' else c for c in s)


def kana(text):
    """읽기(히라가나). 자주 틀리는 낱말은 KFIX 로 먼저 바꾼 뒤 unidic 읽기. 검토 때 한 번 더 본다."""
    def one(t):
        for a, b in KFIX:
            t = t.replace(a, b)
        return hira(''.join(w.surface if w.feature.pos1 in ('補助記号', '空白') or not w.feature.kana else w.feature.kana for w in LC.T(t))) if t else ''
    return '{name}'.join(one(x) for x in text.split('{name}'))   # {name} 에서 잘라 따로 읽는다(NUL 자리표시는 형태소 분석이 거기서 끊김)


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
    if bool(POL.search(orig)) != bool(POL.search(p)):
        return '말투 바뀜'
    if len(outside(p, end) - outside(orig, end)) > 2:
        return '레벨 밖 낱말 늘어남'
    return ''


FIXF = f'{R}/data/drafts/fixes.json'
FIX = json.load(open(FIXF, encoding='utf-8')) if os.path.exists(FIXF) else {}
DROPF = f'{R}/data/drafts/drops.json'   # 검수에서 버린 변형 {편id:{턴:{변형:이유}}} — 뜻이 바뀌었거나 비문
DROP = json.load(open(DROPF, encoding='utf-8')) if os.path.exists(DROPF) else {}


def run(eid):
    src = glob.glob(f'{R}/data/drafts/dialogues/*/{eid}.json')[0]
    ep = json.load(open(src, encoding='utf-8')); raw = json.load(open(f'{RAW}/{eid}.json', encoding='utf-8'))
    got = {int(x['num']): x.get('para', []) for x in raw['lines'] if isinstance(x, dict) and 'num' in x}
    end = LC.END[ep['level']]; ok = bad = 0
    for t in ep['turns']:
        t['para'] = []
        for p in (got.get(t['num']) or [])[:2]:
            why = DROP.get(eid, {}).get(str(t['num']), {}).get(p) or judge(t['ja'], p, end); t['para'].append({'ja': p, 'ok': not why, 'why': why})
            ok += not why; bad += bool(why)
        keys = [norm(k['ja']) for k in ep.get('key', []) if norm(k['ja']) and norm(k['ja']) in norm(t['base'] if t.get('base') else t['ja'])]
        bw = {k for k, _ in LC.words(t['base'] if t.get('base') else t['ja']) if LC.RANK.get(k, 10**6) <= end}   # 밑글의 구간 낱말(uk 12-03 3f9a82f5: 구간 낱말이 남은 변형을 고름)
        score = lambda x: (sum(k in norm(x) for k in keys), len(bw & {k for k, _ in LC.words(x)}))
        good = sorted([x['ja'] for x in t['para'] if x['ok']], key=lambda x: score(x), reverse=True)  # 핵심 표현 → 구간 낱말을 많이 남긴 변형 먼저(같으면 젬마 순서)
        t['base'] = t.get('base') or t['ja']
        fx = FIX.get(eid, {}).get(str(t['num']))
        if fx:   # 젬마 문장을 바탕으로 Claude 가 고친 것(uk 12-03 0428ae1a B) — 다시 젬마에 보내지 않음
            t['ja'] = fx; t['kana'] = kana(fx); t['src'] = 'gemma+claude'
        elif good:
            t['ja'] = good[0]; t['kana'] = kana(good[0]); t['src'] = 'gemma'
        else:
            t['src'] = 'claude'
    body = norm(''.join(t['ja'] for t in ep['turns']))
    for k in ep.get('key', []):
        k['in_text'] = norm(k['ja']) in body
    ep['para_src'] = 'gemma4:31b-it-qat (GB10), 1차 자동 검토'
    json.dump(ep, open(f'{OUT}/{eid}.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    return ok, bad


if __name__ == '__main__':
    ids = sys.argv[1:] or sorted(os.path.basename(p)[:-5] for p in glob.glob(f'{RAW}/*.json'))
    T = [0, 0]
    for i in ids:
        a, b = run(i); T[0] += a; T[1] += b; print(i, '통과', a, '버림', b)
    print('합계 통과', T[0], '버림', T[1])
