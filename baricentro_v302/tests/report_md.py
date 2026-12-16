#!/usr/bin/env python3
"""Trasforma l'uscita degli scenari (righe "scenario | id | verifica | atteso | osservato | esito")
in una tabella Markdown con una breve descrizione per scenario.

Uso: python3 report_md.py <scenari_302.txt> <confronto_301_302.txt> <uscita.md>
"""
import sys

DESCR = {
    'S1': "Scatto lunedi' 02/06/2025 14:07:30 Roma (meta' M15): 9600,01 non scatta, 9600,00 scatta; registrazione prima delle chiusure; chiusa solo l'esposizione del bot (presenti posizioni manuali e di un altro EA); rimbalzo dell'equity; pausa martedi'; ripresa mercoledi'; segnali solo dopo il confine.",
    'S2a': "Scatto venerdi', lunedi' festivo dichiarato in InpSessionExceptions: pausa martedi', ripresa mercoledi'.",
    'S2b': "Come S2a ma festivo NON dichiarato: riconosciuto dallo storico sincronizzato senza barre.",
    'S3': "Riavvii in D0, D1 e D2 (dopo la ripresa): nessuna nuova pausa, stesso scatto, confine dei segnali conservato, nessun segnale recuperato.",
    'S4a': "VPS spento da lunedi' sera a mercoledi': D1 riconosciuta dallo storico, ripresa senza nuova pausa.",
    'S4b': "VPS spento fino a martedi' sera: la pausa continua, ripresa mercoledi'.",
    'S5': "Storico di D1 mancante e non sincronizzato: CALENDARIO DA VERIFICARE, nessuno sblocco anticipato; dopo la sincronizzazione ripresa.",
    'S6': "Due istanze (magic diversi) sullo stesso conto: un solo scatto, ognuna chiude solo le proprie posizioni; terza istanza avviata dopo la ripresa senza pausa.",
    'S7a': "Migrazione: la 3.01 reale scatta lunedi'; la 3.02 avviata lunedi' sera adotta lo stop attivo (D0 lunedi').",
    'S7b': "Migrazione: come S7a con la 3.02 avviata martedi' (D1).",
    'S8a': "Migrazione: stop 3.01 gia' confermato (risolto) e vecchio snapshot FTMO presente: nessuna nuova pausa, snapshot mai aperto.",
    'S8b': "Conferme in formato 3.01 (file + latch) non risolvono uno scatto della 3.02.",
    'S8c': "Migrazione non verificabile (file 3.01 illeggibile, nessun latch 3.01): blocco prudenziale con segnalazione, dati 3.01 non toccati.",
    'S8d': "File 3.01 illeggibile ma latch 3.01 presente: scatto ricostruito dal latch.",
    'S9a': "File di rischio 3.02 e record della pausa corrotti: copie .corrotto_ conservate, scatto ricostruito dal latch, pausa mantenuta.",
    'S9b': "File di rischio 3.02 assente (latch presente): pausa mantenuta.",
    'S9c': "File di rischio e latch persi, record della pausa presente: scatto ripristinato dal record d'istanza.",
    'S10': "Scrittura dei file fallita allo scatto: blocco in memoria, DATI INSUFFICIENTI segnalato, liquidazione eseguita; salvataggio riuscito dopo il guasto.",
    'S11': "Chiusure difficili: rifiuto, chiusura parziale, mercato chiuso, timeout con rifiuto tardivo e con esecuzione tardiva, fill tardivo di un'apertura in volo, pendente del bot cancellato e pendente altrui intatto.",
    'S11c': "La perdita arriva tra le due gambe di un'inversione: la seconda gamba non viene inviata.",
    'S12': "Netting con deal di altro magic nella posizione del bot: posizione non chiusa, segnalata, blocco mantenuto; segnalazione che decade quando la posizione sparisce; ripresa solo dopo la chiusura manuale.",
    'S13': "Equity <= Max Loss del profilo: BLOCCO CONTO permanente, non decade per calendario ne' per riavvio.",
    'S14': "Nuova perdita durante la pausa (martedi') e dopo la ripresa (giovedi'): ogni nuovo scatto ricalcola la pausa.",
    'S15a': "Strategy Tester con persistenza: stato solo nei file T_, stato del conto reale ignorato e intatto.",
    'S15b': "Strategy Tester senza persistenza: nessun file, pausa in memoria.",
    'S16a': "Esempio: stop giovedi', pausa venerdi', ripresa lunedi'.",
    'S16b': "Esempio: stop venerdi', pausa lunedi', ripresa martedi'.",
    'S16c': "Seduta ridotta dichiarata (venerdi' chiuso alle 12:00 server): conta come giornata saltata.",
    'S16d': "Cambio di mese e d'anno: stop 31/12/2025, 01/01/2026 festivo, pausa 02/01, ripresa 05/01.",
    'S17': "Scatto lunedi' 23:59 Roma a mercato chiuso (controllo da timer): martedi' interamente escluso.",
    'S18': "Disallineamento dell'ora legale (server = Roma + 2 h): scatto giovedi' 30/10/2025 23:30 Roma, pausa venerdi', ripresa lunedi' 03/11.",
    'CONFRONTO': "Stessi dati sintetici, 26 giorni senza scatti: 3.01 e 3.02 a confronto (non e' un backtest di redditivita').",
}


def rows(path):
    out = []
    for line in open(path, encoding='utf-8', errors='replace'):
        p = [x.strip() for x in line.rstrip('\n').split(' | ')]
        if len(p) == 6 and p[5] in ('OK', 'FALLITO'):
            out.append(p)
    return out


def esc(s):
    return s.replace('|', '\\|')


def main():
    src, conf, dst = sys.argv[1], sys.argv[2], sys.argv[3]
    allr = rows(src) + rows(conf)
    ok = sum(1 for r in allr if r[5] == 'OK')
    ko = len(allr) - ok
    with open(dst, 'w', encoding='utf-8') as f:
        f.write('# Risultati degli scenari d\'integrazione 3.02\n\n')
        f.write('EA completo tradotto in C++ ed eseguito nel runtime MT5 simulato (tests/sim). ')
        f.write('Prezzo sintetico deterministico, conto 10.000 USD, login 555, server "Sim-Server", magic 26112701, ')
        f.write('lotto 0,20, commissione 2,5 USD per lotto e lato. Ogni scenario gira in un processo separato.\n\n')
        f.write('Totale controlli: %d, OK %d, FALLITI %d.\n\n' % (len(allr), ok, ko))
        cur = None
        for r in allr:
            if r[0] != cur:
                cur = r[0]
                f.write('\n## %s\n\n%s\n\n' % (cur, DESCR.get(cur, '')))
                f.write('| ID | Verifica | Atteso | Osservato | Esito |\n|---|---|---|---|---|\n')
            f.write('| %s | %s | %s | %s | %s |\n' % tuple(esc(x) for x in r[1:]))
    print('%s: %d controlli, %d OK, %d falliti' % (dst, len(allr), ok, ko))
    return 0 if ko == 0 else 1


if __name__ == '__main__':
    sys.exit(main())
