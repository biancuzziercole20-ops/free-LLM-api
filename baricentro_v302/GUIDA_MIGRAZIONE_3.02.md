# Guida di migrazione: da 3.01 a 3.02
Baricentro Momentum XAUUSD M15, variante No London.

## Cosa cambia

La 3.02 cambia solo il comportamento dopo lo stop interno del 4%:

1. Allo scatto il bot smette subito di aprire e chiude la propria esposizione (simbolo + magic).
2. Resta fermo per il resto della giornata di Roma (D0).
3. Salta interamente la giornata di mercato XAUUSD successiva (D1).
4. Dalla giornata di mercato seguente (D2) torna ad attendere un segnale nuovo, dopo i controlli locali.

La ripresa non dipende più da Account MetriX, da snapshot FTMO o da servizi esterni. Fuori dallo stop, a parità di dati, la 3.02 invia le stesse richieste di trading della 3.01.

## 1. Prima della sostituzione: salvare gli input effettivi

Per **ogni grafico** su cui gira la 3.01:

1. Apri le proprietà dell'EA (doppio clic sul nome in alto a destra, oppure F7), scheda **Input**.
2. Premi **Salva** e conserva il file `.set` con un nome riconoscibile (simbolo, magic, data).
3. Annota a parte `InpMagic`, `InpLotBase`, `InpLotAfterSLStreak`, `InpProfileLogin` e i valori del gruppo «10) Profilo conto FTMO».

I lotti predefiniti del sorgente (1,00 e 1,50) possono essere diversi da quelli che usi sul grafico. Fanno fede quelli del tuo `.set`, non i predefiniti.

## 2. Compilare la 3.02

