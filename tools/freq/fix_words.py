#!/usr/bin/env python3
"""낱말 자료의 틀린 읽기·뜻 바로잡기 — 2026-12-26(uk 목록 hints_run/flags_all/ja.tsv 를 하나씩 보고 맞는 것만).

  python3 tools/freq/fix_words.py && python3 tools/freq/fix_ranks.py   # 여러 번 돌려도 같다. fill_cliff_notes.py 뒤에 돌린다.

읽기가 여럿인 표기에서 먼저 보일 읽기는 fix_ranks.py 의 PREF, 카드에서 빼는 말은 lib/core/hidden_words.dart.
"""
import json
import re
from pathlib import Path

import exam_fix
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
    ('曲がる', 'まがる'): '돌다 · 구부러지다', ('剥がす', 'はがす'): '벗기다 · 떼다 · 뜯다', ('下がる', 'さがる'): '내려가다 · 떨어지다 · 물러나다', ('茶の間', 'ちゃのま'): '거실 (가족이 모이는 방)',
    ('草履', 'ぞうり'): '일본식 샌들 (기모노용)', ('弱', 'じゃく'): '~에 조금 못 미침', ('末期', 'まっき'): '말기 · 끝 무렵', ('～年', '～ねん'): '~년 (해)', ('～合わせ', '～あわせ'): '~ 모음 · ~ 맞춤',
    ('～味', '～み'): '~맛 · ~한 느낌', ('大部', 'たいぶ'): '대부분', ('寄せる', 'よせる'): '가까이 대다 · 모으다', ('対', 'たい'): '~ 대 ~ · ~에 대한', ('コンセント', 'コンセント'): '콘센트',
    # 회화에 나오는 흔한 뜻이 빠져 있던 것(칩 검수)
    ('かける', 'かける'): '(전화를) 걸다 · 앉다 · 뿌리다 · (시간을) 들이다',
    ('だって', 'だって'): '~인데/라도 · 하지만 · 왜냐하면',
    ('あれ', 'あれ'): '저것 · 어? (놀랄 때)',
    ('返す', 'かえす'): '돌려주다 · 갚다 · 뒤집다',
    ('ついてる', 'ついてる'): '붙어 있다 · 운이 좋다',
    ('乙', 'おつ'): '을 (두 번째) · 수고 (인터넷 말)',
    ('草', 'くさ'): '풀 · ㅋㅋ (인터넷 말)',
    ('疲れ', 'つかれ'): '피로 · 수고했어 (인사)',
    ('ええ', 'ええ'): '네 · 그래 · 좋다 (간사이 말)',
    ('噛む', 'かむ'): '물다 · 씹다 · 말이 꼬이다',
    ('引く', 'ひく'): '끌다 · 당기다 · 빼다 · (선을) 긋다',
    ('上がる', 'あがる'): '올라가다 · (목욕을 마치고) 나오다',
    ('めちゃくちゃ', 'めちゃくちゃ'): '엉망진창 · 엄청 · 매우',
    ('出会う', 'であう'): '만나다 (우연히)', ('～日', '～にち'): '~일 (날짜·날수)', ('～日', '～か'): '~일 (날짜·날수)', ('～間', '～かん'): '~간 (사이·동안)', ('大物', 'おおもの'): '거물 · 큰 것 (대어)',
    ('～月', '～がつ'): '~월 (달 이름)', ('～目', '～め'): '~번째', ('～手', '～しゅ'): '~하는 사람 · ~수', ('～月', '～つき'): '~달 (개월 수)', ('女～', 'じょ～'): '여~ · 여자 ~', ('～女', '～じょ'): '~녀 · ~째 딸', ('～前', '～まえ'): '~ 앞 · ~ 전', ('～前', '～ぜん'): '~ 이전', ('今～', 'こん～'): '이번 ~', ('前～', 'ぜん～'): '전 ~ · 이전 ~',
}
EN = {('目下', 'めした'): 'subordinate, one\'s junior', ('畜生', 'ちくしょう'): 'beast, animal', ('実', 'じつ'): 'truth, reality', ('俺', 'おれ'): 'I, me (casual, male)',
      ('また', 'また'): 'again; also',
      ('方', 'かた'): 'person (polite); way of doing',
      ('より', 'より'): 'than; from',
      ('いただく', 'いただく'): 'to receive (humble); to eat, to drink (humble)',
      ('差す', 'さす'): 'to open (an umbrella); to shine in (light)',
      ('伯父さん', 'おじさん'): 'uncle, middle-aged man',
      ('人文科学', 'じんぶんかがく'): 'humanities',
      ('明明後日', 'しあさって'): 'three days from now',
      ('統計', 'とうけい'): 'statistics',
      ('潜る', 'もぐる'): 'to dive; to get under, to hide in',
      ('重量', 'じゅうりょう'): 'weight',
      ('錆', 'さび'): 'rust',
      ('隔てる', 'へだてる'): 'to separate, to keep apart',
      ('締め切る', 'しめきる'): 'to close (applications); to shut tightly',
      ('草履', 'ぞうり'): 'zori (sandals worn with kimono)',
      ('～きる', '～きる'): 'to do completely, to finish doing',
      ('ポーズ', 'ポーズ'): 'pose',
      ('イエス', 'イエス'): 'yes; Jesus',
      ('内蔵', 'ないぞう'): 'built-in, internal',
      ('冷やかす', 'ひやかす'): 'to tease, to make fun of; to window-shop',
      ('出演', 'しゅつえん'): 'appearance (on stage, on TV)',
      ('出直し', 'でなおし'): 'fresh start',
      ('努めて', 'つとめて'): 'as much as one can, making an effort',
      ('不審', 'ふしん'): 'suspicion, doubt',
      ('乳', 'ちち'): 'milk, breast',
      ('予言', 'よげん'): 'prediction, prophecy',
      ('倍率', 'ばいりつ'): 'magnification; competition rate',
      ('大部', 'たいぶ'): 'most part',
      ('口吟む', 'くちずさむ'): 'to hum, to sing to oneself',
      ('感度', 'かんど'): 'sensitivity',
      ('押し寄せる', 'おしよせる'): 'to surge, to rush in',
      ('寛容', 'かんよう'): 'tolerance, generosity',
      ('導く', 'みちびく'): 'to guide, to lead',
      ('干し物', 'ほしもの'): 'washing hung out to dry; dried things',
      ('庇う', 'かばう'): 'to protect, to cover up for (someone)',
      ('延べ', 'のべ'): 'total, cumulative',
      ('弱', 'じゃく'): 'a little under ~',
      ('徹する', 'てっする'): 'to devote oneself to, to stick to; to do all through (the night)',
      ('控除', 'こうじょ'): 'deduction',
      ('末期', 'まっき'): 'final stage, last years',
      ('中学校', 'ちゅうがっこう'): 'junior high school',
      ('～人', '～じん'): 'person from ~ (nationality, origin)',
      ('～年', '～ねん'): 'year ~; ~ years',
      ('おいでになる', 'おいでになる'): '(honorific) to come, to go, to be',
      ('言付け', 'ことづけ'): 'message (left with someone)',
      ('細やか', 'こまやか'): 'attentive, tender, warm',
      ('給う', 'たまう'): 'to grant, to give (honorific)',
      ('緩やか', 'ゆるやか'): 'gentle, gradual; lenient',
      ('茶の間', 'ちゃのま'): 'family living room (Japanese style)',
      ('～合わせ', '～あわせ'): 'assortment of ~, ~ matching',
      ('～味', '～み'): '~ taste; touch of ~',
      ('辞典', 'じてん'): 'dictionary',
      ('湧く', 'わく'): 'to gush out, to well up',
      ('交ぜる', 'まぜる'): 'to mix, to blend',
      ('カード', 'カード'): 'card',
      ('グランド', 'グランド'): 'playground, sports ground',
      ('トン', 'トン'): 'ton (1,000 kg)',
      ('偶', 'たま'): 'occasionally, rarely',
      ('末', 'すえ'): 'the end of',
      ('棟', 'とう'): 'counter for buildings; building, wing',
      ('寄せる', 'よせる'): 'to bring near; to gather',
      ('対', 'たい'): 'versus; toward, against',
      ('盛り', 'さかり'): 'peak, prime, height',
      ('お帰り', 'おかえり'): 'welcome home; return',
      ('郡', 'ぐん'): 'county, district',
      ('一昨昨日', 'さきおととい'): 'three days ago',
      ('ご苦労様', 'ごくろうさま'): 'thank you for your hard work',
      ('しょうがない', 'しょうがない'): "it can't be helped",
      ('だいいち', 'だいいち'): 'first of all, above all',
      ('コレクション', 'コレクション'): 'collection',
      ('コンセント', 'コンセント'): 'power outlet',
      ('度', 'たび'): 'each time; times',
      ('下す', 'くだす'): 'to hand down (an order, a ruling); to have diarrhea',
      ('かける', 'かける'): 'to make (a call); to sit; to sprinkle; to spend (time)',
      ('だって', 'だって'): 'even, too; but; because',
      ('あれ', 'あれ'): 'that (over there); huh? (surprise)',
      ('返す', 'かえす'): 'to return, to give back; to flip over',
      ('ついてる', 'ついてる'): 'to be attached; to be lucky',
      ('乙', 'おつ'): 'second, B; good job, thanks (net slang)',
      ('草', 'くさ'): 'grass; lol (net slang)',
      ('疲れ', 'つかれ'): 'tiredness; good work (greeting)',
      ('ええ', 'ええ'): 'yes; good, fine (Kansai)',
      ('噛む', 'かむ'): 'to bite, to chew; to stumble over words',
      ('引く', 'ひく'): 'to pull, to draw; to subtract; to draw (a line)',
      ('上がる', 'あがる'): 'to go up, to rise; to get out (of the bath)',
      ('めちゃくちゃ', 'めちゃくちゃ'): 'messy, absurd; extremely',
      ('大物', 'おおもの'): 'big shot, leading figure; big catch',
      ('お前', 'おまえ'): 'you (casual, rough)', ('背', 'せ'): 'back; height, stature', ('分', 'ぶん'): 'part, portion, share'}
