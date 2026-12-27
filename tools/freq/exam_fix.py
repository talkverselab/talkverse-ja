#!/usr/bin/env python3
"""급수 낱말 고침 자료(uk 목록 flags_exam/ja_review.tsv, 2026-12-27) — fix_words.py 가 읽는다.

  python3 tools/freq/exam_fix.py   # 뜻이 바뀐 낱말의 20개 언어 번역을 data/i18n/content_tr 에 적는다(여러 번 돌려도 같다)
"""
import json
from pathlib import Path

KO = {
    ('移る', 'うつる'): '옮겨 가다 · 이동하다 · 옮다', ('湧く', 'わく'): '(물이) 솟다 · (감정이) 솟아나다', ('～おしまい', '～おしまい'): '끝 · 마지막',
    ('労力', 'ろうりょく'): '수고 · 품 · 노동력', ('悩ましい', 'なやましい'): '고민스럽다 · 괴롭다', ('霰', 'あられ'): '싸라기눈', ('鞠', 'まり'): '공 (옛 놀이용)',
    ('～心', '～しん'): '~심 (마음)', ('謹む', 'つつしむ'): '삼가다 · 공손히 하다',
    # 사용자 결정(12-27): 뜻만 다듬기 · 「마음속」으로 · 유흥업 뜻 지우기 (畜生 는 그대로)
    ('セックス', 'セックス'): '성 · 성별', ('心中', 'しんちゅう'): '마음속 · 심중', ('風俗', 'ふうぞく'): '풍속 · 풍습',
}
EN = {
    ('移る', 'うつる'): 'to move, to transfer; to shift; to spread (a cold)', ('習慣', 'しゅうかん'): 'habit; custom', ('～ちゃん', '～ちゃん'): '-chan (affectionate suffix for names)',
    ('しまった', 'しまった'): 'Oh no!, Oops!', ('パス', 'パス'): 'pass (exam, ball); travel pass', ('住宅', 'じゅうたく'): 'housing, residence', ('余裕', 'よゆう'): 'room to spare, leeway (time, money, mind)',
    ('判', 'はん'): 'size (of paper or books); seal, stamp', ('夢中', 'むちゅう'): 'absorbed in, engrossed, crazy about', ('酌む', 'くむ'): 'to pour (sake); to take into consideration',
    ('おかげさまで', 'おかげさまで'): 'thanks to you; fortunately', ('さす', 'さす'): 'to put up (an umbrella); to stab, to prick; to point at', ('水着', 'みずぎ'): 'swimsuit, bathing suit',
    ('西暦', 'せいれき'): 'Western calendar year, Common Era (CE/AD)', ('～おしまい', '～おしまい'): 'end', ('さも', 'さも'): 'as if, truly (looking as though)', ('やけに', 'やけに'): 'awfully, unusually, strangely',
    ('ブル', 'ブル'): 'bulldozer (short form); bull', ('人影', 'ひとかげ'): "person's shadow; figure, sign of a person", ('人目', 'ひとめ'): 'public gaze, public notice',
    ('悩ましい', 'なやましい'): 'troubling, worrying, hard to decide', ('悩ます', 'なやます'): 'to trouble, to bother, to torment', ('愛想', 'あいそ'): 'friendliness, amiability; hospitality',
    ('期末', 'きまつ'): 'end of term, end of a period', ('未開', 'みかい'): 'undeveloped, uncivilized; unexplored', ('母国', 'ぼこく'): "one's home country, mother country",
    ('比重', 'ひじゅう'): 'relative importance, weight; specific gravity', ('海峡', 'かいきょう'): 'strait', ('脚本', 'きゃくほん'): 'script, screenplay', ('記述', 'きじゅつ'): 'description, account',
    ('設定', 'せってい'): 'setting, setup', ('設置', 'せっち'): 'installation, setting up', ('許容', 'きょよう'): 'tolerance, allowance', ('謹む', 'つつしむ'): 'to be respectful, to act humbly',
    ('身の上', 'みのうえ'): "one's circumstances, one's lot in life; personal history", ('違える', 'ちがえる'): 'to make different, to change; to mistake', ('霰', 'あられ'): 'snow pellets, small hail',
    ('面会', 'めんかい'): 'visit, meeting (face to face)', ('鞠', 'まり'): 'ball (for traditional games)', ('頻繁', 'ひんぱん'): 'frequent', ('～心', '～しん'): 'sense of ~, ~ heart, ~ mind',
    ('セックス', 'セックス'): 'sex, gender', ('心中', 'しんちゅう'): "one's heart, inner feelings", ('風俗', 'ふうぞく'): 'manners, customs',
}
KANA = {('愛想', 'あいそう'): ('あいそ', [['愛', 'あい'], ['想', 'そ']]), ('心中', 'しんじゅう'): ('しんちゅう', [['心', 'しん'], ['中', 'ちゅう']])}
RENAME = {
    ('一月', 'ひとつき'): ('ひと月', 'ひとつき', 'ひと 月:つき'), ('陽射', 'ひざし'): ('日差し', 'ひざし', '日:ひ 差:ざ し'), ('ティシュペーパー', 'ティシュペーパー'): ('ティッシュペーパー', 'ティッシュペーパー', None),
    ('兆', 'きざし'): ('兆し', 'きざし', '兆:きざ し'), ('月並', 'つきなみ'): ('月並み', 'つきなみ', '月:つき 並:な み'), ('箇条書', 'かじょうがき'): ('箇条書き', 'かじょうがき', '箇:か 条:じょう 書:が き'),
    ('生ける, 活ける', 'いける'): ('生ける', 'いける', '生:い ける'),
}
MERGE = {('塵', 'ごみ'): ('ごみ', 'ごみ'), ('清ます', 'すます'): ('澄ます', 'すます')}

