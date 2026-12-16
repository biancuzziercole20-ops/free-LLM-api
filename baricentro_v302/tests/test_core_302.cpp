// test_core_302.cpp — test deterministici sulle funzioni REALI della 3.02 (core estratto dal .mq5
// con extract_core.py, senza modifiche). Compilazione ed esecuzione: vedi run_tests.sh.
// Ogni verifica stampa: ID | descrizione | atteso | osservato | esito.
#include "mql5_shim.h"
#include "core_302.h"
#include <map>
#include <set>
#include <iostream>
#include <fstream>
#include <sstream>

//------------------------------------------------------------------ mini framework
struct TRes { std::string id, desc, exp, obs; bool ok; };
static std::vector<TRes> g_res;
static std::string g_sec;
static void Section(const std::string &s) { g_sec = s; g_res.push_back({"", "## " + s, "", "", true}); }
static void Check(const std::string &id, const std::string &desc, const std::string &exp, const std::string &obs)
  { g_res.push_back({id, desc, exp, obs, exp == obs}); }
static void CheckB(const std::string &id, const std::string &desc, bool exp, bool obs)
  { Check(id, desc, exp ? "true" : "false", obs ? "true" : "false"); }
static std::string D2(double v) { char b[64]; std::snprintf(b, sizeof(b), "%.2f", v); return b; }
static std::string I(long long v) { return std::to_string(v); }
static std::string Ymd(int y) { return BmxYmdStr(y); }

//------------------------------------------------------------------ mercato sintetico XAUUSD
// Sessioni in ora server (profilo NY-close GMT+2/+3): lun-gio 01:00-24:00, ven 01:00-23:55.
static const char *SYM = "XAUUSD";
struct Market
  {
   BmxWeekSessions ws;
   std::set<int> holidaysRome;       // giorni di Roma senza scambi NON dichiarati (scoperti solo dallo storico)
   std::set<int> historyMissing;     // giorni di Roma con storico non disponibile (Bars = -1)
   bool synced = true;               // SERIES_SYNCHRONIZED
   void Init()
     {
      ws.Clear();
      for(int d = 1; d <= 4; d++) ws.Add(d, 3600, 86400);
      ws.Add(5, 3600, 86100);
     }
   // giorno di Roma y negoziato fino all'istante nowSrv? (barre con tick reali nelle sessioni)
   int Bars(int y, datetime nowSrv)
     {
      if(historyMissing.count(y)) return -1;
      if(holidaysRome.count(y)) return 0;
      BmxIntervals iv; BmxRomeDayIntervals(ws, SYM, y, iv);
      int c = 0;
      datetime a = BmxRomeDayStartSrv(y), b = BmxRomeDayStartSrv(BmxYmdAdd(y, 1));
      for(datetime t = a; t < b; t += 900)
         if(t + 900 <= nowSrv && BmxBarInIntervals(iv, t, 900)) c++;
      return c;
     }
   bool LiveTick(int today, datetime nowSrv)
     {
      if(holidaysRome.count(today)) return false;
      return BmxSessionOpenAt(ws, SYM, nowSrv);
     }
   // stessa logica di V3CalUpdate (ma con il mercato sintetico al posto di Bars/CopyRates)
   void Calendar(int d0, int today, datetime nowSrv, BmxCalDays &cal)
     {
      cal.Clear();
      int from = BmxYmdAdd(d0, 1), floorDay = BmxYmdAdd(today, -30);
      if(from < floorDay) from = floorDay;
      int limit = BmxYmdAdd(today, 10);
      for(int y = from; y <= limit && cal.n < BMX_MAX_CAL; y = BmxYmdAdd(y, 1))
        {
         BmxIntervals iv; BmxRomeDayIntervals(ws, SYM, y, iv);
         int sched = iv.n, dow = BmxYmdDow(y), bars = 0;
         bool cov = false, live = false, syn = synced;
         if(dow != 0 && dow != 6 && sched > 0 && y <= today)
           {
            bars = Bars(y, nowSrv);
            if(bars < 0) { bars = 0; syn = false; }
            cov = !historyMissing.count(y);
            if(y == today) live = LiveTick(today, nowSrv);
           }
         cal.Add(y, BmxClassifyRomeDay(y, today, true, sched, bars, syn, cov, live));
        }
     }
  };

static datetime RomeT(int y, int mo, int d, int h, int mi) { return BmxMakeTime(y, mo, d, h, mi, 0); }

// Simulazione di una pausa: scatto all'ora di Roma 'tripRome', poi controlli ogni 15 minuti
// (tick/timer) fino alla ripresa. Il terminale puo' essere spento in un intervallo di giorni.
struct PauseRun
  {
   int d0 = 0, d1 = 0, resumeDay = 0;
   datetime resumeRome = 0;
   bool enteredBeforeD2 = false;     // ripresa prima della data attesa (errore)
   bool stopOnD0 = true;             // fase STOP_D0 per tutto D0
   bool pausedOnD1 = true;           // nessuna ripresa durante D1
   std::string phases;               // fasi viste per giorno (diagnostica)
  };
static PauseRun RunPause(Market &m, datetime tripRome, int offFromYmd = 0, int offToYmd = 0, int maxDays = 12,
                         std::set<int> *syncAfterFirstCheck = nullptr)
  {
   PauseRun pr;
   BmxPauseRec p; p.Clear();
   datetime tripUtc = BmxRomeToUtc(tripRome), tripSrv = BmxUtcToServer(tripUtc);
   int d0 = BmxYmd(tripRome);
   long id = BV3_MakeTripId(d0, BV3_SecOfDay(tripRome));
   pr.d0 = d0;
   int tr = BmxPauseTrack(p, id, d0, tripUtc, tripSrv, 0, 0, 0, 0, d0);
   if(tr != 1) { pr.phases = "track=" + I(tr); return pr; }
   int lastDay = 0;
   bool firstCheckDone = false;
   for(datetime r = tripRome + 60; r < tripRome + maxDays * 86400; r += 900)
     {
      datetime u = BmxRomeToUtc(r), s = BmxUtcToServer(u);
      int today = BmxYmd(r);
      if(offFromYmd > 0 && today >= offFromYmd && today <= offToYmd) continue;   // terminale spento
      BmxCalDays cal; m.Calendar(p.d0, today, s, cal);
      BmxPauseView v; BmxPauseResolve(p, cal, today, v);
      if(syncAfterFirstCheck && !firstCheckDone) { firstCheckDone = true; for(int y : *syncAfterFirstCheck) m.historyMissing.erase(y); }
      if(today != lastDay) { pr.phases += Ymd(today).substr(5) + ":" + I(v.phase) + " "; lastDay = today; }
      if(today == d0 && v.phase != BMX_PZ_STOP_D0) pr.stopOnD0 = false;
      if(v.phase == BMX_PZ_WAIT)
        {
         // condizioni di ripresa (lato mercato): oggi provato aperto, sessione aperta adesso
         bool todayOpen = (cal.StatusOf(today) == BMX_DS_OPEN);
         bool sessOpen = BmxSessionOpenAt(m.ws, SYM, s) && !m.holidaysRome.count(today);
         if(todayOpen && sessOpen)
           {
            BmxPauseResume(p, s, u);
            pr.resumeDay = today; pr.resumeRome = r; pr.d1 = p.d1;
            break;
           }
        }
      if(p.d1 > 0 && today == p.d1 && (v.phase == BMX_PZ_WAIT || v.phase == BMX_PZ_RESUMED)) pr.pausedOnD1 = false;
     }
   if(pr.d1 == 0) pr.d1 = p.d1;
   return pr;
  }
