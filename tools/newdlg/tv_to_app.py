"""토크버스 필수 회화 원고(data/newdlg/TV/tv_NN.json) → 앱 편 자료 assets/data/dialogues/R1/<주제>/tv_NN.json.
읽기 괄호·숫자 읽기 보정(fix/kfix)·독음 보정(fix/rdfix)·낱말 보정(fix/lemfix)·감정(fix/emo). 편 파일의 series 태그를 그대로 싣는다.
  ~/.venvs/ja/bin/python tools/newdlg/tv_to_app.py [-v]"""
import json, re, sys, os
_F = os.path.expanduser('~/talkverse/ja/data/newdlg/TV/fix')
if len([a for a in sys.argv[1:] if not a.startswith('-')]) < 4:
    sys.argv[1:1] = [f'{_F}/emo.json', f'{_F}/kfix.json', f'{_F}/rdfix.json', f'{_F}/lemfix.json']
R = os.path.expanduser('~/talkverse/ja')
sys.path.insert(0, f'{R}/tools'); sys.path.insert(0, f'{R}/tools/drafts')
import rd_ja
src = open(f'{R}/tools/drafts/to_app.py', encoding='utf-8').read()
exec(src.split('\nn = 0')[0]); R = os.path.expanduser('~/talkverse/ja')
PURP = {'tv_01': 'numbers', 'tv_02': 'time', 'tv_03': 'weekdays', 'tv_04': 'money', 'tv_05': 'big_numbers',
        'tv_06': 'address_terms', 'tv_07': 'casual_polite', 'tv_08': 'counters', 'tv_09': 'te_iru', 'tv_10': 'refusing'}
META = {'tv_01': ('life', 'short', '🔢'), 'tv_02': ('friends', 'chat', '⏰'), 'tv_03': ('friends', 'short', '📅'),
        'tv_04': ('survival', 'short', '💰'), 'tv_05': ('life', 'short', '🏠'),
        'tv_06': ('life', 'short', '🙋'), 'tv_07': ('friends', 'short', '🗣️'), 'tv_08': ('friends', 'short', '🐱'),
        'tv_09': ('love', 'short', '💍'), 'tv_10': ('love', 'short', '🤏')}
EMO = json.load(open(sys.argv[1], encoding='utf-8'))
KANA_FIX = json.load(open(sys.argv[2], encoding='utf-8'))
BR = re.compile(r'([0-9一-龥々ァ-ヶー]+)\(([ぁ-んァ-ンー・ ]+)\)')
def hira(s): return ''.join(chr(ord(c) - 0x60) if 'ァ' <= c <= 'ヶ' else c for c in s)
def jkana(text):
    out = ''
    for tok in rd_ja._tokenizer().tokenize(text):
        r = tok.reading if tok.reading != '*' else tok.surface
        out += hira(r)
    return out
def kata(s): return ''.join(chr(ord(c) + 0x60) if 'ぁ' <= c <= 'ゖ' else c for c in s)
def subst(ja, read, extra):
    used, loc = [], []
    def place(surf, rd, shrink):
        cands = [surf[k:] for k in range(len(surf))] if shrink else [surf]
        for c in cands:
            i = ja.find(c)
            while i >= 0:
                if all(i + len(c) <= u0 or i >= u1 for u0, u1 in used):
                    used.append((i, i + len(c))); loc.append((i, c, rd)); return
                i = ja.find(c, i + 1)
        raise SystemExit(f'못 찾음 {surf} in {ja}')
    for x in extra: place(x[0], x[1], False)
    for m in BR.finditer(read): place(m.group(1), re.sub(r'[・ ]', '', m.group(2)), True)
    out, pos = '', 0
    for i, surf, rd in sorted(loc):
        out += ja[pos:i] + kata(rd); pos = i + len(surf)
    return out + ja[pos:]
RD_FIX = json.load(open(sys.argv[3], encoding='utf-8'))
LEM_FIX2 = json.load(open(sys.argv[4], encoding='utf-8'))
for i in range(1, 11):
    eid = f'tv_{i:02d}'; d = json.load(open(f'{R}/data/newdlg/TV/{eid}.json', encoding='utf-8'))
    isl, kind, emoji = META[eid]
    ep = {'id': eid, 'region': 'R1', 'free': True, 'island': isl, 'kind': kind, 'series': d['series'],
          'title': d['title'], 'emoji': emoji, 'scene': d['scene'], 'speakers': d['speakers'], 'names': d['names'],
          'register': 'chat' if kind == 'chat' else d['register'], 'twist': len(d['turns']),
          'purpose': [PURP[eid]], 'domain': [isl], 'goal': d['goal'], 'expressions': [], 'turns': []}
    for t in d['turns']:
        sub = subst(t['ja'], t['read'], KANA_FIX.get(f"{eid}:{t['num']}", []))
        k = jkana(sub)
        turn = {'num': t['num'], 'speaker': t['speaker'], 'ja': t['ja'], 'kana': k, 'rd': RD_FIX.get(f"{eid}:{t['num']}") or rd_ja.to_rd(sub),
                'ko': t['ko'], 'note': t.get('note', ''), 'tags': [], 'new': [],
                'emotion': EMO.get(f"{eid}:{t['num']}", 'neutral'), 'lemmas': LEM_FIX2.get(f"{eid}:{t['num']}") or lem(t['ja']), 'rd_manual': True}
        if kind == 'chat': turn['ui'] = 'bubble'
        ep['turns'].append(turn)
    out = f'{R}/assets/data/dialogues/R1/{isl}/{eid}.json'
    json.dump(ep, open(out, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    if '-v' in sys.argv:
        for t in ep['turns']: print(eid, t['num'], t['kana'], '|', t['rd'])
