#!/usr/bin/env python3
"""낱말 자료의 틀린 읽기·뜻 바로잡기 — 2026-12-26(uk 목록 hints_run/flags_all/ja.tsv 를 하나씩 보고 맞는 것만).

  python3 tools/freq/fix_words.py && python3 tools/freq/fix_ranks.py   # 여러 번 돌려도 같다. fill_cliff_notes.py 뒤에 돌린다.

읽기가 여럿인 표기에서 먼저 보일 읽기는 fix_ranks.py 의 PREF, 카드에서 빼는 말은 lib/core/hidden_words.dart.
"""
import json
import re

from fix_ranks import D, PREF, dump

KANJI = re.compile('[一-龥々]')
# (표기, 읽기) → 새 한국어 뜻
KO = {
    ('方', 'かた'): '분 (사람을 높인 말)', ('方', 'ほう'): '쪽 · 방향', ('止める', 'とめる'): '멈추다 · 세우다', ('止める', 'とどめる'): '멈추다 · 붙들어 두다',
    ('取れる', 'とれる'): '떨어지다 · 빠지다 · 잡히다', ('目下', 'めした'): '손아랫사람', ('畜生', 'ちくしょう'): '짐승 · 가축',
    ('分', 'ぶん'): '부분 · 몫 · ~만큼', ('分', 'ぶ'): '~부 (비율) · 정도',
    # 글자가 같은 다른 말의 번역이 나오던 것(때 → time, 회사 → Office …) — 뜻을 갈라 적음
    ('垢', 'あか'): '때 (몸의 때)', ('あそこ', 'あそこ'): '저기 (먼 곳)', ('会社', 'かいしゃ'): '회사 (기업)', ('購買', 'こうばい'): '구매 · 구입', ('抗議', 'こうぎ'): '항의 · 이의 제기',
    ('静止', 'せいし'): '정지 · 멈춰 있음', ('ぬいぐるみ', 'ぬいぐるみ'): '봉제 인형', ('鳴き声', 'なきごえ'): '울음소리 (동물)', ('～君', '～くん'): '~군', ('～家', '～か'): '~가 (전문가)', ('～家', '～け'): '~가 (가문)',
    ('～中', '～じゅう'): '~ 내내 · 온 ~', ('～中', '～ちゅう'): '~ 중 · ~하는 동안', ('～分', '～ふん'): '~분 (시간)', ('～時間', '～じかん'): '~시간 (동안)', ('～時', '～じ'): '~시 (시각)', ('～時', '～とき'): '~할 때',
    ('然う言う', 'そういう'): '그런 · 그러한', ('然う言う', 'そうゆう'): '그런 · 그러한', ('言論', 'げんろん'): '언론 · 의견을 밝히는 일', ('反', 'はん'): '반대 · 맞섬 (반~)', ('貫', 'ぬき'): '기둥을 꿰는 가로대',
    ('厘', 'り'): '리 (1전의 10분의 1)', ('厘', 'りん'): '리 (1전의 10분의 1)', ('本番', 'ほんばん'): '실전 · 본 공연', ('お待ち', 'おまち'): '기다림',
    ('～月', '～がつ'): '~월 (달 이름)', ('～目', '～め'): '~번째', ('～手', '～しゅ'): '~하는 사람 · ~수', ('～月', '～つき'): '~달 (개월 수)', ('女～', 'じょ～'): '여~ · 여자 ~', ('～女', '～じょ'): '~녀 · ~째 딸', ('～前', '～まえ'): '~ 앞 · ~ 전', ('～前', '～ぜん'): '~ 이전', ('今～', 'こん～'): '이번 ~', ('前～', 'ぜん～'): '전 ~ · 이전 ~',
}
EN = {('目下', 'めした'): 'subordinate, one\'s junior', ('畜生', 'ちくしょう'): 'beast, animal', ('実', 'じつ'): 'truth, reality', ('俺', 'おれ'): 'I, me (casual, male)',
      ('お前', 'おまえ'): 'you (casual, rough)', ('背', 'せ'): 'back; height, stature', ('分', 'ぶん'): 'part, portion, share'}
