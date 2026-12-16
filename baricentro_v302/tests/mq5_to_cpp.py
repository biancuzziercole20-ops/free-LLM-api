#!/usr/bin/env python3
"""Traduce un sorgente .mq5 in C++ per una VERIFICA SINTATTICA E DI TIPO con g++ -fsyntax-only.

Non sostituisce MetaEditor: serve a trovare identificatori non dichiarati, firme sbagliate,
uso prima della dichiarazione e conversioni implicite numero->stringa (lo stub di string le vieta).
L'API MT5 e' dichiarata (senza implementazione) in shim/mt5_full.h.

Uso: python3 mq5_to_cpp.py <sorgente.mq5> <uscita.cpp> [--sim]
  --sim: gli input diventano variabili globali modificabili (il pilota dei test le imposta prima di OnInit)
Trasformazioni (solo sintattiche, nessun cambio di logica):
  - #property, 'input group' rimossi; 'input T x' -> 'const T x'
  - letterali stringa "..." -> S("...") (in MQL5 "a"+"b" e' lecito, in C++ no)
  - D'AAAA.MM.GG' -> costante datetime
  - array dinamici: 'T a[]' (variabili) -> MArr<T> a ; parametri 'T &a[]' -> MArr<T> &a
"""
import re
import sys


def tokenize_literals(src):
    """Avvolge i letterali stringa in S(...); salta commenti e letterali carattere."""
    out = []
    i, n = 0, len(src)
    while i < n:
        c = src[i]
        if src.startswith('//', i):
            j = src.find('\n', i)
            j = n if j < 0 else j
            out.append(src[i:j]); i = j; continue
        if src.startswith('/*', i):
            j = src.find('*/', i + 2)
            j = n if j < 0 else j + 2
            out.append(src[i:j]); i = j; continue
        if c == "'":
            j = i + 1
            while j < n and src[j] != "'":
                j += 2 if src[j] == '\\' else 1
            out.append(src[i:j + 1]); i = j + 1; continue
        if c == '"':
            j = i + 1
            while j < n and src[j] != '"':
                j += 2 if src[j] == '\\' else 1
            lit = src[i:j + 1]
            # direttive del preprocessore che richiedono letterali nudi
            line_start = src.rfind('\n', 0, i) + 1
            if src[line_start:i].lstrip().startswith('#include'):
                out.append(lit)
            else:
                out.append('S(' + lit + ')')
            i = j + 1; continue
        out.append(c); i += 1
    return ''.join(out)


KW_NOT_FUNC = ('struct', 'class', 'enum', 'union', 'typedef', '#')


def strip_code(text):
    """Copia del testo con commenti, stringhe e char literal sostituiti da spazi (stesse posizioni)."""
    out = list(text)
    i, n = 0, len(text)
    while i < n:
        if text.startswith('//', i):
            j = text.find('\n', i); j = n if j < 0 else j
            for k in range(i, j): out[k] = ' '
            i = j; continue
        if text.startswith('/*', i):
            j = text.find('*/', i + 2); j = n if j < 0 else j + 2
            for k in range(i, j):
                if out[k] != '\n': out[k] = ' '
            i = j; continue
        c = text[i]
        if c in '"\'':
            j = i + 1
            while j < n and text[j] != c:
                j += 2 if text[j] == '\\' else 1
            for k in range(i + 1, min(j, n)): out[k] = ' '
            i = j + 1; continue
        if c == '#' and (i == 0 or text.rfind('\n', 0, i) + 1 == i or text[text.rfind('\n', 0, i) + 1:i].strip() == ''):
            j = text.find('\n', i); j = n if j < 0 else j
            for k in range(i, j): out[k] = ' '
            i = j; continue
        i += 1
    return ''.join(out)


def split_params(ps):
    parts, depth, cur = [], 0, ''
    for ch in ps:
        if ch in '(<[': depth += 1
        if ch in ')>]': depth -= 1
        if ch == ',' and depth == 0:
            parts.append(cur); cur = ''
        else:
            cur += ch
    if cur.strip(): parts.append(cur)
    return parts


def strip_defaults(ps):
    return ','.join(re.sub(r'=.*$', '', x, flags=re.S) for x in split_params(ps))


