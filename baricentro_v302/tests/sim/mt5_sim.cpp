// mt5_sim.cpp — implementazione in memoria dell'API MQL5 usata dall'EA (solo test).
// Conto, simbolo XAUUSD sintetico con sessioni, barre M15 deterministiche, posizioni, deal,
// storico, variabili globali, file Common/locali, transazioni. Nessuna rete, nessun terminale.
#include "mt5_sim.h"
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <algorithm>
#include <iostream>

string _Symbol = S("XAUUSD");
ENUM_TIMEFRAMES _Period = PERIOD_M15;
double _Point = 0.01;
int _Digits = 2;
int _LastError = 0;

namespace sim
{
Config cfg;
datetime nowSrv = 0;
double balance = 0;
bool connected = true;
bool synced = true;
std::set<int> missingHistoryRome;
std::set<int> holidaySrv;
std::vector<Pos> positions;
std::vector<POrd> orders;
std::vector<Deal> deals;
std::vector<HOrd> horders;
std::map<std::string, Gv> gvars;
std::map<std::string, std::vector<uchar>> commonFiles, localFiles;
std::set<std::string> failWrites;
std::vector<SendMode> sendQueue;
std::vector<MqlTradeTransaction> txQueue;
int curInst = 0;
std::vector<std::pair<int, std::string>> logs;
std::map<int, std::string> comments;
std::vector<std::string> sendLog;
std::function<void(const MqlTradeRequest &)> onSend;
std::vector<std::string> fileOpenLog;
static std::vector<std::pair<datetime, double>> shifts;
static ulong nextTicket = 1000;
static ulong selPos = 0, selOrd = 0;
static std::vector<size_t> selDeals, selHOrds;
static std::map<int, int> timers;
static long long tickCount = 0;
static std::vector<datetime> barCache;
static bool barDirty = true;

//------------------------------------------------------------------ tempo e fusi
datetime MkTime(int y, int mo, int d, int h, int mi, int s)
  {
   struct tm g; std::memset(&g, 0, sizeof(g));
   g.tm_year = y - 1900; g.tm_mon = mo - 1; g.tm_mday = d; g.tm_hour = h; g.tm_min = mi; g.tm_sec = s;
   return (datetime)timegm(&g);
  }
static void Split(datetime t, struct tm &g) { time_t tt = (time_t)t; gmtime_r(&tt, &g); }
int Ymd(datetime t) { struct tm g; Split(t, g); return (g.tm_year + 1900) * 10000 + (g.tm_mon + 1) * 100 + g.tm_mday; }
int Dow(datetime t) { struct tm g; Split(t, g); return g.tm_wday; }
std::string Fmt(datetime t) { struct tm g; Split(t, g); char b[32]; std::snprintf(b, sizeof(b), "%04d.%02d.%02d %02d:%02d:%02d", g.tm_year + 1900, g.tm_mon + 1, g.tm_mday, g.tm_hour, g.tm_min, g.tm_sec); return b; }
static datetime NthSunday(int y, int mo, int n) { datetime f = MkTime(y, mo, 1, 0, 0); int add = (7 - Dow(f)) % 7; return f + (add + 7 * (n - 1)) * 86400; }
static datetime LastSunday(int y, int mo) { int ny = y, nm = mo + 1; if(nm > 12) { nm = 1; ny++; } datetime l = MkTime(ny, nm, 1, 0, 0) - 86400; return l - Dow(l) * 86400; }
static int Year(datetime t) { return Ymd(t) / 10000; }
static bool UsDst(datetime u) { int y = Year(u); return u >= NthSunday(y, 3, 2) + 7 * 3600 && u < NthSunday(y, 11, 1) + 6 * 3600; }
static bool EuDst(datetime u) { int y = Year(u); return u >= LastSunday(y, 3) + 3600 && u < LastSunday(y, 10) + 3600; }
datetime ServerFromUtc(datetime u) { return u + (UsDst(u) ? 3 : 2) * 3600; }
datetime UtcFromServer(datetime s) { datetime u = s - 3 * 3600; if(UsDst(u)) return u; return s - 2 * 3600; }
datetime RomeFromUtc(datetime u) { return u + (EuDst(u) ? 2 : 1) * 3600; }
datetime UtcFromRome(datetime r) { datetime u = r - 7200; if(EuDst(u)) return u; return r - 3600; }
datetime SrvFromRome(datetime r) { return ServerFromUtc(UtcFromRome(r)); }
datetime RomeFromSrv(datetime s) { return RomeFromUtc(UtcFromServer(s)); }

//------------------------------------------------------------------ sessioni e prezzi
static bool SessionTable(int dow, int idx, int &f, int &t)
  {
   if(idx != 0) return false;
   if(dow >= 1 && dow <= 4) { f = 3600; t = 86400; return true; }
   if(dow == 5) { f = 3600; t = 86100; return true; }
   return false;
  }
static std::map<int, int> earlyClose;
bool SessionOpen(datetime srv)
  {
   datetime day = (srv / 86400) * 86400;
   if(holidaySrv.count(Ymd(day))) return false;
   int f, t;
   if(!SessionTable(Dow(day), 0, f, t)) return false;
   auto ec = earlyClose.find(Ymd(day));
   if(ec != earlyClose.end() && ec->second < t) t = ec->second;
   long sod = srv - day;
   return sod >= f && sod < t;
  }
void SetEarlyClose(int ymd, int sec) { earlyClose[ymd] = sec; barDirty = true; }
double Price(datetime x)
  {
   const double pi = 3.14159265358979;
   double p = 2000.0 + 12.0 * std::sin(2 * pi * (double)x / 21600.0) + 5.0 * std::sin(2 * pi * (double)x / 5820.0) + 2.5 * std::sin(2 * pi * (double)x / 2700.0);
   for(auto &s : shifts) if(x >= s.first) p += s.second;
   return std::round(p * 100.0) / 100.0;
  }
double Bid() { return Price(nowSrv); }
double Ask() { return std::round((Price(nowSrv) + cfg.spread) * 100.0) / 100.0; }
void AddShift(datetime from, double d) { shifts.push_back({from, d}); }
static double Floating(const Pos &p)
  {
   if(p.sym != "XAUUSD") return p.fixedProfit;
   return (p.type == 0) ? (Bid() - p.open) * 100.0 * p.vol : (p.open - Ask()) * 100.0 * p.vol;
  }
double Equity() { double e = balance; for(auto &p : positions) e += Floating(p); return std::round(e * 100.0) / 100.0; }

static std::vector<datetime> visBars;     // barre visibili (festivi e storico mancante esclusi)
static size_t visSig = (size_t)-1;
static void RebuildBars()
  {
   barCache.clear();
   for(datetime t = cfg.historyStart; t < cfg.historyStart + 500LL * 86400; t += 900)
      if(SessionOpen(t) || holidaySrv.count(Ymd(t))) barCache.push_back(t);
   barDirty = false;
   visSig = (size_t)-1;
  }
static bool BarVisible(datetime t) { return !missingHistoryRome.count(Ymd(RomeFromSrv(t))); }
static size_t SetSig()
  {
   size_t h = holidaySrv.size() * 1000003u + missingHistoryRome.size();
   for(int x : holidaySrv) h = h * 31u + (size_t)x;
   for(int x : missingHistoryRome) h = h * 37u + (size_t)x;
   return h;
  }
// barre fino all'istante corrente (barra in formazione inclusa): [0, n) di visBars
static size_t BarsUpToNow()
  {
   if(barDirty) RebuildBars();
   size_t sig = SetSig();
   if(sig != visSig)
     {
      visBars.clear();
      for(datetime t : barCache) if(!holidaySrv.count(Ymd(t)) && BarVisible(t)) visBars.push_back(t);
      visSig = sig;
     }
   return (size_t)(std::upper_bound(visBars.begin(), visBars.end(), nowSrv) - visBars.begin());
  }
static MqlRates MakeBar(datetime t)
  {
   MqlRates r; r.time = t;
   datetime end = std::min(t + 899, nowSrv);
   r.open = Price(t); r.close = Price(end); r.high = r.open; r.low = r.open;
   for(datetime x = t; x <= end; x += 60) { double p = Price(x); r.high = std::max(r.high, p); r.low = std::min(r.low, p); }
   r.high = std::max(r.high, r.close); r.low = std::min(r.low, r.close);
   r.tick_volume = 100; r.spread = 20; r.real_volume = 0;
   return r;
  }

//------------------------------------------------------------------ conto e ordini
static void PushTx(ulong deal, ulong order, long posId, int dtype)
  {
   MqlTradeTransaction t = MqlTradeTransaction();
   t.deal = deal; t.order = order; t.symbol = S("XAUUSD"); t.type = TRADE_TRANSACTION_DEAL_ADD;
   t.deal_type = (ENUM_DEAL_TYPE)dtype; t.position = (ulong)posId;
   txQueue.push_back(t);
  }
static ulong AddDeal(int type, int entry, long magic, long posId, double vol, double price, double profit, const std::string &cmt, int reason, ulong order)
  {
   Deal d; d.ticket = nextTicket++; d.order = order; d.time = nowSrv; d.type = type; d.entry = entry; d.reason = reason;
   d.magic = magic; d.posId = posId; d.vol = vol; d.price = price; d.profit = profit;
   d.commission = (type <= 1) ? -cfg.commissionPerLotSide * vol : 0.0; d.swap = 0; d.fee = 0;
   d.sym = (type <= 1) ? "XAUUSD" : ""; d.comment = cmt;
   deals.push_back(d);
   balance += d.profit + d.commission;
   balance = std::round(balance * 100.0) / 100.0;
   PushTx(d.ticket, order, posId, type);
   return d.ticket;
  }
static ulong AddHOrder(int type, long magic, long posId, double vol, double price, const std::string &cmt, int state)
  {
   HOrd h; h.ticket = nextTicket++; h.setup = nowSrv; h.type = type; h.state = state; h.magic = magic; h.posId = posId;
   h.volInit = vol; h.volCur = 0; h.price = price; h.sl = 0; h.sym = "XAUUSD"; h.comment = cmt;
   horders.push_back(h);
   return h.ticket;
  }
static Pos *FindPos(ulong ticket) { for(auto &p : positions) if(p.ticket == ticket) return &p; return nullptr; }
static void ClosePart(Pos &p, double vol, int reason, const std::string &cmt, ulong order)
  {
   double px = (p.type == 0) ? Bid() : Ask();
   double prof = (p.type == 0) ? (px - p.open) * 100.0 * vol : (p.open - px) * 100.0 * vol;
   prof = std::round(prof * 100.0) / 100.0;
   long id = p.id; long mg = p.magic; ulong tk = p.ticket;
   int dtype = (p.type == 0) ? DEAL_TYPE_SELL : DEAL_TYPE_BUY;    // chiusura = deal opposto
   p.vol = std::round((p.vol - vol) * 100.0) / 100.0;
   if(p.vol <= 0.0) positions.erase(std::remove_if(positions.begin(), positions.end(), [&](const Pos &q) { return q.ticket == tk; }), positions.end());
   AddDeal(dtype, DEAL_ENTRY_OUT, mg, id, vol, px, prof, cmt, reason, order);
  }
static ulong OpenPos(int type, double vol, double sl, double tp, long magic, const std::string &cmt)
  {
   double px = (type == 0) ? Ask() : Bid();
   if(!cfg.hedging)
      for(auto &p : positions)
         if(p.sym == "XAUUSD")
           {
            ulong ord = AddHOrder(type, magic, p.id, vol, px, cmt, ORDER_STATE_FILLED);
            if(p.type == type)
              {
               p.open = std::round(((p.open * p.vol + px * vol) / (p.vol + vol)) * 100.0) / 100.0; p.vol += vol;
               AddDeal(type, DEAL_ENTRY_IN, magic, p.id, vol, px, 0.0, cmt, 3, ord);
               return p.ticket;
              }
            double c = std::min(vol, p.vol);
            ClosePart(p, c, 3, cmt, ord);
            return 0;
           }
   ulong ord = AddHOrder(type, magic, 0, vol, px, cmt, ORDER_STATE_FILLED);
   Pos p; p.ticket = ord; p.id = (long)ord; p.sym = "XAUUSD"; p.type = type; p.vol = vol; p.open = px; p.sl = sl; p.tp = tp;
   p.magic = magic; p.comment = cmt; p.time = nowSrv;
   positions.push_back(p);
   horders.back().posId = p.id;
   AddDeal(type, DEAL_ENTRY_IN, magic, p.id, vol, px, 0.0, cmt, 3, ord);
   return p.ticket;
  }
ulong OpenManual(int type, double vol, long magic, const std::string &cmt) { return OpenPos(type, vol, 0, 0, magic, cmt); }
ulong OpenOther(long magic, double profit)
  {
   Pos p; p.ticket = nextTicket++; p.id = (long)p.ticket; p.sym = "EURUSD"; p.type = 0; p.vol = 0.01; p.open = 1.1; p.sl = 0; p.tp = 0;
   p.magic = magic; p.comment = "altro simbolo"; p.time = nowSrv; p.fixedProfit = profit;
   positions.push_back(p);
   return p.ticket;
  }
void SetOtherProfit(ulong t, double profit) { Pos *p = FindPos(t); if(p) p->fixedProfit = profit; }
void CloseManual(ulong t)
  {
   Pos *p = FindPos(t); if(!p) return;
   if(p->sym != "XAUUSD")
     {
      double pr = p->fixedProfit; long id = p->id;
      positions.erase(std::remove_if(positions.begin(), positions.end(), [&](const Pos &q) { return q.ticket == t; }), positions.end());
      Deal d; d.ticket = nextTicket++; d.order = 0; d.time = nowSrv; d.type = DEAL_TYPE_SELL; d.entry = DEAL_ENTRY_OUT; d.reason = 0;
      d.magic = 0; d.posId = id; d.vol = 0.01; d.price = 1.1; d.profit = pr; d.commission = 0; d.swap = 0; d.fee = 0; d.sym = "EURUSD"; d.comment = "";
      deals.push_back(d); balance = std::round((balance + pr) * 100.0) / 100.0; PushTx(d.ticket, 0, id, d.type);
      return;
     }
   ClosePart(*p, p->vol, 0, "manuale", 0);
  }
void AddInFlight(int type, double vol, long magic, datetime fillAt, const std::string &cmt)
  {
   ulong ord = AddHOrder(type, magic, 0, vol, 0, cmt, ORDER_STATE_STARTED);
   POrd o; o.ticket = ord; o.posId = 0; o.sym = "XAUUSD"; o.type = type; o.vol = vol; o.price = 0; o.magic = magic;
   o.comment = cmt; o.setup = nowSrv; o.fillAt = fillAt; o.sl = 0; o.tp = 0;
   orders.push_back(o);
  }
void RemoveOrder(ulong t)
  {
   for(size_t i = 0; i < orders.size(); i++)
      if(orders[i].ticket == t)
        {
         for(auto &h : horders) if(h.ticket == t) h.state = ORDER_STATE_CANCELED;
         orders.erase(orders.begin() + (long)i);
         return;
        }
  }
ulong AddPending(int type, double vol, double price, long magic, const std::string &cmt)
  {
   ulong ord = AddHOrder(type, magic, 0, vol, price, cmt, ORDER_STATE_PLACED);
   POrd o; o.ticket = ord; o.posId = 0; o.sym = "XAUUSD"; o.type = type; o.vol = vol; o.price = price; o.magic = magic;
   o.comment = cmt; o.setup = nowSrv; o.fillAt = 0; o.sl = 0; o.tp = 0;
   orders.push_back(o);
   return ord;
  }
void Deposit(double amount, const std::string &cmt) { AddDeal(DEAL_TYPE_BALANCE, DEAL_ENTRY_IN, 0, 0, 0, 0, amount, cmt, 0, 0); }

void SetTime(datetime srv)
  {
   nowSrv = srv;
   tickCount += 1000;
   if(!SessionOpen(nowSrv)) return;
   // fill tardivi degli ordini in volo
   for(size_t i = 0; i < orders.size();)
     {
      if(orders[i].fillAt > 0 && orders[i].fillAt <= nowSrv)
        {
         POrd o = orders[i]; orders.erase(orders.begin() + (long)i);
         if(o.reject)
           {
            // esito incerto risolto come rifiuto: nessun deal
            for(auto &h : horders) if(h.ticket == o.ticket) h.state = ORDER_STATE_REJECTED;
            sendLog.push_back(Fmt(nowSrv) + " RIFIUTO_TARDIVO ordine " + std::to_string(o.ticket));
            continue;
           }
         for(auto &h : horders) if(h.ticket == o.ticket) h.state = ORDER_STATE_FILLED;
         if(o.closeTicket)
           {
            Pos *cp = FindPos(o.closeTicket);
            if(cp) { double v = std::min(o.vol, cp->vol); ClosePart(*cp, v, 3, o.comment, o.ticket); }
            sendLog.push_back(Fmt(nowSrv) + " CHIUSURA_TARDIVA pos " + std::to_string(o.posId));
            continue;
           }
         double px = (o.type == 0) ? Ask() : Bid();
         Pos p; p.ticket = o.ticket; p.id = (long)o.ticket; p.sym = o.sym; p.type = o.type; p.vol = o.vol; p.open = px; p.sl = o.sl; p.tp = o.tp;
         p.magic = o.magic; p.comment = o.comment; p.time = nowSrv;
         positions.push_back(p);
         AddDeal(o.type, DEAL_ENTRY_IN, o.magic, p.id, o.vol, px, 0.0, o.comment, 3, o.ticket);
         sendLog.push_back(Fmt(nowSrv) + " FILL_TARDIVO " + (o.type == 0 ? "BUY " : "SELL ") + std::to_string(o.vol));
        }
      else i++;
     }
   // SL / TP
   for(size_t i = 0; i < positions.size();)
     {
      Pos &p = positions[i];
      bool hitSl = p.sl > 0 && ((p.type == 0 && Bid() <= p.sl) || (p.type == 1 && Ask() >= p.sl));
      bool hitTp = p.tp > 0 && ((p.type == 0 && Bid() >= p.tp) || (p.type == 1 && Ask() <= p.tp));
      if(hitSl || hitTp)
        {
         sendLog.push_back(Fmt(nowSrv) + (hitSl ? " SL " : " TP ") + "pos " + std::to_string(p.id));
         ClosePart(p, p.vol, hitSl ? DEAL_REASON_SL : DEAL_REASON_TP, hitSl ? "[sl]" : "[tp]", 0);
         continue;
        }
      i++;
     }
  }

void Reset(const Config &c, datetime startSrv)
  {
   cfg = c; nowSrv = startSrv; balance = 0; connected = true; synced = true;
   missingHistoryRome.clear(); holidaySrv.clear(); positions.clear(); orders.clear(); deals.clear(); horders.clear();
   gvars.clear(); commonFiles.clear(); localFiles.clear(); failWrites.clear(); sendQueue.clear(); txQueue.clear();
   logs.clear(); comments.clear(); sendLog.clear(); shifts.clear(); fileOpenLog.clear(); onSend = nullptr; timers.clear(); selDeals.clear(); selHOrds.clear();
   nextTicket = 1000; curInst = 0; barDirty = true; earlyClose.clear();
   if(cfg.historyStart == 0) cfg.historyStart = ((startSrv / 86400) - 70) * 86400;
   datetime keep = nowSrv; nowSrv = cfg.historyStart;
   Deposit(cfg.initialBalance, "deposito iniziale");
   nowSrv = keep;
   txQueue.clear();
  }
void RestartTerminal()
  {
   for(auto it = gvars.begin(); it != gvars.end();) { if(it->second.temp) it = gvars.erase(it); else ++it; }
   txQueue.clear(); timers.clear(); comments.clear();
  }
int CountLogs(int inst, const std::string &needle)
  {
   int n = 0;
   for(auto &l : logs) if((inst < 0 || l.first == inst) && l.second.find(needle) != std::string::npos) n++;
   return n;
  }
int OurPositions(long magic) { int n = 0; for(auto &p : positions) if(p.magic == magic) n++; return n; }
} // namespace sim

