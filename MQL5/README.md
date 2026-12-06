# MACD_XAUUSD_Herkules — Expert Advisor per MetaTrader 5

Sorgente: [`MQL5/Experts/MACD_XAUUSD_Herkules.mq5`](Experts/MACD_XAUUSD_Herkules.mq5)

L'EA apre una posizione su XAUUSD quando la **linea principale del MACD calcolato su M30**
attraversa lo zero, con TakeProfit e StopLoss inviati insieme all'ordine. Ogni evento
(chiusura della candela che conferma il segnale, tick su cui viene presa la decisione,
deal eseguito) è registrato con data, ora e offset in **ora del server del broker**,
**UTC**, **Italia** (Europe/Rome) e **New York** (America/New_York), così ogni entrata
si può confrontare con la candela M30 sul grafico del broker.

In breve:

- strumento: il simbolo del grafico, purché contenga `XAUUSD` (anche con prefissi o suffissi,
  per esempio `XAUUSD.a`); point, tick size e limiti di negoziazione sono letti da quel simbolo;
- calcolo sempre su `PERIOD_M30`, qualunque sia il timeframe visualizzato;
- segnale: solo il passaggio per lo zero del buffer 0 (`MAIN_LINE`) di `iMACD`, letto sulle
  barre chiuse;
- un solo tentativo d'ingresso per incrocio, al massimo una posizione della strategia per simbolo;
- uscite: solo TP e SL;
- volume fisso (0,50 lotti predefiniti), indipendente dal saldo;
- nessun filtro orario: l'EA valuta i segnali in tutte le sessioni negoziabili offerte dal broker.
  Gli orari di Italia e New York servono solo a leggere e verificare gli eventi.

---

## 1. Installazione

