#!/usr/bin/env python3
# Integrazione MQL5 3.02 - parte 1: intestazione, I/O comune, input, globali, modulo giornaliero.
import os
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
F = os.path.join(ROOT, 'Baricentro_Momentum_XAUUSD_v3_02_no_lond_integrato.mq5')
raw = open(F, 'rb').read()
assert raw[:3] == b'\xef\xbb\xbf'
s = raw[3:].decode('utf-8')


def rep(old, new, cnt=1):
    global s
    n = s.count(old)
    assert n == cnt, (n, old[:100])
    s = s.replace(old, new)


def rep_between(start, end, new, keep_end=True):
    """sostituisce da start (incluso) fino a end (escluso se keep_end)"""
    global s
    a = s.index(start)
    assert s.count(start) == 1, start[:60]
    b = s.index(end, a)
    if not keep_end:
        b += len(end)
    s = s[:a] + new + s[b:]


# ------------------------------------------------------------------ intestazione (righe CRLF)
rep('//| Baricentro_Momentum_XAUUSD_v3_01_no_lond_integrato.mq5           |\r\n',
    '//| Baricentro_Momentum_XAUUSD_v3_02_no_lond_integrato.mq5           |\r\n')
rep('//| Baricentro Momentum XAUUSD M15 — versione 3.01, variante         |\r\n',
    '//| Baricentro Momentum XAUUSD M15 — versione 3.02, variante         |\r\n')
rep('#property version     "3.01"\r\n', '#property version     "3.02"\r\n')
rep('#property description "Baricentro Momentum XAUUSD v3.01 — variante v3_no_lond."\r\n',
    '#property description "Baricentro Momentum XAUUSD v3.02 — variante v3_no_lond."\r\n')
rep('#property description "Stop -4% persistente fino alla conferma del reset FTMO (servizio MetriX separato)."\r\n',
    '#property description "Stop -4%: resto del giorno + una giornata di mercato XAUUSD saltata, poi ripresa locale (nessun servizio esterno)."\r\n')

# ------------------------------------------------------------------ banner
rep('''//|  - stop -4% persistente per conto fino alla conferma del reset   |
//|    FTMO (Account MetriX, servizio separato), anche al riavvio    |
''', '''//|  - stop -4% per conto (v3.02): resto del giorno di Roma + una    |
//|    giornata di mercato XAUUSD saltata, poi ripresa locale dopo i |
//|    controlli; persistente a riavvio, nessun servizio esterno     |
''')
rep('''//| nuova gamba, giorni di trading FTMO, snapshot MetriX, log once.  |
''', '''//| nuova gamba, giorni di trading FTMO, log once (v3.02: niente     |
//| snapshot MetriX, stato di rischio 3.02 isolato per server).      |
''')
rep('''//|  - stop interno -4% persistente + attesa reset FTMO              |
''', '''//|  - stop interno -4% (v3.02): pausa D0 + giornata di mercato D1   |
''')
rep('''//|  - parsing della pagina MetriX condivisa e verifica del reset    |
''', '''//|  - v3.02: nessun parsing MetriX, migrazione in sola lettura 3.01 |
''')

