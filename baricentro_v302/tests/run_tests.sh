#!/bin/sh
# run_tests.sh — rigenera ed esegue tutte le verifiche disponibili senza MetaEditor.
# Requisiti: python3, g++ (C++17). Nessuna rete, nessun terminale MT5, nessun ordine.
# Uso (dalla cartella tests):   sh run_tests.sh
# Esito: 0 se tutto passa; i risultati vanno in tests/risultati/.
set -u
cd "$(dirname "$0")"
T=$(pwd)
ROOT=$(cd .. && pwd)
V301="$ROOT/Baricentro_Momentum_XAUUSD_v3_01_no_lond_integrato.mq5"
V302="$ROOT/Baricentro_Momentum_XAUUSD_v3_02_no_lond_integrato.mq5"
B="$T/build"
R="$T/risultati"
mkdir -p "$B" "$R"
FAIL=0
CXX="${CXX:-g++}"
say() { printf '%s\n' "$*" | tee -a "$R/riepilogo_esecuzione.txt"; }
: > "$R/riepilogo_esecuzione.txt"

say "== 0. ambiente"
say "$($CXX --version | head -1)"
say "python3 $(python3 -c 'import sys; print(sys.version.split()[0])')"
if command -v metaeditor64.exe >/dev/null 2>&1 || command -v wine >/dev/null 2>&1; then
  say "MetaEditor/wine presenti: la compilazione MQL5 reale va eseguita a parte (non automatizzata qui)"
else
  say "MetaEditor NON disponibile: compilazione MQL5 reale NON eseguita (verifica con g++ e stub severi)"
fi

say "== 1. sorgenti"
if command -v sha256sum >/dev/null 2>&1; then
  say "3.01 sha256 $(sha256sum "$V301" | cut -d' ' -f1)"
  say "3.02 sha256 $(sha256sum "$V302" | cut -d' ' -f1)"
fi
# riproducibilita': la 3.02 rigenerata dalla 3.01 con la pipeline deve coincidere con quella consegnata
TMP=$(mktemp -d)
mkdir -p "$TMP/strumenti"
cp -r "$ROOT/strumenti/genera_302" "$TMP/strumenti/"
cp "$V301" "$TMP/"
if sh "$TMP/strumenti/genera_302/build_302.sh" >/dev/null 2>&1 && cmp -s "$TMP/Baricentro_Momentum_XAUUSD_v3_02_no_lond_integrato.mq5" "$V302"; then
  say "OK   3.02 rigenerata dalla 3.01 con strumenti/genera_302: identica al file consegnato"
else
  say "FALLITO 3.02 rigenerata diversa dal file consegnato"; FAIL=1
fi
rm -rf "$TMP"

say "== 2. lint MQL5 (regole che g++ non vede)"
python3 mql5_lint.py "$V301" > "$R/lint_301.txt" 2>&1
python3 mql5_lint.py "$V302" > "$R/lint_302.txt" 2>&1
L301=$(grep -c '^L[0-9]' "$R/lint_301.txt"); L302=$(grep -c '^L[0-9]' "$R/lint_302.txt")
G302=$(grep -c '^L[1-8] ' "$R/lint_302.txt")
say "segnalazioni 3.01=$L301 3.02=$L302 (bloccanti L1-L8 nella 3.02: $G302)"
[ "$G302" -eq 0 ] || FAIL=1

say "== 3. compilazione C++ del sorgente completo contro stub severi dell'API MQL5"
python3 mq5_to_cpp.py "$V301" "$B/full_301.cpp" >/dev/null
python3 mq5_to_cpp.py "$V302" "$B/full_302.cpp" >/dev/null
for v in 301 302; do
  $CXX -std=c++17 -fsyntax-only -Wall -Wextra -Wconversion -Wno-sign-conversion -Wshadow -Wvla -Ishim "$B/full_$v.cpp" > "$B/full_$v.log" 2>&1
  rc=$?
  e=$(grep -c ' error' "$B/full_$v.log"); w=$(grep -c 'warning:' "$B/full_$v.log")
  say "$v: rc=$rc errori=$e warning=$w"
  [ $rc -eq 0 ] || FAIL=1
done
grep 'warning:' "$B/full_301.log" | sed 's/^[^:]*:[0-9]*:[0-9]*: //' | sort > "$B/w_301.txt"
grep 'warning:' "$B/full_302.log" | sed 's/^[^:]*:[0-9]*:[0-9]*: //' | sort > "$B/w_302.txt"
if cmp -s "$B/w_301.txt" "$B/w_302.txt"; then say "OK   warning della 3.02 = warning gia' presenti nella 3.01"; else say "ATTENZIONE warning diversi dalla 3.01 (vedi build/w_30x.txt)"; fi
cp "$B/full_302.log" "$R/compilazione_stub_302.log"
cp "$B/full_301.log" "$R/compilazione_stub_301.log"
# controllo che gli stub siano severi: una conversione implicita numero->string deve essere rifiutata
printf '#include "full_302.cpp"\nvoid zz(){ string s = S("a") + 5; }\n' > "$B/probe.cpp"
if $CXX -std=c++17 -fsyntax-only -w -Ishim -I"$B" "$B/probe.cpp" >/dev/null 2>&1; then
  say "FALLITO stub non severi (S(\"a\")+5 accettato)"; FAIL=1
