# Risultati degli scenari d'integrazione 3.02

EA completo tradotto in C++ ed eseguito nel runtime MT5 simulato (tests/sim). Prezzo sintetico deterministico, conto 10.000 USD, login 555, server "Sim-Server", magic 26112701, lotto 0,20, commissione 2,5 USD per lotto e lato. Ogni scenario gira in un processo separato.

Totale controlli: 296, OK 296, FALLITI 0.


## S1

Scatto lunedi' 02/06/2025 14:07:30 Roma (meta' M15): 9600,01 non scatta, 9600,00 scatta; registrazione prima delle chiusure; chiusa solo l'esposizione del bot (presenti posizioni manuali e di un altro EA); rimbalzo dell'equity; pausa martedi'; ripresa mercoledi'; segnali solo dopo il confine.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S1.01 | equity 9600,01 (soglia 9600,00): nessuno scatto | 0 | 0 | OK |
| S1.02 | etichetta prima dello scatto | ATTESA NUOVO SEGNALE | ATTESA NUOVO SEGNALE | OK |
| S1.03 | tripId = data di Roma + secondi (14:07:30) | 2025060250850 | 2025060250850 | OK |
| S1.04 | un solo messaggio SCATTO nell'intero scenario | 1 | 1 | OK |
| S1.05 | file di rischio con lo scatto gia' scritto alla prima chiusura | true | true | OK |
| S1.06 | latch GV dello scatto gia' impostato alla prima chiusura | 2025060250850 | 2025060250850 | OK |
| S1.07 | posizioni del bot dopo lo scatto | 0 | 0 | OK |
| S1.08 | posizione manuale (magic 0) non toccata | true | true | OK |
| S1.09 | posizione di un altro EA (magic 777) non toccata | true | true | OK |
| S1.10 | nessuna chiusura inviata su posizioni non del bot | 0 | 0 | OK |
| S1.11 | etichetta in D0 dopo lo scatto | STOP INTERNO | STOP INTERNO | OK |
| S1.12 | rimbalzo a 10100: etichetta invariata | STOP INTERNO | STOP INTERNO | OK |
| S1.13 | rimbalzo: pausa ancora attiva | true | true | OK |
| S1.14 | martedi' (D1) a meta' giornata | PAUSA GIORNATA DI MERCATO | PAUSA GIORNATA DI MERCATO | OK |
| S1.15 | martedi' 23:59:50 Roma | PAUSA GIORNATA DI MERCATO | PAUSA GIORNATA DI MERCATO | OK |
| S1.16 | martedi' 23:59:50: pausa attiva | true | true | OK |
| S1.17 | mercoledi' 00:10 Roma: ripresa locale avvenuta | true | true | OK |
| S1.18 | nessuna apertura da scatto a fine D1 | 0 | 0 | OK |
| S1.19 | confine dei segnali >= mercoledi' 00:00 Roma | true | true | OK |
| S1.20 | D0 registrata | 20250602 | 20250602 | OK |
| S1.21 | D1 registrata (martedi') | 20250603 | 20250603 | OK |
| S1.22 | ripresa legata alla D0 | 20250602 | 20250602 | OK |
| S1.23 | pannello D0: riferimento, soglia ed equity | true | true | OK |
| S1.24 | pannello D0: giornata saltata prevista e D2 | true | true | OK |
| S1.25 | pannello D1: giornata saltata | true | true | OK |
| S1.26 | pannello D2: RIPRESA LOCALE | true | true | OK |
| S1.27 | pannello senza RESET FTMO CONFERMATO | false | false | OK |
| S1.28 | nessun file FTMO/MetriX aperto | false | false | OK |
| S1.29 | nessun messaggio ripetuto a ogni tick (stesso testo al massimo 2 volte in 15 minuti) | true | true | OK |
| S1.30 | dopo la ripresa il bot torna ad aprire (gio-ven) | true | true | OK |
| S1.31 | alla ripresa: conferme e attese del motore solo dopo il confine | true | true | OK |
| S1.32 | alla ripresa: nessun segnale in attesa di invio | false | false | OK |
| S1.33 | segnali dopo la ripresa: nessuna barra chiusa entro il confine (32 segnali) | 0 | 0 | OK |
| S1.34 | segnali dopo la ripresa esaminati | true | true | OK |
| S1.36 | controllo dello strumento: con un confine futuro le barre citate risultano violazioni | true | true | OK |
| S1.35 | nessun segnale creato durante la pausa (pendente mai attivo) | 0 | 0 | OK |

## S2a

Scatto venerdi', lunedi' festivo dichiarato in InpSessionExceptions: pausa martedi', ripresa mercoledi'.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S2a.01 | scatto venerdi' 06/06 16:20 Roma (16:20 = 58800 s) | 2025060658800 | 2025060658800 | OK |
| S2a.02 | etichetta venerdi' dopo lo scatto | STOP INTERNO | STOP INTERNO | OK |
| S2a.03 | lunedi' festivo: pausa attiva (non conta come giornata saltata) | true | true | OK |
| S2a.04 | etichetta lunedi' festivo | PAUSA GIORNATA DI MERCATO | PAUSA GIORNATA DI MERCATO | OK |
| S2a.05 | martedi': pausa attiva (giornata saltata) | true | true | OK |
| S2a.06 | etichetta martedi' | PAUSA GIORNATA DI MERCATO | PAUSA GIORNATA DI MERCATO | OK |
| S2a.07 | pannello martedi': D1 2025.06.10 confermata | true | true | OK |
| S2a.08 | martedi' 23:59:50: pausa ancora attiva | true | true | OK |
| S2a.09 | mercoledi' 00:10 Roma: ripresa | true | true | OK |
| S2a.10 | D1 registrata = martedi' 10/06 | 20250610 | 20250610 | OK |
| S2a.11 | nessuna apertura da scatto a mercoledi' | 0 | 0 | OK |
| S2a.12 | aperture dopo la ripresa | true | true | OK |

## S2b

Come S2a ma festivo NON dichiarato: riconosciuto dallo storico sincronizzato senza barre.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S2b.01 | scatto venerdi' 06/06 16:20 Roma (16:20 = 58800 s) | 2025060658800 | 2025060658800 | OK |
| S2b.02 | etichetta venerdi' dopo lo scatto | STOP INTERNO | STOP INTERNO | OK |
| S2b.03 | lunedi' festivo: pausa attiva (non conta come giornata saltata) | true | true | OK |
| S2b.04 | etichetta lunedi' festivo | PAUSA GIORNATA DI MERCATO | PAUSA GIORNATA DI MERCATO | OK |
| S2b.05 | martedi': pausa attiva (giornata saltata) | true | true | OK |
| S2b.06 | etichetta martedi' | PAUSA GIORNATA DI MERCATO | PAUSA GIORNATA DI MERCATO | OK |
| S2b.07 | pannello martedi': D1 2025.06.10 confermata | true | true | OK |
| S2b.08 | martedi' 23:59:50: pausa ancora attiva | true | true | OK |
| S2b.09 | mercoledi' 00:10 Roma: ripresa | true | true | OK |
| S2b.10 | D1 registrata = martedi' 10/06 | 20250610 | 20250610 | OK |
| S2b.11 | nessuna apertura da scatto a mercoledi' | 0 | 0 | OK |
| S2b.12 | aperture dopo la ripresa | true | true | OK |

## S3

Riavvii in D0, D1 e D2 (dopo la ripresa): nessuna nuova pausa, stesso scatto, confine dei segnali conservato, nessun segnale recuperato.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S3.01 | riavvio in D0: etichetta | STOP INTERNO | STOP INTERNO | OK |
| S3.02 | riavvio in D0: pausa attiva | true | true | OK |
| S3.03 | riavvio in D0: stesso scatto | 2025060250850 | 2025060250850 | OK |
| S3.04 | riavvio in D1: etichetta | PAUSA GIORNATA DI MERCATO | PAUSA GIORNATA DI MERCATO | OK |
| S3.05 | riavvio in D1: pausa attiva | true | true | OK |
| S3.06 | ripresa del mercoledi' legata alla D0 | 20250602 | 20250602 | OK |
| S3.07 | riavvio in D2: nessuna nuova pausa | false | false | OK |
| S3.08 | riavvio in D2: etichetta di ripresa del giorno | true | true | OK |
| S3.09 | riavvio in D2: confine dei segnali conservato | 1748998800 | 1748998800 | OK |
| S3.10 | un solo SCATTO con tre riavvii | 1 | 1 | OK |
| S3.11 | nessuna apertura nei 15 minuti dopo il riavvio (nessun segnale recuperato) | 0 | 0 | OK |
| S3.14 | segnali dopo ripresa e riavvio: nessuna barra entro il confine (32 segnali) | 0 | 0 | OK |
| S3.12 | nessuna apertura dallo scatto alla ripresa | 0 | 0 | OK |
| S3.13 | aperture dopo la ripresa | true | true | OK |

## S4a

VPS spento da lunedi' sera a mercoledi': D1 riconosciuta dallo storico, ripresa senza nuova pausa.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S4a.01 | VPS spento: nessun nuovo scatto alla riaccensione | 1 | 1 | OK |
| S4a.02 | riacceso mercoledi': D1 (martedi') riconosciuta dallo storico, ripresa | true | true | OK |
| S4a.03 | riacceso mercoledi': pausa non attiva | false | false | OK |
| S4a.04 | D1 = martedi' | 20250603 | 20250603 | OK |
| S4a.05 | nessuna apertura prima di mercoledi' | 0 | 0 | OK |

