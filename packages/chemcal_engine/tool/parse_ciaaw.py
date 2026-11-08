"""Builds tool/ciaaw_atomic_weights.csv from saved CIAAW pages.

Inputs (saved from https://www.ciaaw.org/atomic-weights.htm and
https://www.ciaaw.org/abridged-atomic-weights.htm):
    python tool/parse_ciaaw.py STANDARD.html ABRIDGED.html
"""
import csv, html, io, re, sys


def text_of(path):
    s = io.open(path, encoding='utf-8', errors='replace').read()
    t = html.unescape(re.sub(r'<[^>]+>', ' ', s))
    return re.sub(r'\s+', ' ', t)


ROW = re.compile(r'(?<!\d)(\d{1,3}) ([A-Z][a-z]?) ([a-z]+) ')


def rows(text, start_marker):
    text = text[text.find(start_marker):]
    found = list(ROW.finditer(text))
    out, expected = {}, 1
    for i, m in enumerate(found):
        z = int(m.group(1))
        if z != expected:
            continue
        end = found[i + 1].start() if i + 1 < len(found) else len(text)
        out[z] = (m.group(2), m.group(3), text[m.end():end].strip())
        expected += 1
        if expected > 118:
            break
    return out


std = rows(text_of(sys.argv[1]), 'Standard Atomic Weights 20')
abr = rows(text_of(sys.argv[2]), 'Abridged Standard Atomic Weights 20')
assert len(std) == 118, len(std)
assert len(abr) == 118, len(abr)

w = csv.writer(io.open('tool/ciaaw_atomic_weights.csv', 'w', encoding='utf-8', newline=''))
w.writerow(['z', 'symbol', 'name', 'kind', 'value', 'uncertainty', 'low', 'high'])
for z in range(1, 119):
    sym, name, raw = std[z]
    raw = raw.replace(' ', '')
    interval = re.match(r'\[([\d.]+),([\d.]+)\]', raw)
    measured = re.match(r'([\d.]+)\((\d+)\)', raw)
    if interval:
        lo, hi = interval.groups()
        conv = re.match(r'([\d.]+)', abr[z][2].replace(' ', '')).group(1)
        w.writerow([z, sym, name, 'interval', conv, '', lo, hi])
    elif measured:
        value, digits = measured.groups()
        decimals = len(value.split('.')[1]) if '.' in value else 0
        u = int(digits) / 10 ** decimals
        w.writerow([z, sym, name, 'measured', value, repr(u), '', ''])
    else:
        w.writerow([z, sym, name, 'none', '', '', '', ''])
print('ok')
