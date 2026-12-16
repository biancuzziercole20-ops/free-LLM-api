# Riepilogo delle modifiche: Baricentro Momentum XAUUSD 3.02
Variante No London (`v3_02_no_lond_integrato`). Si parte dal sorgente reale 3.01 e cambia solo quello che succede dopo lo stop interno del 4%.

## 1. Stato delle verifiche: leggere prima di tutto

| Verifica | Stato |
|---|---|
| Compilazione in **MetaEditor** | **NON eseguita**: MetaEditor (e wine) non sono disponibili in questo ambiente |
| File `.ex5` | **NON prodotto**: la consegna non contiene `.ex5` |
| **Strategy Tester** di MT5 | **NON eseguito** |
| Terminali, conti, Algo Trading, ordini reali o demo, VPS | mai usati |
| Rete, DLL, `#import`, WebRequest, servizi esterni | assenti in entrambe le versioni (controllo con grep) |

Al posto della compilazione MT5 ci sono verifiche locali ripetibili, che **non la sostituiscono**:

- il sorgente `.mq5` completo, 3.01 e 3.02, tradotto in C++ e compilato con g++ 13.3 contro stub severi dell'API MQL5;
- un lint delle regole MQL5 che g++ non controlla;
- test deterministici sulle funzioni reali estratte dal sorgente;
- l'EA completo, 3.02 e 3.01 reale, eseguito in un runtime MT5 simulato in memoria.

Prima dell'uso va comunque compilato in MetaEditor, con l'esito atteso di 0 errori e 0 warning, e provato nel tester: vedi `GUIDA_MIGRAZIONE_3.02.md`.

## 2. File consegnati

| File | Contenuto |
|---|---|
| `Baricentro_Momentum_XAUUSD_v3_02_no_lond_integrato.mq5` | EA 3.02, file unico senza include (7.037 righe) |
| `Baricentro_Momentum_XAUUSD_v3_01_no_lond_integrato.mq5` | originale 3.01, **intatto** (sha256 `f7f49660…0a977c41`) |
| `GUIDA_MIGRAZIONE_3.02.md` | guida italiana al passaggio |
| `RIEPILOGO_MODIFICHE_3.02.md` | questo documento |
| `strumenti/genera_302/` | script che generano la 3.02 dalla 3.01: la 3.02 si rigenera identica byte per byte |
| `tests/` | traduttore, stub, lint, test del core, runtime simulato, scenari, confronto, `run_tests.sh` |
| `tests/risultati/` | uscite dell'ultima esecuzione: tabelle atteso/osservato/esito |

La 3.02 non si modifica a mano. Si cambiano gli script in `strumenti/genera_302/` e si rigenera con `sh strumenti/genera_302/build_302.sh`. Il passo 1 di `run_tests.sh` verifica che il file consegnato coincida con quello rigenerato.

## 3. Modifiche per area

### 3.1 Soglia e scatto al centesimo (sezione 2)

- Il riferimento è il saldo dell'intero conto alle 00:00 di Roma, ricostruito dallo storico con i flussi neutralizzati. La logica di ricostruzione è quella della 3.01.
- Formula unica, usata da `BV3_InternalThreshold`, `BmxDdThreshold` e quindi `BmxDdEvaluate` e `BV3_Decide`:
  `soglia = NormalizeDouble( NormalizeDouble(saldo × (1 − pct/100), 2) + flussi netti, 2 )`
- Scatto unico, usato da `BV3_InternalHit` e `BmxDdBreached`: `NormalizeDouble(equity,2) <= NormalizeDouble(soglia,2)`.
- Esempi: con 10.000,00 la soglia è 9.600,00. A 9.600,01 non scatta, a 9.600,00 scatta. Il recupero dell'equity non annulla lo scatto.
- **Correzione documentata.** Nella 3.01 le due vie non coincidevano:
  - `BV3_InternalThreshold` non arrotondava (`saldo − saldo×pct/100 + flussi`) e scattava con `equity <= soglia + 1e-7`;
  - il modulo giornaliero arrotondava già al centesimo.

  Esempi:
  - saldo 10.000,05: la 3.01 calcolava 9.600,048, la 3.02 usa 9.600,05;
  - saldo 9.999,96: la 3.01 calcolava 9.599,9616, la 3.02 usa 9.599,96.

  La 3.02 è al massimo mezzo centesimo più severa e i moduli non possono più divergere.
- Il controllo gira sul tick, sul timer (`Heartbeat`) e prima di ogni invio, compresi i retry e la seconda gamba dell'inversione (`V3RecheckSend` → `BV3_Decide`).
- Se il saldo di riferimento non è ricostruibile, gli ingressi restano bloccati con il motivo. Non si promette un limite monetario garantito.