## S4b

VPS spento fino a martedi' sera: la pausa continua, ripresa mercoledi'.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S4b.01 | VPS spento: nessun nuovo scatto alla riaccensione | 1 | 1 | OK |
| S4b.02 | riacceso martedi' 18:00: pausa in corso | PAUSA GIORNATA DI MERCATO | PAUSA GIORNATA DI MERCATO | OK |
| S4b.03 | riacceso martedi': pausa attiva | true | true | OK |
| S4b.04 | mercoledi': ripresa | true | true | OK |
| S4b.05 | nessuna apertura prima di mercoledi' | 0 | 0 | OK |

## S5

Storico di D1 mancante e non sincronizzato: CALENDARIO DA VERIFICARE, nessuno sblocco anticipato; dopo la sincronizzazione ripresa.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S5.01 | storico di martedi' non sincronizzato: calendario incerto | CALENDARIO DA VERIFICARE | CALENDARIO DA VERIFICARE | OK |
| S5.02 | calendario incerto: pausa mantenuta (nessuno sblocco anticipato) | true | true | OK |
| S5.03 | calendario incerto: nessuna apertura | 0 | 0 | OK |
| S5.04 | pannello: motivo e nuovo controllo | true | true | OK |
| S5.05 | storico sincronizzato: ripresa entro 3 minuti | true | true | OK |
| S5.06 | storico sincronizzato: pausa conclusa | false | false | OK |
| S5.07 | D1 = martedi' dopo la sincronizzazione | 20250603 | 20250603 | OK |
| S5.08 | attesa del calendario senza messaggi a ogni tick | true | true | OK |

