#!/usr/bin/env python3
"""Controllo di compilazione dell'intero MACD_XAUUSD_Herkules.mq5 con g++.

MetaEditor gira solo su Windows. Questo script traduce il sorgente MQL5 in C++
con trasformazioni puramente sintattiche e lo compila con le dichiarazioni di
mql5_api_stub.h (firme dalla documentazione MQL5 e da Trade.mqh). Rileva
identificatori inesistenti, tipi e numero di argomenti errati, proprieta' lette
con la funzione sbagliata, percorsi senza return e conversioni implicite
numero -> stringa. Non sostituisce la compilazione in MetaEditor.

Trasformazioni:
  - rimossi #property, #include <Trade\\Trade.mqh> e le righe "input group";
  - "input" -> "const" (in MQL5 gli input sono di sola lettura);
  - array dinamici "T nome[];" -> "MqlArray<T> nome;";
  - tutto racchiuso in una struct, perche' MQL5 (a differenza del C++)
    consente di chiamare funzioni definite piu' avanti nel file.

Due passaggi: il primo lascia i letterali stringa come sono, cosi' "a" + "b"
(due letterali sommati) non compila; il secondo li avvolge in string(...),
perche' in C++ "testo" + numero e' aritmetica di puntatori e passerebbe
inosservato, mentre in MQL5 e' una conversione implicita numero -> stringa.
"""
import os
import re
import subprocess
import sys
import tempfile

QUI = os.path.dirname(os.path.abspath(__file__))
SRC = sys.argv[1] if len(sys.argv) > 1 else os.path.join(QUI, "..", "Experts", "MACD_XAUUSD_Herkules.mq5")


def traduci(testo: str) -> str:
    righe = []
    for riga in testo.split("\n"):
        r = riga.strip()
        if r.startswith("#property") or r.startswith("#include <Trade") or r.startswith("input group"):
            righe.append("")
            continue
        riga = re.sub(r"^input\s+", "const ", riga)
        riga = re.sub(r"^(\s*)(\w+)\s+(\w+)\[\];", r"\1MqlArray<\2> \3;", riga)
        righe.append(riga)
    return "struct ExpertAdvisor {\n" + "\n".join(righe) + "\n};\n"


def avvolgi_letterali(riga: str) -> str:
    """Avvolge ogni letterale "..." in string(...); salta commenti e caratteri '...'."""
    out, i, n = [], 0, len(riga)
    while i < n:
        c = riga[i]
        if riga.startswith("//", i):
            out.append(riga[i:])
            break
        if c == "'":
            j = i + 1
            while j < n and riga[j] != "'":
                j += 2 if riga[j] == "\\" else 1
            out.append(riga[i:j + 1])
            i = j + 1
            continue
        if c == '"':
            j = i + 1
            while j < n and riga[j] != '"':
                j += 2 if riga[j] == "\\" else 1
            out.append("string(" + riga[i:j + 1] + ")")
            i = j + 1
            continue
        out.append(c)
        i += 1
    return "".join(out)


def compila(cpp: str, tmp: str, nome: str) -> tuple:
    percorso = os.path.join(tmp, nome + ".cpp")
    open(percorso, "w").write(cpp)
    # -c con -fkeep-inline-functions: tutte le funzioni vengono generate, cosi'
    # anche i controlli di flusso (percorsi senza return) sono eseguiti.
    cmd = ["g++", "-std=c++17", "-c", "-o", os.path.join(tmp, nome + ".o"), "-fkeep-inline-functions",
           "-Wall", "-Wextra", "-Wconversion", "-Wshadow", "-Wno-unused-parameter", "-Wno-unused-variable",
           "-include", os.path.join(QUI, "mql5_api_stub.h"), percorso]
    esito = subprocess.run(cmd, capture_output=True, text=True)
    return esito.returncode, (esito.stdout + esito.stderr).strip()


def main() -> int:
    cpp = traduci(open(SRC, encoding="ascii").read())
    passaggi = [("letterali", cpp), ("stringhe", "\n".join(avvolgi_letterali(r) for r in cpp.split("\n")))]
    errori = avvisi = 0
    ok = True
    with tempfile.TemporaryDirectory() as tmp:
        for nome, testo in passaggi:
            rc, uscita = compila(testo, tmp, nome)
            if uscita:
                print(f"--- passaggio '{nome}':")
                print(uscita)
            e, a = uscita.count(" error: "), uscita.count(" warning: ")
            errori += e
            avvisi += a
            ok = ok and rc == 0 and a == 0
    print(f"compilazione completa del .mq5 (g++ con dichiarazioni MQL5, 2 passaggi): {errori} errori, {avvisi} avvisi")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
