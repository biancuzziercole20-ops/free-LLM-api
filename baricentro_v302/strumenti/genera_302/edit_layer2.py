#!/usr/bin/env python3
# Integrazione MQL5 3.02 - parte 2: stato di rischio, pausa, decisione, pannello, segnali, eventi.
import os
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
F = os.path.join(ROOT, 'Baricentro_Momentum_XAUUSD_v3_02_no_lond_integrato.mq5')
SP = HERE + '/'
raw = open(F, 'rb').read()
s = raw[3:].decode('utf-8')


def rep(old, new, cnt=1):
    global s
    n = s.count(old)
    assert n == cnt, (n, old[:120])
    s = s.replace(old, new)


def rep_between(start, end, new):
    global s
    assert s.count(start) == 1, start[:60]
    a = s.index(start)
    b = s.index(end, a)
    s = s[:a] + new + s[b:]


# ------------------------------------------------------------------ scope e persistenza
rep('''bool     V3Persist()   { return (!g_isTester || InpPersistInTester); }
string   V3Scope()     { return (g_isTester ? "T" : "")+IntegerToString(g_login); }''',
    '''bool     V3Persist()   { return ((!g_isTester || InpPersistInTester) && !g_testerStateIgnored); }
// 3.02: conto + server (Tester con prefisso "T_"); 3.01: nomi della versione precedente (migrazione, quota Londra)
string   V3Scope()     { return (g_isTester ? "T_" : "")+g_srvTag+"_"+IntegerToString(g_login); }
string   V3Scope301()  { return (g_isTester ? "T" : "")+IntegerToString(g_login); }''')
rep('''   BV3_SaveQuota(g_quota,V3Scope(),g_sym,InpMagic);''', '''   BV3_SaveQuota(g_quota,V3Scope301(),g_sym,InpMagic);''')
rep('''      if(V3Persist()) BV3_LoadQuotaPending(g_quota,V3Scope(),g_sym,InpMagic);''',
    '''      if(V3Persist()) BV3_LoadQuotaPending(g_quota,V3Scope301(),g_sym,InpMagic);''')

# ------------------------------------------------------------------ blocco V3 (rischio, pausa, ripresa)
rep_between('//--- stato di rischio per conto (Common\\Files + latch GlobalVariable)\n',
            '// violazione osservata in MT5 (equity <= soglia FTMO): blocco persistente della fase\n',
            open(SP + 'v3block_302.txt').read())
rep('''   g_risk.ftmoBlocked=true;
   g_risk.ftmoBlockedWhy="violazione osservata in MT5: "+why;
   V3RiskSave();
   Log("STATO_FTMO","VIOLAZIONE FTMO osservata ("+why+"): nessun ingresso nella fase");''',
    '''   g_risk.ftmoBlocked=true;
   g_risk.ftmoBlockedWhy="violazione osservata in MT5: "+why;
   V3RiskSave();
   Log("BLOCCO_CONTO","VIOLAZIONE FTMO osservata ("+why+"): BLOCCO CONTO, nessun ingresso nella fase (non decade per calendario)");''')

# dichiarazione anticipata della costruzione dell'input decisionale (usata dalla ripresa)
rep('''bool   V3RecheckSend(string &why);
''', '''bool   V3RecheckSend(string &why);
void   V3BuildInput(int dir,double lot,bool isReversal,ulong revTicket,bool baseOk,string baseWhy,
                    bool quotaReserved,bool useFrozen,BV3_DecisionInput &in);
''')

# ------------------------------------------------------------------ input della decisione
rep('''   //--- blocchi persistenti
   in.internalTripped=(g_risk.tripped || g_dd.locked);
   in.awaitingFtmo=g_risk.awaitingFtmo;
   in.tripToday=(g_dd.locked || (V3RiskAwaiting() && g_risk.tripDay==today));
   in.awaitingFtmoWhy=g_risk.lastFtmoResult;
   in.ftmoResetConfirmed=(g_risk.tripId>0 && g_risk.confirmedTripId==g_risk.tripId);
   in.liquidationPending=(g_dd.liqPending || (V3RiskAwaiting() && g_risk.liquidationPending));
   in.ftmoBlocked=g_risk.ftmoBlocked;
   in.ftmoBlockedWhy=g_risk.ftmoBlockedWhy;
   in.equityPathUnknown=g_risk.pathUnknown;
   in.profileMismatch=g_profMismatch;
   in.profileMismatchWhy=g_profMismatchWhy;''',
    '''   //--- blocchi persistenti (3.02: stop del giorno, pausa di calendario, blocco conto, persistenza)
   in.internalTripped=((g_dd.locked && g_dd.ymd==today) || (BV3_HasTrip(g_risk) && g_risk.tripDay==today));
   in.pauseActive=V3PauseActive();
   in.pauseCause=in.pauseActive ? V3PauseLabel()+": "+V3PauseWhy() : "";
   in.pauseReeval=in.pauseActive ? V3PauseReeval() : "";
   in.liquidationPending=(g_dd.liqPending || g_ambiguous);
   in.ftmoBlocked=g_risk.ftmoBlocked;
   in.ftmoBlockedWhy=g_risk.ftmoBlockedWhy;
   in.equityPathUnknown=g_risk.pathUnknown;
   string pw="";
   in.persistFailed=V3PersistFailed(pw);
   in.persistWhy=pw;''')
