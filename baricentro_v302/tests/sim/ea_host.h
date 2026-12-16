// ea_host.h — ospita piu' copie dell'EA tradotto (una per namespace: stato globale separato,
// come istanze o riavvii distinti del terminale) e le pilota nel runtime simulato.
// Uso: definire EA_SRC (file tradotto con mq5_to_cpp.py --sim) e EA_V302 o EA_V301, poi includere.
#pragma once
#define MT5_SIM
#include "mt5_sim.h"
#include <functional>
#include <iostream>
#include <sstream>

#ifdef EA_WITH_301
// 3.01 originale (per la migrazione e il confronto): incluso per primo, le macro 3.02 lo seguono
namespace old301 {
#include EA301_SRC
}
#endif
#undef BV3_EA_BODY_MQH
#undef BV3_MT5_MQH
#undef BV3_CORE_MQH
#undef BV3_COMPAT_MQH
namespace ea1 {
#include EA_SRC
}
#undef BV3_EA_BODY_MQH
#undef BV3_MT5_MQH
#undef BV3_CORE_MQH
#undef BV3_COMPAT_MQH
namespace ea2 {
#include EA_SRC
}
#undef BV3_EA_BODY_MQH
#undef BV3_MT5_MQH
#undef BV3_CORE_MQH
#undef BV3_COMPAT_MQH
namespace ea3 {
#include EA_SRC
}
#undef BV3_EA_BODY_MQH
#undef BV3_MT5_MQH
#undef BV3_CORE_MQH
#undef BV3_COMPAT_MQH
namespace ea4 {
#include EA_SRC
}

// Input comuni ai test (stesso valore per 3.01 e 3.02)
struct EaInputs
  {
   long magic = 26112701;
   double lot = 0.20, lotBoost = 0.30;
   long profileLogin = 555;
   bool profileSimulated = false;
   std::string sessionExceptions = "";
   bool csvLog = false;
   double commission = 2.5;       // commissione per lotto e lato (esplicita: lo storico simulato non basta)
   bool persistInTester = false;
  };

struct EA
  {
   int chart = 0;                 // grafico (ChartID e log): resta uguale dopo un riavvio
   bool running = false;
   std::string name;
   std::function<void(const EaInputs &)> setInputs;
   std::function<int()> init;
   std::function<void(int)> deinit;
   std::function<void()> tick, timer;
   std::function<void(const MqlTradeTransaction &)> tx;
#ifdef EA_V302
   std::function<std::string()> label;
   std::function<bool()> pauseActive;
   std::function<long()> tripId;
   std::function<int()> tripDay, pauseD0, pauseD1, resumedD0, phase, d2, riskResumeD0;
   std::function<bool()> ddLocked, liqPending, ambiguous, persistFailed, ftmoBlocked;
   std::function<datetime()> sigFrom, engBuy, engSell, engWait;
   std::function<bool()> pendActive;
   std::function<int()> streak, dailySL, idsN;
#endif
  };

#ifdef EA_V302
#define EA_V302_BIND(ns, e) \
   e.label = [] { return ns::V3PauseLabel().raw(); }; \
   e.pauseActive = [] { return ns::V3PauseActive(); }; \
   e.tripId = [] { return ns::g_risk.tripId; }; \
   e.tripDay = [] { return ns::g_risk.tripDay; }; \
   e.pauseD0 = [] { return ns::g_pause.d0; }; \
   e.pauseD1 = [] { return ns::g_pause.d1; }; \
   e.resumedD0 = [] { return ns::g_pause.resumedD0; }; \
   e.phase = [] { return ns::g_pv.phase; }; \
   e.d2 = [] { return ns::g_pv.d2; }; \
   e.riskResumeD0 = [] { return ns::g_risk.resumeD0; }; \
   e.ddLocked = [] { return ns::g_dd.locked; }; \
   e.liqPending = [] { return ns::g_dd.liqPending; }; \
   e.ambiguous = [] { return ns::g_ambiguous; }; \
   e.persistFailed = [] { string w; return ns::V3PersistFailed(w); }; \
   e.ftmoBlocked = [] { return ns::g_risk.ftmoBlocked; }; \
   e.sigFrom = [] { return ns::g_pause.sigFrom; }; \
   e.engBuy = [] { return ns::g_eng.buy.active ? ns::g_eng.buy.barTime : (datetime)0; }; \
   e.engSell = [] { return ns::g_eng.sell.active ? ns::g_eng.sell.barTime : (datetime)0; }; \
   e.engWait = [] { return ns::g_eng.waitDir != 0 ? ns::g_eng.waitTime : (datetime)0; }; \
   e.pendActive = [] { return ns::g_pendActive; }; \
   e.streak = [] { return (int)ns::g_cnt.streak; }; \
   e.dailySL = [] { return (int)ns::g_cnt.dailySL; }; \
   e.idsN = [] { return (int)ns::g_eng.idsN; };
#else
#define EA_V302_BIND(ns, e)
#endif

