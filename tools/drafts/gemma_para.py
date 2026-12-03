#!/usr/bin/env python3
"""GB10 젬마(gemma4:31b-it-qat)에게 회화 한 편씩 줄마다 바꿔 말한 문장 2개를 받는다(uk 12-03 공지 df966812).
  python3 tools/drafts/gemma_para.py [--watch] <편.json|폴더>...
- 한 번에 한 편만(동시 요청 금지), 요청 제한 30분, 실패하면 5분 뒤 다시(3번까지).
- 받은 원문 답은 data/drafts/para_raw/<편id>.json 에 저장, 이미 있으면 건너뜀. 검토(통과·버림)는 Claude 가 따로 한다.
- --watch: 폴더에 새 편이 생기면 이어서 보낸다(STOP 파일 data/drafts/para_raw/STOP 이 있으면 끝)."""
import glob, json, os, re, sys, time, urllib.request
URL = 'http://100.84.94.23:11434/api/chat'
R = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = f'{R}/data/drafts/para_raw'; os.makedirs(OUT, exist_ok=True)
REG = {'casual': '반말(タメ口)', 'polite': '정중체(です・ます)', 'mixed': '원문 줄마다의 말투'}
SYS = ('You are a native Japanese editor. For each numbered line of the dialogue, write exactly 2 alternative Japanese sentences '
       'that a native speaker would naturally say in the same situation, with the SAME meaning, the SAME speech level/politeness, '
       'and words that are as easy as or easier than the original (this is for beginner learners). Keep placeholders like {name} unchanged. '
       'Use only Japanese (kanji, hiragana, katakana, Japanese punctuation). No romaji, no Korean, no explanations. '
       'Answer with JSON only: {"lines":[{"num":1,"para":["...","..."]}, ...]}')
log = lambda *a: print(time.strftime('%H:%M:%S'), *a, flush=True)


def ask(ep):
    lines = '\n'.join(f"{t['num']}. {t['speaker']}: {t['ja']}" for t in ep['turns'])
    user = f"Scene: {ep.get('scene','')}\nSpeech level: {REG.get(ep.get('register'), ep.get('register',''))}\n\n{lines}"
    body = json.dumps({'model': 'gemma4:31b-it-qat', 'stream': False, 'think': False, 'format': 'json',
                       'options': {'temperature': 0.7, 'num_ctx': 4096},
                       'messages': [{'role': 'system', 'content': SYS}, {'role': 'user', 'content': user}]}).encode()
    req = urllib.request.Request(URL, body, {'Content-Type': 'application/json'})
    with urllib.request.urlopen(req, timeout=1800) as r:
        return json.load(r)['message']['content']


def one(path):
    ep = json.load(open(path, encoding='utf-8')); dst = f"{OUT}/{ep['id']}.json"
    if os.path.exists(dst):
        return
    for n in range(3):
        try:
            t0 = time.time(); txt = ask(ep)
            js = json.loads(re.sub(r'^```(json)?|```$', '', txt.strip()))
            json.dump({'id': ep['id'], 'sec': round(time.time() - t0), 'lines': js.get('lines', js)}, open(dst, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
            log('받음', ep['id'], f'{time.time() - t0:.0f}초'); return
        except Exception as e:
            log('실패', ep['id'], n + 1, str(e)[:200]); time.sleep(300)


def paths(args):
    out = []
    for a in args:
        out += sorted(glob.glob(f'{a}/**/*.json', recursive=True)) if os.path.isdir(a) else [a]
    return out


if __name__ == '__main__':
    args = [a for a in sys.argv[1:] if a != '--watch']
    while True:
        todo = [p for p in paths(args) if not os.path.exists(f"{OUT}/{os.path.basename(p)}")]
        for p in todo:
            if os.path.exists(f'{OUT}/STOP'):   # 차례 기다리기(uk 12-03): 보내 놓은 편만 받고 멈춤
                break
            one(p)
        if '--watch' not in sys.argv or os.path.exists(f'{OUT}/STOP'):
            break
        if not todo:
            time.sleep(60)
    log('끝')