## S6

Due istanze (magic diversi) sullo stesso conto: un solo scatto, ognuna chiude solo le proprie posizioni; terza istanza avviata dopo la ripresa senza pausa.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S6.01 | istanza 1: etichetta dopo lo scatto | STOP INTERNO | STOP INTERNO | OK |
| S6.02 | istanza 2: etichetta dopo lo scatto | STOP INTERNO | STOP INTERNO | OK |
| S6.03 | stesso scatto del conto per le due istanze | 2025060250850 | 2025060250850 | OK |
| S6.04 | un solo messaggio SCATTO tra le istanze | 1 | 1 | OK |
| S6.05 | posizioni del bot 1 chiuse | 0 | 0 | OK |
| S6.06 | posizioni del bot 2 chiuse | 0 | 0 | OK |
| S6.07 | ogni istanza chiude solo le proprie posizioni | 0 | 0 | OK |
| S6.08 | istanza 1: ripresa mercoledi' | true | true | OK |
| S6.09 | istanza 2: ripresa mercoledi' | true | true | OK |
| S6.10 | terza istanza avviata giovedi': nessuna pausa | false | false | OK |
| S6.11 | terza istanza: in attesa di un segnale | true | true | OK |
| S6.12 | nessuna apertura di nessuna istanza da scatto a ripresa | 0 | 0 | OK |
| S6.13 | file di rischio del conto con lo scatto | true | true | OK |

## S7a