LANGS = 'de es fil fr hi id it kk km lo mn ms my nl pt th uz vi zh-Hant'.split()
# 새 뜻 → 언어별 번역(LANGS 차례)
TR = {
    '싸라기눈': 'Graupel|granizo menudo|maliliit na butil ng yelo|grésil|बर्फ़ के छोटे कण|butiran salju|neve tonda|түйіршік қар|ព្រិលគ្រាប់តូចៗ|ຫິມະເມັດນ້ອຍ|ширхэглэсэн цас|butiran salji|နှင်းစေ့|korrelhagel|granizo miúdo|เม็ดหิมะเล็ก|mayda do‘l|mưa đá nhỏ|霰 (小冰粒)',
    '공 (옛 놀이용)': 'Ball (für alte Spiele)|pelota (de juegos tradicionales)|bola (sa sinaunang laro)|balle (de jeux anciens)|गेंद (पुराने खेलों की)|bola (permainan tradisional)|palla (per giochi antichi)|доп (ескі ойындарға арналған)|បាល់ (សម្រាប់ល្បែងបុរាណ)|ບານ (ສຳລັບການຫຼິ້ນສະໄໝກ່ອນ)|бөмбөг (эртний тоглоомын)|bola (permainan tradisional)|ဘောလုံး (ရှေးကစားနည်းသုံး)|bal (voor oude spelen)|bola (de jogos antigos)|ลูกบอล (ของเล่นโบราณ)|to‘p (qadimiy o‘yinlar uchun)|quả bóng (trò chơi xưa)|球 (古代遊戲用)',
    '~심 (마음)': '~sinn · ~gefühl|sentido de ~ · espíritu de ~|diwa ng ~ · damdamin ng ~|esprit de ~ · sens de ~|~ की भावना|rasa ~ · jiwa ~|senso di ~ · spirito di ~|~ сезімі|ចិត្ត ~|ໃຈ ~ · ຄວາມຮູ້ສຶກ ~|~ сэтгэл|rasa ~ · semangat ~|~ စိတ်|~zin · ~gevoel|espírito de ~ · senso de ~|ใจ ~ · ความรู้สึก ~|~ hissi · ~ tuyg‘usi|lòng ~ · tinh thần ~|～心',
    '삼가다 · 공손히 하다': 'ehrerbietig sein · sich zurückhalten|actuar con respeto · contenerse|magpakumbaba · maging magalang|agir avec respect · se retenir|आदर से पेश आना · संयम रखना|bersikap hormat · menahan diri|agire con rispetto · trattenersi|ізет көрсету · өзін ұстау|គោរព · សុភាពរាបសា|ເຄົາລົບ · ສຸພາບນອບນ້ອມ|хүндэтгэлтэй байх · биеэ барих|bersikap hormat · menahan diri|ရိုသေသည် · ချင့်ချိန်သည်|eerbiedig zijn · zich inhouden|agir com respeito · conter-se|สำรวม · นอบน้อม|hurmat bilan tutmoq · tiyilmoq|kính cẩn · giữ ý|恭謹 · 謹慎',
    '성 · 성별': 'Geschlecht|sexo · género|kasarian|sexe · genre|लिंग|jenis kelamin|sesso · genere|жыныс|ភេទ|ເພດ|хүйс|jantina|လိင် · ကျားမ|geslacht|sexo · gênero|เพศ|jins|giới tính|性 · 性別',
    '마음속 · 심중': 'im Herzen · innere Gefühle|en el corazón · sentimientos íntimos|nasa loob ng puso · saloobin|au fond du cœur · sentiments intimes|मन में · मन की बात|dalam hati · isi hati|nel cuore · sentimenti intimi|көңіл түкпірі · ішкі сезім|ក្នុងចិត្ត|ໃນໃຈ · ຄວາມໃນໃຈ|сэтгэл дотор · дотоод сэтгэл|dalam hati · isi hati|စိတ်ထဲ · ရင်တွင်းခံစားချက်|in het hart · innerlijke gevoelens|no coração · sentimentos íntimos|ในใจ · ความในใจ|ko‘ngil · ichki his|trong lòng · nỗi lòng|心中 · 內心',
    '풍속 · 풍습': 'Sitten · Gebräuche|costumbres · usos|kaugalian · gawi|mœurs · coutumes|रीति-रिवाज|adat kebiasaan · tata cara|usanze · costumi|әдет-ғұрып · салт-дәстүр|ទំនៀមទម្លាប់ · ប្រពៃណី|ຮີດຄອງປະເພນີ|заншил|adat resam · kebiasaan|ဓလေ့ထုံးစံ|gebruiken · zeden|costumes · hábitos|ขนบธรรมเนียม · ประเพณี|urf-odat|phong tục · tập quán|風俗 · 習俗',
}
FIX = {('kk', '허용'): 'рұқсат ету · жол беру'}  # 틀린 영어 뜻(pardon)을 따라간 번역
# 옛 뜻의 번역에서 그대로 옮기거나 한 토막을 뺀다: 새 뜻 → (옛 뜻, 뺄 자리)
FROM = {'옮겨 가다 · 이동하다 · 옮다': ('옮기다 · 이동하다 · 옮다', None), '수고 · 품 · 노동력': ('노력 · 수고 · 노동력', None), '(물이) 솟다 · (감정이) 솟아나다': ('(물이) 솟다 · 끓다 · (감정이) 솟아나다', 1)}
NAYAMU = 'quälend · bedrückend|angustioso · preocupante|nakakabagabag · nakakaabala|tourmentant · soucieux|कष्टदायक · चिंताजनक|menyusahkan · membingungkan|tormentoso · problematico|азапты · уайымды|គួរឲ្យព្រួយបារម្ភ · ពិបាកចិត្ត|ລຳບາກໃຈ · ຫຍຸ້ງໃຈ|зовлонтой · түвэгтэй|menyusahkan · merisaukan|စိတ်ဆင်းရဲစရာကောင်းသည် · စိတ်ပူပန်စရာကောင်းသည်|kwellend · bezwarend|angustiante · perturbador|ทุกข์ใจ · กลุ้มใจ|qiynaydigan · tashvishli|day dứt · phiền não|苦惱 · 煩惱'
TR['고민스럽다 · 괴롭다'] = NAYAMU


