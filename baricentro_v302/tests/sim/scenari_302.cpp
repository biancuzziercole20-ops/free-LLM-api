// scenari_302.cpp — scenari d'integrazione della 3.02 completa nel runtime MT5 simulato.
// Ogni scenario gira in un processo separato: ./scenari_302 <nome>. Nessuna rete, nessun terminale.
#define EA_V302
#define EA_SRC "sim_302.cpp"
#ifdef WITH_301
#define EA_WITH_301
#define EA301_SRC "sim_301.cpp"
#endif
#include "scen_common.h"

//====================================================================== S1
// Scatto lunedi' 02/06/2025 14:07:30 Roma (meta' M15), soglia al centesimo, registrazione prima
// delle chiusure, chiusura solo del bot, rimbalzo, pausa D1 = martedi', ripresa mercoledi'.
static int S1()
  {
   sim::Config c; sim::Reset(c, sim::MkTime(2025, 6, 2, 0, 30));
   Host h; EaInputs in;
   EquityPin pin;      // posizione di servizio aperta dopo la riapertura (la liquidazione del weekend 3.01 chiude tutto il conto)
   EA *a = h.Start(1, in);
   const datetime tNear = Rome(2025, 6, 2, 13, 50), tTrip = Rome(2025, 6, 2, 14, 7, 30), tBounce = Rome(2025, 6, 2, 14, 40);
   const datetime tD1 = Rome(2025, 6, 3, 0, 0), tD2 = Rome(2025, 6, 4, 0, 0);
   ulong manual = 0, other = 0;
   bool injected = false;
   // posizioni presenti allo scatto: del bot (simbolo + magic), manuale (magic 0), altro EA (magic 777)
   h.before = [&] {
      if(!injected && sim::nowSrv >= tTrip - 300)
        {
         // chiude eventuali posizioni del bot aperte da sole, per controllare esattamente cosa c'e' allo scatto
         sim::OpenManual(0, 0.10, kMagic, "BMX bot");
         sim::OpenManual(1, 0.20, kMagic, "BMX bot");
         manual = sim::OpenManual(1, 0.05, 0, "manuale");
         other = sim::OpenManual(0, 0.07, 777, "altro EA");
         // SL stretti: posizioni esterne protette (senza SL i controlli di rischio pre-ingresso restano NON VERIFICABILE)
         SetSL(manual, R2(sim::Ask() + 2.0)); SetSL(other, R2(sim::Bid() - 2.0));
         injected = true;
        }
      if(sim::nowSrv >= tNear && sim::nowSrv < tTrip) pin.Set(9600.01);
      else if(sim::nowSrv >= tTrip && sim::nowSrv < tBounce) pin.Set(9600.00);
      else if(sim::nowSrv >= tBounce && sim::nowSrv < tD1) pin.Set(10100.00);
      else if(sim::nowSrv >= tD1) { if(pin.on) pin.Off(); }
   };
   // registrazione persistente prima della prima chiusura
   std::string riskAtFirstClose = "-";
   double gvAtFirstClose = -1;
   sim::onSend = [&](const MqlTradeRequest &rq) {
      if(rq.action == TRADE_ACTION_DEAL && rq.position > 0 && riskAtFirstClose == "-" && sim::nowSrv >= tTrip)
        { riskAtFirstClose = FileText(RiskFile()); gvAtFirstClose = Gv(GvTrip()); }
   };
   h.Run(tTrip - 10);
   int scattiPrima = LogsMatching(1, "SCATTO #");
   std::string lblPrima = a->label();
   h.Run(tTrip);
   long trip = a->tripId();
   std::string lblD0 = a->label();
   int botAfter = CountPosMagic(kMagic);
   bool manualOk = false, otherOk = false;
   for(auto &p : sim::positions) { if(p.ticket == manual) manualOk = true; if(p.ticket == other) otherOk = true; }
   h.Run(tBounce + 600);
   std::string lblBounce = a->label();
   bool pauseBounce = a->pauseActive();
   std::string panelD0 = Panel(1);
   h.Run(Rome(2025, 6, 3, 12, 0));
   std::string lblD1 = a->label();
   std::string panelD1 = Panel(1);
   h.Run(Rome(2025, 6, 3, 23, 59, 50));
   std::string lblD1end = a->label();
   bool pauseD1end = a->pauseActive();
   h.Run(Rome(2025, 6, 4, 0, 10));
   std::string lblD2 = a->label();
   std::string panelD2 = Panel(1);
   datetime sigFrom = a->sigFrom();
   bool engOk = EngineAfter(a, sigFrom);
   bool pendAfter = a->pendActive();
   h.Run(Rome(2025, 6, 6, 22, 0));

   Expect("S1.01", "equity 9600,01 (soglia 9600,00): nessuno scatto", "0", I(scattiPrima));
   Expect("S1.02", "etichetta prima dello scatto", "ATTESA NUOVO SEGNALE", lblPrima);
   Expect("S1.03", "tripId = data di Roma + secondi (14:07:30)", "2025060250850", I(trip));
   Expect("S1.04", "un solo messaggio SCATTO nell'intero scenario", "1", I(LogsMatching(1, "SCATTO #")));
   ExpectB("S1.05", "file di rischio con lo scatto gia' scritto alla prima chiusura", true, Has(riskAtFirstClose, "tripId=2025060250850"));
   Expect("S1.06", "latch GV dello scatto gia' impostato alla prima chiusura", "2025060250850", I((long long)gvAtFirstClose));
   Expect("S1.07", "posizioni del bot dopo lo scatto", "0", I(botAfter));
   ExpectB("S1.08", "posizione manuale (magic 0) non toccata", true, manualOk);
   ExpectB("S1.09", "posizione di un altro EA (magic 777) non toccata", true, otherOk);
   Expect("S1.10", "nessuna chiusura inviata su posizioni non del bot", "0",
          I(CountSend(" pos " + I((long long)manual) + " ", tTrip, tD2) + CountSend(" pos " + I((long long)other) + " ", tTrip, tD2)));
   Expect("S1.11", "etichetta in D0 dopo lo scatto", "STOP INTERNO", lblD0);
   Expect("S1.12", "rimbalzo a 10100: etichetta invariata", "STOP INTERNO", lblBounce);
   ExpectB("S1.13", "rimbalzo: pausa ancora attiva", true, pauseBounce);
   Expect("S1.14", "martedi' (D1) a meta' giornata", "PAUSA GIORNATA DI MERCATO", lblD1);
   Expect("S1.15", "martedi' 23:59:50 Roma", "PAUSA GIORNATA DI MERCATO", lblD1end);
   ExpectB("S1.16", "martedi' 23:59:50: pausa attiva", true, pauseD1end);
   ExpectB("S1.17", "mercoledi' 00:10 Roma: ripresa locale avvenuta", true, Has(lblD2, "RIPRESA LOCALE"));
   Expect("S1.18", "nessuna apertura da scatto a fine D1", "0", I(CountOpens(tTrip, tD2, 1)));
   ExpectB("S1.19", "confine dei segnali >= mercoledi' 00:00 Roma", true, sigFrom >= tD2);
   Expect("S1.20", "D0 registrata", "20250602", I(a->pauseD0()));
   Expect("S1.21", "D1 registrata (martedi')", "20250603", I(a->pauseD1()));
   Expect("S1.22", "ripresa legata alla D0", "20250602", I(a->resumedD0()));
   ExpectB("S1.23", "pannello D0: riferimento, soglia ed equity", true,
           Has(panelD0, "Riferimento 00:00 Roma: 10000.00") && Has(panelD0, "soglia 9600.00") && Has(panelD0, "Ultimo scatto: scatto #2025060250850"));
   ExpectB("S1.24", "pannello D0: giornata saltata prevista e D2", true, Has(panelD0, "Giornata saltata (D1): 2025.06.03 prevista") && Has(panelD0, "(D2): 2025.06.04 prevista"));
   ExpectB("S1.25", "pannello D1: giornata saltata", true, Has(panelD1, "PAUSA GIORNATA DI MERCATO") && Has(panelD1, "2025.06.03 CONFERMATA"));
   ExpectB("S1.26", "pannello D2: RIPRESA LOCALE", true, Has(panelD2, "RIPRESA LOCALE"));
   ExpectB("S1.27", "pannello senza RESET FTMO CONFERMATO", false, Has(panelD0 + panelD1 + panelD2, "RESET FTMO"));
   ExpectB("S1.28", "nessun file FTMO/MetriX aperto", false, FileOpenedLike("ftmo") || FileOpenedLike("metrix"));
   std::string rep;
   int mr = MaxBurst(1, 900, &rep);
   ExpectB("S1.29", "nessun messaggio ripetuto a ogni tick (stesso testo al massimo 2 volte in 15 minuti)", true, mr <= 2);
   if(mr > 2) std::cerr << "ripetuto " << mr << ": " << rep.substr(0, 300) << "\n";
   ExpectB("S1.30", "dopo la ripresa il bot torna ad aprire (gio-ven)", true, CountOpens(tD2, Rome(2025, 6, 6, 22, 0), 1) > 0);
   ExpectB("S1.31", "alla ripresa: conferme e attese del motore solo dopo il confine", true, engOk);
   ExpectB("S1.32", "alla ripresa: nessun segnale in attesa di invio", false, pendAfter);
   int nsig = 0, badSig = SignalsBeforeBoundary(1, tD2, Rome(2025, 6, 6, 22, 0), sigFrom, nsig);
   Expect("S1.33", "segnali dopo la ripresa: nessuna barra chiusa entro il confine (" + I(nsig) + " segnali)", "0", I(badSig));
   ExpectB("S1.34", "segnali dopo la ripresa esaminati", true, nsig > 0);
   int nsig2 = 0;
   ExpectB("S1.36", "controllo dello strumento: con un confine futuro le barre citate risultano violazioni", true,
           SignalsBeforeBoundary(1, tD2, Rome(2025, 6, 6, 22, 0), Rome(2025, 6, 10, 0, 0), nsig2) >= 2 * nsig2);
   Expect("S1.35", "nessun segnale creato durante la pausa (pendente mai attivo)", "0", I(LogsMatching(1, "SEGNALE] srv=2025.06.03", "segnale precedente non inviato")));
   if(std::getenv("SCEN_VERBOSE")) { DumpLogs(1, "RIPRESA"); DumpLogs(1, "SCATTO"); for(auto &o : OpensBetween(tD2, Rome(2025, 6, 6, 22, 0), 1)) std::cerr << o << "\n"; DumpLogs(1, "SEGNALE] srv=2025.06.04"); DumpLogs(1, "srv=2025.06.04 01:0"); }
   std::cerr << "--- pannello D0\n" << panelD0 << "\n--- pannello D1\n" << panelD1 << "\n--- pannello D2\n" << panelD2 << "\n";
   return Report("S1");
  }