Migrazione: la 3.01 reale scatta lunedi'; la 3.02 avviata lunedi' sera adotta lo stop attivo (D0 lunedi').

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S7a.01 | la 3.01 ha registrato il proprio scatto | true | true | OK |
| S7a.02 | stop 3.01 attivo adottato: stessa data D0 | 20250602 | 20250602 | OK |
| S7a.03 | 3.02 avviata lunedi' sera: etichetta | STOP INTERNO | STOP INTERNO | OK |
| S7a.04 | pausa attiva all'avvio | true | true | OK |
| S7a.05 | martedi': giornata saltata | PAUSA GIORNATA DI MERCATO | PAUSA GIORNATA DI MERCATO | OK |
| S7a.06 | mercoledi': ripresa | true | true | OK |
| S7a.07 | log di migrazione | true | true | OK |
| S7a.08 | file 3.01 non modificato ne' cancellato | true | true | OK |
| S7a.09 | nessun file FTMO/MetriX/snapshot aperto dalla 3.02 | false | false | OK |
| S7a.10 | latch 3.01 invariato | 1748866050 | 1748866050 | OK |

## S7b

Migrazione: come S7a con la 3.02 avviata martedi' (D1).

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S7b.01 | la 3.01 ha registrato il proprio scatto | true | true | OK |
| S7b.02 | stop 3.01 attivo adottato: stessa data D0 | 20250602 | 20250602 | OK |
| S7b.03 | 3.02 avviata martedi': etichetta | PAUSA GIORNATA DI MERCATO | PAUSA GIORNATA DI MERCATO | OK |
| S7b.04 | pausa attiva all'avvio | true | true | OK |
| S7b.05 | martedi': giornata saltata | PAUSA GIORNATA DI MERCATO | PAUSA GIORNATA DI MERCATO | OK |
| S7b.06 | mercoledi': ripresa | true | true | OK |
| S7b.07 | log di migrazione | true | true | OK |
| S7b.08 | file 3.01 non modificato ne' cancellato | true | true | OK |
| S7b.09 | nessun file FTMO/MetriX/snapshot aperto dalla 3.02 | false | false | OK |
| S7b.10 | latch 3.01 invariato | 1748866050 | 1748866050 | OK |

## S8a

Migrazione: stop 3.01 gia' confermato (risolto) e vecchio snapshot FTMO presente: nessuna nuova pausa, snapshot mai aperto.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S8a.01 | la 3.01 ha registrato il proprio scatto | true | true | OK |
| S8a.02 | stop 3.01 gia' confermato: nessuna nuova pausa | false | false | OK |
| S8a.03 | etichetta | ATTESA NUOVO SEGNALE | ATTESA NUOVO SEGNALE | OK |
| S8a.04 | martedi': nessuna pausa | false | false | OK |
| S8a.05 | log di migrazione: stop gia' risolto | true | true | OK |
| S8a.06 | nessuno scatto 3.02 creato | 0 | 0 | OK |
| S8a.07 | aperture martedi' (nessun blocco) | true | true | OK |
| S8a.08 | file 3.01 non modificato ne' cancellato | true | true | OK |
| S8a.09 | nessun file FTMO/MetriX/snapshot aperto dalla 3.02 | false | false | OK |
| S8a.10 | latch 3.01 invariato | 1748866050 | 1748866050 | OK |

## S8b

Conferme in formato 3.01 (file + latch) non risolvono uno scatto della 3.02.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S8b.01 | martedi': pausa non risolta da conferme 3.01 | PAUSA GIORNATA DI MERCATO | PAUSA GIORNATA DI MERCATO | OK |
| S8b.02 | martedi': pausa attiva | true | true | OK |
| S8b.03 | mercoledi': ripresa solo per calendario | true | true | OK |
| S8b.04 | nessuna apertura martedi' | 0 | 0 | OK |

## S8c

Migrazione non verificabile (file 3.01 illeggibile, nessun latch 3.01): blocco prudenziale con segnalazione, dati 3.01 non toccati.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S8c.01 | la 3.01 ha registrato il proprio scatto | true | true | OK |
| S8c.02 | dati 3.01 illeggibili e nessun latch: blocco prudenziale | true | true | OK |
| S8c.03 | segnalazione nel log | true | true | OK |
| S8c.04 | pausa calcolata da oggi (martedi' = D0, mercoledi' = D1) | true | true | OK |
| S8c.05 | D0 del blocco prudenziale = martedi' | 20250603 | 20250603 | OK |
| S8c.08 | file 3.01 non modificato ne' cancellato | true | true | OK |
| S8c.09 | nessun file FTMO/MetriX/snapshot aperto dalla 3.02 | false | false | OK |
| S8c.10 | latch 3.01 non ricreato dalla 3.02 | 0 | 0 | OK |

## S8d

File 3.01 illeggibile ma latch 3.01 presente: scatto ricostruito dal latch.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S8d.01 | la 3.01 ha registrato il proprio scatto | true | true | OK |
| S8d.02 | file 3.01 illeggibile: scatto ricostruito dal latch 3.01 (D0 lunedi') | 20250602 | 20250602 | OK |
| S8d.03 | 3.02 avviata martedi': etichetta | PAUSA GIORNATA DI MERCATO | PAUSA GIORNATA DI MERCATO | OK |
| S8d.04 | pausa attiva all'avvio | true | true | OK |
| S8d.05 | martedi': giornata saltata | PAUSA GIORNATA DI MERCATO | PAUSA GIORNATA DI MERCATO | OK |
| S8d.06 | mercoledi': ripresa | true | true | OK |
| S8d.07 | log di migrazione | true | true | OK |
| S8d.08 | file 3.01 non modificato ne' cancellato | true | true | OK |
| S8d.09 | nessun file FTMO/MetriX/snapshot aperto dalla 3.02 | false | false | OK |
| S8d.10 | latch 3.01 invariato | 1748866050 | 1748866050 | OK |

## S9a

File di rischio 3.02 e record della pausa corrotti: copie .corrotto_ conservate, scatto ricostruito dal latch, pausa mantenuta.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S9a.01 | record della pausa presente prima del guasto | true | true | OK |
| S9a.02 | martedi' dopo il guasto: pausa mantenuta | true | true | OK |
| S9a.03 | martedi': etichetta | PAUSA GIORNATA DI MERCATO | PAUSA GIORNATA DI MERCATO | OK |
| S9a.04 | scatto ricostruito (stessa data di Roma) | 20250602 | 20250602 | OK |
| S9a.05 | copie .corrotto_ conservate (rischio + pausa) | 2 | 2 | OK |
| S9a.06 | mercoledi': ripresa | true | true | OK |
| S9a.07 | nessuna apertura martedi' | 0 | 0 | OK |
| S9a.08 | file di rischio riscritto con lo scatto | true | true | OK |

## S9b

File di rischio 3.02 assente (latch presente): pausa mantenuta.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S9b.01 | record della pausa presente prima del guasto | true | true | OK |
| S9b.02 | martedi' dopo il guasto: pausa mantenuta | true | true | OK |
| S9b.03 | martedi': etichetta | PAUSA GIORNATA DI MERCATO | PAUSA GIORNATA DI MERCATO | OK |
| S9b.04 | scatto ricostruito (stessa data di Roma) | 20250602 | 20250602 | OK |
| S9b.05 | nessuna copia .corrotto_ (file assente, non corrotto) | 0 | 0 | OK |
| S9b.06 | mercoledi': ripresa | true | true | OK |
| S9b.07 | nessuna apertura martedi' | 0 | 0 | OK |
| S9b.08 | file di rischio riscritto con lo scatto | true | true | OK |

## S9c

File di rischio e latch persi, record della pausa presente: scatto ripristinato dal record d'istanza.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S9c.01 | record della pausa presente prima del guasto | true | true | OK |
| S9c.02 | martedi' dopo il guasto: pausa mantenuta | true | true | OK |
| S9c.03 | martedi': etichetta | PAUSA GIORNATA DI MERCATO | PAUSA GIORNATA DI MERCATO | OK |
| S9c.04 | scatto ricostruito (stessa data di Roma) | 20250602 | 20250602 | OK |
| S9c.05 | nessuna copia .corrotto_ (file assente, non corrotto) | 0 | 0 | OK |
| S9c.06 | mercoledi': ripresa | true | true | OK |
| S9c.07 | nessuna apertura martedi' | 0 | 0 | OK |
| S9c.08 | file di rischio riscritto con lo scatto | true | true | OK |

## S10

Scrittura dei file fallita allo scatto: blocco in memoria, DATI INSUFFICIENTI segnalato, liquidazione eseguita; salvataggio riuscito dopo il guasto.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S10.01 | scrittura fallita: etichetta in D0 | STOP INTERNO | STOP INTERNO | OK |
| S10.02 | scrittura fallita: errore rilevato | true | true | OK |
| S10.03 | pannello: DATI INSUFFICIENTI con motivo | true | true | OK |
| S10.04 | protezioni attive: posizioni del bot chiuse | 0 | 0 | OK |
| S10.05 | file non scritto durante il guasto | false | false | OK |
| S10.06 | latch GV comunque impostato | 2025060250850 | 2025060250850 | OK |
| S10.07 | guasto risolto: errore rientrato | false | false | OK |
| S10.08 | guasto risolto: file con lo scatto | true | true | OK |
| S10.09 | riavvio martedi': pausa | PAUSA GIORNATA DI MERCATO | PAUSA GIORNATA DI MERCATO | OK |
| S10.10 | mercoledi': ripresa | true | true | OK |

## S11

Chiusure difficili: rifiuto, chiusura parziale, mercato chiuso, timeout con rifiuto tardivo e con esecuzione tardiva, fill tardivo di un'apertura in volo, pendente del bot cancellato e pendente altrui intatto.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S11.12 | chiusure con esito incerto (timeout) inviate | 2 | 2 | OK |
| S11.13 | esiti incerti risolti: una chiusura tardiva e un rifiuto tardivo | 1/1 | 1/1 | OK |
| S11.01 | pannello subito dopo lo scatto: liquidazione in corso | true | true | OK |
| S11.02 | chiusure rifiutate/parziali: posizioni ancora da chiudere al primo tentativo | true | true | OK |
| S11.03 | fill tardivo arrivato dopo lo scatto | 1 | 1 | OK |
| S11.04 | tutte le posizioni del bot chiuse entro 5 minuti (compreso il fill tardivo) | 0 | 0 | OK |
| S11.05 | ordine pendente del bot cancellato | false | false | OK |
| S11.06 | ordine pendente di un altro EA non toccato | true | true | OK |
| S11.07 | nessuna apertura dopo lo scatto | 0 | 0 | OK |
| S11.08 | pannello finale: nessuna esposizione residua | true | true | OK |
| S11.09 | mercoledi': ripresa | true | true | OK |
| S11.10 | rifiuto registrato nei log | true | true | OK |
| S11.11 | chiusura parziale registrata nei log | true | true | OK |

## S11c

La perdita arriva tra le due gambe di un'inversione: la seconda gamba non viene inviata.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S11c.01 | inversione intercettata | true | true | OK |
| S11c.02 | seconda gamba non inviata | 0 | 0 | OK |
| S11c.03 | scatto registrato | 1 | 1 | OK |
| S11c.04 | etichetta | STOP INTERNO | STOP INTERNO | OK |
| S11c.05 | nessuna apertura fino a fine giornata | 0 | 0 | OK |

## S12

Netting con deal di altro magic nella posizione del bot: posizione non chiusa, segnalata, blocco mantenuto; segnalazione che decade quando la posizione sparisce; ripresa solo dopo la chiusura manuale.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S12.01 | attribuzione ambigua rilevata allo scatto | true | true | OK |
| S12.02 | posizione ambigua non chiusa dall'EA (un'ora di osservazione) | 0 | 0 | OK |
| S12.03 | pannello: liquidazione sospesa per attribuzione ambigua | true | true | OK |
| S12.04 | dopo un'ora: posizione ancora aperta e ancora segnalata | true | true | OK |
| S12.05 | chiusa a mano: segnalazione ambigua decaduta (senza riavvio) | false | false | OK |
| S12.06 | martedi': etichetta | PAUSA GIORNATA DI MERCATO | PAUSA GIORNATA DI MERCATO | OK |
| S12.07 | nuova posizione ambigua in D1: segnalata | true | true | OK |
| S12.08 | nuova posizione ambigua non chiusa dall'EA | 0 | 0 | OK |
| S12.09 | mercoledi' 00:10 con posizione ambigua aperta: nessuna ripresa | true | true | OK |
| S12.10 | pannello mercoledi': motivo (attribuzione ambigua) | true | true | OK |
| S12.11 | chiusa a mano: ripresa | true | true | OK |
| S12.12 | nessuna apertura prima della ripresa | 0 | 0 | OK |

## S13

Equity <= Max Loss del profilo: BLOCCO CONTO permanente, non decade per calendario ne' per riavvio.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S13.01 | equity 8999,99: BLOCCO CONTO | BLOCCO CONTO | BLOCCO CONTO | OK |
| S13.02 | blocco permanente registrato | true | true | OK |
| S13.03 | mercoledi' (dopo D1): il blocco non decade per calendario | BLOCCO CONTO | BLOCCO CONTO | OK |
| S13.04 | riavvio giovedi': ancora BLOCCO CONTO | BLOCCO CONTO | BLOCCO CONTO | OK |
| S13.05 | latch GV del blocco permanente | true | true | OK |
| S13.06 | nessuna apertura dopo il blocco | 0 | 0 | OK |

## S14

Nuova perdita durante la pausa (martedi') e dopo la ripresa (giovedi'): ogni nuovo scatto ricalcola la pausa.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S14.01 | nuovo superamento martedi' (in pausa): nuovo scatto | 20250603 | 20250603 | OK |
| S14.02 | etichetta martedi' dopo il nuovo scatto | STOP INTERNO | STOP INTERNO | OK |
| S14.03 | mercoledi' = nuova giornata saltata | PAUSA GIORNATA DI MERCATO | PAUSA GIORNATA DI MERCATO | OK |
| S14.04 | mercoledi': pausa attiva (lo scatto piu' recente prevale) | true | true | OK |
| S14.05 | giovedi': ripresa | true | true | OK |
| S14.06 | giovedi' 16:00: terzo scatto | 20250605 | 20250605 | OK |
| S14.07 | venerdi': giornata saltata | PAUSA GIORNATA DI MERCATO | PAUSA GIORNATA DI MERCATO | OK |
| S14.08 | lunedi' 09/06: ripresa | true | true | OK |
| S14.09 | tre messaggi SCATTO | 3 | 3 | OK |
| S14.10 | nessuna apertura lun 14:07 -> gio 00:00 | 0 | 0 | OK |
| S14.11 | nessuna apertura gio 16:00 -> lun 00:00 | 0 | 0 | OK |