# ------------------------------------------------------------------ I/O comune
IO_NEW = r'''//--- nome temporaneo unico per istanza: due istanze non scrivono mai lo stesso file .tmp
string g_bv3TmpTag = "0";
// 0 letto, 1 assente, 2 presente ma non leggibile
int BV3_ReadCommonEx(const string name, string &text)
  {
   text = "";
   if(!FileIsExist(name, FILE_COMMON)) return 1;
   int h = FileOpen(name, FILE_READ | FILE_BIN | FILE_COMMON | FILE_SHARE_READ);
   if(h == INVALID_HANDLE) return 2;
   uchar buf[];
   uint n = FileReadArray(h, buf);
   FileClose(h);
   if(n > 0) text = CharArrayToString(buf, 0, (int)n, CP_UTF8);
   return 0;
  }
bool BV3_ReadCommon(const string name, string &text) { return BV3_ReadCommonEx(name, text) == 0; }
// scrittura atomica: file temporaneo dell'istanza + rinomina (il file precedente resta valido se fallisce)
bool BV3_WriteCommon(const string name, const string text)
  {
   string tmp = name + "." + g_bv3TmpTag + ".tmp";
   int h = FileOpen(tmp, FILE_WRITE | FILE_BIN | FILE_COMMON);
   if(h == INVALID_HANDLE) return false;
   uchar buf[];
   int n = StringToCharArray(text, buf, 0, WHOLE_ARRAY, CP_UTF8);
   if(n > 0) n--;
   uint w = FileWriteArray(h, buf, 0, n);
   FileClose(h);
   if((int)w != n) { FileDelete(tmp, FILE_COMMON); return false; }
   if(!FileMove(tmp, FILE_COMMON, name, FILE_COMMON | FILE_REWRITE)) { FileDelete(tmp, FILE_COMMON); return false; }
   return true;
  }
//--- 3.02: stato di rischio per conto E server; nello Strategy Tester con prefisso "T_" (mai mescolati)
string BV3_RiskFile302(const string scope) { return "BV3_risk302_" + scope + ".txt"; }
string BV3_GvTrip302(const string scope)   { return "B302T_" + scope; }   // id dell'ultimo scatto (D0 dentro l'id), mai all'indietro
string BV3_GvBlock302(const string scope)  { return "B302B_" + scope; }   // blocco permanente del conto (mai azzerato)
//--- 3.01: SOLA LETTURA per la migrazione (file e latch 3.01 non vengono mai scritti né cancellati)
string BV3_RiskFile301(const string scope301) { return "BV3_risk_" + scope301 + ".txt"; }
string BV3_GvTrip301(const string scope301)   { return "BV3_TRIP_" + scope301; }
string BV3_GvConf301(const string scope301)   { return "BV3_CONF_" + scope301; }
string BV3_GvFtmo301(const string scope301)   { return "BV3_FTMOV_" + scope301; }
string BV3_QuotaFile(const string scope, const string sym, long magic)
  { return "BV3_quota_" + scope + "_" + sym + "_" + IntegerToString(magic) + ".txt"; }
long BV3_GvReadLong(const string name, bool &exists)
  {
   exists = GlobalVariableCheck(name);
   return exists ? (long)GlobalVariableGet(name) : 0;
  }
'''
rep_between('bool BV3_ReadCommon(const string name, string &text)\n',
            '\n//====================================================================\n// Log senza ripetizioni',
            IO_NEW)

# ------------------------------------------------------------------ input
rep('''input int             InpEquityPathAckDay      = 0;     // Verifica manuale su MetriX del percorso equity: giorno AAAAMMGG

input group "12) Reset FTMO dopo lo stop -4% (Account MetriX)"
input int             InpFtmoCheckSec          = 60;    // Lettura dello snapshot del servizio ogni (s)
input int             InpFtmoMaxDataAgeMin     = 360;   // Eta' massima del dato MetriX al download (min)
input double          InpFtmoTolerance         = 0.01;  // Tolleranza di visualizzazione (valuta)
input bool            FtmoAcceptDerivedPermittedLoss = false; // Ammetti Today's permitted loss derivato (equity - minTodaysEquityLimit)
input bool            InpTesterSimulateFtmo    = true;  // Solo Tester con profilo simulato: dati FTMO simulati per il reset
input bool            InpShowPanel             = true;  // Pannello Summary sul grafico
''', '''input int             InpEquityPathAckDay      = 0;     // Percorso equity verificato manualmente: giorno AAAAMMGG (mai automatico)

// v3.02: i cinque input del gruppo "Reset FTMO (Account MetriX)" della 3.01 (InpFtmoCheckSec,
// InpFtmoMaxDataAgeMin, InpFtmoTolerance, FtmoAcceptDerivedPermittedLoss, InpTesterSimulateFtmo)
// sono stati rimossi: la ripresa dopo lo stop non dipende piu' da servizi esterni. Nei file .set
// della 3.01 quelle righe vengono ignorate da MT5 (nome sconosciuto); gli altri valori restano validi.
input group "12) Pannello"
input bool            InpShowPanel             = true;  // Pannello Summary sul grafico
''')
rep('''// oppure se l'utente ha confermato la verifica su MetriX per oggi (ackDay = YYYYMMDD).''',
    '''// oppure se l'utente ha confermato la verifica manuale per oggi (ackDay = YYYYMMDD, mai automatico).''')

