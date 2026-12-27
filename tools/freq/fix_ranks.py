#!/usr/bin/env python3
"""낱말 자료의 회화 순위를 절벽 단어표(lang_ja_with_regions.csv)에 맞춘다 — 2026-12-25.

옛 표(2026-08)는 소리가 같은 문법어를 한자 낱말로 적어(ます→増す, た→田, てる→照る) 엉뚱한 낱말이 앞 순위에 있었다.
  python3 tools/freq/fix_ranks.py          # words_jlpt.json · kanji_index.json 을 고친다(여러 번 돌려도 같다)

- 표기가 표에 있으면 그 순위. 표에 가나로 있는 낱말(可愛い=かわいい)은 읽기가 3자 이상이고 같은 소리 낱말이 없을 때만 그 순위.
- 표에 없지만 옛 순위가 있던 낱말(お母さん)은 LATER + 옛 순위 — 차례에서 순위 있는 낱말 바로 뒤, 화면에는 번호를 보이지 않는다.
- 같은 소리 때문에 붙은 순위(읽기 2자 이하·표의 가나 낱말과 같은 소리·WRONG)는 뺀다. 낱말을 표에 새로 더할 때도 이 도구를 돌릴 것.
"""
import collections
import csv
import json
from pathlib import Path

D = Path(__file__).resolve().parents[2] / 'assets/data'
LATER = 10000
WRONG = {'老いる', '担う', '閉まる', '一同', '医院', '茣蓙', '積もる', '然う言う'}
NOT_KANA = {'杉', '生ける'}  # すぎ(過ぎ) · いける(行ける)
# 읽기가 여럿인 표기에서 회화의 읽기 — 나머지 줄은 LATER 를 더해 뒤로 보낸다(앱은 순위가 앞선 줄을 먼저 보인다)
PREF = dict(p.split(':') for p in (
    '毎月:まいつき 私:わたし 来る:くる 今日:きょう 日本:にほん 日本人:にほんじん 他:ほか 実:じつ 得る:える 時:とき 我:われ 分:ふん 船:ふね 番:ばん 屋:や 会:かい 夕:ゆう 指示:しじ 新:しん '
    '格好:かっこう 霊:れい 奴等:やつら 初:はつ 兵:へい 戦:せん 語:ご 無:む 台:だい 毎:まい 願:ねがい 何の:なんの 何にも:なんにも 兄さん:にいさん 俺ら:おれら '
    '私たち:わたしたち 私達:わたしたち １人:ひとり １日:いちにち 東京:とうきょう 本意:ほんい 抱く:だく 歪む:ゆがむ 反る:そる 執着:しゅうちゃく 手数:てすう '
    '羅:ら 驢:ろ 砲:ほう 槍:やり 厘:りん 御簾:みす 本當:ほんとう 辛い:つらい 塵:ちり 下る:くだる').split())


def main():
    N = {}
    for r in csv.DictReader(open(D / 'freq/lang_ja_with_regions.csv', encoding='utf-8-sig')):
        N.setdefault(r['word'], int(r['rank']))
    p = D / 'words/words_jlpt.json'
    raw = p.read_text(encoding='utf-8')
    d = json.loads(raw)
    same = collections.defaultdict(set)
    kana = collections.defaultdict(set)
    for e in d['entries']:
        same[e['kana']].add(e['surface'])
        kana[e['surface']].add(e['kana'])

    def rank(w, reads, old):
        if w in N:
            return N[w]
        while old and old > LATER:
            old -= LATER
        for k in reads:
            if k in N:
                return N[k] if len(k) >= 3 and len(same[k]) == 1 and w not in NOT_KANA else None
        if not old or w in WRONG or any(len(k) <= 2 for k in reads):
            return None
        return LATER + old

    for e in d['entries']:
        r = rank(e['surface'], {e['kana']}, e.get('rank'))
        if r is None:
            e.pop('rank', None)
        else:
            e['rank'] = r + (LATER if PREF.get(e['surface'], e['kana']) != e['kana'] else 0)
    p.write_text(dump(d, raw), encoding='utf-8')

    p = D / 'kanji/kanji_index.json'
    raw = p.read_text(encoding='utf-8')
    d = json.loads(raw)
    for k in d['entries']:
        for w in k['words']:
            w['rank'] = rank(w['word'], kana.get(w['word'], set()), w['rank'] if w['rank'] < 99999 else None) or 99999
        k['words'].sort(key=lambda w: w['rank'])
    p.write_text(dump(d, raw), encoding='utf-8')


def dump(d, raw):
    """원래 파일과 같은 꼴로."""
    end = '\n' if raw.endswith('\n') else ''
    src = json.loads(raw)
    for kw in ({'separators': (',', ':')}, {}, {'indent': 0}, {'indent': 1}, {'indent': 2}):
        if json.dumps(src, ensure_ascii=False, **kw) + end == raw:
            return json.dumps(d, ensure_ascii=False, **kw) + end
    raise SystemExit('원래 파일 꼴을 모르겠음')


if __name__ == '__main__':
    main()