1. In MetaTrader 5 apri **File → Apri cartella dati** (*File → Open Data Folder*).
2. Copia `MACD_XAUUSD_Herkules.mq5` nella cartella `MQL5\Experts\` della cartella dati.
3. Apri MetaEditor (**F4** dal terminale). Nel *Navigatore* di MetaEditor apri
   `Experts\MACD_XAUUSD_Herkules.mq5` e premi **F7** (*Compila*). Nella scheda *Errori* della
   *Casella degli strumenti* di MetaEditor devono comparire 0 errori; viene creato
   `MACD_XAUUSD_Herkules.ex5` accanto al sorgente.
4. Torna in MetaTrader 5: nel *Navigatore* (Ctrl+N), sotto *Expert Advisors*, fai clic destro →
   *Aggiorna*. Trascina **MACD_XAUUSD_Herkules** su un grafico **XAUUSD** del tuo broker
   (va bene qualunque timeframe; M30 è il più comodo per il confronto visivo).
5. Nella finestra dell'EA, scheda *Comune*, abilita **Consenti Algo Trading**; nella scheda
   *Input* imposta i parametri (vedi sotto, in particolare il profilo orario del broker).
   Sulla barra degli strumenti il pulsante **Algo Trading** deve essere attivo.
6. Apri la *Casella degli strumenti* (Ctrl+T) → scheda **Esperti**: devono comparire le righe
   `[AUTOTEST] superato`, `[AVVIO] ...` e, appena i dati M30 sono pronti, `[STATO] ricostruito`.

> Il sorgente è in ASCII puro (nessuna lettera accentata) per essere letto correttamente da
> qualunque versione di MetaEditor. Serve una build di MetaTrader 5 che supporti `input group`
> (build 2085 o successive).

---

## 2. Parametri di input

| Gruppo | Input | Predefinito | Significato |
|---|---|---|---|
| Strategia | `MacdVeloce` | 12 | Periodo EMA veloce |
| | `MacdLento` | 26 | Periodo EMA lenta |
| | `MacdSegnale` | 9 | Periodo della linea segnale (richiesto da `iMACD`; **non** usato per entrare) |
| | `MacdPrezzo` | `PRICE_CLOSE` | Prezzo applicato |
| Ordini | `VolumeLotti` | 0,50 | Volume fisso per ogni ingresso; non cambia al variare del saldo |
| | `MagicNumber` | 20260309 | Identifica le posizioni della strategia |
| | `TakeProfit` | 15 | Distanza del TP, nell'unità scelta in `UnitaDistanza` |
| | `StopLoss` | 15 | Distanza dello SL, nell'unità scelta in `UnitaDistanza` |
| | `UnitaDistanza` | `PUNTI_MT5` | `PUNTI_MT5`: valore × `SYMBOL_POINT`. `PREZZO`: valore come variazione diretta della quotazione dell'oro |
| | `DeviazionePunti` | 30 | Slippage massimo richiesto al server (punti MT5) |
| | `SpreadMaxPunti` | 0 | Spread massimo accettato (punti MT5); 0 = nessun limite |
| Fusi orari | `ProfiloBroker` | `AUTO live` | Come ricavare l'UTC dall'ora del server (vedi § 5) |
| | `OffsetFissoMinuti` | 120 | Profilo FISSO: offset UTC del server in minuti (120 = UTC+2) |
| | `OffsetInvernoMinuti` | 120 | Profilo STAGIONALE: offset nel periodo invernale |
| | `OffsetEstateMinuti` | 180 | Profilo STAGIONALE: offset nel periodo estivo |
| | `CalendarioBroker` | `USA` | Profilo STAGIONALE: date in cui il broker cambia offset (USA o UE) |
| | `VerificaProfiloLive` | true | In live confronta il profilo manuale con l'offset rilevato su un tick fresco |
| Diagnostica | `LogOgniBarra` | false | Registra il MACD di ogni barra M30 chiusa (utile per le verifiche) |
| | `Autotest` | true | Esegue le verifiche interne in `OnInit`; se una fallisce l'EA non parte |
| | `Pannello` | true | Mostra sul grafico stato, profilo e orari dell'ultimo tick |
| | `Marcatori` | true | Disegna una freccia sulla candela M30 che conferma ogni segnale |

Gli input dei fusi orari influenzano **solo** il testo dei log e del pannello: segnali, ordini
e prezzi non cambiano (vedi § 7.6).

---

## 3. Segnale e gestione

### 3.1 Lettura del MACD

- L'handle `iMACD(_Symbol, PERIOD_M30, 12, 26, 9, PRICE_CLOSE)` viene creato in `OnInit` e
  rilasciato in `OnDeinit` con `IndicatorRelease`.
- Al **primo tick della nuova barra M30** l'EA legge la barra appena chiusa (shift 1) dal
  buffer 0 (`MAIN_LINE`), dopo aver controllato `BarsCalculated` e l'esito di `CopyBuffer`
  e che l'orario della barra letta coincida con quello della barra appena chiusa.
- Se i dati dell'indicatore non sono ancora pronti, la lettura viene ripetuta sui tick
  successivi della stessa barra (riga `[ATTESA DATI]`, registrata una volta per barra).
- La candela ancora aperta non viene mai considerata: le sue oscillazioni intorno allo zero
  sono ignorate.

### 3.2 Regola dell'incrocio

Il segno della barra appena chiusa viene confrontato con quello dell'**ultima barra chiusa
precedente con MACD diverso da zero**:

- da negativo a positivo → **BUY**;
- da positivo a negativo → **SELL**;
- un valore uguale a zero non genera ordini e conserva l'ultimo segno noto (anche con più
  zeri consecutivi). Per assorbire il solo rumore numerico, |MACD| < 1·10⁻¹⁰ vale zero.

| Chiusure M30 successive | Esito |
|---|---|
| −0,12 → +0,03 | BUY sulla barra +0,03 |
| +0,08 → 0 → −0,02 | SELL sulla barra −0,02 |
| −0,05 → 0 → −0,01 | nessun ordine |
| +0,10 → 0 → 0 → 0 → −0,10 | SELL sull'ultima barra |

### 3.3 Un tentativo per incrocio, avvio, riavvio e disconnessioni

- Ogni barra chiusa viene elaborata una sola volta: i tick successivi della stessa barra non
  possono generare un secondo segnale. Se l'ordine viene rifiutato, l'incrocio è comunque
  consumato e non si riprova.
- **All'avvio** (anche dopo un cambio di timeframe o di parametri) l'EA ricostruisce l'ultimo
  segno noto dalle barre M30 chiuse e **non apre ordini**: attende un nuovo incrocio. Se l'ultima
  barra chiusa conteneva un incrocio avvenuto prima dell'avvio, il log lo segnala e non lo
  esegue. Per questo un riavvio a metà candela non duplica un ordine.
- **Dopo una disconnessione** che ha fatto perdere barre (la barra appena chiusa non è quella
  successiva all'ultima elaborata), l'EA registra `[STATO] continuita' persa`, ricostruisce lo
  stato e attende un nuovo incrocio.