static std::string PauseSummary(const PauseRun &r)
  {
   return "D0 " + Ymd(r.d0) + " D1 " + Ymd(r.d1) + " ripresa " + Ymd(r.resumeDay);
  }

//------------------------------------------------------------------ motore segnali
static void Bar(BmxEngine &e, datetime t, long seq, double o, double c, datetime sigFrom, BmxBarResult &r)
  {
   // linee fisse: baricentro 100, mascella 99, denti 98, labbra 97
   BmxEngineStep(e, t, seq, o, c, 100.0, 99.0, 98.0, 97.0, r, true, sigFrom, 900);
  }

int main()
  {
   BmxTzConfigure(BMX_SRV_NY_CLOSE, 120, 60);
   Market m; m.Init();

   //================================================================ 1. soglia
   Section("Soglia al centesimo e scatto (BV3_InternalThreshold/Hit, BmxDdThreshold/Breached/Evaluate)");
   Check("S01", "riferimento 10000,00, 4%: soglia", "9600.00", D2(BV3_InternalThreshold(10000.0, 4.0, 0.0)));
   CheckB("S02", "equity 9600,01: non scatta", false, BV3_InternalHit(9600.01, 9600.00));
   CheckB("S03", "equity 9600,00: scatta", true, BV3_InternalHit(9600.00, 9600.00));
   CheckB("S04", "equity 9599,99 (-1 cent): scatta", true, BV3_InternalHit(9599.99, 9600.00));
   Check("S05", "saldo 9999,96: soglia al centesimo (3.01: 9599,9616 non arrotondata)", "9599.96", D2(BV3_InternalThreshold(9999.96, 4.0, 0.0)));
   CheckB("S06", "saldo 9999,96, equity 9599,97: non scatta", false, BV3_InternalHit(9599.97, BV3_InternalThreshold(9999.96, 4.0, 0.0)));
   CheckB("S07", "saldo 9999,96, equity 9599,96: scatta", true, BV3_InternalHit(9599.96, BV3_InternalThreshold(9999.96, 4.0, 0.0)));
   Check("S08", "saldo 10000,05: 9600,048 arrotondato a 9600,05 (differenza documentata con la 3.01)", "9600.05", D2(BV3_InternalThreshold(10000.05, 4.0, 0.0)));
   Check("S09", "deposito +500 nel giorno: soglia 9600+500", "10100.00", D2(BV3_InternalThreshold(10000.0, 4.0, 500.0)));
   Check("S10", "prelievo -1000 nel giorno: soglia 9600-1000", "8600.00", D2(BV3_InternalThreshold(10000.0, 4.0, -1000.0)));
   Check("S11", "BmxDdThreshold = BV3_InternalThreshold (stesso criterio)", D2(BV3_InternalThreshold(9876.54, 4.0, 12.34)), D2(BmxDdThreshold(9876.54, 4.0, 12.34)));
   bool same = true;
   for(int c = 900000; c <= 1100000; c += 7)
     {
      double ref = c / 100.0, thr = BmxDdThreshold(ref, 4.0, 0.0);
      for(int k = -2; k <= 2; k++) { double eq = thr + k / 100.0; if(BmxDdBreached(eq, thr) != BV3_InternalHit(eq, BV3_InternalThreshold(ref, 4.0, 0.0))) same = false; }
     }
   CheckB("S12", "28.572 saldi da 9000 a 11000 x ±2 cent: BmxDdBreached == BV3_InternalHit", true, same);
   // flottante e costi: l'equity li comprende gia' (nessuna neutralizzazione)
   CheckB("S13", "balance 9800, flottante -200,01 (equity 9599,99): scatta", true, BV3_InternalHit(9800.0 - 200.01, 9600.0));
   CheckB("S14", "commissioni/swap gia' addebitati: equity 9600,00 dopo costi: scatta", true, BV3_InternalHit(9612.40 - 7.00 - 5.40, 9600.0));
   {
      BmxDdState st; st.Clear(); BmxDdRoll(st, 20250602); BmxDdSetRef(st, 10000.0, 0.0, 1);
      datetime t0 = BmxMakeTime(2025, 6, 2, 13, 7, 30);
      CheckB("S15", "Evaluate 9600,01: nessuno scatto", false, BmxDdEvaluate(st, 4.0, 9600.01, t0));
      CheckB("S16", "Evaluate 9600,00: scatto a meta' M15", true, BmxDdEvaluate(st, 4.0, 9600.00, t0 + 5));
      CheckB("S17", "doppia valutazione (tick + timer) nello stesso secondo: nessun secondo scatto", false, BmxDdEvaluate(st, 4.0, 9590.00, t0 + 5));
      CheckB("S18", "rimbalzo a 9700: il blocco resta", true, st.locked && !BmxDdEvaluate(st, 4.0, 9700.0, t0 + 60) && st.locked);
      CheckB("S19", "liquidazione pendente dopo lo scatto", true, st.liqPending);
      CheckB("S20", "chiusura parziale (esposizione residua): liquidazione ancora pendente", false, BmxDdExposure(st, true) || !st.liqPending);
      CheckB("S21", "esposizione azzerata: liquidazione completata", true, BmxDdExposure(st, false) && !st.liqPending);
      CheckB("S22", "fill tardivo dopo lo scatto: torna pendente", true, (BmxDdExposure(st, true), st.liqPending));
      BmxDdExposure(st, false);
      CheckB("S23", "nessun ingresso consentito nel giorno dello scatto", false, BmxDdEntriesAllowed(st));
      BmxDdState s2 = st; s2.liqPending = true;
      BmxDdRoll(s2, 20250603);
      CheckB("S24", "cambio di data: blocco del giorno azzerato ma liquidazione incompleta mantenuta", true, !s2.locked && s2.liqPending);
   }

   //================================================================ 2. id dello scatto
   Section("Identificativo dello scatto, doppi eventi, cambio di mese e d'anno");
   long id1 = BV3_MakeTripId(20250602, 13 * 3600 + 7 * 60 + 35);
   Check("I01", "id = AAAAMMGG*100000 + secondi di Roma", "2025060247255", I(id1));
   Check("I02", "D0 letto dall'id", "20250602", I(BV3_TripIdDay(id1)));
   CheckB("I03", "id valido", true, BV3_TripIdValid(id1));
   CheckB("I04", "id 3.01 (secondi Unix) non valido come id 3.02", false, BV3_TripIdValid(1748869655));
   bool same1 = false, same2 = false, same3 = false;
   long a = BV3_TripIdFor(id1, 20250602, 13 * 3600 + 8 * 60, same1);
   CheckB("I05", "secondo evento della stessa data (timer dopo tick): stesso evento", true, same1 && a == id1);
   long b = BV3_TripIdFor(id1, 20250603, 600, same2);
   CheckB("I06", "nuovo superamento in una data successiva: nuovo id", true, !same2 && b > id1);
   long c = BV3_TripIdFor(BV3_MakeTripId(20251231, 86399), 20260101, 0, same3);
   CheckB("I07", "31/12 23:59:59 -> 01/01: id crescente anche al cambio d'anno", true, !same3 && c > BV3_MakeTripId(20251231, 86399));
   CheckB("I08", "30/06 -> 01/07: id crescente al cambio di mese", true, BV3_MakeTripId(20250701, 0) > BV3_MakeTripId(20250630, 86399));
   {
      BV3_RiskState r; BV3_RiskInit(r, 123, "srv");
      CheckB("I09", "registrazione del primo scatto", true, BV3_RegisterTrip(r, id1, 1748862455, 20250602, 10000, 0, 9600, 9600, "test"));
      CheckB("I10", "stesso giorno da un'altra fonte: nessuna seconda registrazione", false, BV3_RegisterTrip(r, id1 + 30, 1748862485, 20250602, 10000, 0, 9600, 9599, "timer"));
      CheckB("I11", "nuova perdita in pausa in una data successiva: nuovo scatto", true, BV3_RegisterTrip(r, b, 1748937000, 20250603, 9500, 0, 9120, 9119, "test"));
      CheckB("I12", "uno scatto piu' vecchio non sostituisce quello recente", false, BV3_RegisterTrip(r, id1, 1748862455, 20250602, 10000, 0, 9600, 9600, "vecchio"));
   }

   //================================================================ 3. stato persistente e istanze
   Section("Stato persistente: unione tra istanze, latch, serializzazione, file corrotto");
   {
      BV3_RiskState A, B; BV3_RiskInit(A, 555, "FTMO-Demo"); BV3_RiskInit(B, 555, "FTMO-Demo");
      long ia = BV3_MakeTripId(20250602, 50000), ib = BV3_MakeTripId(20250602, 50002);
      BV3_RegisterTrip(A, ia, 1, 20250602, 10000, 0, 9600, 9600, "istanza A");
      BV3_RegisterTrip(B, ib, 2, 20250602, 10000, 0, 9600, 9598, "istanza B");
      BV3_RiskState mA = A; BV3_RiskMerge(mA, B);
      BV3_RiskState mB = B; BV3_RiskMerge(mB, A);
      CheckB("P01", "due istanze, scatto quasi simultaneo: id canonico = il minore, su entrambe", true, mA.tripId == ia && mB.tripId == ia);
      BV3_RiskState R = A; R.resumeD0 = 20250602; R.resumeDay = 20250604; R.resumeUtc = 99;
      BV3_RiskState N; BV3_RiskInit(N, 555, "FTMO-Demo");
      BV3_RegisterTrip(N, BV3_MakeTripId(20250605, 100), 3, 20250605, 9700, 0, 9312, 9311, "nuovo");
      BV3_RiskState x = R; BV3_RiskMerge(x, N);
      CheckB("P02", "scatto piu' recente prevale su un vecchio sblocco", true, x.tripDay == 20250605 && x.resumeD0 != x.tripDay);
      BV3_RiskState y = N; BV3_RiskMerge(y, R);
      CheckB("P03", "un vecchio sblocco non sovrascrive lo stato piu' recente di un'altra istanza", true, y.tripDay == 20250605 && y.resumeD0 == 0);
      BV3_RiskState z = R; BV3_RiskState pb = R; pb.ftmoBlocked = true; pb.ftmoBlockedWhy = "MAX LOSS";
      BV3_RiskMerge(z, pb); BV3_RiskState z2 = pb; BV3_RiskState clean = R; BV3_RiskMerge(z2, clean);
      CheckB("P04", "blocco permanente: si somma e non si cancella", true, z.ftmoBlocked && z2.ftmoBlocked);
      BV3_RiskState other; BV3_RiskInit(other, 777, "FTMO-Demo"); other.tripId = BV3_MakeTripId(20250606, 1); other.tripDay = 20250606;
      BV3_RiskState w = A; BV3_RiskMerge(w, other);
      CheckB("P05", "stato di un altro conto: ignorato (isolamento per conto)", true, w.tripDay == 20250602);
      BV3_RiskState srv2; BV3_RiskInit(srv2, 555, "FTMO-Real"); srv2.tripId = BV3_MakeTripId(20250606, 1); srv2.tripDay = 20250606;
      BV3_RiskState w2 = A; BV3_RiskMerge(w2, srv2);
      CheckB("P06", "stesso login su un altro server: ignorato (isolamento per server)", true, w2.tripDay == 20250602);
      BV3_RiskState L = A; BV3_RiskAdoptLatch(L, BV3_MakeTripId(20250603, 7));
      CheckB("P07", "latch GV piu' recente del file: adottato con D0 dall'id", true, L.tripDay == 20250603 && L.tripUtc == 0);
      BV3_RiskState L2 = A; BV3_RiskAdoptLatch(L2, BV3_MakeTripId(20250601, 7));
      CheckB("P08", "latch piu' vecchio: ignorato", true, L2.tripDay == 20250602 && L2.tripId == ia);
      // serializzazione
      BV3_RiskState S = A; S.resumeD0 = 20250602; S.resumeDay = 20250604; S.legacyDone = true; S.legacyTripId = 1748800000;
      std::string blob = BV3_RiskSerialize(S);
      BV3_RiskState S2; int rc = BV3_RiskDeserialize(blob, 555, "FTMO-Demo", S2);
      CheckB("P09", "roundtrip del file di stato", true, rc == BV3_RD_OK && S2.tripId == S.tripId && S2.tripDay == S.tripDay && S2.resumeD0 == S.resumeD0 &&
             D2(S2.tripThreshold) == "9600.00" && S2.legacyDone && S2.legacyTripId == S.legacyTripId);
      std::string bad = blob; size_t pp = bad.find("tripDay=20250602"); bad[pp + 15] = '3';
      Check("P10", "file alterato (data modificata): corrotto", I(BV3_RD_CORRUPT), I(BV3_RiskDeserialize(bad, 555, "FTMO-Demo", S2)));
      std::string trunc = blob.substr(0, blob.size() / 2);
      Check("P11", "file troncato: corrotto", I(BV3_RD_CORRUPT), I(BV3_RiskDeserialize(trunc, 555, "FTMO-Demo", S2)));
      Check("P12", "file assente/vuoto: primo avvio", I(BV3_RD_EMPTY), I(BV3_RiskDeserialize("", 555, "FTMO-Demo", S2)));
      Check("P13", "file di un altro conto: estraneo", I(BV3_RD_FOREIGN), I(BV3_RiskDeserialize(blob, 556, "FTMO-Demo", S2)));
      BV3_RiskState M = A; M.tripDay = 20250603;   // id e data incoerenti
      Check("P14", "id e D0 incoerenti (sigillo valido): corrotto", I(BV3_RD_CORRUPT), I(BV3_RiskDeserialize(BV3_RiskSerialize(M), 555, "FTMO-Demo", S2)));
      BV3_RiskState Ro = A; Ro.day = 20250604; BV3_RiskRollover(Ro, 20250605, 9800, 0);
      CheckB("P15", "rollover di mezzanotte: lo scatto (e quindi la pausa) resta", true, Ro.tripDay == 20250602 && Ro.tripId == ia);
   }

   //================================================================ 4. migrazione 3.01
   Section("Migrazione dalla 3.01 (sola lettura dei dati 3.01)");
   {
      // scatto 3.01 di lunedi 02/06/2025 15:10 Roma (13:10 UTC), id 3.01 = secondi Unix
      datetime u301 = BmxRomeToUtc(RomeT(2025, 6, 2, 15, 10));
      std::string f301 = "v=3.01\nlogin=555\ntripId=" + I(u301) + "\ntripUtc=" + I(u301) + "\ntripDay=20250602\nconfirmedTripId=0\n";
      BV3_Legacy301 l; int d0 = 0; std::string why;
      BV3_LegacyParse(f301, true, 555, 0, 0, false, l);
      int v01 = BV3_LegacyVerdict(l, false, 0, false, d0, why);
      Check("M01", "stop 3.01 attivo (non confermato): pausa 3.02 con D0 = data dello scatto", I(BV3_LEG_ACTIVE) + "/20250602", I(v01) + "/" + I(d0));
      BV3_RiskState r; BV3_RiskInit(r, 555, "FTMO-Demo");
      long nid = BV3_MakeTripId(d0, BV3_SecOfDay(BmxUtcToRome(u301)));
      CheckB("M02", "importazione dello stop attivo", true, BV3_LegacyApply(r, nid, l.tripId, u301, d0, 10000, 0, 9600, 9599, "3.01"));
      CheckB("M03", "seconda esecuzione della migrazione: nessun nuovo scatto", false, BV3_LegacyApply(r, nid + 5, l.tripId, u301, d0, 10000, 0, 9600, 9599, "3.01"));
      Check("M04", "scatto 3.01 gia' esaminato: non trattato di nuovo", I(BV3_LEG_NONE), I(BV3_LegacyVerdict(l, false, l.tripId, true, d0, why)));
      std::string fConf = "v=3.01\nlogin=555\ntripId=" + I(u301) + "\ntripUtc=" + I(u301) + "\ntripDay=20250602\nconfirmedTripId=" + I(u301) + "\n";
      BV3_Legacy301 lc; BV3_LegacyParse(fConf, true, 555, 0, 0, false, lc);
      Check("M05", "stop 3.01 gia' risolto (confermato con la 3.01): nessuna nuova pausa", I(BV3_LEG_RESOLVED), I(BV3_LegacyVerdict(lc, false, 0, false, d0, why)));
      // vecchia conferma MetriX (latch BV3_CONF) e scatto 3.02 piu' recente: la conferma non lo risolve
      BV3_RiskState r2; BV3_RiskInit(r2, 555, "FTMO-Demo");
      BV3_RegisterTrip(r2, BV3_MakeTripId(20250605, 100), 5, 20250605, 9700, 0, 9312, 9311, "3.02");
      BV3_Legacy301 lg; BV3_LegacyParse(fConf, true, 555, (long)u301, (long)u301, false, lg);
      int vd = BV3_LegacyVerdict(lg, true, 0, false, d0, why);
      BV3_RiskState r2b = r2;
      if(vd == BV3_LEG_ACTIVE) BV3_LegacyApply(r2b, BV3_MakeTripId(d0, 1), lg.tripId, u301, d0, 0, 0, 0, 0, "3.01");
      CheckB("M06", "vecchia conferma MetriX: non risolve lo scatto 3.02 (pausa 3.02 intatta)", true, r2b.tripDay == 20250605 && r2b.resumeD0 == 0);
      BV3_Legacy301 lu; BV3_LegacyParse("spazzatura", true, 555, 0, 0, false, lu);
      Check("M07", "file 3.01 illeggibile e nessun latch: non verificabile (blocco con segnalazione)", I(BV3_LEG_UNVERIFIABLE), I(BV3_LegacyVerdict(lu, false, 0, false, d0, why)));
      Check("M08", "stesso caso gia' gestito una volta: nessun nuovo blocco", I(BV3_LEG_NONE), I(BV3_LegacyVerdict(lu, false, 0, true, d0, why)));
      BV3_Legacy301 lt; BV3_LegacyParse("", false, 555, (long)u301, 0, false, lt);
      int v09 = BV3_LegacyVerdict(lt, true, 0, false, d0, why);
      Check("M09", "solo latch 3.01 (file assente): stop attivo dalla data dell'ora", I(BV3_LEG_ACTIVE) + "/20250602", I(v09) + "/" + I(d0));
      BV3_Legacy301 lb; BV3_LegacyParse("v=3.01\nlogin=555\nftmoBlocked=1\nftmoBlockedWhy=MAX LOSS\n", true, 555, 0, 0, false, lb);
      CheckB("M10", "blocco permanente 3.01 letto (da riportare nel BLOCCO CONTO)", true, lb.ftmoBlocked);
      BV3_Legacy301 ln; BV3_LegacyParse("", false, 555, 0, 0, false, ln);
      Check("M11", "nessun dato 3.01 (installazione nuova): nessuna migrazione", I(BV3_LEG_NONE), I(BV3_LegacyVerdict(ln, false, 0, false, d0, why)));
   }

   //================================================================ 5. decisione unica
   Section("Decisione unica (BV3_Decide) e verdetto pre-invio");
   {
      BV3_AccountProfile p; BV3_Profile10kVerification(p, 555);
      BV3_DecisionInput in; BV3_DecisionInputDefaults(in);
      in.variant = BV3_VARIANT_NO_LOND; in.accountLogin = 555; in.romeNow = RomeT(2025, 6, 4, 17, 0);
      in.equity = 10050; in.balance = 10050; in.dayStartBalance = 10000; in.ftmoMidnightBalance = 10000;
      in.side = BV3_BUY; in.lot = 0.10; in.newLegLoss = 50; in.reserve = 10;
      BV3_Decision o; BV3_Decide(p, in, o);
      Check("D01", "nessun blocco, segnale valido: puo' aprire", I(BV3_V_PUO_APRIRE), I(o.verdict));
      BV3_DecisionInput pin = in; pin.pauseActive = true; pin.pauseCause = "PAUSA GIORNATA DI MERCATO: giornata 2025.06.03";
      BV3_Decide(p, pin, o);
      CheckB("D02", "pausa attiva: bloccato con il motivo della pausa", true, o.verdict == BV3_V_BLOCCATO && o.cause.find("PAUSA GIORNATA") == 0);
      BV3_DecisionInput rin = pin; rin.isReversal = true; rin.side = BV3_SELL;
      BV3_Decide(p, rin, o);
      CheckB("D03", "seconda gamba dell'inversione in pausa: invio negato", false, BV3_DecisionAllowsSend(o));
      BV3_DecisionInput tin = in; tin.internalTripped = true; BV3_Decide(p, tin, o);
      CheckB("D04", "stop interno scattato oggi: bloccato", true, o.verdict == BV3_V_BLOCCATO && o.cause.find("STOP INTERNO") == 0);
      BV3_DecisionInput hin = in; hin.equity = 9600.00; BV3_Decide(p, hin, o);
      CheckB("D05", "equity alla soglia prima della registrazione: bloccato (stesso criterio)", true, o.verdict == BV3_V_BLOCCATO && o.cause.find("STOP INTERNO") == 0);
      hin.equity = 9600.01; hin.side = BV3_NONE; BV3_Decide(p, hin, o);
      CheckB("D06", "equity 9600,01 senza segnale: nessun blocco da stop", true, o.verdict == BV3_V_ATTESA_SEGNALE);
      BV3_DecisionInput fin = pin; fin.ftmoBlocked = true; fin.ftmoBlockedWhy = "MAX LOSS FTMO osservato"; BV3_Decide(p, fin, o);
      CheckB("D07", "blocco permanente prevale sulla pausa e non decade", true, o.cause.find("BLOCCO CONTO") == 0);
      BV3_DecisionInput sin = in; sin.persistFailed = true; sin.persistWhy = "scrittura fallita"; BV3_Decide(p, sin, o);
      Check("D08", "stato di rischio non salvato: mai via libera", I(BV3_V_NON_VERIFICABILE), I(o.verdict));
      BV3_DecisionInput din = in; din.dayStartBalance = 0; BV3_Decide(p, din, o);
      Check("D09", "saldo di inizio giorno non ricostruibile: non verificabile", I(BV3_V_NON_VERIFICABILE), I(o.verdict));
      BV3_DecisionInput lin = in; lin.liquidationPending = true; BV3_Decide(p, lin, o);
      CheckB("D10", "liquidazione pendente: bloccato", true, o.verdict == BV3_V_BLOCCATO && o.cause == "LIQUIDAZIONE PENDENTE");
      std::string w;
      BV3_DecisionInput gin = pin; gin.romeNow = RomeT(2025, 6, 4, 10, 0);
      CheckB("D11", "controlli di ripresa: ignorano la pausa e la finestra Londra", true, BV3_ResumeRiskGate(p, gin, w));
      BV3_DecisionInput gin2 = gin; gin2.dayStartBalance = 0;
      CheckB("D12", "controlli di ripresa senza saldo iniziale: negati", false, BV3_ResumeRiskGate(p, gin2, w));
      BV3_DecisionInput gin3 = gin; gin3.ftmoBlocked = true; gin3.ftmoBlockedWhy = "violazione";
      CheckB("D13", "controlli di ripresa con blocco permanente: negati", false, BV3_ResumeRiskGate(p, gin3, w));
      // testo del pannello: niente servizi esterni, nessuna garanzia monetaria
      std::string txt = BV3_SummaryText("v3_no_lond", p, pin, o, "ok", "Stop/pausa: PAUSA GIORNATA DI MERCATO\n");
      CheckB("D14", "pannello: nessun riferimento a MetriX/FTMO confermato, nota sulla garanzia", true,
             txt.find("MetriX") == std::string::npos && txt.find("RESET FTMO") == std::string::npos && txt.find("nessun limite monetario") != std::string::npos);
   }

   //================================================================ 6. ripresa: condizioni
   Section("Condizioni della ripresa locale (BmxResumeGate)");
   {
      BmxResumeIn ri; ri.Clear();
      ri.todayOpen = ri.sessionOpen = ri.quoteFresh = ri.connected = ri.refOk = ri.riskOk = true;
      std::string w;
      CheckB("R01", "tutte le condizioni: ripresa", true, BmxResumeGate(ri, w));
      BmxResumeIn a = ri; a.exposure = true; CheckB("R02", "esposizione residua del bot: niente ripresa", false, BmxResumeGate(a, w));
      a = ri; a.liqPending = true; CheckB("R03", "liquidazione incompleta: niente ripresa", false, BmxResumeGate(a, w));
      a = ri; a.ambiguous = true; CheckB("R04", "attribuzione ambigua: niente ripresa", false, BmxResumeGate(a, w));
      a = ri; a.todayOpen = false; CheckB("R05", "oggi non provato come giornata di mercato: niente ripresa", false, BmxResumeGate(a, w));
      a = ri; a.sessionOpen = false; CheckB("R06", "sessione chiusa adesso: niente ripresa", false, BmxResumeGate(a, w));
      a = ri; a.quoteFresh = false; CheckB("R07", "quotazioni non recenti: niente ripresa", false, BmxResumeGate(a, w));
      a = ri; a.refOk = false; CheckB("R08", "saldo iniziale non ricostruito: niente ripresa", false, BmxResumeGate(a, w));
      a = ri; a.persistOk = false; CheckB("R09", "stato non salvato: niente ripresa", false, BmxResumeGate(a, w));
      a = ri; a.permanent = true; CheckB("R10", "blocco permanente: niente ripresa", false, BmxResumeGate(a, w));
      a = ri; a.connected = false; CheckB("R11", "terminale non connesso: niente ripresa", false, BmxResumeGate(a, w));
   }

   //================================================================ 7. calendario D0/D1/D2
   Section("Calendario D0/D1/D2 (esempi della specifica e casi limite)");
   {
      CheckB("C00", "02/06/2025 e' lunedi (base degli esempi)", true, BmxYmdDow(20250602) == 1);
      PauseRun r;
      r = RunPause(m, RomeT(2025, 6, 2, 14, 0));
      Check("C01", "lunedi -> martedi -> mercoledi", "D0 2025.06.02 D1 2025.06.03 ripresa 2025.06.04", PauseSummary(r));
      CheckB("C01b", "nessuna ripresa in D0 e in D1", true, r.stopOnD0 && r.pausedOnD1);
      r = RunPause(m, RomeT(2025, 6, 5, 11, 0));
      Check("C02", "giovedi -> venerdi -> lunedi", "D0 2025.06.05 D1 2025.06.06 ripresa 2025.06.09", PauseSummary(r));
      r = RunPause(m, RomeT(2025, 6, 6, 16, 0));
      Check("C03", "venerdi -> lunedi -> martedi", "D0 2025.06.06 D1 2025.06.09 ripresa 2025.06.10", PauseSummary(r));
      std::string err;
      BmxParseDayExceptions("2025.06.09,XAUUSD,CLOSED", err);
      r = RunPause(m, RomeT(2025, 6, 6, 16, 0));
      Check("C04", "venerdi con lunedi festivo dichiarato -> martedi -> mercoledi", "D0 2025.06.06 D1 2025.06.10 ripresa 2025.06.11", PauseSummary(r));
      BmxParseDayExceptions("", err);
      m.holidaysRome.insert(20250609);
      r = RunPause(m, RomeT(2025, 6, 6, 16, 0));
      Check("C05", "venerdi con lunedi festivo NON dichiarato (scoperto dallo storico) -> martedi -> mercoledi", "D0 2025.06.06 D1 2025.06.10 ripresa 2025.06.11", PauseSummary(r));
      m.holidaysRome.clear();
      r = RunPause(m, RomeT(2025, 6, 2, 23, 59));
      Check("C06", "lunedi 23:59 -> martedi interamente escluso -> mercoledi", "D0 2025.06.02 D1 2025.06.03 ripresa 2025.06.04", PauseSummary(r));
      CheckB("C06b", "ripresa non prima dell'apertura di mercoledi (ora server 01:00)", true, r.resumeRome >= BmxServerToRome(BmxMakeTime(2025, 6, 4, 1, 0, 0)));
      r = RunPause(m, RomeT(2025, 6, 2, 0, 5));
      Check("C07", "lunedi 00:05 (subito dopo la mezzanotte di Roma): D0 = lunedi", "D0 2025.06.02 D1 2025.06.03 ripresa 2025.06.04", PauseSummary(r));
      // seduta ridotta e festivi di fine anno
      BmxParseDayExceptions("2025.12.24,XAUUSD,CLOSE,19:00;2025.12.25,XAUUSD,CLOSED;2026.01.01,XAUUSD,CLOSED", err);
      r = RunPause(m, RomeT(2025, 12, 23, 15, 0));
      Check("C08", "martedi 23/12 -> 24/12 seduta ridotta (conta) -> 25/12 chiuso -> venerdi 26/12", "D0 2025.12.23 D1 2025.12.24 ripresa 2025.12.26", PauseSummary(r));
      r = RunPause(m, RomeT(2025, 12, 31, 18, 0));
      Check("C09", "cambio d'anno: mercoledi 31/12 -> 01/01 chiuso -> venerdi 02/01 -> lunedi 05/01", "D0 2025.12.31 D1 2026.01.02 ripresa 2026.01.05", PauseSummary(r));
      BmxParseDayExceptions("", err);
      r = RunPause(m, RomeT(2025, 10, 31, 16, 0));
      Check("C10", "cambio di mese: venerdi 31/10 -> lunedi 03/11 -> martedi 04/11", "D0 2025.10.31 D1 2025.11.03 ripresa 2025.11.04", PauseSummary(r));
      // DST: settimana di disallineamento (server = Roma+2) e cambi d'ora
      CheckB("C11a", "30/10/2025 23:30 Roma = 31/10 01:30 server (disallineamento DST)", true, BmxRomeToServer(RomeT(2025, 10, 30, 23, 30)) == BmxMakeTime(2025, 10, 31, 1, 30, 0));
      r = RunPause(m, RomeT(2025, 10, 30, 23, 30));
      Check("C11", "giovedi 30/10 23:30 Roma (venerdi sul server): D0 = giovedi di Roma", "D0 2025.10.30 D1 2025.10.31 ripresa 2025.11.03", PauseSummary(r));
      r = RunPause(m, RomeT(2026, 3, 27, 16, 0));
      Check("C12", "venerdi 27/03/2026 (prima del cambio d'ora UE) -> lunedi 30/03 -> martedi 31/03", "D0 2026.03.27 D1 2026.03.30 ripresa 2026.03.31", PauseSummary(r));
      r = RunPause(m, RomeT(2026, 3, 6, 16, 0));
      Check("C13", "venerdi 06/03/2026 (cambio d'ora USA domenica 08/03) -> lunedi -> martedi", "D0 2026.03.06 D1 2026.03.09 ripresa 2026.03.10", PauseSummary(r));
      // terminale spento per tutta D1, storico sincronizzato
      r = RunPause(m, RomeT(2025, 6, 2, 14, 0), 20250603, 20250603);
      Check("C14", "VPS spento per tutto martedi (D1), storico lo conferma: ripresa mercoledi", "D0 2025.06.02 D1 2025.06.03 ripresa 2025.06.04", PauseSummary(r));
      // VPS spento in D1 e D2: alla riaccensione (giovedi) D1 confermata, ripresa giovedi (nessun giorno aggiunto)
      r = RunPause(m, RomeT(2025, 6, 2, 14, 0), 20250603, 20250604);
      Check("C15", "VPS spento martedi e mercoledi: ripresa giovedi (nessun giorno aggiunto)", "D0 2025.06.02 D1 2025.06.03 ripresa 2025.06.05", PauseSummary(r));
      // storico non sincronizzato per D1, poi sincronizzato
      m.historyMissing.insert(20250603);
      r = RunPause(m, RomeT(2025, 6, 2, 14, 0), 20250603, 20250603, 12);
      CheckB("C16", "storico di D1 non disponibile: nessuna ripresa (CALENDARIO DA VERIFICARE)", true, r.resumeDay == 0 || r.resumeDay >= 20250605);
      Check("C16b", "...con D1 al piu' tardi provata da un giorno successivo concluso", "D0 2025.06.02 D1 2025.06.04 ripresa 2025.06.05", PauseSummary(r));
      std::set<int> sync = {20250603};
      m.historyMissing.insert(20250603);
      r = RunPause(m, RomeT(2025, 6, 2, 14, 0), 20250603, 20250603, 12, &sync);
      Check("C17", "storico prima incompleto e poi sincronizzato: D1 confermata, ripresa mercoledi", "D0 2025.06.02 D1 2025.06.03 ripresa 2025.06.04", PauseSummary(r));
      m.historyMissing.clear();
   }

   //================================================================ 8. riavvi e istanze (record d'istanza)
   Section("Record d'istanza: riavvio in D0/D1/D2, istanza nuova, nuovo scatto in pausa");
   {
      BmxPauseRec p; p.Clear();
      datetime tr = RomeT(2025, 6, 2, 14, 0), tu = BmxRomeToUtc(tr), ts = BmxUtcToServer(tu);
      long id = BV3_MakeTripId(20250602, 14 * 3600);
      BmxPauseTrack(p, id, 20250602, tu, ts, 0, 0, 0, 0, 20250602);
      std::string s = BmxPauseToStr(p);
      BmxPauseRec q; int rc = BmxPauseFromStr(s, q);
      CheckB("A01", "riavvio in D0: record riletto, pausa attiva", true, rc == BV3_RD_OK && BmxPauseActive(q) && q.d0 == 20250602);
      Check("A02", "riavvio: lo stesso scatto non crea una seconda pausa", "0", I(BmxPauseTrack(q, id, 20250602, tu, ts, 0, 0, 0, 0, 20250603)));
      BmxCalDays cal; BmxPauseView v;
      datetime nowS = BmxRomeToServer(RomeT(2025, 6, 3, 10, 0));
      m.Calendar(q.d0, 20250603, nowS, cal); BmxPauseResolve(q, cal, 20250603, v);
      CheckB("A03", "riavvio in D1 (martedi 10:00): pausa mantenuta, D1 confermata", true, v.phase == BMX_PZ_PAUSE_D1 && v.d1 == 20250603 && q.d1 == 20250603);
      BmxPauseRec q2; BmxPauseFromStr(BmxPauseToStr(q), q2);
      nowS = BmxRomeToServer(RomeT(2025, 6, 4, 10, 0));
      m.Calendar(q2.d0, 20250604, nowS, cal); BmxPauseResolve(q2, cal, 20250604, v);
      CheckB("A04", "riavvio in D2 (mercoledi 10:00): attesa dei controlli di ripresa", true, v.phase == BMX_PZ_WAIT && v.d2 == 20250604 && v.d2Confirmed);
      BmxPauseResume(q2, nowS, BmxServerToUtc(nowS));
      BmxPauseRec q3; BmxPauseFromStr(BmxPauseToStr(q2), q3);
      CheckB("A05", "riavvio dopo la ripresa: nessuna nuova pausa (MT5 riaperto)", true, !BmxPauseActive(q3) && BmxPauseTrack(q3, id, 20250602, tu, ts, 0, 0, 0, 0, 20250604) == 0 && !BmxPauseActive(q3));
      CheckB("A06", "confine dei segnali = istante della ripresa", true, q3.sigFrom == nowS);
      BmxPauseRec nb; nb.Clear();
      Check("A07", "istanza nuova dopo la ripresa registrata sul conto: nessuna pausa", "2",
            I(BmxPauseTrack(nb, id, 20250602, tu, ts, 20250602, 20250604, BmxServerToUtc(nowS), nowS, 20250605)));
      BmxPauseRec nc; nc.Clear();
      Check("A08", "istanza nuova durante D1: pausa", "1", I(BmxPauseTrack(nc, id, 20250602, tu, ts, 0, 0, 0, 0, 20250603)));
      long id2 = BV3_MakeTripId(20250603, 11 * 3600);
      datetime tr2 = RomeT(2025, 6, 3, 11, 0), tu2 = BmxRomeToUtc(tr2);
      int t09 = BmxPauseTrack(nc, id2, 20250603, tu2, BmxUtcToServer(tu2), 0, 0, 0, 0, 20250603);
      Check("A09", "nuova perdita durante la pausa (posizioni manuali) in D1: nuovo scatto, nuova D0", "1/20250603/0",
            I(t09) + "/" + I(nc.d0) + "/" + I(nc.d1));
      std::string bad = BmxPauseToStr(q); bad[bad.find("d0=") + 3] = '3';
      BmxPauseRec qb; Check("A10", "record d'istanza alterato: corrotto", I(BV3_RD_CORRUPT), I(BmxPauseFromStr(bad, qb)));
   }

   //================================================================ 9. segnali e confine
   Section("Segnali: confine dello scatto/ripresa, replay, finestra No London");
   {
      datetime t0 = BmxMakeTime(2025, 6, 2, 16, 0, 0);   // ora server
      BmxEngine e; e.Init(8, true);
      BmxBarResult r;
      Bar(e, t0, 1, 97.5, 99.5, 0, r);                     // conferma BUY (Alligator verso l'alto) alle 16:00
      CheckB("G01", "conferma BUY registrata", true, e.buy.active);
      BmxEngine ctl = e; Bar(ctl, t0 + 900, 2, 99.6, 100.4, 0, r);
      Check("G02", "controllo senza scatto: la barra successiva da' BUY", "1", I(r.signal));
      datetime trip = t0 + 900 + 7 * 60;                  // scatto a meta' della M15 delle 16:15
      BmxEngine p1 = e; Bar(p1, t0 + 900, 2, 99.6, 100.4, trip, r);
      Check("G03", "scatto a meta' M15: la conferma precedente non produce segnali", "0", I(r.signal));
      CheckB("G04", "barra in corso allo scatto: non operabile (pausa)", false, BmxBarTradable(t0 + 900, 900, 0, trip, true));
      datetime resume = BmxMakeTime(2025, 6, 4, 10, 3, 0);
      CheckB("G05", "dopo la ripresa: barra chiusa prima del confine non operabile", false, BmxBarTradable(resume - 900, 900, 0, resume, false));
      CheckB("G06", "dopo la ripresa: prima M15 chiusa dopo il confine operabile", true, BmxBarTradable(resume - 180, 900, 0, resume, false));
      // conferma registrata durante la pausa e recuperata al riavvio (replay): scartata
      BmxEngine p2; p2.Init(8, true);
      Bar(p2, resume - 1800, 10, 97.5, 99.5, 0, r);       // conferma durante la pausa
      std::string saved = BmxEngineToStr(p2);
      BmxEngine p3; p3.Init(8, true); BmxEngineFromStr(saved, p3);
      BmxEngineDropBefore(p3, resume, 900);
      CheckB("G07", "conferma della pausa recuperata al riavvio: invalidata", false, p3.buy.active);
      Bar(p3, resume - 3, 12, 99.6, 100.4, resume, r);
      Check("G08", "...quindi nessuna apertura sulla vecchia conferma", "0", I(r.signal));
      Bar(p3, resume + 897, 13, 97.5, 99.5, resume, r);
      Bar(p3, resume + 1797, 14, 99.6, 100.4, resume, r);
      Check("G09", "setup NUOVO dopo la ripresa: segnale BUY", "1", I(r.signal));
      // attesa B-first (baricentro senza conferma) prima del confine: invalidata
      BmxEngine p4; p4.Init(8, true);
      Bar(p4, t0, 1, 99.6, 100.4, 0, r);                  // baricentro su senza conferma -> attesa
      CheckB("G10", "attesa B-first registrata", true, p4.waitDir == 1);
      BmxEngineDropBefore(p4, trip, 900);
      CheckB("G11", "attesa precedente allo scatto invalidata", true, p4.waitDir == 0);
      // fill gia' contabilizzati e riscaldamento non toccati
      BmxEngine p5; p5.Init(8, true); p5.AddId(4242); Bar(p5, t0, 1, 97.5, 99.5, 0, r);
      BmxEngineDropBefore(p5, trip, 900);
      CheckB("G12", "id dei fill mantenuti dopo il confine", true, p5.HasId(4242));
      // chiusure M15 e finestra No London [08:00, 15:30) Roma
      std::string w; std::string got;
      int hh[4] = {8, 15, 15, 15}, mm[4] = {0, 15, 30, 45};
      for(int k = 0; k < 4; k++) got += BV3_SessionAllowsSignal(BV3_VARIANT_NO_LOND, RomeT(2025, 6, 4, hh[k], mm[k]), w) ? "si " : "no ";
      Check("G13", "chiusure M15 alle 08:00, 15:15, 15:30, 15:45 Roma (segnale ammesso?)", "no no si si ", got);
   }

   //================================================================ 10. attribuzione
   Section("Liquidazione: solo posizioni del bot (simbolo + magic), ambiguita'");
   {
      Check("O01", "simbolo e magic del bot (hedging): chiudere", I(BMX_OWN_YES), I(BmxOwnership(true, true, false, true, 0)));
      Check("O02", "posizione manuale (magic 0): non toccare", I(BMX_OWN_NO), I(BmxOwnership(true, false, false, true, 0)));
      Check("O03", "altro EA (magic diverso): non toccare", I(BMX_OWN_NO), I(BmxOwnership(true, false, false, true, 0)));
      Check("O04", "altro simbolo: non toccare", I(BMX_OWN_NO), I(BmxOwnership(false, true, false, true, 0)));
      Check("O05", "netting con ingressi di altri magic: ambigua (non chiudere, segnalare)", I(BMX_OWN_AMBIG), I(BmxOwnership(true, true, true, true, 1)));
      Check("O06", "netting con storico non verificabile: ambigua", I(BMX_OWN_AMBIG), I(BmxOwnership(true, true, true, false, 0)));
      Check("O07", "netting con soli ingressi del bot: chiudere", I(BMX_OWN_YES), I(BmxOwnership(true, true, true, true, 0)));
   }

   //------------------------------------------------------------------ uscita
   int nok = 0, nko = 0;
   std::ostringstream md;
   md << "| ID | Verifica | Atteso | Osservato | Esito |\n|---|---|---|---|---|\n";
   for(auto &x : g_res)
     {
      if(x.id.empty()) { md << "| | **" << x.desc.substr(3) << "** | | | |\n"; continue; }
      (x.ok ? nok : nko)++;
      md << "| " << x.id << " | " << x.desc << " | " << x.exp << " | " << x.obs << " | " << (x.ok ? "OK" : "**FALLITO**") << " |\n";
      if(!x.ok) std::cout << "FALLITO " << x.id << ": " << x.desc << " atteso [" << x.exp << "] osservato [" << x.obs << "]\n";
     }
   std::ofstream f("risultati_core_302.md");
   f << "# Test deterministici sul core 3.02\n\nEsito: " << nok << " OK, " << nko << " falliti.\n\n" << md.str();
   std::cout << "core 3.02: " << nok << " OK, " << nko << " falliti\n";
   return nko == 0 ? 0 : 1;
  }
