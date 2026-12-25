#!/usr/bin/env python3
"""L0 문장마다 낱말 자리를 넣는다 — ja_l0_sentences.json 의 `w` = [[시작 글자, 글자 수, 낱말(기본형)], …]. 2026-12-26.

  ~/.venvs/ja/bin/python tools/freq/l0_words.py   # 문장을 더하거나 고치면 다시 돌린다

앱은 이 자리에만 그림·밑줄을 붙인다. 글자만 견주면 「薬はありますか」에 「はあ」 그림이 붙는다.
"""
import json
import re
from pathlib import Path

from janome.tokenizer import Tokenizer

D = Path(__file__).resolve().parents[2] / 'assets/data'
P = D / 'sentences/ja_l0_sentences.json'
KANJI = re.compile('[一-龥々]')
KANA = re.compile('[ァ-ヶ]')
SKIP = ('助詞', '助動詞', '記号', 'フィラー')


def words(tk, known, text):
    ts, p = [], 0
    for t in tk.tokenize(text):
        at = text.index(t.surface, p)
        p = at + len(t.surface)
        ts.append((at, t.surface, t.base_form, t.part_of_speech))
    out, i, gap = [], 0, -1
    while i < len(ts):
        if ts[i][3].startswith(SKIP):
            i += 1
            continue
        # 앞 말과 한 낱말인데 앞이 낱말표에 없으면 뒤 도막만 잡지 않는다(韓国語 → 語, チェックアウト → アウト)
        if i and gap == i and ts[i][3].startswith('名詞') and ts[i - 1][3].startswith('名詞'):
            gap = i + 1
            i += 1
            continue
        hit = None
        for j in range(min(len(ts), i + 6), i, -1):  # 이어 붙인 말이 낱말이면 긴 것부터(お願いします)
            if j - i > 1 and ts[j - 1][3].startswith(('助詞', '記号')):
                continue
            w = ''.join(t[1] for t in ts[i:j])
            b = ''.join(t[1] for t in ts[i:j - 1]) + ts[j - 1][2]
            verb = ts[j - 1][3].startswith(('動詞', '形容詞'))
            # 마지막 도막을 기본형으로(来 → 来る, 間に合っ → 間に合う)
            if verb and len(b) > 1 and b in known and (KANJI.search(b) or KANA.search(b)):
                hit = (b, len(w), j)
                break
            if verb and b != w:
                continue
            if len(w) > 1 and w in known or (len(w) == 1 and KANJI.match(w) and w in known):
                hit = (w, len(w), j)
                break
        if hit:
            out.append([ts[i][0], hit[1], hit[0]])
            i = hit[2]
        else:
            i += 1
            gap = i
    return out


def main():
    known = {e['surface'] for e in json.loads((D / 'words/words_jlpt.json').read_text(encoding='utf-8'))['entries']}
    raw = P.read_text(encoding='utf-8')
    d = json.loads(raw)
    tk, n = Tokenizer(), 0
    for s in d['sets']:
        for x in s['sentences']:
            x['w'] = words(tk, known, x['ja'])
            n += len(x['w'])
    for kw in ({}, {'separators': (',', ':')}, {'indent': 0}, {'indent': 1}, {'indent': 2}):
        if json.dumps(json.loads(raw), ensure_ascii=False, **kw) == raw.rstrip('\n'):
            break
    else:
        raise SystemExit('원래 파일 꼴을 모르겠음')
    P.write_text(json.dumps(d, ensure_ascii=False, **kw) + ('\n' if raw.endswith('\n') else ''), encoding='utf-8')
    print('낱말', n)


if __name__ == '__main__':
    main()