else
  say "OK   stub severi: string + numero rifiutato come in MQL5"
fi

say "== 4. test deterministici del core 3.02 (funzioni reali estratte dal sorgente)"
python3 extract_core.py "$V302" "$B/core_302.h" >/dev/null
$CXX -std=c++17 -O1 -w -Ishim -I"$B" test_core_302.cpp -o "$B/test_core_302" || FAIL=1
(cd "$R" && "$B/test_core_302" > "$R/test_core_302.txt" 2>&1); rc=$?
say "$(tail -1 "$R/test_core_302.txt") (rc=$rc)"
[ $rc -eq 0 ] || FAIL=1

say "== 5. scenari d'integrazione: EA completo (3.02 e 3.01 reale) nel runtime MT5 simulato"
python3 mq5_to_cpp.py "$V301" "$B/sim_301.cpp" --sim >/dev/null
python3 mq5_to_cpp.py "$V302" "$B/sim_302.cpp" --sim >/dev/null
$CXX -std=c++17 -O2 -DMT5_SIM -w -Ishim -Isim -c sim/mt5_sim.cpp -o "$B/mt5_sim.o" || FAIL=1
$CXX -std=c++17 -O1 -DMT5_SIM -DWITH_301 -w -Ishim -Isim -I"$B" sim/scenari_302.cpp "$B/mt5_sim.o" -o "$B/scenari_302" || FAIL=1
: > "$R/scenari_302.txt"
for s in S1 S2a S2b S3 S4a S4b S5 S6 S7a S7b S8a S8b S8c S8d S9a S9b S9c S10 S11 S11c S12 S13 S14 S15a S15b S16a S16b S16c S16d S17 S18; do
  "$B/scenari_302" "$s" >> "$R/scenari_302.txt" 2>/dev/null
  rc=$?
  [ $rc -eq 0 ] || { say "FALLITO scenario $s (rc=$rc)"; FAIL=1; }
done
OK=$(grep -c '| OK$' "$R/scenari_302.txt"); KO=$(grep -c '| FALLITO$' "$R/scenari_302.txt")
say "scenari: controlli OK=$OK FALLITI=$KO"

say "== 6. confronto 3.01 / 3.02 senza scatti dello stop"
$CXX -std=c++17 -O1 -DMT5_SIM -w -Ishim -Isim -I"$B" sim/confronto_301_302.cpp "$B/mt5_sim.o" -o "$B/confronto_301_302" || FAIL=1
(cd "$T" && "$B/confronto_301_302" > "$R/confronto_301_302.txt" 2>&1) || FAIL=1
cp "$B/confronto_301_302.md" "$R/" 2>/dev/null
cat "$R/confronto_301_302.txt" | tee -a "$R/riepilogo_esecuzione.txt" >/dev/null
say "confronto: $(grep -c '| OK$' "$R/confronto_301_302.txt") OK, $(grep -c '| FALLITO$' "$R/confronto_301_302.txt") falliti"

python3 report_md.py "$R/scenari_302.txt" "$R/confronto_301_302.txt" "$R/risultati_scenari_302.md" >/dev/null || FAIL=1
say "tabella: tests/risultati/risultati_scenari_302.md; core: tests/risultati/risultati_core_302.md"

# controprova facoltativa (CONTROPROVA=1): la 3.02 senza la correzione di edit_layer3 deve far fallire S12
if [ "${CONTROPROVA:-0}" = "1" ]; then
  say "== 7. controprova: 3.02 senza edit_layer3.py (attribuzione ambigua non ricalcolata)"
  TMP=$(mktemp -d); mkdir -p "$TMP/strumenti" "$TMP/b"
  cp -r "$ROOT/strumenti/genera_302" "$TMP/strumenti/"; rm "$TMP/strumenti/genera_302/edit_layer3.py"; cp "$V301" "$TMP/"
  sh "$TMP/strumenti/genera_302/build_302.sh" >/dev/null 2>&1
  python3 mq5_to_cpp.py "$TMP/Baricentro_Momentum_XAUUSD_v3_02_no_lond_integrato.mq5" "$TMP/b/sim_302.cpp" --sim >/dev/null
  $CXX -std=c++17 -O1 -DMT5_SIM -w -Ishim -Isim -I"$TMP/b" sim/scenari_302.cpp "$B/mt5_sim.o" -o "$TMP/b/scen" && "$TMP/b/scen" S12 > "$R/controprova_S12.txt" 2>/dev/null
  if grep -q 'FALLITO' "$R/controprova_S12.txt"; then say "OK   senza la correzione S12 fallisce: $(grep -c FALLITO "$R/controprova_S12.txt") controlli (vedi risultati/controprova_S12.txt)"; else say "FALLITO la controprova non rileva il difetto"; FAIL=1; fi
  rm -rf "$TMP"
fi

if [ $FAIL -eq 0 ]; then say "== ESITO: TUTTE LE VERIFICHE DISPONIBILI SUPERATE (MetaEditor non eseguito)"; else say "== ESITO: CI SONO VERIFICHE FALLITE"; fi
exit $FAIL