def main():
    root = Path(__file__).resolve().parents[2]
    kos = {(e['surface'], e['kana']): e['ko'] for e in json.loads((root / 'assets/data/words/words_jlpt.json').read_text(encoding='utf-8'))['entries']}
    for i, l in enumerate(['en'] + LANGS):
        d = root / 'data/i18n/content_tr' / l
        where = {}
        for p in sorted(d.glob('*.json')):
            for k in json.loads(p.read_text(encoding='utf-8')):
                where[k] = p.name
        new = {}
        if l == 'en':
            for k, v in EN.items():
                if kos[k] not in ('끝 · 마지막', '~짱', '설치'):  # 다른 낱말과 함께 쓰는 알맞은 번역이 이미 있다
                    new[kos[k]] = v
            new['수고 · 품 · 노동력'] = 'labor, effort, trouble'
            new['(물이) 솟다 · (감정이) 솟아나다'] = 'to gush out, to well up'
        else:
            for ko, t in TR.items():
                v = t.split('|')
                assert len(v) == len(LANGS), ko
                new[ko] = v[i - 1]
            words = json.loads((d / 'words.json').read_text(encoding='utf-8'))
            for ko, (old, cut) in FROM.items():
                parts = words[old].split(' · ')
                if cut is not None:
                    assert len(parts) == 3, (l, words[old])
                    parts.pop(cut)
                new[ko] = ' · '.join(parts)
            new.update({k: v for (x, k), v in FIX.items() if x == l})
        n = 0
        for f in {where.get(k, 'words.json') for k in new}:
            p = d / f
            raw = p.read_text(encoding='utf-8')
            j = json.loads(raw)
            for k, v in new.items():
                if where.get(k, 'words.json') == f and j.get(k) != v:
                    j[k] = v
                    n += 1
            from fix_ranks import dump
            p.write_text(dump(j, raw), encoding='utf-8')
        print(l, n, end=' ')
    print()


if __name__ == '__main__':
    main()