for _k, _v in json.loads((Path(__file__).parent / 'en_fix.json').read_text(encoding='utf-8')).items():  # 영어 검수(12-26)에서 고친 것
    EN.setdefault(tuple(_k.split('|')), _v)
KANA = {('～増し', '～増し'): ('～まし', [['～', None], ['増', 'ま'], ['し', None]]), ('擦る', 'こ'): ('こする', [['擦', 'こす'], ['る', None]]), ('擦る', 'か'): ('かする', [['擦', 'かす'], ['る', None]]), ('背', 'せい'): ('せ', [['背', 'せ']])}
DROP = {('奴等', 'めら'), ('汝', 'うぬ')}
NEW = [{'surface': '下す', 'kana': 'くだす', 'jlpt': None, 'en': 'to hand down (an order, a ruling); to have diarrhea', 'ko': '(명령·판결을) 내리다 · 설사하다', 'src': 'corpus', 'id': 8933, 'segs': [['下', 'くだ'], ['す', None]]},
       {'surface': '分', 'kana': 'ふん', 'jlpt': None, 'en': 'minute(s)', 'ko': '~분 (시간)', 'rank': 258, 'src': 'corpus', 'id': 8932, 'segs': [['分', 'ふん']]}]
# 옛 표기 → 요즘 표준 표기 (표기, 읽기) → (새 표기, 새 읽기, 자리) — 2026-12-26 uk 목록 wordfix2/ja.tsv
RENAME = {
    ('ラジオカセ', 'ラジオカセ'): ('ラジカセ', 'ラジカセ', None), ('傾らか', 'なだらか'): ('なだらか', 'なだらか', None), ('卒直', 'そっちょく'): ('率直', 'そっちょく', '率:そっ 直:ちょく'),
    ('引受る', 'ひきうける'): ('引き受ける', 'ひきうける', '引:ひ き 受:う ける'), ('田ぼ', 'たんぼ'): ('田んぼ', 'たんぼ', '田:た んぼ'), ('摩する', 'さする'): ('摩る', 'さする', '摩:さす る'),
    ('副', 'とりわけ'): ('とりわけ', 'とりわけ', None), ('イェス', 'イェス'): ('イエス', 'イエス', None), ('切替', 'きりかえ'): ('切り替え', 'きりかえ', '切:き り 替:か え'),
    ('前売', 'まえうり'): ('前売り', 'まえうり', '前:まえ 売:う り'), ('割当', 'わりあて'): ('割り当て', 'わりあて', '割:わ り 当:あ て'), ('割込む', 'わりこむ'): ('割り込む', 'わりこむ', '割:わ り 込:こ む'),
    ('交す', 'かわす'): ('交わす', 'かわす', '交:か わす'), ('仕上', 'しあげ'): ('仕上げ', 'しあげ', '仕:し 上:あ げ'), ('仕掛', 'しかけ'): ('仕掛け', 'しかけ', '仕:し 掛:か け'),
    ('仕組', 'しくみ'): ('仕組み', 'しくみ', '仕:し 組:く み'), ('継目', 'つぎめ'): ('継ぎ目', 'つぎめ', '継:つ ぎ 目:め'), ('落葉', 'おちば'): ('落ち葉', 'おちば', '落:お ち 葉:ば'),
    ('蒸溜', 'じょうりゅう'): ('蒸留', 'じょうりゅう', '蒸:じょう 留:りゅう'), ('馴々しい', 'なれなれしい'): ('馴れ馴れしい', 'なれなれしい', '馴:な れ 馴:な れしい'),
    ('賭', 'かけ'): ('賭け', 'かけ', '賭:か け'), ('軒並', 'のきなみ'): ('軒並み', 'のきなみ', '軒:のき 並:な み'), ('雛祭', 'ひなまつり'): ('雛祭り', 'ひなまつり', '雛:ひな 祭:まつ り'),
    ('真中', 'まんなか'): ('真ん中', 'まんなか', '真:ま ん 中:なか'), ('答', 'こたえ'): ('答え', 'こたえ', '答:こた え'), ('下す', 'おろす'): ('下ろす', 'おろす', '下:お ろす'),
    ('当り', 'あたり'): ('当たり', 'あたり', '当:あ たり'), ('タイア', 'タイア'): ('タイヤ', 'タイヤ', None), ('レクリェーション', 'レクリェーション'): ('レクリエーション', 'レクリエーション', None),
    ('～合せ', '～あわせ'): ('～合わせ', '～あわせ', '～ 合:あ わせ'),
}
# 표준 표기가 이미 단어장에 있는 것 — 옛 표기를 빼고 급수만 넘긴다(쉬운 급수 쪽)
MERGE = {
    ('曲る', 'まがる'): ('曲がる', 'まがる'), ('終る', 'おわる'): ('終わる', 'おわる'), ('剥す', 'はがす'): ('剥がす', 'はがす'), ('伯父', 'おじさん'): ('伯父さん', 'おじさん'),
    ('堅', 'かたい'): ('堅い', 'かたい'), ('硬', 'かたい'): ('硬い', 'かたい'), ('下る', 'さがる'): ('下がる', 'さがる'), ('楽む', 'たのしむ'): ('楽しむ', 'たのしむ'), ('落す', 'おとす'): ('落とす', 'おとす'),
    ('落る', 'おちる'): ('落ちる', 'おちる'), ('反る', 'かえる'): ('反る', 'そる'), ('清む', 'すむ'): ('澄む', 'すむ'), ('〜式', '～しき'): ('～式', '～しき'), ('会', 'え'): ('会', 'かい'),
}