### 3.4 Una sola posizione

- Conto **hedging**: le posizioni della strategia sono individuate per simbolo e `MagicNumber`;
  se ce n'è una aperta, il segnale viene consumato e saltato (`posizione aperta`), anche se è
  di direzione opposta.
- Conto **netting**: se esiste già una posizione sul simbolo (di qualunque provenienza),
  l'ingresso viene saltato (`posizione aperta sul simbolo (conto netting)`).
- Quando la posizione si chiude per TP o SL (riga `[DEAL USCITA]`), l'EA attende il prossimo
  incrocio. Non ci sono altre uscite.

---

## 4. Take profit, stop loss ed esecuzione

### 4.1 Calcolo dei livelli

- BUY: entrata di riferimento = **Ask** corrente; SL sotto, TP sopra.
- SELL: entrata di riferimento = **Bid** corrente; SL sopra, TP sotto.
- `PUNTI_MT5`: distanza = valore × `SYMBOL_POINT`. `PREZZO`: distanza = valore.

Con entrata di riferimento 3.000,00, point e tick size 0,01:

| Unità | BUY SL | BUY TP | SELL SL | SELL TP |
|---|---|---|---|---|
| `PUNTI_MT5` (15 / 15) | 2.999,85 | 3.000,15 | 3.000,15 | 2.999,85 |
| `PREZZO` (15 / 15) | 2.985,00 | 3.015,00 | 3.015,00 | 2.985,00 |