def add_prototypes(text):
    """MQL5 risolve le funzioni globali anche se definite piu' avanti: in C++ servono i prototipi.
    Per ogni funzione usata prima della definizione si inserisce un prototipo (con i valori di
    default) prima dell'elemento di primo livello che la usa; dalla definizione si tolgono i default."""
    code = strip_code(text)
    n = len(code)
    items = []          # (start, end, head_start, head_end) elementi di primo livello
    funcs = []          # (name, ret, params, head_start, paren_open, paren_close, item_start)
    depth, last_term, i = 0, 0, 0
    item_starts = [0]
    while i < n:
        c = code[i]
        if c == '{':
            if depth == 0:
                head = code[last_term:i]
                m = re.search(r'([A-Za-z_][\w<>\s\*&]*?)\b([A-Za-z_]\w*)\s*\(([^()]*(?:\([^()]*\)[^()]*)*)\)\s*(const\s*)?$', head, re.S)
                hs = head.strip()
                if m and not hs.startswith(KW_NOT_FUNC) and m.group(2) not in ('if', 'while', 'for', 'switch'):
                    ret = ' '.join(m.group(1).split())
                    if ret and ret not in ('return', 'else'):
                        po = last_term + m.start(3) - 1
                        pc = last_term + m.end(3)
                        funcs.append((m.group(2), ret, text[po + 1:pc], last_term + m.start(1), po, pc))
            depth += 1
        elif c == '}':
            depth -= 1
            if depth == 0:
                j = i + 1
                while j < n and code[j] in ' \t': j += 1
                if j < n and code[j] == ';': j += 1
                last_term = j; item_starts.append(j)
        elif c == ';' and depth == 0:
            last_term = i + 1; item_starts.append(i + 1)
        elif c == '\n' and depth == 0 and text[last_term:i].strip().startswith('#'):
            last_term = i + 1; item_starts.append(i + 1)
        i += 1
    import bisect
    inserts = {}        # posizione -> lista di prototipi
    edits = []          # (po, pc, nuovo testo parametri)
    for name, ret, params, hstart, po, pc in funcs:
        m = re.search(r'\b' + re.escape(name) + r'\s*\(', code[:hstart])
        if not m:
            continue
        pos = m.start()
        k = bisect.bisect_right(item_starts, pos) - 1
        ins = item_starts[k]
        # il prototipo va prima dell'elemento che usa la funzione
        inserts.setdefault(ins, []).append('%s %s(%s);' % (ret, name, ' '.join(params.split())))
        if '=' in params:
            edits.append((po, pc, strip_defaults(params)))
    # applica dalla fine
    ops = [(po + 1, pc, rep) for po, pc, rep in edits] + [(p, p, '\n' + '\n'.join(v) + '\n') for p, v in inserts.items()]
    ops.sort(key=lambda x: (x[0], x[1]), reverse=True)
    for a, b, rep in ops:
        text = text[:a] + rep + text[b:]
    return text, len(funcs), sum(len(v) for v in inserts.values())


def main():
    src, dst = sys.argv[1], sys.argv[2]
    simmode = '--sim' in sys.argv[3:]
    text = open(src, encoding='utf-8-sig').read().replace('\r\n', '\n')
    lines = []
    for l in text.split('\n'):
        st = l.lstrip()
        if st.startswith('#property'):
            lines.append('// ' + l); continue
        if re.match(r'^\s*input\s+group\b', l):
            lines.append('// ' + l); continue
        l = re.sub(r'^(\s*)input\s+', r'\1' + ('' if simmode else 'const '), l)
        lines.append(l)
    text = '\n'.join(lines)
    text = re.sub(r"D'(\d{4})\.(\d{2})\.(\d{2})'", r'((datetime)32503680000LL)', text)
    text = tokenize_literals(text)
    # parametri array per riferimento: [const] T &name[]
    text = re.sub(r'(\bconst\s+)?\b([A-Za-z_]\w*)\s*&\s*([A-Za-z_]\w*)\s*\[\s*\]', r'\1MArr<\2> &\3', text)
    # variabili array dinamiche: T name[];
    text = re.sub(r'\b([A-Za-z_]\w*)\s+([A-Za-z_]\w*)\s*\[\s*\]\s*;', r'MArr<\1> \2;', text)
    text, nf, npro = add_prototypes(text)
    with open(dst, 'w', encoding='utf-8') as f:
        f.write('#include "mt5_full.h"\n')
        f.write(text)
    print('%s -> %s (funzioni %d, prototipi aggiunti %d)' % (src.split('/')[-1], dst, nf, npro))


if __name__ == '__main__':
    main()