## S15a

Strategy Tester con persistenza: stato solo nei file T_, stato del conto reale ignorato e intatto.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S15a.01 | latch del conto reale ignorato: nessuna pausa prima dello scatto | false | false | OK |
| S15a.02 | scatto nel tester | STOP INTERNO | STOP INTERNO | OK |
| S15a.03 | ripresa nel tester mercoledi' | true | true | OK |
| S15a.04 | file reale non modificato | live-intatto\n | live-intatto\n | OK |
| S15a.05 | latch reale non modificato | 2025052250000 | 2025052250000 | OK |
| S15a.06 | stato del tester nei file T_ | true | true | OK |
| S15a.07 | nessun file 3.02 con nomi del conto reale | 0 | 0 | OK |

## S15b

Strategy Tester senza persistenza: nessun file, pausa in memoria.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S15b.01 | latch del conto reale ignorato: nessuna pausa prima dello scatto | false | false | OK |
| S15b.02 | scatto nel tester | STOP INTERNO | STOP INTERNO | OK |
| S15b.03 | ripresa nel tester mercoledi' | true | true | OK |
| S15b.04 | file reale non modificato | live-intatto\n | live-intatto\n | OK |
| S15b.05 | latch reale non modificato | 2025052250000 | 2025052250000 | OK |
| S15b.06 | nessun file di stato del tester | false | false | OK |
| S15b.07 | nessun file 3.02 con nomi del conto reale | 0 | 0 | OK |

