#!/usr/bin/env python3
"""Estrae le sezioni pure (core) da un sorgente Baricentro .mq5 per compilarle con g++.

Uso: python3 extract_core.py <sorgente.mq5> <uscita.h>

- Core BV3: tra "// BEGIN_BV3_CORE" e "// END_BV3_CORE" (3.02); per la 3.01, che non ha
  questi marcatori, da "#define BV3_VERSION" all'"#endif" che chiude BV3_CORE_MQH.
- Core BMX: tra "// BEGIN_CORE" e "// END_CORE" (presente sia nella 3.01 sia nella 3.02).
Il file d'uscita include lo shim e poi le due sezioni nell'ordine in cui compaiono nel sorgente.
"""
import sys


def section(lines, begin, end):
    try:
        b = next(i for i, l in enumerate(lines) if l.strip() == begin)
        e = next(i for i in range(b + 1, len(lines)) if lines[i].strip() == end)
    except StopIteration:
        return None
    return lines[b + 1:e]


def bv3_core_301(lines):
    b = next(i for i, l in enumerate(lines) if l.startswith('#define BV3_VERSION'))
    t = next(i for i, l in enumerate(lines) if l.startswith('typedef datetime (*BV3_ServerToRomeFn)'))
    e = max(i for i in range(b, t) if lines[i].strip() == '#endif')
    return lines[b:e]


def main():
    src, out = sys.argv[1], sys.argv[2]
    text = open(src, encoding='utf-8-sig').read().replace('\r\n', '\n')
    lines = text.split('\n')
    bv3 = section(lines, '// BEGIN_BV3_CORE', '// END_BV3_CORE')
    if bv3 is None:
        bv3 = bv3_core_301(lines)
    bmx = section(lines, '// BEGIN_CORE', '// END_CORE')
    if bmx is None:
        sys.exit('sezione BEGIN_CORE/END_CORE non trovata in ' + src)
    with open(out, 'w', encoding='utf-8') as f:
        f.write('// generato da extract_core.py da: %s\n' % src.split('/')[-1])
        f.write('#pragma once\n#include "mql5_shim.h"\n')
        f.write('#define BV3_NO_LOND\n#define BV3_VARIANT_NAME "v3_no_lond"\n')
        f.write('#define BV3_VARIANT BV3_VARIANT_NO_LOND\n')
        f.write('\n'.join(bv3))
        f.write('\n// ---- core BMX ----\n')
        f.write('\n'.join(bmx))
        f.write('\n')
    print('%s: core BV3 %d righe, core BMX %d righe' % (out, len(bv3), len(bmx)))


if __name__ == '__main__':
    main()