rep('''   //--- margini del sito solo dopo un reset confermato oggi, riallineati all'equity MT5 attuale
   if(g_snapHave && in.ftmoResetConfirmed && g_risk.verifiedFtmoDay==today && g_snap.fetched && g_snap.parsed &&
      g_snap.login==g_prof.login && g_snap.hasEquity && g_snap.dataUtc>0 && BmxYmd(BmxUtcToRome(g_snap.dataUtc))==today)
     {
      double dq=g_snap.equity-in.equity;
      if(g_snap.hasTpl) { in.siteDailyKnown=true; in.siteDailyMargin=g_snap.tpl-dq; }
      if(g_snap.hasMpl) { in.siteTotalKnown=true; in.siteTotalMargin=g_snap.mpl-dq; }
     }
''', '')

# ------------------------------------------------------------------ attivita' periodiche
rep('''   V3CheckFtmoViolation();
   V3QuotaReconcile(false);
  }''', '''   V3CheckFtmoViolation();
   V3LegacyCheck(false);                         // v3.02: migrazione 3.01 in sola lettura (ogni 60 s)
   if((g_persistFailRisk || g_persistFailRec) && (g_persistLastTry==0 || nu-g_persistLastTry>=10))
     {
      g_persistLastTry=nu;                       // salvataggio non riuscito: nuovo tentativo ogni 10 s
      if(g_persistFailRisk) V3RiskSave();
      if(g_persistFailRec) V3PauseSave();
     }
   V3QuotaReconcile(false);
  }''')

# ------------------------------------------------------------------ pannello e log di stato
rep_between('string V3FtmoLine()\n', 'void V3Panel(bool force)\n', '')
rep('''   if(InpShowPanel) Comment(BV3_SummaryText(BV3_VARIANT_NAME,g_prof,in,o,V3SessionLine(in.romeNow),V3FtmoLine(),V3ResetLine()));''',
    '''   if(InpShowPanel) Comment(BV3_SummaryText(BV3_VARIANT_NAME,g_prof,in,o,V3SessionLine(in.romeNow),V3PauseLines()));''')
rep('''   if(InpRiskReserve<0.0 || InpSlippagePips<0.0 || InpFtmoCheckSec<1 || InpFtmoMaxDataAgeMin<0 ||
      InpFtmoTolerance<0.0 || InpEquityGapMaxSec<1 || InpRolloverGuardMin<0)
     { err="parametri del controllo monetario o del reset FTMO non validi"; return false; }''',
    '''   if(InpRiskReserve<0.0 || InpSlippagePips<0.0 || InpEquityGapMaxSec<1 || InpRolloverGuardMin<0)
     { err="parametri del controllo monetario non validi"; return false; }''')
rep('''   string s=V3RiskBlocked(w) ? "BLOCCO ATTIVO: "+w : "nessun blocco di rischio per conto";
   if(g_risk.tripId>0) s+=" | "+V3ResetLine();''',
    '''   string s=V3RiskBlocked(w) ? "BLOCCO ATTIVO: "+w : "nessun blocco di rischio per conto";
   s+=" | "+V3PauseStatusStr();''')

# ------------------------------------------------------------------ segnali: confine e pausa anche nel replay
rep('''   g_eng.ProcessBar(r[c].time,c,o,cl,B,J,T,L,res,allowBFirst);
   if(!live) return;''',
    '''   // v3.02: stesso percorso dal vivo e nel replay; conferme/attese chiuse entro il confine non contano
   BmxEngineStep(g_eng,r[c].time,c,o,cl,B,J,T,L,res,allowBFirst,g_pause.sigFrom,g_periodSec);
   if(!live) return;''')
rep('''      else Log("SEGNALE","non operato: candela chiusa prima dell'avvio/riconnessione o recuperata in ritardo; attendo una nuova M15 chiusa");''',
    '''      else
        {
         string nw="candela chiusa prima dell'avvio/riconnessione o recuperata in ritardo; attendo una nuova M15 chiusa";
         if(V3PauseActive()) nw=V3PauseLabel()+" dopo lo stop interno: nessun segnale creato ne' recuperato durante la pausa";
         else if(g_pause.sigFrom>0 && r[c].time+g_periodSec<=g_pause.sigFrom)
            nw="M15 chiusa entro il confine dei segnali "+FmtSrvRome(g_pause.sigFrom)+" (scatto/ripresa): attendo un segnale nuovo";
         Log("SEGNALE","non operato: "+nw);
        }''')
rep('''   g_lastProcessedBar=r[lastClosed].time;
   g_lastBar0=r[got-1].time;
   g_tradeFrom=NowServer();
   g_ready=true;''', '''   BmxEngineDropBefore(g_eng,g_pause.sigFrom,g_periodSec);   // v3.02: anche lo stato ricaricato rispetta il confine
   g_lastProcessedBar=r[lastClosed].time;
   g_lastBar0=r[got-1].time;
   g_tradeFrom=NowServer();
   g_ready=true;''')