# ------------------------------------------------------------------ globali
rep('''datetime            g_riskLastRefresh=0;
datetime            g_ftmoLastCheck=0;
''', '''datetime            g_riskLastRefresh=0;
''')
rep('''BV3_FtmoSnapshot    g_snap;
bool                g_snapHave=false;
bool                g_profMismatch=false;
string              g_profMismatchWhy="";
''', '''//--- v3.02: pausa dopo lo stop interno, persistenza, migrazione (nessun servizio esterno)
string              g_srvTag="";            // server del conto sanificato: isola file e latch per server
bool                g_testerStateIgnored=false; // Tester: stato persistito successivo all'istante simulato
bool                g_persistFailRisk=false;    // ultimo salvataggio dello stato del conto non riuscito
string              g_persistWhyRisk="";
bool                g_persistFailRec=false;     // ultimo salvataggio del record della pausa non riuscito
string              g_persistWhyRec="";
datetime            g_persistLastTry=0;
datetime            g_legacyLastCheck=0;
bool                g_ambiguous=false;      // posizione del bot con attribuzione ambigua: non chiusa, blocco mantenuto
string              g_ambiguousWhy="";
BmxPauseRec         g_pause;                // pausa di questa istanza (conto/simbolo/magic), Common\\Files
BmxPauseView        g_pv;                   // ultima valutazione della pausa
BmxCalDays          g_cal;                  // giorni di Roma valutati dopo D0
BmxWeekSessions     g_calWs;                // sessioni del simbolo usate dal calendario
datetime            g_calLastHeavy=0;
int                 g_calLastToday=0;
int                 g_calCacheYmd[];        // classificazioni definitive dei giorni trascorsi
int                 g_calCacheSt[];
string              g_pauseLastMsg="";
string              g_resumeLastWhy="";
datetime            g_resumeLastTry=0;
''')
rep('''bool   V3RiskBlocked(string &why);
bool   V3RiskAwaiting();
void   V3OnInternalTrip(double eq,double thr);
void   V3RiskSyncDay();
void   V3RiskSyncLiq();
''', '''bool   V3RiskBlocked(string &why);
bool   V3PauseActive();
void   V3PauseUpdate(bool force);
string V3PauseLabel();
void   V3OnInternalTrip(double eq,double thr);
void   V3RiskSyncDay();
''')

# ------------------------------------------------------------------ modulo giornaliero
rep('''   return "BMX_DD_"+SanitizeName(AccountInfoString(ACCOUNT_SERVER))+"_"+IntegerToString(g_login)+"_"+''',
    '''   return "BMX_DD_"+(g_isTester ? "T_" : "")+SanitizeName(AccountInfoString(ACCOUNT_SERVER))+"_"+IntegerToString(g_login)+"_"+''')
rep('''   if(g_dd.locked)     return "limite di perdita giornaliera "+DdPctStr()+"% scattato "+FmtSrvRome(g_dd.lockSrv)+": nessun nuovo ingresso fino alla conferma del reset FTMO";''',
    '''   if(g_dd.locked)     return "STOP INTERNO: limite di perdita giornaliera "+DdPctStr()+"% scattato "+FmtSrvRome(g_dd.lockSrv)+
                              ": nessun nuovo ingresso per il resto della giornata e per la prossima giornata di mercato";''')