KANA = {('擦る', 'こ'): ('こする', [['擦', 'こす'], ['る', None]]), ('擦る', 'か'): ('かする', [['擦', 'かす'], ['る', None]]), ('背', 'せい'): ('せ', [['背', 'せ']])}
DROP = {('奴等', 'めら'), ('汝', 'うぬ')}
NEW = [{'surface': '分', 'kana': 'ふん', 'jlpt': None, 'en': 'minute(s)', 'ko': '~분 (시간)', 'rank': 258, 'src': 'corpus', 'id': 8932, 'segs': [['分', 'ふん']]}]
# 절벽 단어 메모: 낱말 → (읽기 — 가나 낱말은 '', 새 뜻 또는 None)
GUY = {'あいつ': '저 녀석 · 그 녀석', 'アイツ': '저 녀석 · 그 녀석', 'こいつ': '이 녀석', 'コイツ': '이 녀석', 'そいつ': '그 녀석'}
NOTE = {
    '言': ('げん', '말/언어'), 'とりあえず': ('', '우선 · 일단'), '層': ('そう', '층 · 겹'), '見捨てる': ('みすてる', '저버리다 · 못 본 체하다'), 'トリ': ('', '새 (동물)'), 'め': ('', '눈/목표'),
    **{w: ('', k) for w, k in GUY.items()},
    'なん': ('', None), 'ホント': ('', None), 'ほんと': ('', None), 'ハウス': ('', None), 'ウォール': ('', None), 'ウチ': ('', None), 'ほんま': ('', '정말 (간사이 말)'),
    'あたし': ('', '나 (여성 말투)'), '行ける': ('いける', '갈 수 있다 · 괜찮다'), 'カッコ': ('', '모습/멋'), 'かっこ': ('', '모습/멋'), 'すっごい': ('', None), 'おまえ': ('', '너/임마'),
    '吾': ('われ', '나 (옛말)'), '我': ('われ', None), '思える': ('おもえる', '생각되다 · 여겨지다'), 'いえる': ('', '말할 수 있다'), 'ゆう': ('', None), 'ワシ': ('', '나(노인말)'), '儂': ('わし', '나(노인말)'),
    'ぴん': ('', '딱 · 번쩍 (감이 오는 모양)'), '見れる': ('みれる', '볼 수 있다'), '勝てる': ('かてる', '이길 수 있다'), '出せる': ('だせる', '낼 수 있다 · 꺼낼 수 있다'), 'ちそう': ('', None),
    'アホ': ('', None), 'バカ': ('', None), 'マジ': ('', None), 'ウソ': ('', None), 'ヤダ': ('', '싫어'), '何に': ('なにに', '무엇에 · 무엇으로'), '戻れる': ('もどれる', '돌아갈 수 있다'),
    '聞ける': ('きける', '들을 수 있다 · 물을 수 있다'), 'よす': ('', None), '待てる': ('まてる', '기다릴 수 있다'), '帰れる': ('かえれる', '돌아갈 수 있다'), '寝れる': ('ねれる', '잘 수 있다'),
    '初': ('はつ', '첫~'), '品': ('ひん', None), 'じゃ': ('', '그럼 · ~는 (では의 축약)'), 'しれる': ('', '~일지도 (かもしれない의 일부)'), '多く': ('おおく', '많음 · 대부분'),
    '出向': ('しゅっこう', '(다른 회사로) 파견 근무'), 'ちょ': ('', '잠깐 (ちょっと의 줄임)'), '抜刀': ('ばっとう', '칼을 뽑음'), '盗': ('とう', None), '御': ('ご', None), 'オレ': ('', None),
}

# 회화 낱말 목록(freq/conv_words_ja.json): 가나만 보고 소리가 같은 다른 낱말의 뜻이 붙은 것
CONV = {'サル': '원숭이', 'ホット': '뜨거운 음료', 'せき': '기침', 'びん': '유리병', 'ウケる': '웃기다 · 재미있다 (속어)', 'タメ': '반말 · 말 놓기', 'オタク': '마니아 · 덕후', 'ふり': '~하는 척', 'ノリ': '분위기 · 흥'}
CONV_DROP = set('ふる なまる いたる たん ぶる ミサキ ホ ちる オン しん あむ おりる はねる さく タン コス ないし いか かい かき つり てん かる'.split())  # 낱말 조각·이름


