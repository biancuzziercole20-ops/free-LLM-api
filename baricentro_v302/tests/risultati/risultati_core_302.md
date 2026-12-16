# Test deterministici sul core 3.02

Esito: 139 OK, 0 falliti.

| ID | Verifica | Atteso | Osservato | Esito |
|---|---|---|---|---|
| | **Soglia al centesimo e scatto (BV3_InternalThreshold/Hit, BmxDdThreshold/Breached/Evaluate)** | | | |
| S01 | riferimento 10000,00, 4%: soglia | 9600.00 | 9600.00 | OK |
| S02 | equity 9600,01: non scatta | false | false | OK |
| S03 | equity 9600,00: scatta | true | true | OK |
| S04 | equity 9599,99 (-1 cent): scatta | true | true | OK |
| S05 | saldo 9999,96: soglia al centesimo (3.01: 9599,9616 non arrotondata) | 9599.96 | 9599.96 | OK |
| S06 | saldo 9999,96, equity 9599,97: non scatta | false | false | OK |
| S07 | saldo 9999,96, equity 9599,96: scatta | true | true | OK |
| S08 | saldo 10000,05: 9600,048 arrotondato a 9600,05 (differenza documentata con la 3.01) | 9600.05 | 9600.05 | OK |
| S09 | deposito +500 nel giorno: soglia 9600+500 | 10100.00 | 10100.00 | OK |
| S10 | prelievo -1000 nel giorno: soglia 9600-1000 | 8600.00 | 8600.00 | OK |
| S11 | BmxDdThreshold = BV3_InternalThreshold (stesso criterio) | 9493.82 | 9493.82 | OK |
| S12 | 28.572 saldi da 9000 a 11000 x ±2 cent: BmxDdBreached == BV3_InternalHit | true | true | OK |
| S13 | balance 9800, flottante -200,01 (equity 9599,99): scatta | true | true | OK |
| S14 | commissioni/swap gia' addebitati: equity 9600,00 dopo costi: scatta | true | true | OK |
| S15 | Evaluate 9600,01: nessuno scatto | false | false | OK |
| S16 | Evaluate 9600,00: scatto a meta' M15 | true | true | OK |
| S17 | doppia valutazione (tick + timer) nello stesso secondo: nessun secondo scatto | false | false | OK |
| S18 | rimbalzo a 9700: il blocco resta | true | true | OK |
| S19 | liquidazione pendente dopo lo scatto | true | true | OK |
| S20 | chiusura parziale (esposizione residua): liquidazione ancora pendente | false | false | OK |
| S21 | esposizione azzerata: liquidazione completata | true | true | OK |
| S22 | fill tardivo dopo lo scatto: torna pendente | true | true | OK |
| S23 | nessun ingresso consentito nel giorno dello scatto | false | false | OK |
| S24 | cambio di data: blocco del giorno azzerato ma liquidazione incompleta mantenuta | true | true | OK |
| | **Identificativo dello scatto, doppi eventi, cambio di mese e d'anno** | | | |
| I01 | id = AAAAMMGG*100000 + secondi di Roma | 2025060247255 | 2025060247255 | OK |
| I02 | D0 letto dall'id | 20250602 | 20250602 | OK |
| I03 | id valido | true | true | OK |
| I04 | id 3.01 (secondi Unix) non valido come id 3.02 | false | false | OK |
| I05 | secondo evento della stessa data (timer dopo tick): stesso evento | true | true | OK |
| I06 | nuovo superamento in una data successiva: nuovo id | true | true | OK |
| I07 | 31/12 23:59:59 -> 01/01: id crescente anche al cambio d'anno | true | true | OK |
| I08 | 30/06 -> 01/07: id crescente al cambio di mese | true | true | OK |
| I09 | registrazione del primo scatto | true | true | OK |
| I10 | stesso giorno da un'altra fonte: nessuna seconda registrazione | false | false | OK |
| I11 | nuova perdita in pausa in una data successiva: nuovo scatto | true | true | OK |
| I12 | uno scatto piu' vecchio non sostituisce quello recente | false | false | OK |
| | **Stato persistente: unione tra istanze, latch, serializzazione, file corrotto** | | | |
| P01 | due istanze, scatto quasi simultaneo: id canonico = il minore, su entrambe | true | true | OK |
| P02 | scatto piu' recente prevale su un vecchio sblocco | true | true | OK |
| P03 | un vecchio sblocco non sovrascrive lo stato piu' recente di un'altra istanza | true | true | OK |
| P04 | blocco permanente: si somma e non si cancella | true | true | OK |
| P05 | stato di un altro conto: ignorato (isolamento per conto) | true | true | OK |
| P06 | stesso login su un altro server: ignorato (isolamento per server) | true | true | OK |
| P07 | latch GV piu' recente del file: adottato con D0 dall'id | true | true | OK |
| P08 | latch piu' vecchio: ignorato | true | true | OK |
| P09 | roundtrip del file di stato | true | true | OK |
| P10 | file alterato (data modificata): corrotto | 2 | 2 | OK |
| P11 | file troncato: corrotto | 2 | 2 | OK |
| P12 | file assente/vuoto: primo avvio | 1 | 1 | OK |
| P13 | file di un altro conto: estraneo | 3 | 3 | OK |
| P14 | id e D0 incoerenti (sigillo valido): corrotto | 2 | 2 | OK |
| P15 | rollover di mezzanotte: lo scatto (e quindi la pausa) resta | true | true | OK |
| | **Migrazione dalla 3.01 (sola lettura dei dati 3.01)** | | | |
| M01 | stop 3.01 attivo (non confermato): pausa 3.02 con D0 = data dello scatto | 2/20250602 | 2/20250602 | OK |
| M02 | importazione dello stop attivo | true | true | OK |
| M03 | seconda esecuzione della migrazione: nessun nuovo scatto | false | false | OK |
| M04 | scatto 3.01 gia' esaminato: non trattato di nuovo | 0 | 0 | OK |
| M05 | stop 3.01 gia' risolto (confermato con la 3.01): nessuna nuova pausa | 1 | 1 | OK |
| M06 | vecchia conferma MetriX: non risolve lo scatto 3.02 (pausa 3.02 intatta) | true | true | OK |
| M07 | file 3.01 illeggibile e nessun latch: non verificabile (blocco con segnalazione) | 3 | 3 | OK |
| M08 | stesso caso gia' gestito una volta: nessun nuovo blocco | 0 | 0 | OK |
| M09 | solo latch 3.01 (file assente): stop attivo dalla data dell'ora | 2/20250602 | 2/20250602 | OK |
| M10 | blocco permanente 3.01 letto (da riportare nel BLOCCO CONTO) | true | true | OK |
| M11 | nessun dato 3.01 (installazione nuova): nessuna migrazione | 0 | 0 | OK |
| | **Decisione unica (BV3_Decide) e verdetto pre-invio** | | | |
| D01 | nessun blocco, segnale valido: puo' aprire | 0 | 0 | OK |
| D02 | pausa attiva: bloccato con il motivo della pausa | true | true | OK |
| D03 | seconda gamba dell'inversione in pausa: invio negato | false | false | OK |
| D04 | stop interno scattato oggi: bloccato | true | true | OK |
| D05 | equity alla soglia prima della registrazione: bloccato (stesso criterio) | true | true | OK |
| D06 | equity 9600,01 senza segnale: nessun blocco da stop | true | true | OK |
| D07 | blocco permanente prevale sulla pausa e non decade | true | true | OK |
| D08 | stato di rischio non salvato: mai via libera | 3 | 3 | OK |
| D09 | saldo di inizio giorno non ricostruibile: non verificabile | 3 | 3 | OK |
| D10 | liquidazione pendente: bloccato | true | true | OK |
| D11 | controlli di ripresa: ignorano la pausa e la finestra Londra | true | true | OK |
| D12 | controlli di ripresa senza saldo iniziale: negati | false | false | OK |
| D13 | controlli di ripresa con blocco permanente: negati | false | false | OK |
| D14 | pannello: nessun riferimento a MetriX/FTMO confermato, nota sulla garanzia | true | true | OK |
| | **Condizioni della ripresa locale (BmxResumeGate)** | | | |
| R01 | tutte le condizioni: ripresa | true | true | OK |
| R02 | esposizione residua del bot: niente ripresa | false | false | OK |
| R03 | liquidazione incompleta: niente ripresa | false | false | OK |
| R04 | attribuzione ambigua: niente ripresa | false | false | OK |
| R05 | oggi non provato come giornata di mercato: niente ripresa | false | false | OK |
| R06 | sessione chiusa adesso: niente ripresa | false | false | OK |
| R07 | quotazioni non recenti: niente ripresa | false | false | OK |
| R08 | saldo iniziale non ricostruito: niente ripresa | false | false | OK |
| R09 | stato non salvato: niente ripresa | false | false | OK |
| R10 | blocco permanente: niente ripresa | false | false | OK |
| R11 | terminale non connesso: niente ripresa | false | false | OK |
| | **Calendario D0/D1/D2 (esempi della specifica e casi limite)** | | | |
| C00 | 02/06/2025 e' lunedi (base degli esempi) | true | true | OK |
| C01 | lunedi -> martedi -> mercoledi | D0 2025.06.02 D1 2025.06.03 ripresa 2025.06.04 | D0 2025.06.02 D1 2025.06.03 ripresa 2025.06.04 | OK |
| C01b | nessuna ripresa in D0 e in D1 | true | true | OK |
| C02 | giovedi -> venerdi -> lunedi | D0 2025.06.05 D1 2025.06.06 ripresa 2025.06.09 | D0 2025.06.05 D1 2025.06.06 ripresa 2025.06.09 | OK |
| C03 | venerdi -> lunedi -> martedi | D0 2025.06.06 D1 2025.06.09 ripresa 2025.06.10 | D0 2025.06.06 D1 2025.06.09 ripresa 2025.06.10 | OK |
| C04 | venerdi con lunedi festivo dichiarato -> martedi -> mercoledi | D0 2025.06.06 D1 2025.06.10 ripresa 2025.06.11 | D0 2025.06.06 D1 2025.06.10 ripresa 2025.06.11 | OK |
| C05 | venerdi con lunedi festivo NON dichiarato (scoperto dallo storico) -> martedi -> mercoledi | D0 2025.06.06 D1 2025.06.10 ripresa 2025.06.11 | D0 2025.06.06 D1 2025.06.10 ripresa 2025.06.11 | OK |
| C06 | lunedi 23:59 -> martedi interamente escluso -> mercoledi | D0 2025.06.02 D1 2025.06.03 ripresa 2025.06.04 | D0 2025.06.02 D1 2025.06.03 ripresa 2025.06.04 | OK |
| C06b | ripresa non prima dell'apertura di mercoledi (ora server 01:00) | true | true | OK |
| C07 | lunedi 00:05 (subito dopo la mezzanotte di Roma): D0 = lunedi | D0 2025.06.02 D1 2025.06.03 ripresa 2025.06.04 | D0 2025.06.02 D1 2025.06.03 ripresa 2025.06.04 | OK |
| C08 | martedi 23/12 -> 24/12 seduta ridotta (conta) -> 25/12 chiuso -> venerdi 26/12 | D0 2025.12.23 D1 2025.12.24 ripresa 2025.12.26 | D0 2025.12.23 D1 2025.12.24 ripresa 2025.12.26 | OK |
| C09 | cambio d'anno: mercoledi 31/12 -> 01/01 chiuso -> venerdi 02/01 -> lunedi 05/01 | D0 2025.12.31 D1 2026.01.02 ripresa 2026.01.05 | D0 2025.12.31 D1 2026.01.02 ripresa 2026.01.05 | OK |
| C10 | cambio di mese: venerdi 31/10 -> lunedi 03/11 -> martedi 04/11 | D0 2025.10.31 D1 2025.11.03 ripresa 2025.11.04 | D0 2025.10.31 D1 2025.11.03 ripresa 2025.11.04 | OK |
| C11a | 30/10/2025 23:30 Roma = 31/10 01:30 server (disallineamento DST) | true | true | OK |
| C11 | giovedi 30/10 23:30 Roma (venerdi sul server): D0 = giovedi di Roma | D0 2025.10.30 D1 2025.10.31 ripresa 2025.11.03 | D0 2025.10.30 D1 2025.10.31 ripresa 2025.11.03 | OK |
| C12 | venerdi 27/03/2026 (prima del cambio d'ora UE) -> lunedi 30/03 -> martedi 31/03 | D0 2026.03.27 D1 2026.03.30 ripresa 2026.03.31 | D0 2026.03.27 D1 2026.03.30 ripresa 2026.03.31 | OK |
| C13 | venerdi 06/03/2026 (cambio d'ora USA domenica 08/03) -> lunedi -> martedi | D0 2026.03.06 D1 2026.03.09 ripresa 2026.03.10 | D0 2026.03.06 D1 2026.03.09 ripresa 2026.03.10 | OK |
| C14 | VPS spento per tutto martedi (D1), storico lo conferma: ripresa mercoledi | D0 2025.06.02 D1 2025.06.03 ripresa 2025.06.04 | D0 2025.06.02 D1 2025.06.03 ripresa 2025.06.04 | OK |
| C15 | VPS spento martedi e mercoledi: ripresa giovedi (nessun giorno aggiunto) | D0 2025.06.02 D1 2025.06.03 ripresa 2025.06.05 | D0 2025.06.02 D1 2025.06.03 ripresa 2025.06.05 | OK |
| C16 | storico di D1 non disponibile: nessuna ripresa (CALENDARIO DA VERIFICARE) | true | true | OK |
| C16b | ...con D1 al piu' tardi provata da un giorno successivo concluso | D0 2025.06.02 D1 2025.06.04 ripresa 2025.06.05 | D0 2025.06.02 D1 2025.06.04 ripresa 2025.06.05 | OK |
| C17 | storico prima incompleto e poi sincronizzato: D1 confermata, ripresa mercoledi | D0 2025.06.02 D1 2025.06.03 ripresa 2025.06.04 | D0 2025.06.02 D1 2025.06.03 ripresa 2025.06.04 | OK |
| | **Record d'istanza: riavvio in D0/D1/D2, istanza nuova, nuovo scatto in pausa** | | | |
| A01 | riavvio in D0: record riletto, pausa attiva | true | true | OK |
| A02 | riavvio: lo stesso scatto non crea una seconda pausa | 0 | 0 | OK |
| A03 | riavvio in D1 (martedi 10:00): pausa mantenuta, D1 confermata | true | true | OK |
| A04 | riavvio in D2 (mercoledi 10:00): attesa dei controlli di ripresa | true | true | OK |
| A05 | riavvio dopo la ripresa: nessuna nuova pausa (MT5 riaperto) | true | true | OK |
| A06 | confine dei segnali = istante della ripresa | true | true | OK |
| A07 | istanza nuova dopo la ripresa registrata sul conto: nessuna pausa | 2 | 2 | OK |
| A08 | istanza nuova durante D1: pausa | 1 | 1 | OK |
| A09 | nuova perdita durante la pausa (posizioni manuali) in D1: nuovo scatto, nuova D0 | 1/20250603/0 | 1/20250603/0 | OK |
| A10 | record d'istanza alterato: corrotto | 2 | 2 | OK |
| | **Segnali: confine dello scatto/ripresa, replay, finestra No London** | | | |
| G01 | conferma BUY registrata | true | true | OK |
| G02 | controllo senza scatto: la barra successiva da' BUY | 1 | 1 | OK |
| G03 | scatto a meta' M15: la conferma precedente non produce segnali | 0 | 0 | OK |
| G04 | barra in corso allo scatto: non operabile (pausa) | false | false | OK |
| G05 | dopo la ripresa: barra chiusa prima del confine non operabile | false | false | OK |
| G06 | dopo la ripresa: prima M15 chiusa dopo il confine operabile | true | true | OK |
| G07 | conferma della pausa recuperata al riavvio: invalidata | false | false | OK |
| G08 | ...quindi nessuna apertura sulla vecchia conferma | 0 | 0 | OK |
| G09 | setup NUOVO dopo la ripresa: segnale BUY | 1 | 1 | OK |
| G10 | attesa B-first registrata | true | true | OK |
| G11 | attesa precedente allo scatto invalidata | true | true | OK |
| G12 | id dei fill mantenuti dopo il confine | true | true | OK |
| G13 | chiusure M15 alle 08:00, 15:15, 15:30, 15:45 Roma (segnale ammesso?) | no no si si  | no no si si  | OK |
| | **Liquidazione: solo posizioni del bot (simbolo + magic), ambiguita'** | | | |
| O01 | simbolo e magic del bot (hedging): chiudere | 1 | 1 | OK |
| O02 | posizione manuale (magic 0): non toccare | 0 | 0 | OK |
| O03 | altro EA (magic diverso): non toccare | 0 | 0 | OK |
| O04 | altro simbolo: non toccare | 0 | 0 | OK |
| O05 | netting con ingressi di altri magic: ambigua (non chiudere, segnalare) | 2 | 2 | OK |
| O06 | netting con storico non verificabile: ambigua | 2 | 2 | OK |
| O07 | netting con soli ingressi del bot: chiudere | 1 | 1 | OK |
