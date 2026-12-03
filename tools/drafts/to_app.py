#!/usr/bin/env python3
"""확정한 새 회화(data/drafts/para/*.json)를 앱 편 자료로 옮긴다 — assets/data/dialogues/R<n>/<주제>/<편id>.json.
(사용자 12-03 밤 「회화만 쓰고 마무리」: 목표 편수까지 쓴 것을 앱·서버에 반영)
L1→R1 · L2→R2 · L3→R3, 주제 shop 은 life 로. 턴: ja·kana·ko·emotion 그대로, rd(한글 독음)·lemmas 를 만들고 note·tags·new 는 빈 값.
잠금은 기본(무료 아님). 음성은 녹음이 올라오기 전까지 기기 음성.

  ~/.venvs/ja/bin/python tools/drafts/to_app.py"""
import glob, json, os, re, sys
R = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, f'{R}/tools')
import rd_ja
from check_dialogues import SKIP_POS, SKIP_SURF, LEMMA_FIX
VAR = re.compile(r'\{[a-z_]+\}')
KIND = {'chat': 'chat', 'talk': 'long', 'scene': 'long'}
ISL = {'shop': 'life'}

def lem(ja):
    out = []
    for tok in rd_ja._tokenizer().tokenize(VAR.sub(' ', ja)):
        f = tok.part_of_speech.split(','); pos, pos2 = f[0], f[1] if len(f) > 1 else ''
        if pos in SKIP_POS or pos2 == '非自立' or re.fullmatch(r'[A-Za-z0-9]+', tok.surface): continue
        base = tok.base_form if tok.base_form != '*' else tok.surface
        base = LEMMA_FIX.get((tok.surface, base), base)
        if base in SKIP_SURF or tok.surface in SKIP_SURF: continue
        if not re.search(r'[ぁ-んァ-ヶ一-龥々]', base): continue
        rd = ''.join(chr(ord(c) - 0x60) if 'ァ' <= c <= 'ヶ' else c for c in (tok.reading if tok.reading != '*' else tok.surface))
        out.append([tok.surface, base, rd])
    return out

n = 0
for p in sorted(glob.glob(f'{R}/data/drafts/para/*.json')):
    d = json.load(open(p, encoding='utf-8')); reg = 'R' + d['level'][1:]; isl = ISL.get(d['domain'][0], d['domain'][0])
    key = d.get('key', [])
    ep = {'id': d['id'], 'region': reg, 'free': False, 'island': isl, 'kind': KIND[d['kind']], 'draft': True,
          'purpose': d['purpose'], 'domain': d['domain'], 'title': d['title'], 'emoji': d['emoji'], 'scene': d['scene'],
          'speakers': d['speakers'], 'register': 'chat' if d['kind'] == 'chat' and d['register'] == 'casual' else d['register'],
          'twist': d['twist'], 'flags': d.get('flags', []),
          'goal': ' · '.join(f"{k['ja']}({k['when']})" for k in key[:3]),
          'expressions': [k['ja'] for k in key if k.get('in_text')], 'twist_type': d['twist_type'], 'written_by': d.get('written_by', '?'), 'turns': []}
    for t in d['turns']:
        kana = t['kana']
        x = {'num': t['num'], 'speaker': t['speaker'], 'ja': t['ja'], 'kana': kana,
             'rd': rd_ja.to_rd(t['ja']),
             'ko': t['ko'], 'note': '', 'tags': [], 'new': [], 'emotion': t.get('emotion', ''), 'lemmas': lem(t['ja'])}
        if d['kind'] == 'chat': x['ui'] = 'bubble'
        ep['turns'].append(x)
    out = f'{R}/assets/data/dialogues/{reg}/{isl}'; assert os.path.isdir(out), out
    if os.path.exists(f'{out}/{d["id"]}.json'): ep['free'] = json.load(open(f'{out}/{d["id"]}.json', encoding='utf-8')).get('free', False)  # 무료 표시는 편 파일이 원본
    open(f'{out}/{d["id"]}.json', 'w', encoding='utf-8').write(json.dumps(ep, ensure_ascii=False, indent=1) + '\n'); n += 1
print('앱으로 옮김', n, '편')
