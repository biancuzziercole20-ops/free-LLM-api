// scen_common.h — utilita' comuni agli scenari d'integrazione (runtime simulato, solo test).
#pragma once
#include "ea_host.h"
#include <algorithm>
#include <cmath>
#include <cstring>
#include <map>
#include <cstdlib>
#include <cstdio>

static const long kMagic = 26112701;
static const long kLogin = 555;

inline double R2(double v) { return std::round(v * 100.0) / 100.0; }
inline datetime Rome(int y, int mo, int d, int h, int mi, int s = 0) { return sim::SrvFromRome(sim::MkTime(y, mo, d, h, mi, s)); }
inline std::string Lower(std::string s) { for(auto &c : s) c = (char)std::tolower((unsigned char)c); return s; }
inline bool Has(const std::string &h, const std::string &n) { return h.find(n) != std::string::npos; }
inline std::string B(bool b) { return b ? "true" : "false"; }
inline std::string I(long long v) { return std::to_string(v); }

// Equity fissata al centesimo con una posizione su un altro simbolo (profitto fisso, magic 0).
struct EquityPin
  {
   ulong other = 0;
   bool on = false;
   double target = 0;
   void Init() { if(!other) other = sim::OpenOther(0, 0.0); }
   void Set(double t) { Init(); on = true; target = t; Apply(); }
   // chiusura manuale della posizione di servizio a profitto zero (senza SL bloccherebbe i controlli di rischio)
   void Off() { if(!other) return; on = false; sim::SetOtherProfit(other, 0.0); sim::CloseManual(other); other = 0; }
   void Apply()
     {
      if(!on || !other) return;
      sim::SetOtherProfit(other, 0.0);
      double e0 = sim::Equity();
      sim::SetOtherProfit(other, R2(target - e0));
     }
  };

inline std::string FileText(const std::string &name)
  {
   auto it = sim::commonFiles.find(name);
   if(it == sim::commonFiles.end()) return "";
   return std::string(it->second.begin(), it->second.end());
  }
inline bool CommonExists(const std::string &name) { return sim::commonFiles.count(name) > 0; }
inline double Gv(const std::string &n) { auto it = sim::gvars.find(n); return it == sim::gvars.end() ? 0.0 : it->second.v; }
inline std::string Scope(bool tester = false) { return std::string(tester ? "T_" : "") + "Sim-Server_" + I(kLogin); }
inline std::string RiskFile(bool tester = false) { return "BV3_risk302_" + Scope(tester) + ".txt"; }
inline std::string GvTrip(bool tester = false) { return "B302T_" + Scope(tester); }
inline std::string GvBlock(bool tester = false) { return "B302B_" + Scope(tester); }
inline std::string Scope301(bool tester = false) { return std::string(tester ? "T" : "") + I(kLogin); }
inline std::string PauseFile(long magic = kMagic, bool tester = false)
  { return std::string("BMX_P302_") + (tester ? "T_" : "") + "Sim-Server_" + I(kLogin) + "_XAUUSD_" + I(magic) + ".state"; }

// conteggi sul registro delle OrderSend
inline int CountSend(const std::string &needle, datetime from = 0, datetime to = 4102444800LL, int inst = -1)
  {
   int n = 0;
   for(auto &s : sim::sendLog)
     {
      if(!Has(s, needle)) continue;
      datetime t = 0;
      { int y, mo, d, h, mi, se; if(std::sscanf(s.c_str(), "%d.%d.%d %d:%d:%d", &y, &mo, &d, &h, &mi, &se) == 6) t = sim::MkTime(y, mo, d, h, mi, se); }
      if(t < from || t >= to) continue;
      if(inst >= 0 && !Has(s, " inst" + I(inst) + " ")) continue;
      n++;
     }
   return n;
  }
// richieste di chiusura (TRADE_ACTION_DEAL con posizione) inviate dall'EA per una posizione
inline int CountCloseReq(long posId, datetime from, datetime to) { return CountSend(" action 1 ", from, to) ? [&] {
   int n = 0;
   for(auto &x : sim::sendLog) if(Has(x, " action 1 ") && Has(x, " pos " + I(posId) + " "))
     {
      int y, mo, d, h, mi, se;
      if(std::sscanf(x.c_str(), "%d.%d.%d %d:%d:%d", &y, &mo, &d, &h, &mi, &se) != 6) continue;
      datetime t = sim::MkTime(y, mo, d, h, mi, se);
      if(t >= from && t < to) n++;
     }
   return n; }() : 0; }
