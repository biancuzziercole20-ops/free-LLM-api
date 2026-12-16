#!/usr/bin/env python3
"""Controlli specifici di MQL5 che g++ non fa (complemento di mq5_to_cpp.py).

Uso: python3 mql5_lint.py <sorgente.mq5>
Segnala:
  L1 strutture/classi passate per valore (MQL5: "objects are passed by reference only")
  L2 variabili locali riferimento (non esistono in MQL5)
  L3 parole chiave solo C++ (auto, nullptr, unsigned, std::, static_cast, constexpr, using, namespace, try/catch/throw)
  L4 identificatori piu' lunghi di 63 caratteri (limite MQL5)
  L5 prototipi senza definizione con la stessa firma (MQL5: "function must have a body")
  L6 inizializzazione per copia di strutture: T x = y;  (segnalata, da confrontare con l'originale)
  L7 funzioni che restituiscono strutture/classi per valore (segnalate, da confrontare con l'originale)
  L8 valori di default su parametri riferimento
  L9 caratteri fuori da Latin-1 nei letterali stringa (il pannello puo' non mostrarli)
"""
import re
import sys
import os

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mq5_to_cpp import strip_code  # noqa: E402

MQL_STRUCTS = {'MqlDateTime', 'MqlRates', 'MqlTick', 'MqlTradeRequest', 'MqlTradeResult',
               'MqlTradeCheckResult', 'MqlTradeTransaction', 'string'}


def main():
    path = sys.argv[1]
    text = open(path, encoding='utf-8-sig').read().replace('\r\n', '\n')
    code = strip_code(text)
    lines = code.split('\n')
    tlines = text.split('\n')
    structs = set(re.findall(r'\b(?:struct|class)\s+([A-Za-z_]\w*)', code))
    objs = structs | (MQL_STRUCTS - {'string'})
    out = []

    def add(tag, ln, msg):
        out.append('%s riga %d: %s' % (tag, ln, msg))

    # firme di funzione (definizioni e prototipi) a livello globale o di metodo
    sig_re = re.compile(r'^\s*(?:const\s+)?([A-Za-z_]\w*)\s+&?\s*([A-Za-z_]\w*)\s*\(([^()]*)\)\s*(const\s*)?(\{|;|$)')
    protos, defs = {}, {}
    for i, l in enumerate(lines, 1):
        m = sig_re.match(l)
        if not m or m.group(1) in ('return', 'else', 'new', 'delete', 'if', 'while', 'for', 'switch'):
            continue
        ret, name, params = m.group(1), m.group(2), m.group(3)
        if name in ('if', 'while', 'for', 'switch', 'return'):
            continue
        for p in [x.strip() for x in params.split(',') if x.strip()]:
            pm = re.match(r'^(?:const\s+)?([A-Za-z_]\w*)\s+([A-Za-z_]\w*)\s*(=.*)?$', p)
            if pm and pm.group(1) in objs:
                add('L1', i, '%s: parametro "%s" passato per valore' % (name, p))
            if re.search(r'&\s*[A-Za-z_]\w*\s*=', p):
                add('L8', i, '%s: default su parametro riferimento "%s"' % (name, p))
        if ret in objs and m.group(5) in ('{', ''):
            add('L7', i, '%s restituisce %s per valore' % (name, ret))
        norm = re.sub(r'\s*=[^,]*', '', ' '.join(params.split()))
        norm = re.sub(r'\b([A-Za-z_]\w*)\s*(\[\s*\])?\s*(,|$)', r'\2\3', norm)  # togli i nomi dei parametri
        norm = norm.replace(' ', '')
        if m.group(5) == ';' and l.strip().endswith(';') and not l.startswith((' ', '\t')):
            protos.setdefault(name, set()).add(norm)
        elif m.group(5) in ('{', ''):
            defs.setdefault(name, set()).add(norm)
    for name, sigs in protos.items():
        for s in sigs:
            if s not in defs.get(name, set()):
                add('L5', 0, 'prototipo %s(%s) senza definizione con la stessa firma (definizioni: %s)'
                    % (name, s, sorted(defs.get(name, set()))))

    kw = re.compile(r'\b(auto|nullptr|unsigned|static_cast|reinterpret_cast|constexpr|using|namespace|try|catch|throw|std::)\b')
    for i, l in enumerate(lines, 1):
        if l.lstrip().startswith('#'):
            continue
        m = kw.search(l)
        if m:
            add('L3', i, 'parola chiave C++ "%s"' % m.group(1))
        m = re.match(r'^\s+(?:const\s+)?([A-Za-z_]\w*)\s*&\s*([A-Za-z_]\w*)\s*=', l)
        if m:
            add('L2', i, 'riferimento locale "%s &%s"' % (m.group(1), m.group(2)))
        for idm in re.finditer(r'\b[A-Za-z_]\w{63,}\b', l):
            add('L4', i, 'identificatore di %d caratteri: %s' % (len(idm.group(0)), idm.group(0)))
        m = re.match(r'^\s*(?:const\s+)?([A-Za-z_]\w*)\s+([A-Za-z_]\w*)\s*=\s*([A-Za-z_][\w\.\[\]]*)\s*;', l)
        if m and m.group(1) in structs:
            add('L6', i, 'copia di struttura %s %s = %s' % (m.group(1), m.group(2), m.group(3)))
    for i, l in enumerate(tlines, 1):
        for sm in re.finditer(r'"((?:[^"\\]|\\.)*)"', l):
            bad = [ch for ch in sm.group(1) if ord(ch) > 255]
            if bad and not l.lstrip().startswith('//'):
                add('L9', i, 'caratteri non Latin-1 %s' % ''.join(sorted(set(bad))))
    for o in out:
        print(o)
    print('totale segnalazioni: %d' % len(out))


if __name__ == '__main__':
    main()