### 3.2 Al momento dello scatto (sezione 3)

- **Prima** di qualunque chiusura, `DailyLossModule` chiama `DdSave()` e `V3OnInternalTrip`. L'evento viene registrato nel latch GV (`GlobalVariableSetOnCondition`) e nel file di rischio con:
  - id univoco;
  - ora UTC;
  - data di Roma;
  - saldo iniziale;
  - soglia;
  - equity.
- **tripId** = `AAAAMMGG × 100000 + secondi dalla mezzanotte di Roma`, per esempio 02/06/2025 14:07:30 → `2025060250850`. Lo stesso scatto visto da più istanze o sorgenti produce un solo evento e una sola pausa. Lo scatto più recente prevale.
- Vengono bloccati tutti gli ingressi: segnali, inversioni (anche la seconda gamba), coda e retry.
- `DailyLossLiquidate` agisce solo sull'istanza leader e solo sull'esposizione del bot:
  - cancella i pendenti con simbolo e magic del bot;
  - chiude le posizioni con simbolo e magic del bot;
  - lascia intatte le posizioni manuali e quelle di altri EA;
  - con un'attribuzione ambigua (netting con deal di un altro magic, `V3PositionOwnership`) **non chiude**, segnala e mantiene il blocco;
  - non tenta di rimuovere un ordine a mercato già in volo.
- Chiusure parziali, rifiuti, risposte incerte o in timeout, mercato chiuso e fill tardivi sono gestiti con retry e riconciliazione. In `OnTradeTransaction` un fill tardivo durante lo stop o la pausa viene subito chiuso.
- Nessun return anticipato. Restano attivi:
  - `Heartbeat`;
  - `WeekendModule` (procedura del venerdì invariata);
  - `ManageOurPositions`;
  - le protezioni.

### 3.3 Calendario D0 / D1 / D2 (sezione 4)

- D0 è la data di Roma dello scatto.
- D1 è la prima data dopo D0, da lunedì a venerdì, con almeno una sessione XAUUSD negoziabile, anche ridotta. È **interamente** vietata agli ingressi.
- D2 è la data valida successiva. Non ci sono timer di 24 o 48 ore.
- `BV3_TradingDays` e `V3TradingDays` sono invariati (corpo identico alla 3.01).
- Le conversioni server ↔ UTC ↔ Roma rispettano le due regole dell'ora legale (USA per il server, UE per Roma).
- Per i giorni futuri la previsione usa `SymbolInfoSessionTrade`, `BmxDayIntervals` e `InpSessionExceptions` (ora server).
- Un giorno passato è confermato solo da barre o tick reali con storico sincronizzato. Nel tester si usano solo dati fino all'istante simulato. Il fallback 24/7 non vale come prova.
- Con calendario incerto non c'è sblocco anticipato: compare «CALENDARIO DA VERIFICARE» e si riprova.
- Il lavoro pesante (`V3CalUpdate`) gira ogni 60 s o al cambio di giorno, non a ogni tick.
- Esempi della specifica verificati nel core e negli scenari:

| Scatto | Giornata saltata | Ripresa |
|---|---|---|
| lunedì | martedì | mercoledì |
| giovedì | venerdì | lunedì |
| venerdì | lunedì | martedì |
| venerdì, lunedì festivo | martedì | mercoledì |
| lunedì 23:59 Roma | martedì (intero) | mercoledì |

### 3.4 Persistenza e migrazione (sezione 5)