//====================================================================== utilita' degli scenari
static datetime g_t0;
static void Begin(const sim::Config &c, datetime start) { sim::Reset(c, start); g_t0 = start; }
static void Restart(Host &h, EA *&e, const EaInputs &in, int chart = 1)
  {
   h.Stop(e);
   sim::RestartTerminal();
   e = h.Start(chart, in);
  }

//====================================================================== S2 venerdi' -> lunedi' festivo -> martedi'
// declared=true: lunedi' chiuso dichiarato in InpSessionExceptions; false: festivo non dichiarato (solo storico).
static int S2(bool declared)
  {
   std::string id = declared ? "S2a" : "S2b";
   sim::Config c; Begin(c, sim::MkTime(2025, 6, 5, 1, 30));
   sim::holidaySrv.insert(20250609);
   Host h; EaInputs in;
   if(declared) in.sessionExceptions = "2025.06.09,XAUUSD,CLOSED;2026.12.25,XAU*,CLOSED";
   Trips tr; tr.Add(Rome(2025, 6, 6, 16, 20), Rome(2025, 6, 6, 16, 22));
   h.before = [&] { tr.Step(); };
   EA *a = h.Start(1, in);
   h.Run(Rome(2025, 6, 6, 16, 30));
   long trip = a->tripId();
   std::string lD0 = a->label();
   h.Run(Rome(2025, 6, 9, 12, 0));
   std::string lMon = a->label(); bool pMon = a->pauseActive();
   h.Run(Rome(2025, 6, 10, 12, 0));
   std::string lTue = a->label(); bool pTue = a->pauseActive(); std::string panTue = Panel(1);
   h.Run(Rome(2025, 6, 10, 23, 59, 50));
   bool pTueEnd = a->pauseActive();
   h.Run(Rome(2025, 6, 11, 0, 10));
   std::string lWed = a->label();
   h.Run(Rome(2025, 6, 12, 22, 0));
   Expect(id + ".01", "scatto venerdi' 06/06 16:20 Roma (16:20 = 58800 s)", "2025060658800", I(trip));
   Expect(id + ".02", "etichetta venerdi' dopo lo scatto", "STOP INTERNO", lD0);
   ExpectB(id + ".03", "lunedi' festivo: pausa attiva (non conta come giornata saltata)", true, pMon);
   Expect(id + ".04", "etichetta lunedi' festivo", declared ? "PAUSA GIORNATA DI MERCATO" : "PAUSA GIORNATA DI MERCATO", lMon);
   ExpectB(id + ".05", "martedi': pausa attiva (giornata saltata)", true, pTue);
   Expect(id + ".06", "etichetta martedi'", "PAUSA GIORNATA DI MERCATO", lTue);
   ExpectB(id + ".07", "pannello martedi': D1 2025.06.10 confermata", true, Has(panTue, "Giornata saltata (D1): 2025.06.10 CONFERMATA"));
   ExpectB(id + ".08", "martedi' 23:59:50: pausa ancora attiva", true, pTueEnd);
   ExpectB(id + ".09", "mercoledi' 00:10 Roma: ripresa", true, Has(lWed, "RIPRESA LOCALE"));
   Expect(id + ".10", "D1 registrata = martedi' 10/06", "20250610", I(a->pauseD1()));
   Expect(id + ".11", "nessuna apertura da scatto a mercoledi'", "0", I(CountOpens(Rome(2025, 6, 6, 16, 20), Rome(2025, 6, 11, 0, 0), 1)));
   ExpectB(id + ".12", "aperture dopo la ripresa", true, CountOpens(Rome(2025, 6, 11, 0, 0), Rome(2025, 6, 12, 22, 0), 1) > 0);
   if(std::getenv("SCEN_VERBOSE")) { DumpLogs(1, "PAUSA]"); std::cerr << panTue << "\n"; }
   return Report(id);
  }

//====================================================================== S3 riavvii in D0, D1, D2
static int S3()
  {
   sim::Config c; Begin(c, sim::MkTime(2025, 6, 2, 1, 30));
   Host h; EaInputs in;
   Trips tr; tr.Add(Rome(2025, 6, 2, 14, 7, 30), Rome(2025, 6, 2, 14, 9));
   h.before = [&] { tr.Step(); };
   EA *a = h.Start(1, in);
   h.Run(Rome(2025, 6, 2, 16, 0));
   long trip = a->tripId();
   Restart(h, a, in);                                  // riavvio in D0
   h.Run(Rome(2025, 6, 2, 16, 1));
   std::string l0 = a->label(); bool p0 = a->pauseActive(); long trip0 = a->tripId();
   h.Run(Rome(2025, 6, 3, 10, 0));
   Restart(h, a, in);                                  // riavvio in D1
   h.Run(Rome(2025, 6, 3, 10, 1));
   std::string l1 = a->label(); bool p1 = a->pauseActive();
   h.Run(Rome(2025, 6, 4, 10, 0));
   datetime sf = a->sigFrom(); int resumed = a->resumedD0();
   int opensBefore = CountOpens(0, Rome(2025, 6, 4, 10, 0), 1);
   Restart(h, a, in);                                  // riavvio in D2 dopo la ripresa
   h.Run(Rome(2025, 6, 4, 10, 1));
   std::string l2 = a->label(); bool p2 = a->pauseActive(); datetime sf2 = a->sigFrom();
   h.Run(Rome(2025, 6, 4, 10, 20));
   int opensRestart = CountOpens(Rome(2025, 6, 4, 10, 0), Rome(2025, 6, 4, 10, 15), 1);
   h.Run(Rome(2025, 6, 6, 22, 0));
   Expect("S3.01", "riavvio in D0: etichetta", "STOP INTERNO", l0);
   ExpectB("S3.02", "riavvio in D0: pausa attiva", true, p0);
   Expect("S3.03", "riavvio in D0: stesso scatto", I(trip), I(trip0));
   Expect("S3.04", "riavvio in D1: etichetta", "PAUSA GIORNATA DI MERCATO", l1);
   ExpectB("S3.05", "riavvio in D1: pausa attiva", true, p1);
   Expect("S3.06", "ripresa del mercoledi' legata alla D0", "20250602", I(resumed));
   ExpectB("S3.07", "riavvio in D2: nessuna nuova pausa", false, p2);
   ExpectB("S3.08", "riavvio in D2: etichetta di ripresa del giorno", true, Has(l2, "RIPRESA LOCALE") || l2 == "ATTESA NUOVO SEGNALE");
   Expect("S3.09", "riavvio in D2: confine dei segnali conservato", I(sf), I(sf2));
   Expect("S3.10", "un solo SCATTO con tre riavvii", "1", I(LogsMatching(1, "SCATTO #")));
   Expect("S3.11", "nessuna apertura nei 15 minuti dopo il riavvio (nessun segnale recuperato)", "0", I(opensRestart));
   int nsig = 0, badSig = SignalsBeforeBoundary(1, Rome(2025, 6, 4, 0, 0), Rome(2025, 6, 6, 22, 0), sf, nsig);
   Expect("S3.14", "segnali dopo ripresa e riavvio: nessuna barra entro il confine (" + I(nsig) + " segnali)", "0", I(badSig));
   Expect("S3.12", "nessuna apertura dallo scatto alla ripresa", "0", I(CountOpens(Rome(2025, 6, 2, 14, 7, 30), Rome(2025, 6, 4, 0, 0), 1)));
   ExpectB("S3.13", "aperture dopo la ripresa", true, CountOpens(Rome(2025, 6, 4, 0, 0), Rome(2025, 6, 6, 22, 0), 1) > 0);
   (void)opensBefore;
   return Report("S3");
  }