using namespace sim;

//================================================================== stringhe e conversioni
std::string SimArgText(const SimArg &a)
  {
   if(a.kind == 2) return a.s;
   if(a.kind == 0) return std::to_string(a.i);
   char b[64]; std::snprintf(b, sizeof(b), "%.8g", a.d); return b;
  }
std::string SimFormat(const std::string &f, const std::vector<SimArg> &args)
  {
   std::string out; size_t ai = 0;
   for(size_t i = 0; i < f.size(); i++)
     {
      if(f[i] != '%') { out += f[i]; continue; }
      if(i + 1 < f.size() && f[i + 1] == '%') { out += '%'; i++; continue; }
      size_t j = i + 1; std::string spec = "%";
      while(j < f.size() && std::strchr("-+ #0", f[j])) spec += f[j++];
      while(j < f.size() && (isdigit((unsigned char)f[j]) || f[j] == '.')) spec += f[j++];
      while(j < f.size() && std::strchr("hlIL6432", f[j])) j++;
      if(j >= f.size()) break;
      char conv = f[j]; i = j;
      SimArg a = ai < args.size() ? args[ai++] : SimArg{0, 0, 0.0, ""};
      char b[512];
      if(std::strchr("diuxXoc", conv))
        {
         long long v = (a.kind == 1) ? (long long)a.d : a.i;
         std::string s2 = spec + "ll" + conv;
         if(conv == 'c') s2 = spec + "c";
         std::snprintf(b, sizeof(b), s2.c_str(), v);
        }
      else if(std::strchr("feEgG", conv))
        {
         double v = (a.kind == 1) ? a.d : (double)a.i;
         std::snprintf(b, sizeof(b), (spec + conv).c_str(), v);
        }
      else
         std::snprintf(b, sizeof(b), (spec + "s").c_str(), SimArgText(a).c_str());
      out += b;
     }
   return out;
  }