1. Copia `Baricentro_Momentum_XAUUSD_v3_02_no_lond_integrato.mq5` in `MQL5\Experts\`. La 3.01 resta dov'è, non serve cancellarla.
2. Aprilo in MetaEditor e compila (F7). Il file è unico e non richiede include.
3. Verifica nella scheda Errori che il risultato sia **0 errori, 0 warning**. Se compare un messaggio, non usare l'EA e conserva il log di compilazione.

> Questa consegna non contiene un `.ex5`: in questo ambiente MetaEditor non era disponibile (vedi il riepilogo).

## 3. Caricare i vecchi `.set`

Carica il `.set` salvato al punto 1 (proprietà dell'EA, Input, **Carica**). Cinque input della 3.01 non esistono più: MT5 ignora le relative righe e gli altri valori restano validi.

| Input 3.01 rimosso | Perché |
|---|---|
| `InpFtmoCheckSec` | serviva a leggere lo snapshot di MetriX |
| `InpFtmoMaxDataAgeMin` | età massima del dato MetriX |
| `InpFtmoTolerance` | tolleranza del confronto con MetriX |
| `FtmoAcceptDerivedPermittedLoss` | uso di «Today's permitted loss» |
| `InpTesterSimulateFtmo` | conferma FTMO simulata nel tester |

Il gruppo 12 ora si chiama «Pannello» e contiene solo `InpShowPanel`. `InpEquityPathAckDay` resta, ma non si attiva mai da solo. `MaxDailyLossPercent` resta 4,0.

Dopo il caricamento ricontrolla a vista:
- **lotti**: `InpLotBase` e `InpLotAfterSLStreak` come nel tuo `.set`;
- **magic**: `InpMagic` uguale alla 3.01, altrimenti l'EA non riconosce le proprie posizioni;
- **profilo**: `InpProfileLogin` uguale al login del conto, piano, fase, capitale, limiti, data di inizio fase;
- **eccezioni di sessione**: `InpSessionExceptions` (ora server) con le festività note.

## 4. Mai due versioni attive insieme

- Rimuovi la 3.01 dal grafico **prima** di attaccare la 3.02, anche sullo stesso grafico.
- Non far girare 3.01 e 3.02 sullo stesso conto, nemmeno su grafici diversi. La 3.01 attenderebbe ancora MetriX dopo uno stop. Inoltre le due versioni non condividono lo stato di pausa: la 3.02 legge quello della 3.01, ma non il contrario.
- Evita di passare alla 3.02 mentre la 3.01 sta chiudendo posizioni. Aspetta che non ci siano ordini in corso.
- Evita il ritorno alla 3.01 durante una pausa della 3.02: la 3.01 non vede gli scatti registrati dalla 3.02.

## 5. File di stato: non cancellare nulla

Il passaggio **non richiede** di cancellare file di rischio o variabili globali.

| Elemento | Chi lo usa | Note |
|---|---|---|
| `Common\Files\BV3_risk_<login>.txt`, GV `BV3_TRIP_*`, `BV3_CONF_*`, `BV3_FTMOV_*` | 3.01 | la 3.02 li legge **in sola lettura** per la migrazione e non li modifica mai |
| `Common\Files\BV3_risk302_<server>_<login>.txt`, GV `B302T_*`, `B302B_*` | 3.02 | stato di rischio del conto, isolato per server |
| `Common\Files\BMX_P302_<server>_<login>_XAUUSD_<magic>.state` | 3.02 | pausa dell'istanza (giornata saltata, ripresa, confine dei segnali) |
| File con prefisso `T_` | 3.02 nel tester | solo se `InpPersistInTester=true`, mai mescolati con il conto reale |

Al primo avvio la 3.02 esamina la 3.01:

| Situazione della 3.01 | Cosa fa la 3.02 |
|---|---|
| Stop **attivo** (non confermato) | Lo adotta come pausa 3.02 con la stessa data D0. |
| Stop **già confermato** | Nessuna nuova pausa. |
| Dati illeggibili e nessun latch | Blocco prudenziale da oggi, con messaggio «MIGRAZIONE … non verificabile». |

In ogni caso il risultato compare nel log con la categoria **MIGRAZIONE**. Le vecchie conferme MetriX non sbloccano mai uno scatto della 3.02.

Se un file 3.02 risulta corrotto, l'EA ne conserva una copia `.corrotto_<ora>` e ricostruisce lo stato in modo prudente.

## 6. Provare la nuova logica in ambiente isolato

Prima di usarla sul conto, prova la 3.02 nello **Strategy Tester**:

1. Imposta XAUUSD, M15, modalità visuale, con gli input del tuo `.set`.
2. Imposta `InpProfileSimulated=true`. Vale solo nel tester: il profilo si applica al conto del tester, qualunque sia `InpProfileLogin`.
3. Lascia `InpPersistInTester=false` per prove ripetibili, senza file.
4. Per vedere un ciclo completo in poco tempo, abbassa **solo nel tester** `MaxDailyLossPercent` (per esempio 0,5). Il pannello deve mostrare in sequenza:
   - **STOP INTERNO**;
   - **PAUSA GIORNATA DI MERCATO** con D1 prevista e poi confermata;
   - **RIPRESA LOCALE** alla prima data utile.
5. Riporta `MaxDailyLossPercent` a 4,0 prima di qualsiasi uso reale.

Non provare la 3.02 su un terminale collegato a un conto con Algo Trading attivo finché non hai verificato compilazione e comportamento nel tester.

## 7. Cosa guardare dopo l'avvio

La riga **Stop/pausa** del pannello mostra uno di questi stati:

| Stato | Significato |
|---|---|
| ATTESA NUOVO SEGNALE | Nessun blocco. |
| STOP INTERNO | Scatto di oggi. |
| PAUSA GIORNATA DI MERCATO | Resto di D0 o giornata saltata. |
| CALENDARIO DA VERIFICARE | Storico non sincronizzato: nessuno sblocco anticipato. |
| LIQUIDAZIONE PENDENTE | Chiusure da completare o attribuzione ambigua da verificare a mano. |
| BLOCCO CONTO | Violazione del profilo: non decade per calendario. |
| DATI INSUFFICIENTI | Saldo di riferimento o salvataggio non disponibili. |
| ATTESA CONDIZIONI DI RIPRESA | D1 conclusa, ma una condizione locale (connessione, sessione, quotazioni, esposizione, rischio pre-ingresso) non è ancora soddisfatta: il motivo è nella riga sotto. |
| RIPRESA LOCALE — ATTESA NUOVO SEGNALE | Solo a transizione avvenuta; poi torna «ATTESA NUOVO SEGNALE». |

Il pannello riporta anche:
- saldo di riferimento delle 00:00 di Roma, equity e soglia;
- ora dello scatto;
- giornata saltata e prima data utile, con l'indicazione «prevista» o «confermata»;
- stato della liquidazione e motivo dell'attesa.

Lo stop interno è un controllo locale. Gap, slippage o disconnessioni possono superare qualsiasi stima: non c'è un limite monetario garantito. Il controllo locale non certifica lo stato ufficiale del conto presso FTMO.