> **Attenzione ai valori predefiniti.** In `PUNTI_MT5` 15 punti su XAUUSD valgono
> tipicamente 0,15 USD, cioè meno dello spread abituale dell'oro. Quando lo spread supera
> 15 punti lo SL di un BUY finisce sopra il Bid (e quello di un SELL sotto l'Ask): il broker
> non può accettarlo e l'EA salta il segnale con il motivo `SL troppo vicino al Bid` /
> `SL troppo vicino all'Ask`. È il comportamento richiesto (nessun allargamento automatico).
> Per distanze di 15 USD usa `UnitaDistanza = PREZZO`.

### 4.2 Controlli prima dell'invio

Se uno di questi controlli fallisce il segnale viene saltato e il log riporta motivo e valori
(`[SEGNALE SALTATO]`); le distanze non vengono mai allargate né arrotondate in silenzio.

1. Posizione/ordine della strategia già presente (§ 3.4).
2. Permessi: Algo Trading del terminale e dell'EA, trading consentito sul conto e agli EA,
   modalità di trading del simbolo (disabilitato, sola chiusura, solo BUY/solo SELL), ordini a
   mercato, SL e TP consentiti dal simbolo.
3. Sessioni di trading del simbolo definite dal broker (orario server).
4. Quotazione valida e spread corrente (limite opzionale `SpreadMaxPunti`).
5. Volume: minimo, massimo, step e limite complessivo del simbolo.
6. Livelli SL/TP sulla griglia del tick (`SYMBOL_TRADE_TICK_SIZE`); se un livello cade fuori
   griglia il segnale viene saltato (`SL fuori dalla griglia del tick`).
7. Distanza minima degli stop (`SYMBOL_TRADE_STOPS_LEVEL`, almeno 1 punto) verificata sia sul
   lato di riferimento sia sul **lato di chiusura** del mercato: Bid per BUY, Ask per SELL.
8. Margine libero sufficiente (`OrderCalcMargin`).

### 4.3 Invio ed esito

- L'ordine è inviato con `CTrade` (Magic Number configurabile), con SL e TP già nell'ordine e
  con il primo filling consentito dal simbolo tra FOK, IOC e RETURN.
- Il log distingue:
  - `[ORDINE INVIATO]`: richiesta, quotazione usata, SL/TP richiesti;
  - `[ORDINE RIFIUTATO]`: retcode del server e descrizione, errore del terminale, nessun nuovo tentativo;
  - `[ORDINE ESEGUITO]` (o `[ORDINE ACCETTATO]` per retcode 10008 *placed*): retcode, ticket di ordine e deal, prezzo confermato;
  - `[DEAL INGRESSO]`: istante effettivo del deal, prezzo eseguito, slippage rispetto alla
    quotazione usata, SL e TP **accettati** (letti dalla posizione) e distanza effettiva dal
    prezzo eseguito. Uno slippage cambia queste distanze.
- Se il broker aprisse la posizione senza SL/TP, il log lo segnala e l'EA prova una sola volta
  a impostare gli stessi livelli richiesti (mai distanze più larghe), se sono ancora validi.

---

## 5. Orari: Italia e New York

### 5.1 Conversione

Per ogni evento l'EA parte dal **timestamp del server del broker**, ricava l'**istante UTC**
con il profilo del broker e da lì converte separatamente verso le due città:

| Città | Fuso IANA | Ora solare | Ora legale | Ora legale (intervallo UTC, inizio incluso, fine esclusa) |
|---|---|---|---|---|
| Italia | Europe/Rome | CET = UTC+1 | CEST = UTC+2 | ultima domenica di marzo 01:00 UTC → ultima domenica di ottobre 01:00 UTC |
| New York | America/New_York | EST = UTC−5 | EDT = UTC−4 | dal 2007: seconda domenica di marzo 07:00 UTC → prima domenica di novembre 06:00 UTC |

Le transizioni sono calcolate per l'anno di ogni evento. Per gli anni 1987–2006 New York
usa la regola allora in vigore (prima domenica di aprile → ultima domenica di ottobre); per
Roma prima del 1996 e New York prima del 1987 la città viene indicata come N/D. Ogni orario
riporta giorno della settimana, data, ora e offset, quindi i passaggi di mezzanotte sono
evidenti (per esempio 15/07 20:30 a New York = 16/07 02:30 a Roma).

### 5.2 Profilo del broker (`ProfiloBroker`)

| Profilo | Quando usarlo | Come funziona |
|---|---|---|
| `AUTO live` | conto reale/demo, VPS con orologio sincronizzato | Su ogni tick fresco confronta l'ora del tick con `TimeGMT()` e arrotonda la differenza al quarto d'ora. Se lo scarto supera 90 s il rilevamento è considerato non affidabile (`[OFFSET]`). L'offset rilevato vale per eventi entro 12 ore dal rilevamento (un cambio d'ora del broker può avvenire nel weekend); per eventi più lontani: N/D. **Nello Strategy Tester non funziona**: N/D. |
| `FISSO` | broker con offset costante tutto l'anno | `UTC = server − OffsetFissoMinuti`. |
| `STAGIONALE` | broker che cambia offset tra inverno ed estate | Offset invernale/estivo e calendario delle transizioni (USA o UE) applicato dal broker; l'offset è calcolato per la data del singolo evento. Un'ora server ripetuta al cambio d'ora resta ambigua → N/D. |
| `NESSUNO` | nessuna informazione sul broker | Solo ora server, conversione N/D. |

Non bisogna presumere che il server sia sempre un'ora avanti rispetto a Roma: molti broker
usano UTC+2 in inverno e UTC+3 in estate con il calendario USA (chiusura giornaliera alle
17:00 di New York), quindi rispetto a Roma la differenza è 1 ora per gran parte dell'anno ma
2 ore nelle settimane tra il cambio d'ora americano e quello europeo. Va verificato per il
proprio broker.

Quando la conversione non è possibile (profilo mancante, ora ambigua), l'EA conserva l'ora
del server, scrive `conversione N/D: <motivo>` e **continua a valutare i segnali**.

Con `VerificaProfiloLive = true` e profilo FISSO o STAGIONALE, in live l'EA confronta il
profilo con l'offset rilevato su un tick fresco e scrive `[OFFSET] profilo broker confermato`
oppure un `[AVVISO]` se non coincidono.

### 5.3 Come verificare l'offset del broker

1. Sincronizza l'orologio del computer/VPS (Windows: *Impostazioni → Data e ora → Sincronizza
   ora*, oppure `w32tm /resync` da prompt amministratore).