void SimPrintText(const std::string &s)
  {
   logs.push_back({curInst, s});
   if(std::getenv("SIM_VERBOSE")) std::cout << "[" << curInst << "] " << Fmt(nowSrv) << " " << s << "\n";
  }
void SimCommentText(const std::string &s) { comments[curInst] = s; }

string DoubleToString(double v, int d)
  {
   if(d < 0) d = 0; if(d > 16) d = 16;
   char b[128]; std::snprintf(b, sizeof(b), "%.*f", d, v); return string::from(b);
  }
string IntegerToString(long v, int len, ushort fill)
  {
   std::string s = std::to_string(v);
   while((int)s.size() < len) s = std::string(1, (char)fill) + s;
   return string::from(s);
  }
string ShortToString(ushort c)
  {
   std::string s;
   if(c < 0x80) s += (char)c;
   else if(c < 0x800) { s += (char)(0xC0 | (c >> 6)); s += (char)(0x80 | (c & 0x3F)); }
   else { s += (char)(0xE0 | (c >> 12)); s += (char)(0x80 | ((c >> 6) & 0x3F)); s += (char)(0x80 | (c & 0x3F)); }
   return string::from(s);
  }
string TimeToString(datetime t, int mode)
  {
   struct tm g; time_t tt = (time_t)t; gmtime_r(&tt, &g);
   char b[64]; std::string s;
   if(mode & TIME_DATE) { std::snprintf(b, sizeof(b), "%04d.%02d.%02d", g.tm_year + 1900, g.tm_mon + 1, g.tm_mday); s += b; }
   if(mode & (TIME_MINUTES | TIME_SECONDS))
     {
      if(!s.empty()) s += " ";
      if(mode & TIME_SECONDS) std::snprintf(b, sizeof(b), "%02d:%02d:%02d", g.tm_hour, g.tm_min, g.tm_sec);
      else std::snprintf(b, sizeof(b), "%02d:%02d", g.tm_hour, g.tm_min);
      s += b;
     }
   return string::from(s);
  }