def main():
    p = D / 'words/words_jlpt.json'
    raw = p.read_text(encoding='utf-8')
    d = json.loads(raw)
    n = dict.fromkeys(('kana', 'ko', 'en', 'drop', 'new', 'note', 'course'), 0)
    es = [e for e in d['entries'] if (e['surface'], e['kana']) not in DROP]
    n['drop'] = len(d['entries']) - len(es)
    for e in es:
        k = (e['surface'], e['kana'])
        if k in KANA:
            e['kana'], e['segs'] = KANA[k]
            n['kana'] += 1
        elif KANJI.search(e['kana']) and not KANJI.search(e['surface']):  # うれしい 의 읽기 칸에 嬉しい
            e['kana'] = e['surface']
            n['kana'] += 1
        k = (e['surface'], e['kana'])
        if k == ('背', 'せ') and e['ko'] != '키 · 등':
            e['ko'] = '키 · 등'
            n['ko'] += 1
        if k in KO and e['ko'] != KO[k]:
            e['ko'] = KO[k]
            n['ko'] += 1
        if k in EN and e['en'] != EN[k]:
            e['en'] = EN[k]
            n['en'] += 1
    have = {(e['surface'], e['kana']) for e in es}
    for x in NEW:
        if (x['surface'], x['kana']) not in have:
            es.append(x)
            n['new'] += 1
    d['entries'], d['total'] = es, len(es)
    p.write_text(dump(d, raw), encoding='utf-8')

    row = {}
    for e in es:
        if e['surface'] not in row or PREF.get(e['surface']) == e['kana']:
            row[e['surface']] = e
    p = D / 'freq/cliff_notes_ja.json'
    raw = p.read_text(encoding='utf-8')
    d = json.loads(raw)
    for w, v in d['words'].items():
        old = dict(v)
        if w in row and v.get('g') != 1:  # 화면은 단어 DB 를 먼저 쓴다 — 메모도 같게
            v['k'], v['ko'] = row[w]['kana'], row[w]['ko']
        elif w in NOTE:
            k, ko = NOTE[w]
            v['k'] = k
            if ko:
                v['ko'] = ko
        if v.get('k') in ('', w):
            v.pop('k', None)
        n['note'] += old != v
    p.write_text(dump(d, raw), encoding='utf-8')

    p = D / 'freq/conv_words_ja.json'
    raw = p.read_text(encoding='utf-8')
    d = json.loads(raw)
    keep = [w for w in d['words'] if w['word'] not in CONV_DROP]
    n['conv'] = len(d['words']) - len(keep)
    for w in keep:
        old = dict(w)
        if w['word'] in row:
            w['kana'], w['ko'] = row[w['word']]['kana'], row[w['word']]['ko']
        elif w['word'] in CONV:
            w['ko'] = CONV[w['word']]
        n['conv'] += old != w
    d['words'] = keep
    p.write_text(dump(d, raw), encoding='utf-8')

    # 시험대비 과정의 한자·낱말 칸: 같은 급수의 먼저 보일 읽기·고친 뜻으로
    by = {}
    for e in es:
        by.setdefault(e['surface'], []).append(e)
    p = D / 'jlpt/course.json'
    raw = p.read_text(encoding='utf-8')
    d = json.loads(raw)
    fixed = {**{(s, k): (s, v[0]) for (s, k), v in KANA.items()}}
    for lv in d:
        for ch in lv['chapters']:
            for g in ch.get('words', []):
                for w in g['w']:
                    s, k = fixed.get((w[0], w[1]), (w[0], w[1]))
                    pref = [e for e in by.get(s, []) if e['kana'] == PREF.get(s) and e['jlpt'] == lv['lv']]
                    hit = pref or [e for e in by.get(s, []) if e['kana'] == k and ((s, k) in KO or (s, k) == ('背', 'せ') or (s, k) != (w[0], w[1]))]
                    if hit and [hit[0]['kana'], hit[0]['ko']] != w[1:3]:
                        w[1:3] = [hit[0]['kana'], hit[0]['ko']]
                        n['course'] += 1
    p.write_text(dump(d, raw), encoding='utf-8')
    print(n)


if __name__ == '__main__':
    main()