2. A mercato aperto apri la *Finestra di mercato* (Ctrl+M): l'ora in alto è l'ora del server
   dell'ultima quotazione. Nello stesso istante leggi l'ora UTC da una fonte affidabile
   (per esempio l'orologio di sistema in UTC).
3. Offset del broker = ora server − ora UTC, arrotondato al quarto d'ora (es. 15:30:04 − 13:30:01 → +2:00).
4. Con il profilo `AUTO live` lo stesso confronto compare nel log: `[OFFSET] offset del broker
   rilevato live: UTC+02:00 | tick server ... | TimeGMT() ...`.
5. Per i backtest ripeti il controllo in una data estiva e in una invernale e imposta
   `FISSO` o `STAGIONALE` di conseguenza.

### 5.4 Strategy Tester e storico

Nello Strategy Tester `TimeGMT()` coincide con l'ora server simulata, quindi il rilevamento
automatico non è possibile: imposta un profilo esplicito (`FISSO` oppure `STAGIONALE` con
offset e calendario del broker). Con `AUTO live` nel tester l'EA lo segnala all'avvio e
scrive `conversione N/D` negli orari, senza cambiare nulla nel trading.

---

## 6. Formato del log

Per ogni segnale vengono registrati separatamente:

1. la **chiusura prevista della candela** che conferma il segnale (apertura + 30 minuti);
2. l'**istante del tick di decisione** (con i millisecondi);
3. l'**istante del deal**, se eseguito (con i millisecondi): mai l'orario nominale della candela.

L'identificativo della candela nel log è sempre la sua **ora di apertura** (`barra 2026.03.09 15:00`).

Esempio **ipotetico**, server UTC+2 (`ProfiloBroker = FISSO`, `OffsetFissoMinuti = 120`),
9 marzo 2026, candela M30 aperta alle 15:00 e chiusa alle 15:30 server, con
`UnitaDistanza = PUNTI_MT5` e spread di 5 punti:

```text
[SEGNALE] barra 2026.03.09 15:00 | chiusura M30 | server lun 09/03/2026 15:30:00 (+02:00) | UTC lun 09/03/2026 13:30:00 | Roma lun 09/03/2026 14:30:00 CET (+01:00) | New York lun 09/03/2026 09:30:00 EDT (-04:00) | MACD -0.12000 (barra 2026.03.09 14:30) -> +0.03000 | BUY
[SEGNALE] barra 2026.03.09 15:00 | tick decisione | server lun 09/03/2026 15:30:00.412 (+02:00) | UTC lun 09/03/2026 13:30:00.412 | Roma lun 09/03/2026 14:30:00.412 CET (+01:00) | New York lun 09/03/2026 09:30:00.412 EDT (-04:00) | Bid 2999.95 Ask 3000.00
[ORDINE INVIATO] barra 2026.03.09 15:00 | BUY 0.50 lotti | quotazione usata Ask 3000.00 (Bid 2999.95, Ask 3000.00, spread 5 pt) | SL 2999.85 | TP 3000.15 | PUNTI_MT5 SL 15.00 TP 15.00 | deviazione 30 pt | filling FOK | commento 'HRK 2026.03.09 15:00'
[ORDINE ESEGUITO] barra 2026.03.09 15:00 | BUY | retcode 10009 (...) | ordine #... | deal #... | volume eseguito 0.50 | prezzo confermato dal server 3000.02
[DEAL INGRESSO] barra 2026.03.09 15:00 | deal | server lun 09/03/2026 15:30:02.118 (+02:00) | UTC lun 09/03/2026 13:30:02.118 | Roma lun 09/03/2026 14:30:02.118 CET (+01:00) | New York lun 09/03/2026 09:30:02.118 EDT (-04:00) | deal #... posizione #... | BUY 0.50 | quotazione usata Ask 3000.00 | prezzo eseguito 3000.02 | slippage +2 pt (sfavorevole) | SL richiesto 2999.85 accettato 2999.85 | TP richiesto 3000.15 accettato 3000.15 | distanza effettiva dal prezzo eseguito: SL 17 pt (0.17), TP 13 pt (0.13)
```

Le 09:30 di New York qui sono solo un esempio di conversione, non un orario di entrata.

Segnali saltati (esempi ipotetici):

```text
[SEGNALE SALTATO] barra 2026.03.09 15:00 | BUY | motivo: SL troppo vicino al Bid | valori: Ask 3000.00, Bid 2999.80, SL 2999.85 (-5 pt dal Bid), TP 3000.15 (35 pt dal Bid), minimo 1 pt (stops level 0 pt), spread 20 pt | segnale consumato, attendo il prossimo incrocio
[SEGNALE SALTATO] barra 2026.03.09 17:30 | SELL | motivo: posizione aperta | valori: posizioni strategia 1, posizioni sul simbolo 1, conto hedging | segnale consumato, attendo il prossimo incrocio
```

Conversione non disponibile (per esempio `AUTO live` nello Strategy Tester):

```text
server lun 09/03/2026 15:30:00 (offset N/D) | UTC N/D | Roma N/D | New York N/D | conversione N/D: profilo AUTO non disponibile nello Strategy Tester (impostare FISSO o STAGIONALE)
```

Altre etichette: `[AVVIO]`, `[AUTOTEST]`, `[STATO]` (ricostruzione e continuità delle barre),
`[ATTESA DATI]`, `[BARRA]` (con `LogOgniBarra`), `[OFFSET]`, `[AVVISO]`, `[DEAL USCITA]`
(chiusura per TP/SL con profitto, swap e commissione), `[ARRESTO]`.

Dove leggere il log:

- **Live**: *Casella degli strumenti* (Ctrl+T) → scheda **Esperti**. I file sono in
  `<cartella dati>\MQL5\Logs\AAAAMMGG.log`. La scheda *Diario* del terminale contiene invece
  gli eventi del terminale (connessione, ordini lato terminale).
- **Strategy Tester**: finestra del tester (Ctrl+R) → scheda **Diario**, che raccoglie anche le
  righe stampate dall'EA. I file sono in `<cartella dati>\Tester\...\logs\` (dal Diario: clic
  destro → *Apri*).