for _a, _b in ((KO, exam_fix.KO), (EN, exam_fix.EN), (KANA, exam_fix.KANA), (RENAME, exam_fix.RENAME), (MERGE, exam_fix.MERGE)):  # 급수 낱말 넷째 회(12-27)
    _a.update(_b)


def segs(t):
    return t and [[x.split(':')[0], x.split(':')[1] if ':' in x else None] for x in t.split()]

# 절벽 단어 메모: 낱말 → (읽기 — 가나 낱말은 '', 새 뜻 또는 None)
GUY = {'あいつ': '저 녀석 · 그 녀석', 'アイツ': '저 녀석 · 그 녀석', 'こいつ': '이 녀석', 'コイツ': '이 녀석', 'そいつ': '그 녀석'}
NOTE = {'合': ('ごう', '합 · 홉 (단위)'), '名': ('めい', '~명 (사람을 세는 단위)'), '的': ('てき', ''), 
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
    at = {(e['surface'], e['kana']): e for e in es}
    for old, to in MERGE.items():
        if old in at:
            jl = [x for x in (at[old]['jlpt'], at[to]['jlpt']) if x]
            at[to]['jlpt'] = max(jl) if jl else None
    es = [e for e in es if (e['surface'], e['kana']) not in MERGE]
    n['drop'] = len(d['entries']) - len(es)
    for e in es:
        if (e['surface'], e['kana']) in RENAME:
            e['surface'], e['kana'], sg = RENAME[e['surface'], e['kana']]
            e['segs'] = segs(sg)
            n['kana'] += 1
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
    kos, lvl, seen = {(e['surface'], e['kana']): e['ko'] for e in es}, {(e['surface'], e['kana']): e['jlpt'] for e in es}, set()
    for lv in d:
        for ch in lv['chapters']:
            for g in ch.get('words', []):
                keep = []
                for w in g['w']:  # 옛 표기는 표준 표기로, 다른 급수로 옮겨 간 낱말은 뺀다
                    to = RENAME.get((w[0], w[1])) or MERGE.get((w[0], w[1])) or w
                    if to is not w:
                        n['course'] += 1
                    if (to[0], to[1]) in {(x, y) for x, y in MERGE.values()} and (lvl[to[0], to[1]] != lv['lv'] or (lv['lv'], to[0], to[1]) in seen):
                        n['course'] += to is w
                        continue
                    seen.add((lv['lv'], to[0], to[1]))
                    at = (to[0], to[1] or to[0])  # 가나 낱말은 과정 자료의 읽기 칸이 비어 있다
                    ko = kos.get(at, w[2])
                    if ko != w[2] and (at in KO or to is not w):
                        n['course'] += 1
                        w[2] = ko
                    w[0], w[1] = to[0], to[1]
                    keep.append(w)
                g['w'] = keep
                for w in g['w']:
                    s, k = fixed.get((w[0], w[1]), (w[0], w[1]))
                    pref = [e for e in by.get(s, []) if e['kana'] == PREF.get(s) and e['jlpt'] == lv['lv']]
                    hit = pref or [e for e in by.get(s, []) if e['kana'] == k and ((s, k) in KO or (s, k) == ('背', 'せ') or (s, k) != (w[0], w[1]))]
                    if hit and [hit[0]['kana'], hit[0]['ko']] != w[1:3]:
                        w[1:3] = [hit[0]['kana'], hit[0]['ko']]
                        n['course'] += 1
    for lv in d:
        for ch in lv['chapters']:
            if 'words' in ch:
                ch['words'] = [g for g in ch['words'] if g['w']]
    p.write_text(dump(d, raw), encoding='utf-8')

    # 외래어 목록·한자 예시 낱말의 옛 표기
    names = {a: b[0] for (a, _), b in RENAME.items() if a in ('イェス', 'タイア', 'ラジオカセ', 'レクリェーション', '摩する', 'ティシュペーパー')}
    p = D / 'vocab/gairaigo.json'
    raw = p.read_text(encoding='utf-8')
    d = json.loads(raw)
    for b in d['branches']:
        for w in b['words']:
            w['ja'] = names.get(w['ja'], w['ja'])
    p.write_text(dump(d, raw), encoding='utf-8')
    p = D / 'kanji/kanji_index.json'
    raw = p.read_text(encoding='utf-8')
    d = json.loads(raw)
    for k in d['entries']:
        for w in k['words']:
            w['word'] = names.get(w['word'], w['word'])
    p.write_text(dump(d, raw), encoding='utf-8')
    print(n)


if __name__ == '__main__':
    main()