rep('''      HandleBar(r,c,B[c],J[c],T[c],L[c],true,(c==lastClosed && r[c].time+g_periodSec>g_tradeFrom));''',
    '''      HandleBar(r,c,B[c],J[c],T[c],L[c],true,
                (c==lastClosed && BmxBarTradable(r[c].time,g_periodSec,g_tradeFrom,g_pause.sigFrom,V3PauseActive())));''')
rep('''   gi.dailyLossBlocked=(!BmxDdEntriesAllowed(g_dd) || V3RiskBlocked(v3w));   // v3: blocco per conto fino al reset FTMO''',
    '''   gi.dailyLossBlocked=(!BmxDdEntriesAllowed(g_dd) || V3RiskBlocked(v3w));   // v3.02: stop, pausa, blocco conto, dati''')

# ------------------------------------------------------------------ battito
rep('''   DailyLossModule();                          // limite di perdita giornaliera: anche a meta' candela
   WeekendModule();''', '''   DailyLossModule();                          // limite di perdita giornaliera: anche a meta' candela
   V3PauseUpdate(false);                       // v3.02: pausa D0/D1, calendario, ripresa locale (nessun return anticipato)
   WeekendModule();''')

# ------------------------------------------------------------------ OnInit / OnDeinit / eventi
rep('''   g_login=AccountInfoInteger(ACCOUNT_LOGIN);
''', '''   g_login=AccountInfoInteger(ACCOUNT_LOGIN);
   g_srvTag=SanitizeName(AccountInfoString(ACCOUNT_SERVER));
   if(StringLen(g_srvTag)>32) g_srvTag=StringSubstr(g_srvTag,0,32);
   if(g_srvTag=="") g_srvTag="server";
''')
rep('''   g_instanceId=(double)((ChartID() & 0x1FFFFFFFFFFFFF)+1);
''', '''   g_instanceId=(double)((ChartID() & 0x1FFFFFFFFFFFFF)+1);
   g_bv3TmpTag=IntegerToString((long)g_instanceId);
''')
rep('''   g_lastFinal=""; g_quotaLastMsg=""; g_panelLast=0; g_ftmoLastCheck=0; g_quotaLastRec=0; g_riskLastRefresh=0; g_hbLastSave=0;
   g_tdAt=0; g_tradingDays=-1; g_snapHave=false; g_profMismatch=false; g_profMismatchWhy=""; g_commTesterWarned=false; g_ddCorrection=false;''',
    '''   g_lastFinal=""; g_quotaLastMsg=""; g_panelLast=0; g_quotaLastRec=0; g_riskLastRefresh=0; g_hbLastSave=0;
   g_tdAt=0; g_tradingDays=-1; g_commTesterWarned=false; g_ddCorrection=false;
   g_persistFailRisk=false; g_persistWhyRisk=""; g_persistFailRec=false; g_persistWhyRec=""; g_persistLastTry=0;
   g_legacyLastCheck=0; g_ambiguous=false; g_ambiguousWhy=""; g_testerStateIgnored=false;''')
rep('''   LoadState();
   V3RiskLoad();                               // blocco per conto caricato PRIMA del modulo giornaliero
''', '''   LoadState();
   V3RiskLoad();                               // stato di rischio del conto (+ migrazione 3.01) PRIMA del modulo giornaliero
   V3PauseLoad();                              // v3.02: record della pausa dell'istanza (confine dei segnali incluso)
''')
rep('''   V3AdoptDdLock();                            // v3: scatto del giorno nello stato 1.03 -> blocco per conto
   V3RiskSyncDay();
   V3EvalEquityPath();
   V3RiskSave();
   V3QuotaReconcile(true);
   V3FtmoCheck(true);
   V3LogStatus("avvio");''', '''   V3AdoptDdLock();                            // v3: scatto del giorno nello stato giornaliero -> scatto del conto
   V3RiskSyncDay();
   V3EvalEquityPath();
   V3RiskSave();
   V3PauseUpdate(true);                        // v3.02: pausa ripresa al riavvio (D0/D1/D2), mai una pausa nuova per lo stesso evento
   V3QuotaReconcile(true);
   V3LogStatus("avvio");''')
rep('''   DdSave();
   V3RiskSave();
   V3QuotaSave();''', '''   DdSave();
   V3RiskSave();
   V3PauseSave();
   V3QuotaSave();''')
rep('''void OnTimer() { V3RiskRefresh(); Heartbeat(); V3FtmoCheck(false); V3Panel(false); }   // lettura MetriX solo sul timer''',
    '''void OnTimer() { V3RiskRefresh(); Heartbeat(); V3Panel(false); }''')
rep('''      if(g_dd.locked || g_dd.liqPending || V3RiskAwaiting())''',
    '''      if(g_dd.locked || g_dd.liqPending || V3PauseActive())   // v3.02: fill tardivo durante stop o pausa''')

open(F, 'wb').write(raw[:3] + s.encode('utf-8'))
print('parte 2 ok')
