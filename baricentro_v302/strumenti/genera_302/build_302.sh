#!/bin/sh
# Rigenera la 3.02 dalla 3.01 in modo riproducibile: core puro + integrazione MQL5.
# Uso: sh strumenti/genera_302/build_302.sh   (la 3.01 non viene modificata)
set -e
T=$(cd "$(dirname "$0")" && pwd)
D=$(cd "$T/../.." && pwd)
cp "$D/Baricentro_Momentum_XAUUSD_v3_01_no_lond_integrato.mq5" "$D/Baricentro_Momentum_XAUUSD_v3_02_no_lond_integrato.mq5"
chmod u+w "$D/Baricentro_Momentum_XAUUSD_v3_02_no_lond_integrato.mq5"
python3 "$T/apply_core.py"
python3 "$T/edit_core2.py"
for p in "$T"/edit_layer*.py; do python3 "$p"; done
echo "3.02 rigenerata: $D/Baricentro_Momentum_XAUUSD_v3_02_no_lond_integrato.mq5"