//====================================================================== S4 VPS spento per tutta D1 (e fino a meta' D1)
static int S4(bool wholeD1)
  {
   std::string id = wholeD1 ? "S4a" : "S4b";
   sim::Config c; Begin(c, sim::MkTime(2025, 6, 2, 1, 30));
   Host h; EaInputs in;
   Trips tr; tr.Add(Rome(2025, 6, 2, 14, 7, 30), Rome(2025, 6, 2, 14, 9));
   h.before = [&] { tr.Step(); };
   EA *a = h.Start(1, in);
   h.Run(Rome(2025, 6, 2, 20, 0));
   h.Stop(a);
   sim::RestartTerminal();
   datetime back = wholeD1 ? Rome(2025, 6, 4, 10, 0) : Rome(2025, 6, 3, 18, 0);
   sim::SetTime(back);
   a = h.Start(1, in);
   h.Run(back + 120);
   std::string l = a->label(); bool p = a->pauseActive();
   h.Run(Rome(2025, 6, 4, 12, 0));
   std::string lw = a->label();
   Expect(id + ".01", "VPS spento: nessun nuovo scatto alla riaccensione", "1", I(LogsMatching(1, "SCATTO #")));
   if(wholeD1)
     {
      ExpectB(id + ".02", "riacceso mercoledi': D1 (martedi') riconosciuta dallo storico, ripresa", true, Has(l, "RIPRESA LOCALE"));
      ExpectB(id + ".03", "riacceso mercoledi': pausa non attiva", false, p);
      Expect(id + ".04", "D1 = martedi'", "20250603", I(a->pauseD1()));
     }
   else
     {
      Expect(id + ".02", "riacceso martedi' 18:00: pausa in corso", "PAUSA GIORNATA DI MERCATO", l);
      ExpectB(id + ".03", "riacceso martedi': pausa attiva", true, p);
      ExpectB(id + ".04", "mercoledi': ripresa", true, Has(lw, "RIPRESA LOCALE"));
     }
   Expect(id + ".05", "nessuna apertura prima di mercoledi'", "0", I(CountOpens(Rome(2025, 6, 2, 14, 7, 30), Rome(2025, 6, 4, 0, 0), 1)));
   return Report(id);
  }

//====================================================================== S5 storico di D1 incompleto, poi sincronizzato
static int S5()
  {
   sim::Config c; Begin(c, sim::MkTime(2025, 6, 2, 1, 30));
   Host h; EaInputs in;
   Trips tr; tr.Add(Rome(2025, 6, 2, 14, 7, 30), Rome(2025, 6, 2, 14, 9));
   h.before = [&] { tr.Step(); };
   EA *a = h.Start(1, in);
   h.Run(Rome(2025, 6, 2, 20, 0));
   h.Stop(a);
   sim::RestartTerminal();
   sim::SetTime(Rome(2025, 6, 4, 10, 0));
   sim::missingHistoryRome.insert(20250603);
   sim::synced = false;
   a = h.Start(1, in);
   h.Run(Rome(2025, 6, 4, 11, 0));
   std::string lU = a->label(); bool pU = a->pauseActive(); std::string panU = Panel(1);
   int opensU = CountOpens(Rome(2025, 6, 4, 10, 0), Rome(2025, 6, 4, 11, 0), 1);
   sim::missingHistoryRome.clear();
   sim::synced = true;
   h.Run(Rome(2025, 6, 4, 11, 3));
   std::string lS = a->label(); bool pS = a->pauseActive();
   Expect("S5.01", "storico di martedi' non sincronizzato: calendario incerto", "CALENDARIO DA VERIFICARE", lU);
   ExpectB("S5.02", "calendario incerto: pausa mantenuta (nessuno sblocco anticipato)", true, pU);
   Expect("S5.03", "calendario incerto: nessuna apertura", "0", I(opensU));
   ExpectB("S5.04", "pannello: motivo e nuovo controllo", true, Has(panU, "CALENDARIO DA VERIFICARE") && Has(panU, "storico"));
   ExpectB("S5.05", "storico sincronizzato: ripresa entro 3 minuti", true, Has(lS, "RIPRESA LOCALE"));
   ExpectB("S5.06", "storico sincronizzato: pausa conclusa", false, pS);
   Expect("S5.07", "D1 = martedi' dopo la sincronizzazione", "20250603", I(a->pauseD1()));
   std::string rep; int mb = MaxBurst(1, 900, &rep);
   ExpectB("S5.08", "attesa del calendario senza messaggi a ogni tick", true, mb <= 2);
   if(mb > 2) std::cerr << "ripetuto " << mb << ": " << rep.substr(0, 300) << "\n";
   if(std::getenv("SCEN_VERBOSE")) std::cerr << panU << "\n";
   return Report("S5");
  }

//====================================================================== S6 due istanze (magic diversi), poi una terza dopo la ripresa
static int S6()
  {
   sim::Config c; Begin(c, sim::MkTime(2025, 6, 2, 1, 30));
   Host h; EaInputs in1, in2, in3; in2.magic = kMagic + 1; in3.magic = kMagic + 2;
   const datetime tTrip = Rome(2025, 6, 2, 14, 7, 30);
   Trips tr; tr.Add(tTrip, tTrip + 90);
   bool injected = false;
   h.before = [&] {
      if(!injected && sim::nowSrv >= tTrip - 120)
        {
         sim::OpenManual(0, 0.10, kMagic, "BMX bot 1");
         sim::OpenManual(1, 0.10, kMagic + 1, "BMX bot 2");
         injected = true;
        }
      tr.Step();
   };
   int wrong = 0;
   sim::onSend = [&](const MqlTradeRequest &rq) {
      if(rq.action != TRADE_ACTION_DEAL || rq.position == 0 || sim::nowSrv < tTrip || sim::nowSrv >= Rome(2025, 6, 4, 0, 0)) return;
      for(auto &p : sim::positions)
         if(p.ticket == rq.position)
           {
            long want = (sim::curInst == 1) ? kMagic : kMagic + 1;
            if(p.magic != want) wrong++;
           }
   };
   EA *a = h.Start(1, in1);
   EA *b = h.Start(2, in2);
   h.Run(tTrip + 300);
   std::string la = a->label(), lb = b->label();
   long ta = a->tripId(), tb = b->tripId();
   int pos1 = CountPosMagic(kMagic), pos2 = CountPosMagic(kMagic + 1);
   h.Run(Rome(2025, 6, 4, 0, 10));
   std::string la2 = a->label(), lb2 = b->label();
   h.Run(Rome(2025, 6, 5, 10, 0));
   EA *cc = h.Start(3, in3);
   h.Run(Rome(2025, 6, 5, 10, 2));
   std::string lc = cc->label(); bool pc = cc->pauseActive();
   h.Run(Rome(2025, 6, 6, 22, 0));
   Expect("S6.01", "istanza 1: etichetta dopo lo scatto", "STOP INTERNO", la);
   Expect("S6.02", "istanza 2: etichetta dopo lo scatto", "STOP INTERNO", lb);
   Expect("S6.03", "stesso scatto del conto per le due istanze", I(ta), I(tb));
   Expect("S6.04", "un solo messaggio SCATTO tra le istanze", "1", I(LogsMatching(-1, "SCATTO #")));
   Expect("S6.05", "posizioni del bot 1 chiuse", "0", I(pos1));
   Expect("S6.06", "posizioni del bot 2 chiuse", "0", I(pos2));
   Expect("S6.07", "ogni istanza chiude solo le proprie posizioni", "0", I(wrong));
   ExpectB("S6.08", "istanza 1: ripresa mercoledi'", true, Has(la2, "RIPRESA LOCALE"));
   ExpectB("S6.09", "istanza 2: ripresa mercoledi'", true, Has(lb2, "RIPRESA LOCALE"));
   ExpectB("S6.10", "terza istanza avviata giovedi': nessuna pausa", false, pc);
   ExpectB("S6.11", "terza istanza: in attesa di un segnale", true, Has(lc, "ATTESA NUOVO SEGNALE"));
   Expect("S6.12", "nessuna apertura di nessuna istanza da scatto a ripresa", "0", I(CountOpens(tTrip, Rome(2025, 6, 4, 0, 0))));
   ExpectB("S6.13", "file di rischio del conto con lo scatto", true, Has(FileText(RiskFile()), "tripId=" + I(ta)));
   return Report("S6");
  }