inline int CountOpens(datetime from, datetime to, int inst = -1) { return CountSend(" OPEN ", from, to, inst); }
inline int CountPosMagic(long magic, const std::string &sym = "XAUUSD")
  { int n = 0; for(auto &p : sim::positions) if(p.magic == magic && p.sym == sym) n++; return n; }

// massimo numero di ripetizioni dello stesso messaggio di log (senza il prefisso con l'ora)
inline int MaxRepeat(int inst, const std::string &filter, std::string *which = nullptr)
  {
   std::map<std::string, int> c;
   for(auto &l : sim::logs)
     {
      if(inst >= 0 && l.first != inst) continue;
      std::string m = l.second;
      size_t k = m.find(" | ");
      std::string cat = m.substr(0, m.find(']') + 1);
      if(k != std::string::npos) m = cat + m.substr(k + 3);
      if(!filter.empty() && !Has(m, filter)) continue;
      c[m]++;
     }
   int mx = 0;
   for(auto &kv : c) if(kv.second > mx) { mx = kv.second; if(which) *which = kv.first; }
   return mx;
  }
// peggior raffica: massimo numero di messaggi identici (senza ora) dentro una finestra di 'win' secondi
inline int MaxBurst(int inst, int win, std::string *which = nullptr)
  {
   std::map<std::string, std::vector<datetime>> c;
   for(auto &l : sim::logs)
     {
      if(inst >= 0 && l.first != inst) continue;
      const std::string &m = l.second;
      size_t k = m.find(" | "), p = m.find("srv=");
      if(k == std::string::npos || p == std::string::npos) continue;
      int y, mo, d, h, mi, se;
      if(std::sscanf(m.c_str() + p + 4, "%d.%d.%d %d:%d:%d", &y, &mo, &d, &h, &mi, &se) != 6) continue;
      c[m.substr(0, m.find(']') + 1) + m.substr(k + 3)].push_back(sim::MkTime(y, mo, d, h, mi, se));
     }
   int mx = 0;
   for(auto &kv : c)
     {
      auto &v = kv.second;
      size_t j = 0;
      for(size_t i = 0; i < v.size(); i++)
        {
         while(v[i] - v[j] >= win) j++;
         int n = (int)(i - j + 1);
         if(n > mx) { mx = n; if(which) *which = kv.first; }
        }
     }
   return mx;
  }
inline void SetSL(ulong ticket, double sl) { for(auto &p : sim::positions) if(p.ticket == ticket) p.sl = sl; }
inline int LogsMatching(int inst, const std::string &a, const std::string &b = "")
  {
   int n = 0;
   for(auto &l : sim::logs) if((inst < 0 || l.first == inst) && Has(l.second, a) && (b.empty() || Has(l.second, b))) n++;
   return n;
  }
inline void DumpLogs(int inst, const std::string &filter = "", size_t maxLen = 400)
  {
   for(auto &l : sim::logs)
      if((inst < 0 || l.first == inst) && (filter.empty() || Has(l.second, filter)))
         std::cerr << "  [" << l.first << "] " << l.second.substr(0, maxLen) << "\n";
  }
inline bool FileOpenedLike(const std::string &needle)
  {
   for(auto &f : sim::fileOpenLog) if(Has(Lower(f), needle)) return true;
   return false;
  }
inline std::string Panel(int chart) { return sim::comments[chart]; }

// apertura OPEN dell'EA prima dell'istante t (ora server) dopo l'istante a
inline std::vector<std::string> OpensBetween(datetime a, datetime b, int inst = -1)
  {
   std::vector<std::string> r;
   for(auto &s : sim::sendLog)
     {
      if(!Has(s, " OPEN ")) continue;
      int y, mo, d, h, mi, se;
      if(std::sscanf(s.c_str(), "%d.%d.%d %d:%d:%d", &y, &mo, &d, &h, &mi, &se) != 6) continue;
      datetime t = sim::MkTime(y, mo, d, h, mi, se);
      if(t < a || t >= b) continue;
      if(inst >= 0 && !Has(s, " inst" + I(inst) + " ")) continue;
      r.push_back(s);
     }
   return r;
  }