## S16a

Esempio: stop giovedi', pausa venerdi', ripresa lunedi'.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S16a.01 | etichetta dopo lo scatto | STOP INTERNO | STOP INTERNO | OK |
| S16a.02 | giornata saltata in corso | PAUSA GIORNATA DI MERCATO | PAUSA GIORNATA DI MERCATO | OK |
| S16a.03 | pausa attiva fino alla vigilia della ripresa | true | true | OK |
| S16a.04 | ripresa alla data attesa | true | true | OK |
| S16a.05 | D1 registrata | 20250606 | 20250606 | OK |
| S16a.06 | nessuna apertura tra scatto e ripresa | 0 | 0 | OK |

## S16b

Esempio: stop venerdi', pausa lunedi', ripresa martedi'.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S16b.01 | etichetta dopo lo scatto | STOP INTERNO | STOP INTERNO | OK |
| S16b.02 | giornata saltata in corso | PAUSA GIORNATA DI MERCATO | PAUSA GIORNATA DI MERCATO | OK |
| S16b.03 | pausa attiva fino alla vigilia della ripresa | true | true | OK |
| S16b.04 | ripresa alla data attesa | true | true | OK |
| S16b.05 | D1 registrata | 20250609 | 20250609 | OK |
| S16b.06 | nessuna apertura tra scatto e ripresa | 0 | 0 | OK |