//====================================================================== S9 file corrotti / assenti
static int S9(int variant)
  {
   // 0: file di rischio e record della pausa corrotti (latch GV presente)
   // 1: file di rischio assente (latch GV presente)
   // 2: file di rischio e latch persi, record della pausa presente
   std::string id = variant == 0 ? "S9a" : (variant == 1 ? "S9b" : "S9c");
   sim::Config c; Begin(c, sim::MkTime(2025, 6, 2, 1, 30));
   Host h; EaInputs in;
   Trips tr; tr.Add(Rome(2025, 6, 2, 14, 7, 30), Rome(2025, 6, 2, 14, 9));
   h.before = [&] { tr.Step(); };
   EA *a = h.Start(1, in);
   h.Run(Rome(2025, 6, 2, 20, 0));
   long trip = a->tripId();
   h.Stop(a);
   sim::RestartTerminal();
   std::string rf = RiskFile(), pf = PauseFile();
   bool hadPause = CommonExists(pf);
   std::string garbage = "spazzatura\x01\x02 tripId=abc\n";
   if(variant == 0)
     {
      sim::commonFiles[rf] = std::vector<uchar>(garbage.begin(), garbage.end());
      sim::commonFiles[pf] = std::vector<uchar>(garbage.begin(), garbage.end());
     }
   else if(variant == 1) sim::commonFiles.erase(rf);
   else { sim::commonFiles.erase(rf); sim::gvars.erase(GvTrip()); }
   sim::SetTime(Rome(2025, 6, 3, 10, 0));
   a = h.Start(1, in);
   h.Run(Rome(2025, 6, 3, 10, 2));
   std::string l = a->label(); bool p = a->pauseActive(); long t2 = a->tripId();
   int corr = 0; for(auto &kv : sim::commonFiles) if(Has(kv.first, "corrotto")) corr++;
   h.Run(Rome(2025, 6, 4, 0, 10));
   std::string lw = a->label();
   ExpectB(id + ".01", "record della pausa presente prima del guasto", true, hadPause);
   ExpectB(id + ".02", "martedi' dopo il guasto: pausa mantenuta", true, p);
   Expect(id + ".03", "martedi': etichetta", "PAUSA GIORNATA DI MERCATO", l);
   Expect(id + ".04", "scatto ricostruito (stessa data di Roma)", I(trip / 100000), I(t2 / 100000));
   if(variant == 0) Expect(id + ".05", "copie .corrotto_ conservate (rischio + pausa)", "2", I(corr));
   else Expect(id + ".05", "nessuna copia .corrotto_ (file assente, non corrotto)", "0", I(corr));
   ExpectB(id + ".06", "mercoledi': ripresa", true, Has(lw, "RIPRESA LOCALE"));
   Expect(id + ".07", "nessuna apertura martedi'", "0", I(CountOpens(Rome(2025, 6, 3, 0, 0), Rome(2025, 6, 4, 0, 0), 1)));
   ExpectB(id + ".08", "file di rischio riscritto con lo scatto", true, Has(FileText(rf), "tripDay=20250602") || Has(FileText(rf), "tripId=" + I(t2)));
   if(std::getenv("SCEN_VERBOSE")) { DumpLogs(1, "corrott"); DumpLogs(1, "PAUSA]"); DumpLogs(1, "STOP_V3]"); }
   return Report(id);
  }

//====================================================================== S10 salvataggio fallito, poi riuscito
static int S10()
  {
   sim::Config c; Begin(c, sim::MkTime(2025, 6, 2, 1, 30));
   Host h; EaInputs in;
   const datetime tTrip = Rome(2025, 6, 2, 14, 7, 30);
   Trips tr; tr.Add(tTrip, tTrip + 90);
   bool injected = false;
   h.before = [&] {
      if(!injected && sim::nowSrv >= tTrip - 120) { sim::OpenManual(0, 0.10, kMagic, "BMX bot"); injected = true; }
      if(sim::nowSrv >= tTrip - 60 && sim::nowSrv < tTrip + 600) { sim::failWrites.insert("BV3_risk302_"); sim::failWrites.insert("BMX_P302_"); }
      else sim::failWrites.clear();
      tr.Step();
   };
   EA *a = h.Start(1, in);
   h.Run(tTrip + 60);
   std::string l = a->label(); bool pf = a->persistFailed(); std::string pan = Panel(1);
   int pos = CountPosMagic(kMagic);
   bool fileHasTrip = Has(FileText(RiskFile()), "tripId=" + I(a->tripId()));
   double gv = Gv(GvTrip());
   h.Run(tTrip + 630);
   bool pf2 = a->persistFailed();
   bool fileHasTrip2 = Has(FileText(RiskFile()), "tripId=" + I(a->tripId()));
   h.Run(Rome(2025, 6, 3, 10, 0));
   Restart(h, a, in);
   h.Run(Rome(2025, 6, 3, 10, 1));
   std::string l1 = a->label();
   h.Run(Rome(2025, 6, 4, 0, 10));
   std::string l2 = a->label();
   Expect("S10.01", "scrittura fallita: etichetta in D0", "STOP INTERNO", l);
   ExpectB("S10.02", "scrittura fallita: errore rilevato", true, pf);
   ExpectB("S10.03", "pannello: DATI INSUFFICIENTI con motivo", true, Has(pan, "DATI INSUFFICIENTI"));
   Expect("S10.04", "protezioni attive: posizioni del bot chiuse", "0", I(pos));
   ExpectB("S10.05", "file non scritto durante il guasto", false, fileHasTrip);
   Expect("S10.06", "latch GV comunque impostato", I(a->tripId()), I((long long)gv));
   ExpectB("S10.07", "guasto risolto: errore rientrato", false, pf2);
   ExpectB("S10.08", "guasto risolto: file con lo scatto", true, fileHasTrip2);
   Expect("S10.09", "riavvio martedi': pausa", "PAUSA GIORNATA DI MERCATO", l1);
   ExpectB("S10.10", "mercoledi': ripresa", true, Has(l2, "RIPRESA LOCALE"));
   return Report("S10");
  }

