#!/usr/bin/env bash
# Compila ed esegue i test della logica pura di MACD_XAUUSD_Herkules.mq5
# con g++ (Linux/macOS/WSL). Richiede i dati IANA in /usr/share/zoneinfo.
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
SRC="$DIR/../Experts/MACD_XAUUSD_Herkules.mq5"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT

# 1) Il blocco HRK_PURE del sorgente MQL5, cosi' com'e'.
sed -n '/HRK_PURE_BEGIN/,/HRK_PURE_END/p' "$SRC" > "$OUT/hrk_pure.inc"
if [ ! -s "$OUT/hrk_pure.inc" ]; then
  echo "blocco HRK_PURE non trovato in $SRC" >&2
  exit 1
fi

# 2) Gli input dei fusi orari compaiono solo nelle dichiarazioni input e nella
#    sezione HRK_FUSI: segnali, ordini e prezzi non possono dipenderne.
IDENT='ProfiloBroker|OffsetFissoMinuti|OffsetInvernoMinuti|OffsetEstateMinuti|CalendarioBroker|VerificaProfiloLive'
fuori=$(awk '/HRK_FUSI_BEGIN/{s=1} /HRK_FUSI_END/{s=0; next} !s' "$SRC" | sed 's://.*$::' \
  | grep -nE "\b($IDENT)\b" | grep -vE '^[0-9]+:input ' || true)
if [ -n "$fuori" ]; then
  echo "input dei fusi orari usati fuori dalla sezione HRK_FUSI:" >&2
  echo "$fuori" >&2
  exit 1
fi
echo "controllo statico: input dei fusi orari usati solo nella sezione HRK_FUSI (solo log)"

# 3) Solo ASCII nel sorgente (MetaEditor lo legge con qualunque code page).
if LC_ALL=C grep -n '[^[:print:][:space:]]' "$SRC" >/dev/null; then
  echo "il sorgente contiene caratteri non ASCII" >&2
  exit 1
fi
echo "controllo statico: sorgente ASCII puro"

g++ -std=c++17 -O2 -Wall -Wextra -Werror -Wno-unused-parameter \
  -I"$OUT" -I"$DIR" "$DIR/herkules_logic_test.cpp" -o "$OUT/herkules_logic_test"
"$OUT/herkules_logic_test"