## S16c

Seduta ridotta dichiarata (venerdi' chiuso alle 12:00 server): conta come giornata saltata.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S16c.01 | etichetta dopo lo scatto | STOP INTERNO | STOP INTERNO | OK |
| S16c.02 | giornata saltata in corso | PAUSA GIORNATA DI MERCATO | PAUSA GIORNATA DI MERCATO | OK |
| S16c.03 | pausa attiva fino alla vigilia della ripresa | true | true | OK |
| S16c.04 | ripresa alla data attesa | true | true | OK |
| S16c.05 | D1 registrata | 20250606 | 20250606 | OK |
| S16c.06 | nessuna apertura tra scatto e ripresa | 0 | 0 | OK |

## S16d

Cambio di mese e d'anno: stop 31/12/2025, 01/01/2026 festivo, pausa 02/01, ripresa 05/01.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S16d.01 | etichetta dopo lo scatto | STOP INTERNO | STOP INTERNO | OK |
| S16d.02 | giornata saltata in corso | PAUSA GIORNATA DI MERCATO | PAUSA GIORNATA DI MERCATO | OK |
| S16d.03 | pausa attiva fino alla vigilia della ripresa | true | true | OK |
| S16d.04 | ripresa alla data attesa | true | true | OK |
| S16d.05 | D1 registrata | 20260102 | 20260102 | OK |
| S16d.06 | nessuna apertura tra scatto e ripresa | 0 | 0 | OK |

## S17

Scatto lunedi' 23:59 Roma a mercato chiuso (controllo da timer): martedi' interamente escluso.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S17.01 | mercato chiuso allo scatto (verifica da timer) | false | false | OK |
| S17.02 | tripId lunedi' 23:59:00 | 2025060286340 | 2025060286340 | OK |
| S17.03 | martedi' interamente escluso | PAUSA GIORNATA DI MERCATO | PAUSA GIORNATA DI MERCATO | OK |
| S17.04 | martedi' 23:59:50 pausa attiva | true | true | OK |
| S17.05 | mercoledi': ripresa | true | true | OK |
| S17.06 | D1 = martedi' | 20250603 | 20250603 | OK |
| S17.07 | nessuna apertura martedi' | 0 | 0 | OK |

## S18

Disallineamento dell'ora legale (server = Roma + 2 h): scatto giovedi' 30/10/2025 23:30 Roma, pausa venerdi', ripresa lunedi' 03/11.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| S18.01 | disallineamento DST: server = Roma + 2 h | 7200 | 7200 | OK |
| S18.02 | tripId giovedi' 30/10 23:30 Roma | 2025103084600 | 2025103084600 | OK |
| S18.03 | venerdi' 31/10 = giornata saltata | PAUSA GIORNATA DI MERCATO | PAUSA GIORNATA DI MERCATO | OK |
| S18.04 | domenica 02/11: pausa ancora attiva | true | true | OK |
| S18.05 | lunedi' 03/11: ripresa | true | true | OK |
| S18.06 | D1 = venerdi' 31/10 | 20251031 | 20251031 | OK |
| S18.07 | riferimento della mezzanotte di Roma (02:00 server) | true | true | OK |
| S18.08 | nessuna apertura venerdi' | 0 | 0 | OK |

## CONFRONTO

Stessi dati sintetici, 26 giorni senza scatti: 3.01 e 3.02 a confronto (non e' un backtest di redditivita').

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| C.01 | sequenze di richieste identiche (248 vs 248) | 0 | 0 | OK |
| C.02 | nessuno scatto nel periodo (confronto valido) | 0/0 | 0/0 | OK |
| C.03 | nessuna apertura in [08:00, 15:30) Roma | 0/0 | 0/0 | OK |
| C.04 | procedura del venerdi' invariata | 3 | 3 | OK |
| C.05 | il periodo contiene aperture | >0 | 124 | OK |