//====================================================================== S11 chiusure rifiutate, parziali, a mercato chiuso, fill tardivo, pendenti
static int S11()
  {
   sim::Config c; Begin(c, sim::MkTime(2025, 6, 2, 1, 30));
   Host h; EaInputs in;
   const datetime tTrip = Rome(2025, 6, 2, 14, 7, 30);
   Trips tr; tr.Add(tTrip, tTrip + 300);
   bool injected = false, queued = false;
   ulong pendBot = 0, pendOther = 0;
   h.before = [&] {
      if(!injected && sim::nowSrv >= tTrip - 120)
        {
         sim::OpenManual(0, 0.10, kMagic, "BMX bot");
         sim::OpenManual(1, 0.20, kMagic, "BMX bot");
         pendBot = sim::AddPending(2, 0.10, R2(sim::Bid() - 20.0), kMagic, "BMX limite");
         pendOther = sim::AddPending(2, 0.10, R2(sim::Bid() - 20.0), 777, "altro EA");
         sim::AddInFlight(0, 0.10, kMagic, tTrip + 30, "BMX in volo");
         injected = true;
        }
      if(!queued && sim::nowSrv >= tTrip)
        {
         sim::sendQueue = {sim::SEND_REJECT, sim::SEND_PARTIAL, sim::SEND_MARKET_CLOSED, sim::SEND_TIMEOUT_NO_FILL, sim::SEND_TIMEOUT_LATE_FILL};
         queued = true;
        }
      tr.Step();
   };
   EA *a = h.Start(1, in);
   h.Run(tTrip + 1);
   std::string pan0 = Panel(1);
   int posMid = CountPosMagic(kMagic);
   h.Run(tTrip + 300);
   int posEnd = CountPosMagic(kMagic);
   bool pendBotLeft = false, pendOtherLeft = false;
   for(auto &o : sim::orders) { if(o.ticket == pendBot) pendBotLeft = true; if(o.ticket == pendOther) pendOtherLeft = true; }
   int lateFill = CountSend("FILL_TARDIVO", tTrip, tTrip + 300);
   std::string panEnd = Panel(1);
   int timeouts = CountSend("TIMEOUT CHIUSURA", tTrip, tTrip + 300), lateClose = CountSend("CHIUSURA_TARDIVA", tTrip, tTrip + 300), lateRej = CountSend("RIFIUTO_TARDIVO", tTrip, tTrip + 300);
   h.Run(Rome(2025, 6, 3, 12, 0));
   sim::RemoveOrder(pendOther);          // l'altro EA cancella il proprio pendente (senza SL bloccherebbe i controlli di rischio del conto)
   h.Run(Rome(2025, 6, 4, 0, 10));
   std::string lw = a->label();
   Expect("S11.12", "chiusure con esito incerto (timeout) inviate", "2", I(timeouts));
   Expect("S11.13", "esiti incerti risolti: una chiusura tardiva e un rifiuto tardivo", "1/1", I(lateClose) + "/" + I(lateRej));
   ExpectB("S11.01", "pannello subito dopo lo scatto: liquidazione in corso", true, Has(pan0, "Liquidazione: in corso"));
   ExpectB("S11.02", "chiusure rifiutate/parziali: posizioni ancora da chiudere al primo tentativo", true, posMid > 0);
   Expect("S11.03", "fill tardivo arrivato dopo lo scatto", "1", I(lateFill));
   Expect("S11.04", "tutte le posizioni del bot chiuse entro 5 minuti (compreso il fill tardivo)", "0", I(posEnd));
   ExpectB("S11.05", "ordine pendente del bot cancellato", false, pendBotLeft);
   ExpectB("S11.06", "ordine pendente di un altro EA non toccato", true, pendOtherLeft);
   Expect("S11.07", "nessuna apertura dopo lo scatto", "0", I(CountOpens(tTrip, Rome(2025, 6, 4, 0, 0), 1)));
   ExpectB("S11.08", "pannello finale: nessuna esposizione residua", true, Has(panEnd, "nessuna esposizione del bot da chiudere"));
   ExpectB("S11.09", "mercoledi': ripresa", true, Has(lw, "RIPRESA LOCALE"));
   if(std::getenv("SCEN_VERBOSE")) std::cerr << Panel(1) << "\n";
   ExpectB("S11.10", "rifiuto registrato nei log", true, LogsMatching(1, "rifiutata") > 0);
   ExpectB("S11.11", "chiusura parziale registrata nei log", true, LogsMatching(1, "parziale") > 0);
   if(std::getenv("SCEN_VERBOSE")) { DumpLogs(1, "LIQUIDAZIONE"); for(auto &s : sim::sendLog) if(Has(s, "2025.06.02 15:0") || Has(s, "2025.06.02 15:1")) std::cerr << s << "\n"; }
   return Report("S11");
  }

//====================================================================== S11c seconda gamba dell'inversione bloccata
static int S11c()
  {
   sim::Config c; Begin(c, sim::MkTime(2025, 6, 2, 1, 30));
   Host h; EaInputs in;
   EquityPin pin;
   datetime armed = Rome(2025, 6, 2, 0, 0), tTrip = 0;
   h.before = [&] { if(tTrip && sim::nowSrv > tTrip + 120 && pin.on) pin.Off(); };
   sim::onSend = [&](const MqlTradeRequest &rq) {
      if(tTrip || sim::nowSrv < armed || rq.action != TRADE_ACTION_DEAL || rq.position == 0) return;
      // prima chiusura del bot (inversione): la perdita arriva tra la prima e la seconda gamba
      tTrip = sim::nowSrv;
      pin.Set(R2(ThresholdAt(sim::nowSrv) - 1.0));
   };
   EA *a = h.Start(1, in);
   h.Run(Rome(2025, 6, 2, 23, 0));
   int opensAtTrip = tTrip ? CountOpens(tTrip, tTrip + 1, 1) : -1;
   Expect("S11c.01", "inversione intercettata", "true", B(tTrip != 0));
   Expect("S11c.02", "seconda gamba non inviata", "0", I(opensAtTrip));
   Expect("S11c.03", "scatto registrato", "1", I(LogsMatching(1, "SCATTO #")));
   Expect("S11c.04", "etichetta", "STOP INTERNO", a->label());
   Expect("S11c.05", "nessuna apertura fino a fine giornata", "0", I(tTrip ? CountOpens(tTrip, Rome(2025, 6, 2, 23, 0), 1) : -1));
   if(std::getenv("SCEN_VERBOSE")) { std::cerr << "inversione alle " << sim::Fmt(tTrip) << "\n"; DumpLogs(1, "INVERSIONE"); DumpLogs(1, "SCATTO"); }
   return Report("S11c");
  }

//====================================================================== S12 netting con attribuzione ambigua
// A) scatto con posizione netting che contiene un deal manuale: non chiusa, segnalata, blocco mantenuto;
//    la posizione si chiude poi dallo SL: la segnalazione deve decadere (difetto corretto in edit_layer3).
// B) nuova posizione ambigua in D1 (martedi' 22:30): la ripresa di mercoledi' attende la chiusura manuale.
static int S12()
  {
   sim::Config c; c.hedging = false; Begin(c, sim::MkTime(2025, 6, 2, 1, 30));
   Host h; EaInputs in;
   const datetime tTrip = Rome(2025, 6, 2, 14, 7, 30), tB = Rome(2025, 6, 3, 22, 30);
   Trips tr; tr.Add(tTrip, tTrip + 90);
   bool injA = false, injB = false;
   long posA = 0, posB = 0;
   auto inject = [&](long &id) {
      sim::OpenManual(0, 0.10, kMagic, "BMX bot");
      sim::OpenManual(0, 0.05, 0, "manuale");
      // SL/TP larghi gia' presenti (la posizione resta aperta fino a mercoledi')
      for(auto &p : sim::positions) if(p.sym == "XAUUSD") { id = p.id; p.sl = R2(p.open - 60.0); p.tp = R2(p.open + 60.0); }
   };
   h.before = [&] {
      if(!injA && sim::nowSrv >= tTrip - 60) { inject(posA); injA = true; }
      if(!injB && sim::nowSrv >= tB) { inject(posB); injB = true; }
      tr.Step();
   };
   EA *a = h.Start(1, in);
   h.Run(tTrip + 120);
   std::string pan = Panel(1);
   bool amb = a->ambiguous();
   h.Run(tTrip + 3600);
   int closesA = CountCloseReq(posA, tTrip, tTrip + 3600);
   bool aOpen = false; for(auto &p : sim::positions) if(p.id == posA) aOpen = true;
   bool ambA1h = a->ambiguous();
   // la posizione ambigua viene chiusa a mano dopo un'ora: la segnalazione deve decadere senza riavvio
   for(auto &p : sim::positions) if(p.id == posA) { sim::CloseManual(p.ticket); break; }
   h.Run(Rome(2025, 6, 3, 12, 0));
   bool ambAfterSl = a->ambiguous(); std::string l1 = a->label();
   h.Run(tB + 120);
   bool ambB = a->ambiguous();
   h.Run(Rome(2025, 6, 4, 0, 10));
   bool posBOpen = false; for(auto &p : sim::positions) if(p.id == posB) posBOpen = true;
   bool pw = a->pauseActive(); std::string panW = Panel(1);
   int closesB = CountCloseReq(posB, tB, Rome(2025, 6, 4, 0, 10));
   for(auto &p : sim::positions) if(p.id == posB) { sim::CloseManual(p.ticket); break; }
   h.Run(Rome(2025, 6, 4, 0, 13));
   std::string lr = a->label();
   ExpectB("S12.01", "attribuzione ambigua rilevata allo scatto", true, amb);
   Expect("S12.02", "posizione ambigua non chiusa dall'EA (un'ora di osservazione)", "0", I(closesA));
   ExpectB("S12.03", "pannello: liquidazione sospesa per attribuzione ambigua", true, Has(pan, "SOSPESA, attribuzione ambigua"));
   ExpectB("S12.04", "dopo un'ora: posizione ancora aperta e ancora segnalata", true, aOpen && ambA1h);
   ExpectB("S12.05", "chiusa a mano: segnalazione ambigua decaduta (senza riavvio)", false, ambAfterSl);
   Expect("S12.06", "martedi': etichetta", "PAUSA GIORNATA DI MERCATO", l1);
   ExpectB("S12.07", "nuova posizione ambigua in D1: segnalata", true, ambB);
   Expect("S12.08", "nuova posizione ambigua non chiusa dall'EA", "0", I(closesB));
   ExpectB("S12.09", "mercoledi' 00:10 con posizione ambigua aperta: nessuna ripresa", true, posBOpen && pw);
   ExpectB("S12.10", "pannello mercoledi': motivo (attribuzione ambigua)", true, Has(panW, "ambigua"));
   ExpectB("S12.11", "chiusa a mano: ripresa", true, Has(lr, "RIPRESA LOCALE"));
   Expect("S12.12", "nessuna apertura prima della ripresa", "0", I(CountOpens(tTrip, Rome(2025, 6, 4, 0, 10), 1)));
   if(std::getenv("SCEN_VERBOSE")) { std::cerr << pan << "\n" << panW << "\n"; DumpLogs(1, "ambigu"); std::cerr << "posA " << posA << " posB " << posB << "\n"; for(auto &x : sim::sendLog) if(Has(x, "pos " + I(posA)) || Has(x, "pos " + I(posB))) std::cerr << x << "\n"; }
   return Report("S12");
  }