// saldo del conto prima dell'istante srv (somma dei deal): riferimento atteso alla mezzanotte di Roma
inline double BalanceBefore(datetime srv)
  {
   double b = 0;
   for(auto &d : sim::deals) if(d.time < srv) b += d.profit + d.commission + d.swap + d.fee;
   return R2(b);
  }
inline datetime RomeMidnightSrv(datetime srv)
  {
   int ymd = sim::Ymd(sim::RomeFromSrv(srv));
   return sim::SrvFromRome(sim::MkTime(ymd / 10000, (ymd / 100) % 100, ymd % 100, 0, 0));
  }
inline double ThresholdAt(datetime srv) { return R2(BalanceBefore(RomeMidnightSrv(srv)) * 0.96); }

// finestre di equity fissata: dentro [at, release) equity = eq (0 = soglia del giorno - delta)
struct Trips
  {
   struct W { datetime at, release; double eq, delta; double used = 0; };
   std::vector<W> w;
   EquityPin pin;
   void Add(datetime at, datetime release, double eq = 0, double delta = 1.0) { w.push_back({at, release, eq, delta}); }
   void Step()
     {
      for(auto &x : w)
         if(sim::nowSrv >= x.at && sim::nowSrv < x.release)
           {
            if(x.used == 0) x.used = x.eq > 0 ? x.eq : R2(ThresholdAt(x.at) - x.delta);
            pin.Set(x.used);
            return;
           }
      if(pin.on) pin.Off();
     }
  };
inline std::string LabelOr(EA *e) { return e && e->running ? e->label() : "(fermo)"; }

// segnali registrati nel log in [from, to): ogni barra citata (baricentro e conferma Alligator) deve
// essere chiusa dopo il confine. Ritorna il numero di violazioni; 'n' = segnali esaminati.
inline int SignalsBeforeBoundary(int inst, datetime from, datetime to, datetime boundary, int &n)
  {
   int bad = 0; n = 0;
   for(auto &l : sim::logs)
     {
      if(inst >= 0 && l.first != inst) continue;
      const std::string &m = l.second;
      if(!Has(m, "SEGNALE] ")) continue;
      size_t k = m.find(" | ");
      if(k == std::string::npos) continue;
      std::string body = m.substr(k + 3);
      if(body.rfind("BUY:", 0) != 0 && body.rfind("SELL:", 0) != 0) continue;
      size_t p = m.find("srv=");
      int y, mo, d, h, mi, se;
      if(p == std::string::npos || std::sscanf(m.c_str() + p + 4, "%d.%d.%d %d:%d:%d", &y, &mo, &d, &h, &mi, &se) != 6) continue;
      datetime t = sim::MkTime(y, mo, d, h, mi, se);
      if(t < from || t >= to) continue;
      n++;
      // ogni "AAAA.MM.GG HH:MM srv" nel corpo e' l'apertura di una barra M15 citata
      for(size_t q = 0; (q = body.find(" srv", q)) != std::string::npos; q += 4)
        {
         if(q < 16) continue;
         int Y, MO, D, H, MI;
         if(std::sscanf(body.c_str() + q - 16, "%d.%d.%d %d:%d", &Y, &MO, &D, &H, &MI) != 5) continue;
         datetime bt = sim::MkTime(Y, MO, D, H, MI);
         if(Has(body.substr(q > 30 ? q - 30 : 0, 30), "chiusa")) continue;   // "(chiusa ... srv)" e' l'ora di chiusura
         if(bt + 900 <= boundary) bad++;
        }
     }
   return bad;
  }
inline bool EngineAfter(EA *e, datetime boundary)
  {
   datetime b = e->engBuy(), s = e->engSell(), w = e->engWait();
   return (b == 0 || b + 900 > boundary) && (s == 0 || s + 900 > boundary) && (w == 0 || w + 900 > boundary);
  }