datetime StringToTime(const string &s)
  {
   int y = 1970, mo = 1, d = 1, h = 0, mi = 0, se = 0;
   const std::string &r = s.raw();
   if(std::sscanf(r.c_str(), "%d.%d.%d %d:%d:%d", &y, &mo, &d, &h, &mi, &se) >= 3) return MkTime(y, mo, d, h, mi, se);
   if(std::sscanf(r.c_str(), "%d:%d", &h, &mi) == 2) { datetime day = (nowSrv / 86400) * 86400; return day + h * 3600 + mi * 60; }
   return 0;
  }
long   StringToInteger(const string &s) { return std::strtol(s.raw().c_str(), nullptr, 10); }
double StringToDouble(const string &s) { return std::strtod(s.raw().c_str(), nullptr); }
int    StringFind(const string &s, const string &sub, int start)
  {
   if(start < 0) start = 0;
   size_t p = s.raw().find(sub.raw(), (size_t)start);
   return p == std::string::npos ? -1 : (int)p;
  }
int    StringLen(const string &s) { return (int)s.raw().size(); }
string StringSubstr(const string &s, int start, int len)
  {
   const std::string &r = s.raw();
   if(start < 0) start = 0;
   if((size_t)start >= r.size()) return S("");
   if(len < 0) return string::from(r.substr((size_t)start));
   return string::from(r.substr((size_t)start, (size_t)len));
  }
int StringReplace(string &s, const string &a, const string &b)
  {
   if(a.raw().empty()) return -1;
   std::string &r = s.raw(); int n = 0; size_t p = 0;
   while((p = r.find(a.raw(), p)) != std::string::npos) { r.replace(p, a.raw().size(), b.raw()); p += b.raw().size(); n++; }
   return n;
  }
bool StringToUpper(string &s) { for(auto &c : s.raw()) c = (char)toupper((unsigned char)c); return true; }
bool StringToLower(string &s) { for(auto &c : s.raw()) c = (char)tolower((unsigned char)c); return true; }
static bool Ws(char c) { return c == ' ' || c == '\t' || c == '\r' || c == '\n'; }
int StringTrimLeft(string &s) { std::string &r = s.raw(); size_t k = 0; while(k < r.size() && Ws(r[k])) k++; r.erase(0, k); return (int)k; }
int StringTrimRight(string &s) { std::string &r = s.raw(); size_t k = 0; while(!r.empty() && Ws(r.back())) { r.pop_back(); k++; } return (int)k; }
ushort StringGetCharacter(const string &s, int i) { const std::string &r = s.raw(); return (i < 0 || (size_t)i >= r.size()) ? 0 : (ushort)(uchar)r[(size_t)i]; }
bool StringSetCharacter(string &s, int i, ushort c) { std::string &r = s.raw(); if(i < 0) return false; if((size_t)i >= r.size()) r.resize((size_t)i + 1); r[(size_t)i] = (char)c; return true; }
int StringCompare(const string &a, const string &b, bool cs)
  {
   std::string x = a.raw(), y = b.raw();
   if(!cs) { for(auto &c : x) c = (char)tolower((unsigned char)c); for(auto &c : y) c = (char)tolower((unsigned char)c); }
   return x < y ? -1 : (x > y ? 1 : 0);
  }
bool StringAdd(string &s, const string &a) { s.raw() += a.raw(); return true; }
string CharArrayToString(const MArr<uchar> &a, int start, int count, uint)
  {
   std::string s;
   int end = (count < 0) ? (int)a.size() : std::min((int)a.size(), start + count);
   for(int i = start; i < end; i++) { if(a[(size_t)i] == 0) break; s += (char)a[(size_t)i]; }
   return string::from(s);
  }

//================================================================== matematica e tempo
double MathAbs(double v) { return std::fabs(v); }
double MathMax(double a, double b) { return a > b ? a : b; }
double MathMin(double a, double b) { return a < b ? a : b; }
double MathFloor(double v) { return std::floor(v); }
double MathCeil(double v) { return std::ceil(v); }
double MathRound(double v) { return std::round(v); }
double MathSqrt(double v) { return std::sqrt(v); }
double MathPow(double a, double b) { return std::pow(a, b); }
double MathMod(double a, double b) { return std::fmod(a, b); }
double MathLog(double v) { return std::log(v); }
double MathExp(double v) { return std::exp(v); }
bool   MathIsValidNumber(double v) { return std::isfinite(v); }
double NormalizeDouble(double v, int d)
  {
   double p = std::pow(10.0, d), x = v * p;
   double r = (x >= 0.0) ? std::floor(x + 0.5) : -std::floor(-x + 0.5);
   return r / p;
  }
bool TimeToStruct(datetime t, MqlDateTime &s)
  {
   struct tm g; time_t tt = (time_t)t; gmtime_r(&tt, &g);
   s.year = g.tm_year + 1900; s.mon = g.tm_mon + 1; s.day = g.tm_mday; s.hour = g.tm_hour; s.min = g.tm_min; s.sec = g.tm_sec;
   s.day_of_week = g.tm_wday; s.day_of_year = g.tm_yday; return true;
  }
datetime StructToTime(MqlDateTime &s) { return MkTime(s.year, s.mon, s.day, s.hour, s.min, s.sec); }
datetime TimeCurrent() { return nowSrv; }
datetime TimeTradeServer() { return nowSrv; }
datetime TimeGMT() { return UtcFromServer(nowSrv); }
datetime TimeLocal() { return UtcFromServer(nowSrv); }
uint GetTickCount() { return (uint)tickCount; }
ulong GetMicrosecondCount() { return (ulong)tickCount * 1000UL; }
void Sleep(int) {}
int  GetLastError() { return _LastError; }
void ResetLastError() { _LastError = 0; }
long ChartID() { return 1000 + curInst; }
bool EventSetTimer(int s) { timers[curInst] = s; return true; }
void EventKillTimer() { timers.erase(curInst); }
int MQLInfoInteger(ENUM_MQL_INFO_INTEGER p)
  {
   if(p == MQL_TESTER) return cfg.tester ? 1 : 0;
   if(p == MQL_TRADE_ALLOWED) return 1;
   return 0;
  }
int TerminalInfoInteger(ENUM_TERMINAL_INFO_INTEGER p)
  {
   if(p == TERMINAL_CONNECTED) return connected ? 1 : 0;
   if(p == TERMINAL_TRADE_ALLOWED) return 1;
   return 0;
  }