//====================================================================== S13 blocco permanente del conto
static int S13()
  {
   sim::Config c; Begin(c, sim::MkTime(2025, 6, 2, 1, 30));
   Host h; EaInputs in;
   Trips tr; tr.Add(Rome(2025, 6, 2, 14, 0), Rome(2025, 6, 2, 14, 2), 8999.99);
   h.before = [&] { tr.Step(); };
   EA *a = h.Start(1, in);
   h.Run(Rome(2025, 6, 2, 14, 5));
   std::string l0 = a->label(); bool fb = a->ftmoBlocked();
   h.Run(Rome(2025, 6, 4, 10, 0));
   std::string lw = a->label();
   Restart(h, a, in);
   h.Run(Rome(2025, 6, 5, 10, 0));
   std::string lt = a->label();
   Expect("S13.01", "equity 8999,99: BLOCCO CONTO", "BLOCCO CONTO", l0);
   ExpectB("S13.02", "blocco permanente registrato", true, fb);
   Expect("S13.03", "mercoledi' (dopo D1): il blocco non decade per calendario", "BLOCCO CONTO", lw);
   Expect("S13.04", "riavvio giovedi': ancora BLOCCO CONTO", "BLOCCO CONTO", lt);
   ExpectB("S13.05", "latch GV del blocco permanente", true, Gv(GvBlock()) > 0);
   Expect("S13.06", "nessuna apertura dopo il blocco", "0", I(CountOpens(Rome(2025, 6, 2, 14, 0), Rome(2025, 6, 5, 10, 0), 1)));
   return Report("S13");
  }

//====================================================================== S14 nuova perdita durante la pausa e dopo la ripresa
static int S14()
  {
   sim::Config c; Begin(c, sim::MkTime(2025, 6, 2, 1, 30));
   Host h; EaInputs in;
   Trips tr;
   tr.Add(Rome(2025, 6, 2, 14, 7, 30), Rome(2025, 6, 2, 14, 9));   // scatto 1: lunedi'
   tr.Add(Rome(2025, 6, 3, 10, 0), Rome(2025, 6, 3, 10, 2));       // scatto 2: martedi' (in D1)
   tr.Add(Rome(2025, 6, 5, 16, 0), Rome(2025, 6, 5, 16, 2));       // scatto 3: giovedi' dopo la ripresa
   h.before = [&] { tr.Step(); };
   EA *a = h.Start(1, in);
   h.Run(Rome(2025, 6, 3, 10, 5));
   long t2 = a->tripId(); std::string l2 = a->label();
   h.Run(Rome(2025, 6, 4, 12, 0));
   std::string lWed = a->label(); bool pWed = a->pauseActive();
   h.Run(Rome(2025, 6, 5, 0, 10));
   std::string lThu = a->label();
   h.Run(Rome(2025, 6, 5, 16, 5));
   long t3 = a->tripId();
   h.Run(Rome(2025, 6, 6, 12, 0));
   std::string lFri = a->label();
   h.Run(Rome(2025, 6, 9, 0, 10));
   std::string lMon = a->label();
   Expect("S14.01", "nuovo superamento martedi' (in pausa): nuovo scatto", "20250603", I(t2 / 100000));
   Expect("S14.02", "etichetta martedi' dopo il nuovo scatto", "STOP INTERNO", l2);
   Expect("S14.03", "mercoledi' = nuova giornata saltata", "PAUSA GIORNATA DI MERCATO", lWed);
   ExpectB("S14.04", "mercoledi': pausa attiva (lo scatto piu' recente prevale)", true, pWed);
   ExpectB("S14.05", "giovedi': ripresa", true, Has(lThu, "RIPRESA LOCALE"));
   Expect("S14.06", "giovedi' 16:00: terzo scatto", "20250605", I(t3 / 100000));
   Expect("S14.07", "venerdi': giornata saltata", "PAUSA GIORNATA DI MERCATO", lFri);
   ExpectB("S14.08", "lunedi' 09/06: ripresa", true, Has(lMon, "RIPRESA LOCALE"));
   Expect("S14.09", "tre messaggi SCATTO", "3", I(LogsMatching(1, "SCATTO #")));
   Expect("S14.10", "nessuna apertura lun 14:07 -> gio 00:00", "0", I(CountOpens(Rome(2025, 6, 2, 14, 7, 30), Rome(2025, 6, 5, 0, 0), 1)));
   Expect("S14.11", "nessuna apertura gio 16:00 -> lun 00:00", "0", I(CountOpens(Rome(2025, 6, 5, 16, 0), Rome(2025, 6, 9, 0, 0), 1)));
   return Report("S14");
  }

//====================================================================== S15 isolamento nel tester
static int S15(bool persist)
  {
   std::string id = persist ? "S15a" : "S15b";
   sim::Config c; c.tester = true; Begin(c, sim::MkTime(2025, 6, 2, 1, 30));
   // stato del conto reale (stesso login) gia' presente: il tester non lo deve leggere ne' modificare
   sim::gvars[GvTrip()] = sim::Gv{2025052250000.0, false, 0};
   std::string live = "live-intatto\n";
   sim::commonFiles[RiskFile()] = std::vector<uchar>(live.begin(), live.end());
   Host h; EaInputs in; in.persistInTester = persist;
   Trips tr; tr.Add(Rome(2025, 6, 2, 14, 7, 30), Rome(2025, 6, 2, 14, 9));
   h.before = [&] { tr.Step(); };
   EA *a = h.Start(1, in);
   h.Run(Rome(2025, 6, 2, 12, 0));
   bool pBefore = a->pauseActive();
   h.Run(Rome(2025, 6, 2, 15, 0));
   std::string l = a->label();
   h.Run(Rome(2025, 6, 4, 0, 10));
   std::string lw = a->label();
   Expect(id + ".01", "latch del conto reale ignorato: nessuna pausa prima dello scatto", "false", B(pBefore));
   Expect(id + ".02", "scatto nel tester", "STOP INTERNO", l);
   ExpectB(id + ".03", "ripresa nel tester mercoledi'", true, Has(lw, "RIPRESA LOCALE"));
   Expect(id + ".04", "file reale non modificato", live, FileText(RiskFile()));
   Expect(id + ".05", "latch reale non modificato", "2025052250000", I((long long)Gv(GvTrip())));
   ExpectB(id + ".06", persist ? "stato del tester nei file T_" : "nessun file di stato del tester", persist, CommonExists(RiskFile(true)) && CommonExists(PauseFile(kMagic, true)));
   int liveNames = 0; for(auto &kv : sim::commonFiles) if(Has(kv.first, "302") && !Has(kv.first, "T_") && kv.first != RiskFile()) liveNames++;
   Expect(id + ".07", "nessun file 3.02 con nomi del conto reale", "0", I(liveNames));
   return Report(id);
  }

//====================================================================== S17 scatto lunedi' 23:59 Roma (timer, mercato chiuso)
static int S17()
  {
   sim::Config c; Begin(c, sim::MkTime(2025, 6, 2, 1, 30));
   Host h; EaInputs in;
   const datetime tTrip = Rome(2025, 6, 2, 23, 59, 0);
   Trips tr; tr.Add(tTrip, tTrip + 50);
   h.before = [&] { tr.Step(); };
   EA *a = h.Start(1, in);
   h.Run(tTrip - 30);
   h.Run(tTrip + 50, 10, 10);
   long trip = a->tripId();
   bool open = sim::SessionOpen(tTrip);
   h.Run(Rome(2025, 6, 3, 23, 59, 50));
   std::string l1 = a->label(); bool p1 = a->pauseActive();
   h.Run(Rome(2025, 6, 4, 0, 10));
   std::string l2 = a->label();
   Expect("S17.01", "mercato chiuso allo scatto (verifica da timer)", "false", B(open));
   Expect("S17.02", "tripId lunedi' 23:59:00", "2025060286340", I(trip));
   Expect("S17.03", "martedi' interamente escluso", "PAUSA GIORNATA DI MERCATO", l1);
   ExpectB("S17.04", "martedi' 23:59:50 pausa attiva", true, p1);
   ExpectB("S17.05", "mercoledi': ripresa", true, Has(l2, "RIPRESA LOCALE"));
   Expect("S17.06", "D1 = martedi'", "20250603", I(a->pauseD1()));
   Expect("S17.07", "nessuna apertura martedi'", "0", I(CountOpens(Rome(2025, 6, 3, 0, 0), Rome(2025, 6, 4, 0, 0), 1)));
   return Report("S17");
  }