---

## 7. Procedura di verifica

### 7.1 Autotest all'avvio

Con `Autotest = true` (predefinito) l'EA esegue in `OnInit` le verifiche della propria logica
pura e scrive `[AUTOTEST] superato: N verifiche riuscite, 0 fallite`. Se una verifica fallisce
la riga `[AUTOTEST] FALLITO: ...` indica quale, e l'EA non parte (`INIT_FAILED`). Coprono:

- i sei casi orari del § 7.5 e i controlli un secondo prima e all'istante delle transizioni di
  Roma e New York (2026 e 2027), ore ripetute e saltate;
- profili FISSO, STAGIONALE (USA e UE, compresi ora saltata e ora ripetuta), NESSUNO, AUTO non risolto;
- la riga di log dell'esempio (§ 6) e il deal due secondi dopo;
- le sequenze MACD del § 3.2, zeri consecutivi, segno iniziale ignoto, tick ripetuti,
  riavvio sulla stessa barra, ricostruzione con zeri finali;
- una posizione per strategia (hedging e netting);
- i livelli SL/TP del § 4.1, la griglia del tick, gli stop troppo vicini al Bid/all'Ask,
  spread e volume.

### 7.2 Backtest nello Strategy Tester

1. Apri il tester: **Visualizza → Tester strategie** (Ctrl+R).
2. Scheda *Impostazioni*:
   - **Expert**: `MACD_XAUUSD_Herkules`;
   - **Simbolo**: XAUUSD del tuo broker (con l'eventuale suffisso);
   - **Timeframe**: **M30**;
   - **Date**: un intervallo a scelta, possibilmente a cavallo di un cambio d'ora;
   - **Modellazione**: **Ogni tick basato su tick reali** se il broker li fornisce, altrimenti *Ogni tick*;
   - **Deposito**: **100000** (USD), leva del conto reale;
   - spunta **Visualizzazione** per seguire il grafico.
3. Scheda *Input*: imposta `ProfiloBroker = FISSO` o `STAGIONALE` con gli offset del broker
   (§ 5.3) e, per un controllo fine, `LogOgniBarra = true`.
4. Avvia. Al termine controlla la scheda **Diario** (righe dell'EA), *Backtest* (risultati)
   e il grafico.

### 7.3 Controllo visivo del segnale con il MACD standard M30

1. Sul grafico M30 del tester in visualizzazione (o su un grafico M30 live) aggiungi
   **Inserisci → Indicatori → Oscillatori → MACD** con EMA veloce 12, EMA lenta 26, SMA MACD 9,
   *Applica a*: Close (se l'EA non lo mostra già nella sottofinestra).
2. Nel MACD standard di MetaTrader 5 la linea principale è disegnata come **istogramma**: un
   BUY corrisponde alla prima barra dell'istogramma sopra lo zero dopo barre sotto lo zero (gli
   zeri esatti non contano), un SELL al contrario.
3. Apri la **Finestra dati** (Ctrl+D) e porta il mouse sulla candela con l'ora di apertura
   indicata nel log (`barra 2026.03.09 15:00`): il valore *MACD* coincide con quello del log
   (il log usa più decimali dell'indicatore).
4. L'ingresso avviene sul **primo tick della candela successiva**: confronta l'orario
   `tick decisione` e quello `[DEAL INGRESSO]` con l'apertura della candela successiva e la
   freccia del deal disegnata dal tester.
5. Le frecce dell'EA (`Marcatori = true`) sono sulla candela di conferma: verde/rossa se
   l'ordine è stato eseguito, grigia se il segnale è stato saltato, arancione se rifiutato.
   Il tooltip riporta l'esito.

### 7.4 Casi da verificare

| Caso | Come osservarlo | Atteso nel log |
|---|---|---|
| BUY | barra MACD positiva dopo una negativa | `[SEGNALE] ... -> +... \| BUY` seguito da `[ORDINE ...]` o `[SEGNALE SALTATO]` |
| SELL | barra MACD negativa dopo una positiva | `[SEGNALE] ... -> -... \| SELL` |
| Tocco dello zero | con `LogOgniBarra = true`, barra con MACD 0 | `[BARRA] ... MACD 0 \| zero: conservato l'ultimo segno noto`; nessun segnale se dopo lo zero il segno non cambia |
| Tick ripetuti | qualunque incrocio | una sola coppia di righe `[SEGNALE]` per ciascuna `barra ...` |
| Riavvio sulla stessa barra | su un conto demo, dopo un ingresso rimuovi e ricollega l'EA (o cambia timeframe) nella stessa candela M30 | `[STATO] ricostruito (avvio) ... l'incrocio sulla barra ... e' precedente all'avvio: non viene eseguito`, nessun nuovo `[ORDINE INVIATO]` |
| Posizione già aperta | incrocio successivo prima di TP/SL | `[SEGNALE SALTATO] ... motivo: posizione aperta` (anche se opposto) |
| Netting | su un conto netting, con una posizione manuale sul simbolo | `motivo: posizione aperta sul simbolo (conto netting)` |
| Stop troppo vicini | `UnitaDistanza = PUNTI_MT5`, 15/15, spread > 15 punti (oppure `StopLoss = 1`) | `motivo: SL troppo vicino al Bid` (BUY) o `SL troppo vicino all'Ask` (SELL) con i valori |
| Ordine rifiutato dal server | per esempio volume non consentito dal conto | `[ORDINE RIFIUTATO] ... retcode ...`, nessun nuovo tentativo |

### 7.5 Casi orari

Data di partenza a New York → Roma (tutti verificati dall'autotest e dai test esterni):

| New York | Roma | Note |
|---|---|---|
| ven 06/03/2026 09:30 EST | ven 06/03/2026 15:30 CET | entrambe in ora solare |
| lun 09/03/2026 09:30 EDT | lun 09/03/2026 14:30 CET | USA già in ora legale, Italia no |
| lun 30/03/2026 09:30 EDT | lun 30/03/2026 15:30 CEST | entrambe in ora legale |
| lun 26/10/2026 09:30 EDT | lun 26/10/2026 14:30 CET | Italia tornata all'ora solare, USA no |
| lun 02/11/2026 09:30 EST | lun 02/11/2026 15:30 CET | entrambe in ora solare |
| mer 15/07/2026 20:30 EDT | gio 16/07/2026 02:30 CEST | passaggio di mezzanotte |

Subito prima e subito dopo le transizioni del 2026:

| Istante UTC | Ora locale |
|---|---|
| 29/03/2026 00:59:59 | Roma 01:59:59 CET (+01:00) |
| 29/03/2026 01:00:00 | Roma 03:00:00 CEST (+02:00) |
| 25/10/2026 00:59:59 | Roma 02:59:59 CEST (+02:00) |
| 25/10/2026 01:00:00 | Roma 02:00:00 CET (+01:00) |
| 08/03/2026 06:59:59 | New York 01:59:59 EST (−05:00) |
| 08/03/2026 07:00:00 | New York 03:00:00 EDT (−04:00) |
| 01/11/2026 05:59:59 | New York 01:59:59 EDT (−04:00) |
| 01/11/2026 06:00:00 | New York 01:00:00 EST (−05:00) |

### 7.6 Invarianza rispetto ai fusi orari

A parità di storico, input di trading e spread, cambiare la visualizzazione dei fusi deve
lasciare identici segnali, operazioni e prezzi. Per verificarlo:

1. esegui un backtest con `ProfiloBroker = FISSO` (o `STAGIONALE`);
2. ripeti lo stesso backtest (stesso simbolo, date, modellazione, deposito, spread e input di
   trading) cambiando solo `ProfiloBroker` (per esempio `NESSUNO`) o gli offset;
3. confronta numero di operazioni, profitto e l'elenco dei deal (scheda *Backtest*, clic destro
   → *Report* → esporta): orari, prezzi, SL e TP devono coincidere. Cambiano solo le colonne
   UTC/Roma/New York nel Diario.

Nel codice gli input dei fusi orari sono letti solo nella sezione `HRK_FUSI`, che produce
testo per il log; `MQL5/tests/run_tests.sh` lo controlla automaticamente.

### 7.7 Test automatici fuori da MetaTrader (facoltativi)

La logica pura dell'EA (calendario, fusi, stato del segnale, livelli, validazioni, autotest)
sta nel blocco `HRK_PURE_BEGIN … HRK_PURE_END` del sorgente e non usa funzioni del terminale.
Su Linux, macOS o WSL con `g++` e il database dei fusi IANA (`/usr/share/zoneinfo`):

```bash
bash MQL5/tests/run_tests.sh
```

Lo script estrae il blocco dal `.mq5`, lo compila con uno shim minimo dei tipi MQL5 e verifica:
l'autotest dell'EA; il calendario contro `gmtime_r`; offset e sigle di Roma (1996–2037) e New
York (1987–2037) contro IANA ogni 15 minuti e un secondo prima di ogni transizione; la
conversione ora locale → UTC con ore ripetute e saltate; i profili STAGIONALE USA e UE; i casi
orari del § 7.5 ricalcolati con `mktime` di IANA. Controlla inoltre che gli input dei fusi
compaiano solo nella sezione `HRK_FUSI` e che il sorgente sia ASCII.

Lo stesso script lancia anche `MQL5/tests/compile_check.py` (serve `python3`): traduce
l'**intero** `.mq5` in C++ con sostituzioni solo sintattiche e lo compila con
`MQL5/tests/mql5_api_stub.h`, che dichiara le funzioni, le costanti, le strutture e la classe
`CTrade` usate dall'EA con le firme della documentazione MQL5 e di `Trade.mqh`. Fallisce con
qualunque errore o avviso: nomi inesistenti, numero o tipo di argomenti sbagliati, una
proprietà `double` letta con `SymbolInfoInteger`, numeri sommati a stringhe (anche a un letterale), due letterali sommati, funzioni con un
percorso senza `return`, conversioni che perdono dati. È un controllo in più, **non**
sostituisce la compilazione con F7 in MetaEditor (§ 1).

---

## 8. Note e limiti

- Le regole dell'ora legale sono quelle attuali; un'eventuale modifica futura (UE o USA)
  richiede l'aggiornamento delle funzioni `HrkInizioLegale*` / `HrkFineLegale*`.
- Il profilo `AUTO live` dipende dall'orologio del computer/VPS: se non è sincronizzato il
  log lo segnala e la conversione diventa N/D.
- Il controllo delle sessioni usa la specifica del simbolo fornita dal broker; se il broker
  non la pubblica, decide il server.
- Gli esempi di log sono ipotetici: prezzi, ticket e millisecondi dipendono dal broker.
- L'EA non garantisce risultati di trading: provalo prima su conto demo e nello Strategy Tester.