//================================================================== conto e simbolo
double AccountInfoDouble(ENUM_ACCOUNT_INFO_DOUBLE p)
  {
   if(p == ACCOUNT_BALANCE) return balance;
   if(p == ACCOUNT_EQUITY) return Equity();
   if(p == ACCOUNT_PROFIT) return Equity() - balance;
   if(p == ACCOUNT_MARGIN_FREE) { double m = 0; for(auto &x : positions) m += x.vol * x.open; return Equity() - m; }
   return 0;
  }
long AccountInfoInteger(ENUM_ACCOUNT_INFO_INTEGER p)
  {
   if(p == ACCOUNT_LOGIN) return cfg.login;
   if(p == ACCOUNT_MARGIN_MODE) return cfg.hedging ? ACCOUNT_MARGIN_MODE_RETAIL_HEDGING : ACCOUNT_MARGIN_MODE_RETAIL_NETTING;
   if(p == ACCOUNT_LEVERAGE) return 100;
   return 1;
  }
string AccountInfoString(ENUM_ACCOUNT_INFO_STRING p)
  {
   if(p == ACCOUNT_CURRENCY) return string::from(cfg.currency);
   if(p == ACCOUNT_SERVER) return string::from(cfg.server);
   return S("Sim");
  }
double SymbolInfoDouble(const string &, ENUM_SYMBOL_INFO_DOUBLE p)
  {
   switch(p)
     {
      case SYMBOL_BID: return Bid();
      case SYMBOL_ASK: return Ask();
      case SYMBOL_POINT: return 0.01;
      case SYMBOL_TRADE_TICK_SIZE: return 0.01;
      case SYMBOL_TRADE_TICK_VALUE: return 1.0;
      case SYMBOL_TRADE_CONTRACT_SIZE: return 100.0;
      case SYMBOL_VOLUME_MIN: return 0.01;
      case SYMBOL_VOLUME_MAX: return 100.0;
      case SYMBOL_VOLUME_STEP: return 0.01;
      default: return 0.0;
     }
  }
bool SymbolInfoDouble(const string &s, ENUM_SYMBOL_INFO_DOUBLE p, double &v) { v = SymbolInfoDouble(s, p); return true; }
long SymbolInfoInteger(const string &, ENUM_SYMBOL_INFO_INTEGER p)
  {
   switch(p)
     {
      case SYMBOL_DIGITS: return 2;
      case SYMBOL_SPREAD: return 20;
      case SYMBOL_TRADE_MODE: return SYMBOL_TRADE_MODE_FULL;
      case SYMBOL_TRADE_EXEMODE: return SYMBOL_TRADE_EXECUTION_MARKET;
      case SYMBOL_SWAP_MODE: return SYMBOL_SWAP_MODE_DISABLED;
      case SYMBOL_SWAP_ROLLOVER3DAYS: return WEDNESDAY;
      case SYMBOL_FILLING_MODE: return SYMBOL_FILLING_FOK | SYMBOL_FILLING_IOC;
      case SYMBOL_SELECT: return 1;
      case SYMBOL_TIME: return nowSrv;
      default: return 0;
     }
  }
bool SymbolInfoInteger(const string &s, ENUM_SYMBOL_INFO_INTEGER p, long &v) { v = SymbolInfoInteger(s, p); return true; }
string SymbolInfoString(const string &, ENUM_SYMBOL_INFO_STRING) { return S("USD"); }
bool SymbolInfoSessionTrade(const string &, ENUM_DAY_OF_WEEK d, uint idx, datetime &f, datetime &t)
  {
   int a, b;
   if(!SessionTable((int)d, (int)idx, a, b)) return false;
   f = a; t = b; return true;
  }
bool SymbolInfoTick(const string &, MqlTick &t)
  {
   t = MqlTick();
   datetime last = nowSrv;
   if(!SessionOpen(nowSrv))
     {
      last = 0;
      for(datetime x = (nowSrv / 60) * 60; x > nowSrv - 10 * 86400; x -= 60) if(SessionOpen(x)) { last = x; break; }
     }
   t.time = last; t.bid = Price(last); t.ask = std::round((t.bid + cfg.spread) * 100.0) / 100.0; t.time_msc = (long)last * 1000;
   return last > 0;
  }
bool SymbolSelect(const string &, bool) { return true; }

//================================================================== serie storiche
int Bars(const string &, ENUM_TIMEFRAMES) { return (int)BarsUpToNow(); }
int Bars(const string &, ENUM_TIMEFRAMES, datetime a, datetime b)
  {
   if(a > b) std::swap(a, b);
   for(datetime d = a; d <= b; d += 900) if(SessionOpen(d) && missingHistoryRome.count(Ymd(RomeFromSrv(d)))) return -1;
   size_t n = BarsUpToNow();
   auto lo = std::lower_bound(visBars.begin(), visBars.begin() + (long)n, a);
   auto hi = std::upper_bound(visBars.begin(), visBars.begin() + (long)n, b);
   return (int)(hi - lo);
  }
int CopyRates(const string &, ENUM_TIMEFRAMES, int start, int count, MArr<MqlRates> &r)
  {
   int n = (int)BarsUpToNow();
   int last = n - 1 - start;
   if(last < 0) return -1;
   int first = std::max(0, last - count + 1);
   r.clear();
   for(int i = first; i <= last; i++) r.push_back(MakeBar(visBars[(size_t)i]));
   return (int)r.size();
  }
int CopyRates(const string &, ENUM_TIMEFRAMES, datetime a, datetime b, MArr<MqlRates> &r)
  {
   size_t n = BarsUpToNow();
   r.clear();
   auto lo = std::lower_bound(visBars.begin(), visBars.begin() + (long)n, a);
   for(auto it = lo; it != visBars.begin() + (long)n && *it <= b; ++it) r.push_back(MakeBar(*it));
   return (int)r.size();
  }
int CopyRates(const string &, ENUM_TIMEFRAMES, datetime a, int count, MArr<MqlRates> &r)
  {
   size_t n = BarsUpToNow();
   size_t hi = (size_t)(std::upper_bound(visBars.begin(), visBars.begin() + (long)n, a) - visBars.begin());
   size_t lo = (hi > (size_t)count) ? hi - (size_t)count : 0;
   r.clear();
   for(size_t i = lo; i < hi; i++) r.push_back(MakeBar(visBars[i]));
   return (int)r.size();
  }
datetime iTime(const string &, ENUM_TIMEFRAMES, int shift)
  {
   int n = (int)BarsUpToNow();
   int i = n - 1 - shift;
   return (i >= 0) ? visBars[(size_t)i] : 0;
  }
long SeriesInfoInteger(const string &, ENUM_TIMEFRAMES, ENUM_SERIES_INFO_INTEGER p)
  {
   size_t n = BarsUpToNow();
   if(p == SERIES_SYNCHRONIZED) return synced ? 1 : 0;
   if(p == SERIES_FIRSTDATE || p == SERIES_SERVER_FIRSTDATE || p == SERIES_TERMINAL_FIRSTDATE) return n == 0 ? 0 : visBars.front();
   if(p == SERIES_LASTBAR_DATE) return n == 0 ? 0 : visBars[n - 1];
   if(p == SERIES_BARS_COUNT) return (long)n;
   return 0;
  }
bool SeriesInfoInteger(const string &s, ENUM_TIMEFRAMES tf, ENUM_SERIES_INFO_INTEGER p, long &v) { v = SeriesInfoInteger(s, tf, p); return true; }
int PeriodSeconds(ENUM_TIMEFRAMES p) { return (p == PERIOD_CURRENT || p == PERIOD_M15) ? 900 : (p == PERIOD_M1 ? 60 : (p == PERIOD_M5 ? 300 : (p == PERIOD_M30 ? 1800 : (p == PERIOD_H1 ? 3600 : 86400)))); }