//====================================================================== S18 scatto giovedi' 30/10/2025 23:30 Roma (server = Roma + 2 h)
static int S18()
  {
   sim::Config c; Begin(c, sim::MkTime(2025, 10, 29, 2, 30));
   Host h; EaInputs in;
   const datetime tTrip = Rome(2025, 10, 30, 23, 30);
   Trips tr; tr.Add(tTrip, tTrip + 60);
   h.before = [&] { tr.Step(); };
   EA *a = h.Start(1, in);
   h.Run(tTrip + 120);
   long trip = a->tripId();
   long long offs = (long long)tTrip - (long long)sim::MkTime(2025, 10, 30, 23, 30);
   std::string pan0 = Panel(1);
   h.Run(Rome(2025, 10, 31, 12, 0));
   std::string lFri = a->label();
   h.Run(Rome(2025, 11, 2, 23, 0));
   bool pSun = a->pauseActive();
   h.Run(Rome(2025, 11, 3, 0, 10));
   std::string lMon = a->label();
   Expect("S18.01", "disallineamento DST: server = Roma + 2 h", "7200", I(offs));
   Expect("S18.02", "tripId giovedi' 30/10 23:30 Roma", "2025103084600", I(trip));
   Expect("S18.03", "venerdi' 31/10 = giornata saltata", "PAUSA GIORNATA DI MERCATO", lFri);
   ExpectB("S18.04", "domenica 02/11: pausa ancora attiva", true, pSun);
   ExpectB("S18.05", "lunedi' 03/11: ripresa", true, Has(lMon, "RIPRESA LOCALE"));
   Expect("S18.06", "D1 = venerdi' 31/10", "20251031", I(a->pauseD1()));
   ExpectB("S18.07", "riferimento della mezzanotte di Roma (02:00 server)", true, Has(pan0, "mezzanotte") || Has(pan0, "Riferimento 00:00 Roma: "));
   Expect("S18.08", "nessuna apertura venerdi'", "0", I(CountOpens(Rome(2025, 10, 31, 0, 0), Rome(2025, 11, 1, 0, 0), 1)));
   return Report("S18");
  }

//====================================================================== S16 esempi del calendario nel runtime simulato
// a: giovedi' -> venerdi' -> lunedi'; b: venerdi' -> lunedi' -> martedi';
// c: giovedi' -> venerdi' a seduta ridotta (dichiarata, chiusura 12:00 server) -> lunedi';
// d: mercoledi' 31/12/2025 -> 01/01/2026 festivo dichiarato -> venerdi' 02/01 -> lunedi' 05/01 (cambio di mese e d'anno)
static int S16(char v)
  {
   std::string id = std::string("S16") + v;
   sim::Config c;
   Host h; EaInputs in;
   datetime tTrip; int d1; datetime tResume, tBeforeResume, tMidD1;
   if(v == 'a') { Begin(c, sim::MkTime(2025, 6, 4, 1, 30)); tTrip = Rome(2025, 6, 5, 16, 0); d1 = 20250606; tMidD1 = Rome(2025, 6, 6, 12, 0); tBeforeResume = Rome(2025, 6, 8, 23, 0); tResume = Rome(2025, 6, 9, 0, 10); }
   else if(v == 'b') { Begin(c, sim::MkTime(2025, 6, 5, 1, 30)); tTrip = Rome(2025, 6, 6, 16, 0); d1 = 20250609; tMidD1 = Rome(2025, 6, 9, 12, 0); tBeforeResume = Rome(2025, 6, 9, 23, 59, 50); tResume = Rome(2025, 6, 10, 0, 10); }
   else if(v == 'c')
     {
      Begin(c, sim::MkTime(2025, 6, 4, 1, 30));
      sim::SetEarlyClose(20250606, 12 * 3600);
      in.sessionExceptions = "2025.06.06,XAUUSD,CLOSE,12:00;2026.12.25,XAU*,CLOSED";
      tTrip = Rome(2025, 6, 5, 16, 0); d1 = 20250606; tMidD1 = Rome(2025, 6, 6, 10, 0); tBeforeResume = Rome(2025, 6, 8, 23, 0); tResume = Rome(2025, 6, 9, 0, 10);
     }
   else
     {
      Begin(c, sim::MkTime(2025, 12, 30, 1, 30));
      sim::holidaySrv.insert(20260101);
      in.sessionExceptions = "2026.01.01,XAU*,CLOSED;2026.12.25,XAU*,CLOSED";
      tTrip = Rome(2025, 12, 31, 16, 0); d1 = 20260102; tMidD1 = Rome(2026, 1, 2, 12, 0); tBeforeResume = Rome(2026, 1, 4, 23, 0); tResume = Rome(2026, 1, 5, 0, 10);
     }
   Trips tr; tr.Add(tTrip, tTrip + 60);
   h.before = [&] { tr.Step(); };
   EA *a = h.Start(1, in);
   h.Run(tTrip + 120);
   std::string l0 = a->label();
   h.Run(tMidD1);
   std::string l1 = a->label();
   h.Run(tBeforeResume);
   bool pB = a->pauseActive();
   h.Run(tResume);
   std::string lr = a->label();
   Expect(id + ".01", "etichetta dopo lo scatto", "STOP INTERNO", l0);
   Expect(id + ".02", "giornata saltata in corso", "PAUSA GIORNATA DI MERCATO", l1);
   ExpectB(id + ".03", "pausa attiva fino alla vigilia della ripresa", true, pB);
   ExpectB(id + ".04", "ripresa alla data attesa", true, Has(lr, "RIPRESA LOCALE"));
   Expect(id + ".05", "D1 registrata", I(d1), I(a->pauseD1()));
   Expect(id + ".06", "nessuna apertura tra scatto e ripresa", "0", I(CountOpens(tTrip, tResume - 600, 1)));
   return Report(id);
  }

#ifdef WITH_301
//====================================================================== S7/S8 migrazione dalla 3.01 (codice 3.01 reale)
static std::string Kv(const std::string &blob, const std::string &k)
  {
   size_t p = blob.find("\n" + k + "=");
   if(p == std::string::npos) { if(blob.rfind(k + "=", 0) == 0) p = 0; else return ""; } else p++;
   size_t e = blob.find('\n', p);
   return blob.substr(p + k.size() + 1, e == std::string::npos ? std::string::npos : e - p - k.size() - 1);
  }
static std::string SetKv(std::string blob, const std::string &k, const std::string &v)
  {
   size_t p = blob.find("\n" + k + "=");
   if(p == std::string::npos) return blob;
   p++;
   size_t e = blob.find('\n', p);
   return blob.substr(0, p) + k + "=" + v + blob.substr(e);
  }
// la 3.01 scatta lunedi' 14:07:30 Roma e viene fermata alle 20:00
static void Run301Trip(Host &h, Trips &tr, EaInputs &in)
  {
   tr.Add(Rome(2025, 6, 2, 14, 7, 30), Rome(2025, 6, 2, 14, 9));
   h.before = [&] { tr.Step(); };
   EA *o = h.Start(1, in, true);
   h.Run(Rome(2025, 6, 2, 20, 0));
   h.Stop(o);
   sim::RestartTerminal();
  }