rep('''   if(V3RiskBlocked(vw)) return vw;             // v3: blocco per conto oltre la mezzanotte, fino alla conferma FTMO''',
    '''   if(V3RiskBlocked(vw)) return vw;             // v3.02: pausa di calendario, blocco conto, dati insufficienti''')

OWN = r'''// v3.02: attribuzione di una posizione prima di chiuderla. Solo simbolo + magic del bot; in netting
// una posizione con deal d'ingresso di altro magic/simbolo (o storico non verificabile) e' ambigua:
// non si chiude, si segnala e il blocco resta.
int V3PositionOwnership(ulong tk,long pid,string &why)
  {
   why="";
   if(!PositionSelectByTicket(tk)) return BMX_OWN_NO;
   bool symOk=(PositionGetString(POSITION_SYMBOL)==g_sym);
   bool magOk=(PositionGetInteger(POSITION_MAGIC)==InpMagic);
   bool histOk=true;
   int foreign=0;
   if(symOk && magOk && !g_hedging)
     {
      histOk=HistorySelectByPosition(pid);
      if(histOk)
         for(int i=0;i<HistoryDealsTotal();i++)
           {
            ulong d=HistoryDealGetTicket(i);
            if(d==0) continue;
            long en=HistoryDealGetInteger(d,DEAL_ENTRY);
            if(en!=DEAL_ENTRY_IN && en!=DEAL_ENTRY_INOUT) continue;
            if(HistoryDealGetInteger(d,DEAL_MAGIC)!=InpMagic || HistoryDealGetString(d,DEAL_SYMBOL)!=g_sym) foreign++;
           }
      if(!histOk) why="storico della posizione netting #"+IntegerToString(pid)+" non disponibile";
      else if(foreign>0) why=IntegerToString(foreign)+" deal d'ingresso di altro magic/simbolo nella posizione netting #"+IntegerToString(pid);
      PositionSelectByTicket(tk);
     }
   return BmxOwnership(symOk,magOk,!g_hedging,histOk,foreign);
  }
// chiude per ticket SOLO le posizioni del bot (simbolo + magic); manuali e altri EA restano intatti
void DailyLossLiquidate(bool force)
'''
rep('''// chiude per ticket SOLO le posizioni del bot (simbolo + magic); manuali e altri EA restano intatti
void DailyLossLiquidate(bool force)
''', OWN)
rep('''   long t[];
   int n=CollectOurPositions(t);
   bool changed=false;
   for(int i=0;i<n;i++)
     {
      ulong tk=(ulong)t[i];
      if(!PositionSelectByTicket(tk)) continue;
      long pid=PositionGetInteger(POSITION_IDENTIFIER);
      double vol=PositionGetDouble(POSITION_VOLUME);
''', '''   long t[];
   int n=CollectOurPositions(t);
   bool changed=false;
   bool ambig=false;
   for(int i=0;i<n;i++)
     {
      ulong tk=(ulong)t[i];
      if(!PositionSelectByTicket(tk)) continue;
      long pid=PositionGetInteger(POSITION_IDENTIFIER);
      string ow="";
      int own=V3PositionOwnership(tk,pid,ow);
      if(own==BMX_OWN_NO) continue;
      if(own==BMX_OWN_AMBIG)
        {
         ambig=true;
         g_ambiguousWhy=ow;
         DdWaitLog(tk,"attribuzione AMBIGUA ("+ow+"): posizione NON chiusa, verifica manuale richiesta; nuovi ingressi bloccati");
         continue;
        }
      if(!PositionSelectByTicket(tk)) continue;
      double vol=PositionGetDouble(POSITION_VOLUME);
''')
rep('''      else DdWaitLog(o,"cancellazione dell'ordine pendente non riuscita: "+RetcodeText(rs.retcode)+" (ritento)");
     }
   if(changed) SaveState();
  }''', '''      else DdWaitLog(o,"cancellazione dell'ordine pendente non riuscita: "+RetcodeText(rs.retcode)+" (ritento)");
     }
   if(ambig!=g_ambiguous && !ambig) Log("LIQUIDAZIONE_DD","nessuna posizione con attribuzione ambigua");
   g_ambiguous=ambig;
   if(!ambig) g_ambiguousWhy="";
   if(changed) SaveState();
  }''')