//================================================================== variabili globali
bool GlobalVariableCheck(const string &n) { return gvars.count(n.raw()) > 0; }
double GlobalVariableGet(const string &n) { auto it = gvars.find(n.raw()); if(it == gvars.end()) { _LastError = 4501; return 0; } return it->second.v; }
bool GlobalVariableGet(const string &n, double &v) { auto it = gvars.find(n.raw()); if(it == gvars.end()) return false; v = it->second.v; return true; }
datetime GlobalVariableSet(const string &n, double v)
  {
   auto &g = gvars[n.raw()]; bool isNew = (g.t == 0); g.v = v; g.t = UtcFromServer(nowSrv) + 1; if(isNew) g.temp = false;
   return g.t;
  }
bool GlobalVariableSetOnCondition(const string &n, double v, double check)
  {
   auto it = gvars.find(n.raw());
   if(it == gvars.end() || it->second.v != check) return false;
   it->second.v = v; it->second.t = UtcFromServer(nowSrv) + 1; return true;
  }
bool GlobalVariableTemp(const string &n) { if(gvars.count(n.raw())) return true; gvars[n.raw()] = Gv{0.0, true, UtcFromServer(nowSrv) + 1}; return true; }
bool GlobalVariableDel(const string &n) { return gvars.erase(n.raw()) > 0; }
datetime GlobalVariableTime(const string &n) { auto it = gvars.find(n.raw()); return it == gvars.end() ? 0 : it->second.t; }
void GlobalVariablesFlush() {}

//================================================================== file
struct Handle { bool used = false; std::string key; bool common = false; int flags = 0; size_t pos = 0; std::vector<uchar> buf; char delim = ';'; };
static std::vector<Handle> handles(64);
static std::map<std::string, std::vector<uchar>> &Store(bool common) { return common ? commonFiles : localFiles; }
static bool WriteFails(const std::string &n) { for(auto &f : failWrites) if(n.find(f) != std::string::npos) return true; return false; }
int FileOpen(const string &name, int flags, short delim, uint)
  {
   bool common = (flags & FILE_COMMON) != 0, rd = (flags & FILE_READ) != 0, wr = (flags & FILE_WRITE) != 0;
   auto &st = Store(common);
   const std::string &n = name.raw();
   fileOpenLog.push_back(n);
   if(wr && WriteFails(n)) { _LastError = 5004; return INVALID_HANDLE; }
   bool exists = st.count(n) > 0;
   if(rd && !wr && !exists) { _LastError = 5004; return INVALID_HANDLE; }
   int h = -1;
   for(int i = 1; i < (int)handles.size(); i++) if(!handles[(size_t)i].used) { h = i; break; }
   if(h < 0) return INVALID_HANDLE;
   Handle &H = handles[(size_t)h];
   H = Handle(); H.used = true; H.key = n; H.common = common; H.flags = flags; H.pos = 0; H.delim = (char)delim;
   if(rd && exists) H.buf = st[n];
   if(wr && !rd) st[n] = {};
   if(wr && rd && !exists) st[n] = {};
   return h;
  }
static Handle *HP(int h) { return (h > 0 && h < (int)handles.size() && handles[(size_t)h].used) ? &handles[(size_t)h] : nullptr; }
void FileFlush(int h) { Handle *H = HP(h); if(H && (H->flags & FILE_WRITE)) Store(H->common)[H->key] = H->buf; }
void FileClose(int h) { Handle *H = HP(h); if(!H) return; FileFlush(h); H->used = false; }
bool FileIsEnding(int h) { Handle *H = HP(h); return !H || H->pos >= H->buf.size(); }
ulong FileSize(int h) { Handle *H = HP(h); return H ? H->buf.size() : 0; }
bool FileSeek(int h, long off, ENUM_FILE_POSITION o)
  {
   Handle *H = HP(h); if(!H) return false;
   long base = (o == SEEK_SET) ? 0 : (o == SEEK_CUR ? (long)H->pos : (long)H->buf.size());
   long p = base + off; if(p < 0) p = 0; H->pos = (size_t)p; return true;
  }
string FileReadString(int h, int)
  {
   Handle *H = HP(h); if(!H) return S("");
   std::string s;
   bool csv = (H->flags & FILE_CSV) != 0;
   while(H->pos < H->buf.size())
     {
      char c = (char)H->buf[H->pos++];
      if(c == '\n') break;
      if(csv && c == H->delim) break;
      if(c != '\r') s += c;
     }
   return string::from(s);
  }
static uint WriteRaw(Handle *H, const std::string &s)
  {
   for(char c : s) { if(H->pos < H->buf.size()) H->buf[H->pos] = (uchar)c; else H->buf.push_back((uchar)c); H->pos++; }
   return (uint)s.size();
  }
uint FileWriteString(int h, const string &s, int) { Handle *H = HP(h); return H ? WriteRaw(H, s.raw()) : 0; }
uint SimFileWriteFields(int h, const std::vector<std::string> &f)
  {
   Handle *H = HP(h); if(!H) return 0;
   std::string s;
   for(size_t i = 0; i < f.size(); i++) { if(i) s += H->delim; s += f[i]; }
   s += "\r\n";
   return WriteRaw(H, s);
  }
uint SimFileReadBytes(int h, std::vector<uchar> &out, int count)
  {
   Handle *H = HP(h); out.clear(); if(!H) return 0;
   size_t n = H->buf.size() - H->pos; if(count >= 0 && (size_t)count < n) n = (size_t)count;
   out.assign(H->buf.begin() + (long)H->pos, H->buf.begin() + (long)(H->pos + n)); H->pos += n; return (uint)n;
  }
uint SimFileWriteBytes(int h, const uchar *p, int n)
  {
   Handle *H = HP(h); if(!H) return 0;
   for(int i = 0; i < n; i++) { if(H->pos < H->buf.size()) H->buf[H->pos] = p[i]; else H->buf.push_back(p[i]); H->pos++; }
   return (uint)n;
  }
bool FileIsExist(const string &n, int cf) { return Store((cf & FILE_COMMON) != 0).count(n.raw()) > 0; }
bool FileDelete(const string &n, int cf) { return Store((cf & FILE_COMMON) != 0).erase(n.raw()) > 0; }
bool FileMove(const string &src, int cf, const string &dst, int mf)
  {
   auto &a = Store((cf & FILE_COMMON) != 0); auto &b = Store((mf & FILE_COMMON) != 0);
   if(!a.count(src.raw())) { _LastError = 5019; return false; }
   if(WriteFails(dst.raw())) { _LastError = 5004; return false; }
   if(b.count(dst.raw()) && !(mf & FILE_REWRITE)) { _LastError = 5020; return false; }
   std::vector<uchar> data = a[src.raw()]; a.erase(src.raw()); b[dst.raw()] = data; return true;
  }
bool FileCopy(const string &src, int cf, const string &dst, int mf)
  {
   auto &a = Store((cf & FILE_COMMON) != 0); auto &b = Store((mf & FILE_COMMON) != 0);
   if(!a.count(src.raw())) return false;
   if(WriteFails(dst.raw())) return false;
   if(b.count(dst.raw()) && !(mf & FILE_REWRITE)) return false;
   b[dst.raw()] = a[src.raw()]; return true;
  }