// variant 0: 3.02 avviata lunedi' sera; 1: martedi' (D1); 2: stop 3.01 gia' confermato (risolto);
// 3: file 3.01 illeggibile e latch 3.01 assenti (non verificabile); 4: file 3.01 illeggibile ma latch 3.01 presente
static int S7(int variant)
  {
   const char *ids[] = {"S7a", "S7b", "S8a", "S8c", "S8d"};
   std::string id = ids[variant];
   sim::Config c; Begin(c, sim::MkTime(2025, 6, 2, 1, 30));
   Host h; EaInputs in; Trips tr;
   Run301Trip(h, tr, in);
   std::string f301 = "BV3_risk_" + Scope301() + ".txt";
   std::string blob = FileText(f301);
   std::string t301 = Kv(blob, "tripId");
   bool tripped301 = Kv(blob, "tripped") == "1";
   double gvTrip301 = Gv("BV3_TRIP_" + Scope301());
   if(variant == 2)
     {
      // conferma FTMO ricevuta dalla 3.01 per lo scatto di lunedi' (stop gia' risolto)
      blob = SetKv(blob, "confirmedTripId", t301);
      blob = SetKv(blob, "awaitingFtmo", "0");
      blob = SetKv(blob, "tripped", "0");
      blob = SetKv(blob, "verifiedFtmoDay", "20250603");
      sim::commonFiles[f301] = std::vector<uchar>(blob.begin(), blob.end());
      sim::gvars["BV3_CONF_" + Scope301()] = sim::Gv{std::stod(t301), false, 0};
     }
   if(variant >= 3)
     {
      std::string g = "login=555\ntripId=xx\x01";
      sim::commonFiles[f301] = std::vector<uchar>(g.begin(), g.end());
      blob = g;
      if(variant == 3) { sim::gvars.erase("BV3_TRIP_" + Scope301()); sim::gvars.erase("BV3_CONF_" + Scope301()); }
     }
   // vecchio snapshot FTMO e conferma MetriX della 3.01: la 3.02 non li deve aprire
   std::string snap = "resetConfirmed=1\n";
   sim::commonFiles["BV3_ftmo_snapshot_" + I(kLogin) + ".txt"] = std::vector<uchar>(snap.begin(), snap.end());
   std::vector<uchar> before301 = sim::commonFiles[f301];
   sim::fileOpenLog.clear();
   datetime start = (variant == 0) ? Rome(2025, 6, 2, 20, 0) : Rome(2025, 6, 3, 10, 0);
   sim::SetTime(start);
   EA *a = h.Start(1, in);
   h.Run(start + 120);
   std::string l0 = a->label(); bool p0 = a->pauseActive(); long trip = a->tripId();
   h.Run(Rome(2025, 6, 3, 12, 0));
   std::string l1 = a->label(); bool p1 = a->pauseActive();
   h.Run(Rome(2025, 6, 4, 0, 10));
   std::string l2 = a->label();
   h.Run(Rome(2025, 6, 4, 12, 0));
   Expect(id + ".01", "la 3.01 ha registrato il proprio scatto", "true", B(tripped301 && !t301.empty() && gvTrip301 > 0));
   if(variant <= 1 || variant == 4)
     {
      Expect(id + ".02", variant == 4 ? "file 3.01 illeggibile: scatto ricostruito dal latch 3.01 (D0 lunedi')" : "stop 3.01 attivo adottato: stessa data D0", "20250602", I(trip / 100000));
      Expect(id + ".03", variant == 0 ? "3.02 avviata lunedi' sera: etichetta" : "3.02 avviata martedi': etichetta",
             variant == 0 ? "STOP INTERNO" : "PAUSA GIORNATA DI MERCATO", l0);
      ExpectB(id + ".04", "pausa attiva all'avvio", true, p0);
      Expect(id + ".05", "martedi': giornata saltata", "PAUSA GIORNATA DI MERCATO", l1);
      ExpectB(id + ".06", "mercoledi': ripresa", true, Has(l2, "RIPRESA LOCALE"));
      ExpectB(id + ".07", "log di migrazione", true, LogsMatching(1, "MIGRAZIONE", "blocco attivo conservato") > 0);
     }
   else if(variant == 2)
     {
      ExpectB(id + ".02", "stop 3.01 gia' confermato: nessuna nuova pausa", false, p0);
      Expect(id + ".03", "etichetta", "ATTESA NUOVO SEGNALE", l0);
      ExpectB(id + ".04", "martedi': nessuna pausa", false, p1);
      ExpectB(id + ".05", "log di migrazione: stop gia' risolto", true, LogsMatching(1, "MIGRAZIONE") > 0);
      Expect(id + ".06", "nessuno scatto 3.02 creato", "0", I(LogsMatching(1, "SCATTO #")));
      ExpectB(id + ".07", "aperture martedi' (nessun blocco)", true, CountOpens(Rome(2025, 6, 3, 10, 0), Rome(2025, 6, 4, 0, 0), 1) > 0);
     }
   else
     {
      ExpectB(id + ".02", "dati 3.01 illeggibili e nessun latch: blocco prudenziale", true, p0);
      ExpectB(id + ".03", "segnalazione nel log", true, LogsMatching(1, "MIGRAZIONE", "non verificabile") > 0);
      ExpectB(id + ".04", "pausa calcolata da oggi (martedi' = D0, mercoledi' = D1)", true, p1 && !Has(l2, "RIPRESA LOCALE"));
      Expect(id + ".05", "D0 del blocco prudenziale = martedi'", "20250603", I(trip / 100000));
     }
   ExpectB(id + ".08", "file 3.01 non modificato ne' cancellato", true, sim::commonFiles.count(f301) && sim::commonFiles[f301] == before301);
   ExpectB(id + ".09", "nessun file FTMO/MetriX/snapshot aperto dalla 3.02", false, FileOpenedLike("ftmo") || FileOpenedLike("metrix") || FileOpenedLike("snapshot"));
   if(variant != 3) Expect(id + ".10", "latch 3.01 invariato", I((long long)gvTrip301), I((long long)Gv("BV3_TRIP_" + Scope301())));
   else Expect(id + ".10", "latch 3.01 non ricreato dalla 3.02", "0", I((long long)Gv("BV3_TRIP_" + Scope301())));
   if(std::getenv("SCEN_VERBOSE")) { DumpLogs(1, "MIGRAZIONE"); std::cerr << blob << "\n"; }
   return Report(id);
  }
// S8b: le vecchie conferme 3.01 non risolvono uno scatto della 3.02
static int S8b()
  {
   sim::Config c; Begin(c, sim::MkTime(2025, 6, 2, 1, 30));
   Host h; EaInputs in; Trips tr;
   tr.Add(Rome(2025, 6, 2, 14, 7, 30), Rome(2025, 6, 2, 14, 9));
   h.before = [&] { tr.Step(); };
   EA *a = h.Start(1, in);
   h.Run(Rome(2025, 6, 2, 20, 0));
   // conferma "FTMO" in formato 3.01 per lo stesso giorno (scritta da una 3.01 o a mano)
   long t = a->tripId();
   std::string f301 = "BV3_risk_" + Scope301() + ".txt";
   std::string b = "login=555\nday=20250602\ntripped=0\ntripId=" + I(t) + "\ntripDay=20250602\nawaitingFtmo=0\nconfirmedTripId=" + I(t) + "\nverifiedFtmoDay=20250603\n";
   sim::commonFiles[f301] = std::vector<uchar>(b.begin(), b.end());
   sim::gvars["BV3_CONF_" + Scope301()] = sim::Gv{(double)t, false, 0};
   sim::gvars["BV3_TRIP_" + Scope301()] = sim::Gv{(double)t, false, 0};
   Restart(h, a, in);
   h.Run(Rome(2025, 6, 3, 12, 0));
   std::string l1 = a->label(); bool p1 = a->pauseActive();
   h.Run(Rome(2025, 6, 4, 0, 10));
   std::string l2 = a->label();
   Expect("S8b.01", "martedi': pausa non risolta da conferme 3.01", "PAUSA GIORNATA DI MERCATO", l1);
   ExpectB("S8b.02", "martedi': pausa attiva", true, p1);
   ExpectB("S8b.03", "mercoledi': ripresa solo per calendario", true, Has(l2, "RIPRESA LOCALE"));
   Expect("S8b.04", "nessuna apertura martedi'", "0", I(CountOpens(Rome(2025, 6, 3, 0, 0), Rome(2025, 6, 4, 0, 0), 1)));
   return Report("S8b");
  }
#endif

int main(int argc, char **argv)
  {
   std::string s = argc > 1 ? argv[1] : "S1";
   if(s == "S1") return S1();
   if(s == "S2a") return S2(true);
   if(s == "S2b") return S2(false);
   if(s == "S3") return S3();
   if(s == "S4a") return S4(true);
   if(s == "S4b") return S4(false);
   if(s == "S5") return S5();
   if(s == "S6") return S6();
   if(s == "S9a") return S9(0);
   if(s == "S9b") return S9(1);
   if(s == "S9c") return S9(2);
   if(s == "S10") return S10();
   if(s == "S11") return S11();
   if(s == "S11c") return S11c();
   if(s == "S12") return S12();
   if(s == "S13") return S13();
   if(s == "S14") return S14();
   if(s == "S15a") return S15(true);
   if(s == "S15b") return S15(false);
   if(s == "S17") return S17();
   if(s == "S18") return S18();
   if(s.size() == 4 && s.rfind("S16", 0) == 0) return S16(s[3]);
#ifdef WITH_301
   if(s == "S7a") return S7(0);
   if(s == "S7b") return S7(1);
   if(s == "S8a") return S7(2);
   if(s == "S8c") return S7(3);
   if(s == "S8d") return S7(4);
   if(s == "S8b") return S8b();
#endif
   std::cerr << "scenario sconosciuto: " << s << "\n";
   return 2;
  }