- Stati separati:
  - stop giornaliero (`g_dd`);
  - pausa di calendario (record d'istanza);
  - liquidazione pendente;
  - dati insufficienti / persistenza fallita;
  - blocco conto (`ftmoBlocked`, non decade).

  Il cambio di data non cancella la pausa.
- Scrittura atomica: file `.tmp` e poi `FileMove(…, FILE_REWRITE)`. Il record di pausa è sigillato e versionato (`pv=3.02`).
- Isolamento per server, conto e tester (prefisso `T_`):

| Elemento | Nome |
|---|---|
| file di rischio | `BV3_risk302_<server>_<login>.txt` |
| latch dello scatto | GV `B302T_<scope>` |
| blocco conto | GV `B302B_<scope>` |
| pausa d'istanza | `BMX_P302_<server>_<login>_<simbolo>_<magic>.state` |

- Un file corrotto viene copiato in `.corrotto_<ora>` e lo stato si ricostruisce in modo prudente: dal latch, dal record d'istanza o con un blocco. Le istanze in conflitto vengono unite e prevale lo scatto più recente.
- **Migrazione 3.01**, sempre in sola lettura (`V3LegacyCheck`). Nessun dato 3.01 viene modificato o cancellato.
  - Stop 3.01 attivo: viene adottato con la stessa D0.
  - Stop 3.01 confermato: nessuna nuova pausa.
  - Dati illeggibili senza latch: blocco prudenziale con segnalazione «MIGRAZIONE … non verificabile».
  - Le vecchie conferme MetriX non risolvono mai uno scatto 3.02.
- Riavvii:
  - in D1 la pausa resta;
  - con il VPS spento per tutta D1, la giornata viene riconosciuta dallo storico;
  - riaprire MT5 non crea una nuova pausa;
  - un nuovo superamento della soglia crea un nuovo scatto e ricalcola D1.
- Se la scrittura fallisce:
  - il blocco resta in memoria;
  - compare «DATI INSUFFICIENTI»;
  - la liquidazione e le protezioni restano attive;
  - si ritenta il salvataggio.

### 3.5 Ripresa locale senza FTMO/MetriX (sezione 6)

Funzioni rimosse:
- `V3FtmoCheck`;
- `BV3_CheckFtmoReset`;
- `BV3_ApplyFtmoConfirmation`;
- `V3TesterSnapshot`;
- `BV3_SnapshotFile`.

Non restano snapshot, «Today's permitted loss» né le regole R1/R2: il grep dà 0 occorrenze.

Input rimossi (le righe dei vecchi `.set` vengono ignorate da MT5):

| Input | Funzione nella 3.01 |
|---|---|
| `InpFtmoCheckSec` | intervallo di lettura dello snapshot |
| `InpFtmoMaxDataAgeMin` | età massima del dato |
| `InpFtmoTolerance` | tolleranza del confronto |
| `FtmoAcceptDerivedPermittedLoss` | uso del valore derivato «Today's permitted loss» |
| `InpTesterSimulateFtmo` | conferma simulata nel tester |

Il gruppo 12, prima «MetriX», ora si chiama «Pannello» e contiene solo `InpShowPanel`.

Restano senza modifiche di logica:
- `V3CheckFtmoViolation` (cambia solo il messaggio, ora «BLOCCO CONTO … non decade per calendario»);
- profilo e login;
- limiti;
- rischio pre-ingresso;
- esposizione;
- rollover;
- freschezza dei tick;
- buchi di monitoraggio.

`InpEquityPathAckDay` non si attiva mai da solo. `ftmoBlocked` non decade.

La ripresa (`BmxResumeGate`) avviene solo se valgono **tutte** queste condizioni:
- D1 conclusa e oggi una data valida;
- nessun blocco permanente;
- nessuna liquidazione pendente;
- nessuna esposizione residua del bot;
- nessuna attribuzione ambigua;
- terminale connesso;
- sessione aperta;
- quotazioni fresche;
- saldo di riferimento ricostruito;
- persistenza riuscita;
- rischio pre-ingresso superato.

La ripresa riabilita **solo** la ricerca di un segnale nuovo.

### 3.6 Segnali (sezione 7)

- In pausa non si creano né si recuperano segnali, nemmeno nel replay delle M15 (`BmxEngineStep`, `BmxBarTradable`).
- Allo scatto e alla ripresa vengono invalidati pendenti, conferme e attese del motore (`BmxEngineDropBefore`).
- **Confine persistente** (`sigFrom`, salvato nel record d'istanza): il primo segnale usa solo M15 chiuse dopo il confine. Una conferma su una barra precedente viene registrata nel log come «rilevata … scartata, non usata per segnali».
- Restano invariati:
  - il warm-up;
  - gli id dei fill;
  - i contatori;
  - la serie di SL e i lotti;
  - la finestra No London [08:00, 15:30) Roma;
  - i preset.

  Non è stato aggiunto alcun filtro.

### 3.7 Pannello (sezione 8)

- Stati:
  - STOP INTERNO;
  - PAUSA GIORNATA DI MERCATO;
  - CALENDARIO DA VERIFICARE;
  - LIQUIDAZIONE PENDENTE;
  - BLOCCO CONTO;
  - DATI INSUFFICIENTI;
  - ATTESA CONDIZIONI DI RIPRESA (D1 conclusa, una condizione locale ancora mancante, con il motivo);
  - ATTESA NUOVO SEGNALE.

  «RIPRESA LOCALE — ATTESA NUOVO SEGNALE» compare solo dopo la transizione.
- Righe del pannello:
  - saldo di riferimento;
  - equity;
  - soglia;
  - ora dello scatto;
  - giornata saltata;
  - prima data utile («prevista» o «confermata»);
  - stato della liquidazione;
  - motivo dell'attesa.
- «RESET FTMO CONFERMATO» è stato eliminato.
- I messaggi di log si emettono solo al cambio di stato o di motivo. Negli scenari ogni testo compare al massimo 2 volte in 15 minuti.

### 3.8 Funzioni da verificare indicate nella specifica

| Funzione | Esito |
|---|---|
| `OurExposure`, `ManageOurPositions`, `WeekendModule` | corpo **identico** alla 3.01 |
| `Heartbeat` | +1 riga: `V3PauseUpdate(false)` dopo `DailyLossModule()`, senza return anticipato |
| `OnTradeTransaction` | la condizione del fill tardivo usa `V3PauseActive()` al posto dell'attesa MetriX |
| `DailyLossModule` | registrazione dello scatto prima della liquidazione; ricalcolo dell'ambiguità (vedi §4) |
| `DailyLossLiquidate` | leader unico, solo simbolo + magic, ambiguità segnalata e non chiusa, ordini in volo non rimossi |

Sono identici alla 3.01 anche:
- `TryExecutePending`;
- `OpenLeg`;
- `SendDeal`;
- `V3RecheckSend`;
- `LoadWeekSessions`;
- `BmxDayIntervals`;
- `InWeekendWindow`;
- `BmxLotForStreak`;
- `BV3_TradingDays`;
- `V3TradingDays`.

## 4. Difetti trovati dagli scenari e corretti (`edit_layer3.py`)

1. **Ambiguità mai ricalcolata.** Una posizione con attribuzione ambigua poteva sparire per uno SL o per una chiusura manuale, ma `g_ambiguous` restava vero, perché `DailyLossLiquidate` girava solo con liquidazione pendente ed esposizione presente. La ripresa restava bloccata su «LIQUIDAZIONE PENDENTE» fino al riavvio.
   - Correzione: con un'ambiguità segnalata il ricalcolo viene eseguito comunque.
   - **Controprova:** rigenerando la 3.02 senza questa correzione, lo scenario S12 fallisce in 3 controlli (S12.05, S12.06, S12.11). Vedi `tests/risultati/controprova_S12.txt`.
2. **Log fuorviante.** Una conferma su una M15 chiusa entro il confine dei segnali era registrata come «registrata». Ora risulta «rilevata … scartata, non usata per segnali». Cambia solo il log, il comportamento resta quello di prima.

## 5. Comportamento invariato fuori dallo stop

Il confronto `tests/sim/confronto_301_302.cpp` esegue la 3.01 reale e la 3.02 con gli stessi dati sintetici: 26 giorni dal 02/06/2025, senza scatti. Non è un backtest di redditività.

| Grandezza | 3.01 | 3.02 |
|---|---|---|
| Richieste ed eventi di trading | 248 | 248 |
| Aperture | 124 | 124 |
| Chiusure inviate | 37 | 37 |
| Aperture in [08:00, 15:30) Roma | 0 | 0 |
| Scatti dello stop | 0 | 0 |
| Chiusure della procedura del venerdì | 3 | 3 |
| Righe diverse nella sequenza delle richieste | 0 | |

## 6. Esito delle prove (ultima esecuzione di `run_tests.sh`)

| Passo | Esito |
|---|---|
| 1. 3.01 intatta; 3.02 rigenerata identica | OK |
| 2. Lint MQL5 | 3.01: 16 segnalazioni, 3.02: 15; tutte L9 (caratteri non Latin-1 già presenti nella 3.01); 0 bloccanti |
| 3. Compilazione g++ con stub severi | 3.01 e 3.02: 0 errori, 6 warning ciascuna, identici tra le due versioni; probe di severità OK |
| 4. Test deterministici del core | **139 OK, 0 falliti** |
| 5. Scenari d'integrazione (EA completo) | **291 OK, 0 falliti** su 31 scenari |
| 6. Confronto 3.01 / 3.02 | **5 OK, 0 falliti** |
| 7. Controprova S12 senza correzione | fallisce come atteso (3 controlli) |

**Core: 139 test** in 10 gruppi:

| Gruppo | Test |
|---|---|
| soglia al centesimo e scatto | 24 |
| tripId e doppi eventi | 12 |
| stato persistente | 15 |
| migrazione 3.01 | 11 |
| `BV3_Decide` e verdetto pre-invio | 14 |
| `BmxResumeGate` | 11 |
| calendario D0/D1/D2 | 22 |
| record d'istanza | 10 |
| segnali e confine | 13 |
| liquidazione e ambiguità | 7 |

Dettaglio in `tests/risultati/risultati_core_302.md`.

**Scenari: 291 controlli.** La tabella completa con atteso, osservato ed esito è in `tests/risultati/risultati_scenari_302.md`.

| Scenario | Cosa verifica | Controlli |
|---|---|---|
| S1 | lun → mar → mer; 9600,01 / 9600,00; registrazione prima delle chiusure; manuali e altri EA intatti; rimbalzo; confine dei segnali | 36 |
| S2a / S2b | venerdì con lunedì festivo dichiarato / riconosciuto dallo storico | 12 + 12 |
| S3 | riavvii in D0, D1, D2 | 14 |
| S4a / S4b | VPS spento per tutta D1 / fino a martedì sera | 5 + 5 |
| S5 | storico non sincronizzato: CALENDARIO DA VERIFICARE, nessuno sblocco anticipato | 8 |
| S6 | due istanze sullo stesso conto, terza avviata dopo la ripresa | 13 |
| S7a / S7b | migrazione di uno stop 3.01 attivo (3.01 reale), avvio in D0 / D1 | 10 + 10 |
| S8a–S8d | 3.01 confermata; conferme 3.01 che non sbloccano la 3.02; migrazione non verificabile; ricostruzione dal latch | 10 + 4 + 8 + 10 |
| S9a–S9c | file corrotti o assenti, latch perso | 8 + 8 + 8 |
| S10 | scrittura fallita allo scatto | 10 |
| S11 / S11c | rifiuti, chiusure parziali, mercato chiuso, timeout, fill tardivi, pendenti; perdita tra le due gambe | 13 + 5 |
| S12 | netting ambiguo: nessuna chiusura, segnalazione, ripresa dopo la chiusura manuale | 12 |
| S13 | BLOCCO CONTO permanente | 6 |
| S14 | nuovo scatto durante la pausa e dopo la ripresa | 11 |
| S15a / S15b | Strategy Tester con e senza persistenza, conto reale intatto | 6 + 6 |
| S16a–S16d | gio → ven → lun; ven → lun → mar; seduta ridotta; cambio d'anno | 6 × 4 |
| S17 | lunedì 23:59 Roma: martedì escluso per intero | 7 |
| S18 | settimana di disallineamento dell'ora legale | 8 |

## 7. Come ripetere le prove

Servono Linux (o WSL), g++ ≥ 11 e python3 ≥ 3.8. Non servono rete né MT5.

```bash
cd baricentro_v302/tests && sh run_tests.sh
```

Con la controprova della correzione S12 (circa un minuto in più):

```bash
cd baricentro_v302/tests && CONTROPROVA=1 sh run_tests.sh
```

Un singolo scenario con i dettagli (dopo una prima esecuzione completa):

```bash
cd baricentro_v302/tests && SCEN_VERBOSE=1 ./build/scenari_302 S1
```

Rigenerazione della 3.02 dalla 3.01:

```bash
cd baricentro_v302 && sh strumenti/genera_302/build_302.sh
```

Le uscite vanno in `tests/risultati/`. Il riepilogo dell'esecuzione è `riepilogo_esecuzione.txt`.

## 8. Limiti del simulatore

- Prezzo sintetico deterministico, non dati reali XAUUSD.
- Sessioni uguali per tutti i simboli: lun–gio 01:00–24:00 e ven 01:00–23:55, ora server.
- Nessuno slippage. `OrderCheck` e margine semplificati.
- La traduzione C++ verifica tipi e chiamate, ma non sostituisce il compilatore MQL5. Per questo serve comunque MetaEditor.
- Le 15 segnalazioni L9 riguardano caratteri non Latin-1 nei commenti e nelle stringhe, già presenti nella 3.01. MetaEditor le accetta, ma vanno controllate a vista nel pannello.

## 9. Comportamenti da conoscere (ereditati dalla 3.01, non modificati)

1. **Procedura del venerdì.** `WeekendModule` chiude **tutte** le posizioni del conto ancora aperte nella finestra del weekend, comprese quelle manuali e di altri EA. È il comportamento della 3.01 e non è stato toccato, perché la specifica chiede di lasciare invariata la procedura del venerdì.
2. **Posizioni senza SL sul conto.** Posizioni od ordini senza stop loss, anche manuali o di altri EA, rendono il rischio pre-ingresso «NON VERIFICABILE». Di conseguenza ritardano la ripresa dopo la pausa, e il pannello ne mostra il motivo.
3. **Netting ambiguo.** Le protezioni 3.01 impostano lo SL anche su una posizione ambigua, ma la 3.02 non la chiude. Va verificata e chiusa a mano: dopo la chiusura la ripresa avviene da sola.