//================================================================== storico
bool HistorySelect(datetime a, datetime b)
  {
   selDeals.clear(); selHOrds.clear();
   for(size_t i = 0; i < deals.size(); i++) if(deals[i].time >= a && deals[i].time <= b) selDeals.push_back(i);
   for(size_t i = 0; i < horders.size(); i++) if(horders[i].setup >= a && horders[i].setup <= b) selHOrds.push_back(i);
   return true;
  }
bool HistorySelectByPosition(long id)
  {
   selDeals.clear(); selHOrds.clear();
   for(size_t i = 0; i < deals.size(); i++) if(deals[i].posId == id) selDeals.push_back(i);
   for(size_t i = 0; i < horders.size(); i++) if(horders[i].posId == id) selHOrds.push_back(i);
   return true;
  }
static const Deal *FD(ulong t) { for(auto &d : deals) if(d.ticket == t) return &d; return nullptr; }
static const HOrd *FO(ulong t) { for(auto &o : horders) if(o.ticket == t) return &o; return nullptr; }
bool HistoryDealSelect(ulong t) { return FD(t) != nullptr; }
bool HistoryOrderSelect(ulong t) { return FO(t) != nullptr; }
int HistoryDealsTotal() { return (int)selDeals.size(); }
int HistoryOrdersTotal() { return (int)selHOrds.size(); }
ulong HistoryDealGetTicket(int i) { return (i >= 0 && (size_t)i < selDeals.size()) ? deals[selDeals[(size_t)i]].ticket : 0; }
ulong HistoryOrderGetTicket(int i) { return (i >= 0 && (size_t)i < selHOrds.size()) ? horders[selHOrds[(size_t)i]].ticket : 0; }
long HistoryDealGetInteger(ulong t, ENUM_DEAL_PROPERTY_INTEGER p)
  {
   const Deal *d = FD(t); if(!d) return 0;
   switch(p)
     {
      case DEAL_TICKET: return (long)d->ticket; case DEAL_ORDER: return (long)d->order; case DEAL_TIME: return d->time;
      case DEAL_TIME_MSC: return d->time * 1000; case DEAL_TYPE: return d->type; case DEAL_ENTRY: return d->entry;
      case DEAL_MAGIC: return d->magic; case DEAL_REASON: return d->reason; case DEAL_POSITION_ID: return d->posId;
     }
   return 0;
  }
double HistoryDealGetDouble(ulong t, ENUM_DEAL_PROPERTY_DOUBLE p)
  {
   const Deal *d = FD(t); if(!d) return 0;
   switch(p)
     {
      case DEAL_VOLUME: return d->vol; case DEAL_PRICE: return d->price; case DEAL_COMMISSION: return d->commission;
      case DEAL_SWAP: return d->swap; case DEAL_PROFIT: return d->profit; case DEAL_FEE: return d->fee; default: return 0;
     }
  }
string HistoryDealGetString(ulong t, ENUM_DEAL_PROPERTY_STRING p)
  {
   const Deal *d = FD(t); if(!d) return S("");
   return string::from(p == DEAL_SYMBOL ? d->sym : (p == DEAL_COMMENT ? d->comment : ""));
  }
long HistoryOrderGetInteger(ulong t, ENUM_ORDER_PROPERTY_INTEGER p)
  {
   const HOrd *o = FO(t); if(!o) return 0;
   switch(p)
     {
      case ORDER_TICKET: return (long)o->ticket; case ORDER_TIME_SETUP: return o->setup; case ORDER_TYPE: return o->type;
      case ORDER_STATE: return o->state; case ORDER_MAGIC: return o->magic; case ORDER_POSITION_ID: return o->posId; default: return 0;
     }
  }
double HistoryOrderGetDouble(ulong t, ENUM_ORDER_PROPERTY_DOUBLE p)
  {
   const HOrd *o = FO(t); if(!o) return 0;
   switch(p) { case ORDER_VOLUME_INITIAL: return o->volInit; case ORDER_VOLUME_CURRENT: return o->volCur; case ORDER_PRICE_OPEN: return o->price; case ORDER_SL: return o->sl; default: return 0; }
  }
string HistoryOrderGetString(ulong t, ENUM_ORDER_PROPERTY_STRING p)
  {
   const HOrd *o = FO(t); if(!o) return S("");
   return string::from(p == ORDER_SYMBOL ? o->sym : (p == ORDER_COMMENT ? o->comment : ""));
  }

//================================================================== posizioni e ordini
int PositionsTotal() { return (int)positions.size(); }
ulong PositionGetTicket(int i) { if(i < 0 || (size_t)i >= positions.size()) return 0; selPos = positions[(size_t)i].ticket; return selPos; }
bool PositionSelect(const string &s) { for(auto &p : positions) if(p.sym == s.raw()) { selPos = p.ticket; return true; } return false; }
bool PositionSelectByTicket(ulong t) { if(!FindPos(t)) return false; selPos = t; return true; }
long PositionGetInteger(ENUM_POSITION_PROPERTY_INTEGER p)
  {
   Pos *x = FindPos(selPos); if(!x) return 0;
   switch(p)
     {
      case POSITION_TICKET: return (long)x->ticket; case POSITION_TIME: return x->time; case POSITION_TIME_MSC: return x->time * 1000;
      case POSITION_TYPE: return x->type; case POSITION_MAGIC: return x->magic; case POSITION_IDENTIFIER: return x->id; default: return 0;
     }
  }
double PositionGetDouble(ENUM_POSITION_PROPERTY_DOUBLE p)
  {
   Pos *x = FindPos(selPos); if(!x) return 0;
   switch(p)
     {
      case POSITION_VOLUME: return x->vol; case POSITION_PRICE_OPEN: return x->open; case POSITION_SL: return x->sl; case POSITION_TP: return x->tp;
      case POSITION_PRICE_CURRENT: return x->type == 0 ? Bid() : Ask(); case POSITION_PROFIT: return Floating(*x); default: return 0;
     }
  }
string PositionGetString(ENUM_POSITION_PROPERTY_STRING p)
  {
   Pos *x = FindPos(selPos); if(!x) return S("");
   return string::from(p == POSITION_SYMBOL ? x->sym : (p == POSITION_COMMENT ? x->comment : ""));
  }
int OrdersTotal() { return (int)orders.size(); }
ulong OrderGetTicket(int i) { if(i < 0 || (size_t)i >= orders.size()) return 0; selOrd = orders[(size_t)i].ticket; return selOrd; }
bool OrderSelect(ulong t) { for(auto &o : orders) if(o.ticket == t) { selOrd = t; return true; } return false; }
static POrd *FOr(ulong t) { for(auto &o : orders) if(o.ticket == t) return &o; return nullptr; }
long OrderGetInteger(ENUM_ORDER_PROPERTY_INTEGER p)
  {
   POrd *o = FOr(selOrd); if(!o) return 0;
   switch(p)
     {
      case ORDER_TICKET: return (long)o->ticket; case ORDER_TIME_SETUP: return o->setup; case ORDER_TYPE: return o->type;
      case ORDER_STATE: return o->type < 2 ? ORDER_STATE_STARTED : ORDER_STATE_PLACED; case ORDER_MAGIC: return o->magic; case ORDER_POSITION_ID: return o->posId; default: return 0;
     }
  }
double OrderGetDouble(ENUM_ORDER_PROPERTY_DOUBLE p)
  {
   POrd *o = FOr(selOrd); if(!o) return 0;
   switch(p) { case ORDER_VOLUME_INITIAL: case ORDER_VOLUME_CURRENT: return o->vol; case ORDER_PRICE_OPEN: return o->price; case ORDER_SL: return o->sl; case ORDER_TP: return o->tp; default: return 0; }
  }
string OrderGetString(ENUM_ORDER_PROPERTY_STRING p)
  {
   POrd *o = FOr(selOrd); if(!o) return S("");
   return string::from(p == ORDER_SYMBOL ? o->sym : (p == ORDER_COMMENT ? o->comment : ""));
  }