#define EA_BIND_BASE(ns, e) \
   e.setInputs = [](const EaInputs &in) { \
      ns::InpMagic = in.magic; ns::InpLotBase = in.lot; ns::InpLotAfterSLStreak = in.lotBoost; \
      ns::InpProfileLogin = in.profileLogin; ns::InpProfileSimulated = in.profileSimulated; \
      ns::InpSessionExceptions = string::from(in.sessionExceptions); ns::InpCsvLog = in.csvLog; ns::InpCommissionPerLotSide = in.commission; ns::InpPersistInTester = in.persistInTester; }; \
   e.init = [] { return ns::OnInit(); }; \
   e.deinit = [](int r) { ns::OnDeinit(r); }; \
   e.tick = [] { ns::OnTick(); }; \
   e.timer = [] { ns::OnTimer(); }; \
   e.tx = [](const MqlTradeTransaction &t) { MqlTradeRequest rq = MqlTradeRequest(); MqlTradeResult rs = MqlTradeResult(); ns::OnTradeTransaction(t, rq, rs); };
#define EA_BIND(ns, e) EA_BIND_BASE(ns, e) EA_V302_BIND(ns, e)

// slot di namespace liberi: ogni avvio (istanza nuova o riavvio) usa una copia mai inizializzata
inline EA MakeEA(int slot)
  {
   EA e;
   if(slot == 1) { EA_BIND(ea1, e) }
   else if(slot == 2) { EA_BIND(ea2, e) }
   else if(slot == 3) { EA_BIND(ea3, e) }
   else { EA_BIND(ea4, e) }
   e.name = "slot" + std::to_string(slot);
   return e;
  }
#ifdef EA_WITH_301
inline EA MakeOld301() { EA e; EA_BIND_BASE(old301, e) e.name = "3.01"; return e; }
#endif

struct Host
  {
   std::vector<EA *> eas;
   int nextSlot = 1;
   EA *Start(int chart, const EaInputs &in, bool old301 = false)
     {
      if(nextSlot > 4 && !old301) { std::cerr << "troppi avvii nello stesso scenario\n"; std::exit(3); }
#ifdef EA_WITH_301
      EA *e = old301 ? new EA(MakeOld301()) : new EA(MakeEA(nextSlot++));
#else
      EA *e = new EA(MakeEA(nextSlot++));
#endif
      e->chart = chart;
      sim::curInst = chart;
      e->setInputs(in);
      int rc = e->init();
      e->running = (rc == INIT_SUCCEEDED);
      if(!e->running) std::cerr << "OnInit fallito rc=" << rc << "\n";
      eas.push_back(e);
      Deliver();
      return e;
     }
   void Stop(EA *e, int reason = 1)
     {
      if(!e->running) return;
      sim::curInst = e->chart;
      e->deinit(reason);
      e->running = false;
     }
   void Deliver()
     {
      while(!sim::txQueue.empty())
        {
         std::vector<MqlTradeTransaction> q; q.swap(sim::txQueue);
         for(auto &t : q)
            for(EA *e : eas) if(e->running) { sim::curInst = e->chart; e->tx(t); }
        }
     }
   // avanza fino a 'until' (ora server): a ogni passo SL/TP e fill, poi tick (se mercato aperto) e timer
   std::function<void()> before;   // dopo l'avanzamento del tempo, prima delle chiamate all'EA (es. equity fissata)
   void Run(datetime until, int stepOpen = 10, int stepClosed = 120, std::function<void()> each = nullptr)
     {
      while(sim::nowSrv < until)
        {
         bool open = sim::SessionOpen(sim::nowSrv);
         datetime t = sim::nowSrv + (open ? stepOpen : stepClosed);
         if(t > until) t = until;
         sim::SetTime(t);
         if(before) before();
         Deliver();
         for(EA *e : eas)
           {
            if(!e->running) continue;
            sim::curInst = e->chart;
            if(sim::SessionOpen(t)) { e->tick(); Deliver(); }
            sim::curInst = e->chart;
            e->timer(); Deliver();
           }
         if(each) each();
        }
     }
  };

//------------------------------------------------------------------ esito delle verifiche
struct Outcome { std::string id, desc, exp, obs; bool ok; };
static std::vector<Outcome> g_out;
inline void Expect(const std::string &id, const std::string &desc, const std::string &exp, const std::string &obs)
  { g_out.push_back({id, desc, exp, obs, exp == obs}); }
inline void ExpectB(const std::string &id, const std::string &desc, bool exp, bool obs)
  { Expect(id, desc, exp ? "true" : "false", obs ? "true" : "false"); }
inline std::string OneLine(const std::string &v)   // a capo e '|' non spezzano la riga della tabella
  {
   std::string r;
   for(char c : v) { if(c == '\n') r += "\\n"; else if(c == '\r') r += "\\r"; else if(c == '|') r += '/'; else r += c; }
   return r;
  }
inline int Report(const std::string &scenario)
  {
   int ko = 0;
   for(auto &o : g_out)
     {
      std::cout << scenario << " | " << o.id << " | " << o.desc << " | " << OneLine(o.exp) << " | " << OneLine(o.obs) << " | " << (o.ok ? "OK" : "FALLITO") << "\n";
      if(!o.ok) ko++;
     }
   return ko;
  }