rep('''      bool v3Await=V3RiskAwaiting();
      if(hadBlock || v3Await)
        {
         g_tradeFrom=now;                        // si riparte soltanto da segnali nuovi
         if(g_pendActive) { Log("LIMITE_GIORNO","segnale "+DirStr(g_pendDir)+" in attesa scartato al cambio giorno"); g_pendActive=false; }
        }
      string rollMsg="";
      if(v3Await) rollMsg=": nuovo riferimento contabile; blocco MANTENUTO — ATTESA RESET FTMO (scatto #"+IntegerToString(g_risk.tripId)+" del "+DdYmdStr(g_risk.tripDay)+")";
      else if(hadBlock) rollMsg=": blocco del giorno precedente rimosso";''',
    '''      bool v3Pause=V3PauseActive();
      if(hadBlock || v3Pause)
        {
         g_tradeFrom=now;                        // si riparte soltanto da segnali nuovi
         if(g_pendActive) { Log("LIMITE_GIORNO","segnale "+DirStr(g_pendDir)+" in attesa scartato al cambio giorno"); g_pendActive=false; }
        }
      string rollMsg="";
      if(v3Pause) rollMsg=": nuovo riferimento contabile; PAUSA MANTENUTA dopo lo stop #"+IntegerToString(g_risk.tripId)+" del "+DdYmdStr(g_risk.tripDay)+
                          " (il cambio di data non la cancella)";
      else if(hadBlock) rollMsg=": blocco del giorno precedente rimosso";''')
rep('''   V3RiskSyncDay();                            // v3: nuovo riferimento a mezzanotte senza togliere il blocco''',
    '''   V3RiskSyncDay();                            // v3: nuovo riferimento a mezzanotte senza togliere la pausa''')
rep('''      V3OnInternalTrip(eq,g_dd.lockThreshold);   // v3: blocco per conto (file comune + latch GV) fino alla conferma FTMO''',
    '''      V3OnInternalTrip(eq,g_dd.lockThreshold);   // v3.02: scatto registrato per il conto (file + latch) e pausa presa in carico''')
rep('''          "%. Blocco ingressi fino alla conferma del reset FTMO (Account MetriX), anche dopo mezzanotte o riavvio. Da chiudere: "+OurTicketsStr());''',
    '''          "%. Nessun nuovo ingresso per il resto della giornata e per la prossima giornata di mercato, anche dopo mezzanotte o riavvio. Da chiudere: "+OurTicketsStr());''')
rep('''   bool v3Blk=V3RiskAwaiting();''', '''   bool v3Blk=V3PauseActive();''')
rep('''      g_dd.liqPending=true;                      // v3: vale anche dopo mezzanotte finche' si attende il reset FTMO''',
    '''      g_dd.liqPending=true;                      // v3.02: vale anche dopo mezzanotte finche' dura la pausa''')
rep('''          ((g_dd.locked || v3Blk) ? "; nuovi ingressi bloccati fino alla conferma del reset FTMO" : "; ingressi di nuovo consentiti, solo da segnali nuovi"));''',
    '''          ((g_dd.locked || v3Blk) ? "; nuovi ingressi bloccati fino alla ripresa locale (resto del giorno + una giornata di mercato saltata)"
                                  : "; ingressi di nuovo consentiti, solo da segnali nuovi"));''')
rep('''   else if(g_dd.liqPending!=wasPending) DdSave();
   V3RiskSyncLiq();
''', '''   else if(g_dd.liqPending!=wasPending) DdSave();
''')
rep('''//| blocco -4% per conto fino al reset FTMO, decisione unica,        |''',
    '''//| stop -4% per conto con pausa D0/D1 (3.02), decisione unica,      |''')

open(F, 'wb').write(raw[:3] + s.encode('utf-8'))
print('parte 1 ok')