bool OrderCalcMargin(ENUM_ORDER_TYPE, const string &, double vol, double price, double &m) { m = vol * price; return true; }
bool OrderCalcProfit(ENUM_ORDER_TYPE t, const string &, double vol, double a, double b, double &p)
  {
   p = (t == ORDER_TYPE_BUY ? (b - a) : (a - b)) * 100.0 * vol; return true;
  }
bool OrderCheck(const MqlTradeRequest &rq, MqlTradeCheckResult &r)
  {
   r = MqlTradeCheckResult();
   if(rq.action == TRADE_ACTION_DEAL && (rq.volume < 0.01 || rq.volume > 100.0)) { r.retcode = TRADE_RETCODE_INVALID_VOLUME; return false; }
   r.retcode = 0; r.balance = balance; r.equity = Equity(); r.margin_free = Equity() - rq.volume * rq.price; return true;
  }
bool OrderSend(const MqlTradeRequest &rq, MqlTradeResult &rs)
  {
   rs = MqlTradeResult();
   if(onSend) onSend(rq);
   std::string desc = Fmt(nowSrv) + " inst" + std::to_string(curInst) + " action " + std::to_string((int)rq.action) + " type " + std::to_string((int)rq.type) +
                      " vol " + std::to_string(rq.volume) + " pos " + std::to_string(rq.position) + " order " + std::to_string(rq.order) + " magic " + std::to_string(rq.magic);
   if(rq.action == TRADE_ACTION_SLTP)
     {
      Pos *p = FindPos(rq.position);
      if(!p) { rs.retcode = TRADE_RETCODE_INVALID; sendLog.push_back(desc + " -> INVALID"); return false; }
      p->sl = rq.sl; p->tp = rq.tp; rs.retcode = TRADE_RETCODE_DONE; sendLog.push_back(desc + " SLTP"); return true;
     }
   if(rq.action == TRADE_ACTION_REMOVE)
     {
      for(size_t i = 0; i < orders.size(); i++)
         if(orders[i].ticket == rq.order)
           {
            // un ordine a mercato gia' inviato (in volo) non si cancella: solo i pendenti
            if(orders[i].type < 2) { rs.retcode = TRADE_RETCODE_INVALID; sendLog.push_back(desc + " REMOVE INVALID (ordine a mercato in volo)"); return false; }
            for(auto &h : horders) if(h.ticket == rq.order) h.state = ORDER_STATE_CANCELED;
            orders.erase(orders.begin() + (long)i); rs.retcode = TRADE_RETCODE_DONE; sendLog.push_back(desc + " REMOVE"); return true;
           }
      rs.retcode = TRADE_RETCODE_INVALID; sendLog.push_back(desc + " REMOVE INVALID"); return false;
     }
   if(rq.action != TRADE_ACTION_DEAL) { rs.retcode = TRADE_RETCODE_INVALID; return false; }
   if(!SessionOpen(nowSrv)) { rs.retcode = TRADE_RETCODE_MARKET_CLOSED; sendLog.push_back(desc + " -> MARKET_CLOSED"); return false; }
   SendMode mode = SEND_OK;
   if(!sendQueue.empty()) { mode = sendQueue.front(); sendQueue.erase(sendQueue.begin()); }
   if(mode == SEND_REJECT) { rs.retcode = TRADE_RETCODE_REJECT; sendLog.push_back(desc + " -> REJECT"); return false; }
   if(mode == SEND_MARKET_CLOSED) { rs.retcode = TRADE_RETCODE_MARKET_CLOSED; sendLog.push_back(desc + " -> MARKET_CLOSED"); return false; }
   int type = (rq.type == ORDER_TYPE_BUY) ? 0 : 1;
   if(rq.position > 0)
     {
      Pos *p = FindPos(rq.position);
      if(!p) { rs.retcode = TRADE_RETCODE_INVALID; sendLog.push_back(desc + " -> CLOSE INVALID"); return false; }
      if(mode == SEND_TIMEOUT_LATE_FILL || mode == SEND_TIMEOUT_NO_FILL)
        {
         // chiusura con esito incerto: ordine in volo, eseguito o rifiutato 20 s dopo
         ulong ord = AddHOrder(type, (long)rq.magic, p->id, rq.volume, 0, rq.comment.raw(), ORDER_STATE_STARTED);
         POrd o; o.ticket = ord; o.posId = p->id; o.sym = "XAUUSD"; o.type = type; o.vol = rq.volume; o.price = 0; o.magic = (long)rq.magic;
         o.comment = rq.comment.raw(); o.setup = nowSrv; o.fillAt = nowSrv + 20; o.sl = 0; o.tp = 0;
         o.reject = (mode == SEND_TIMEOUT_NO_FILL); o.closeTicket = p->ticket;
         orders.push_back(o);
         rs.retcode = TRADE_RETCODE_TIMEOUT; rs.order = ord;
         sendLog.push_back(desc + " -> TIMEOUT CHIUSURA (ordine in volo " + std::to_string(ord) + (o.reject ? ", sara' rifiutato)" : ", sara' eseguito)"));
         return false;
        }
      double v = std::min(rq.volume, p->vol);
      if(mode == SEND_PARTIAL) v = std::round(v * 50.0) / 100.0;
      ulong ord = AddHOrder(type, (long)rq.magic, p->id, v, 0, rq.comment.raw(), ORDER_STATE_FILLED);
      ClosePart(*p, v, 3, rq.comment.raw(), ord);
      rs.retcode = (mode == SEND_PARTIAL) ? TRADE_RETCODE_DONE_PARTIAL : TRADE_RETCODE_DONE;
      rs.order = ord; rs.deal = deals.back().ticket; rs.volume = v; rs.price = deals.back().price;
      sendLog.push_back(desc + (mode == SEND_PARTIAL ? " CLOSE_PARTIAL " : " CLOSE ") + std::to_string(v));
      return true;
     }
   if(mode == SEND_TIMEOUT_LATE_FILL || mode == SEND_TIMEOUT_NO_FILL)
     {
      ulong ord = AddHOrder(type, (long)rq.magic, 0, rq.volume, rq.price, rq.comment.raw(), ORDER_STATE_STARTED);
      POrd o; o.ticket = ord; o.posId = 0; o.sym = "XAUUSD"; o.type = type; o.vol = rq.volume; o.price = rq.price; o.magic = (long)rq.magic;
      o.comment = rq.comment.raw(); o.setup = nowSrv; o.fillAt = nowSrv + 20; o.sl = rq.sl; o.tp = rq.tp;
      o.reject = (mode == SEND_TIMEOUT_NO_FILL);
      orders.push_back(o);
      rs.retcode = TRADE_RETCODE_TIMEOUT; rs.order = ord;
      sendLog.push_back(desc + " -> TIMEOUT (ordine in volo " + std::to_string(ord) + ")");
      return false;
     }
   double vol = rq.volume;
   if(mode == SEND_PARTIAL) vol = std::round(vol * 50.0) / 100.0;
   ulong t = OpenPos(type, vol, rq.sl, rq.tp, (long)rq.magic, rq.comment.raw());
   rs.retcode = (mode == SEND_PARTIAL) ? TRADE_RETCODE_DONE_PARTIAL : TRADE_RETCODE_DONE;
   rs.order = t; rs.deal = deals.back().ticket; rs.volume = vol; rs.price = deals.back().price;
   sendLog.push_back(desc + " OPEN " + (type == 0 ? "BUY " : "SELL ") + std::to_string(vol) + " @" + std::to_string(rs.price));
   return true;
  }
