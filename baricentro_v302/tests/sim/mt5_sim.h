// mt5_sim.h — controllo del runtime MT5 simulato (solo test, in memoria, nessuna rete).
// Il codice dell'EA vede l'API MQL5 dichiarata in shim/mt5_full.h; qui il pilota dei test
// imposta tempo, prezzi, conto, guasti e legge ordini, file, variabili globali e log.
#pragma once
#include "mt5_full.h"
#include <map>
#include <set>
#include <string>
#include <vector>
#include <functional>

namespace sim
{
struct Pos   { ulong ticket; long id; std::string sym; int type; double vol, open, sl, tp; long magic; std::string comment; datetime time; double fixedProfit = 0; };
struct POrd  { ulong ticket; long posId; std::string sym; int type; double vol, price; long magic; std::string comment; datetime setup, fillAt; double sl, tp; bool reject = false; ulong closeTicket = 0; };
struct Deal  { ulong ticket, order; datetime time; int type, entry, reason; long magic, posId; double vol, price, profit, commission, swap, fee; std::string sym, comment; };
struct HOrd  { ulong ticket; datetime setup; int type, state; long magic, posId; double volInit, volCur, price, sl; std::string sym, comment; };
struct Gv    { double v; bool temp; datetime t; };

// modalita' della prossima OrderSend di apertura/chiusura (coda, consumata in ordine)
enum SendMode { SEND_OK = 0, SEND_REJECT, SEND_TIMEOUT_LATE_FILL, SEND_PARTIAL, SEND_MARKET_CLOSED, SEND_TIMEOUT_NO_FILL };

struct Config
  {
   long login = 555;
   std::string server = "Sim-Server";
   std::string currency = "USD";
   bool hedging = true;
   bool tester = false;
   double initialBalance = 10000.0;
   datetime historyStart = 0;            // primo giorno dello storico (ora server)
   double commissionPerLotSide = 2.5;    // addebitata a ogni deal
   double spread = 0.20;
  };

extern Config cfg;
extern datetime nowSrv;
extern double balance;
extern bool connected;
extern bool synced;                       // SERIES_SYNCHRONIZED
extern std::set<int> missingHistoryRome;  // giorni di Roma con storico M15 non disponibile
extern std::set<int> holidaySrv;          // giorni server senza scambi (non dichiarati al simbolo)
void SetEarlyClose(int ymdSrv, int closeSec);   // seduta ridotta: chiusura anticipata (secondi dalla mezzanotte server)
extern std::vector<Pos> positions;
extern std::vector<POrd> orders;
extern std::vector<Deal> deals;
extern std::vector<HOrd> horders;
extern std::map<std::string, Gv> gvars;
extern std::map<std::string, std::vector<uchar>> commonFiles, localFiles;
extern std::set<std::string> failWrites;  // sottostringhe dei nomi file la cui scrittura fallisce
extern std::vector<SendMode> sendQueue;
extern std::vector<MqlTradeTransaction> txQueue;
extern int curInst;                       // istanza in esecuzione (log, Comment, timer)
extern std::vector<std::pair<int, std::string>> logs;
extern std::map<int, std::string> comments;
extern std::vector<std::string> sendLog;  // traccia di tutte le OrderSend (per i confronti)

void Reset(const Config &c, datetime startSrv);
void SetTime(datetime srv);                // avanza il tempo: SL/TP, fill tardivi
double Price(datetime srv);                // prezzo medio (bid) all'istante
double Bid();
double Ask();
double Equity();
void AddShift(datetime fromSrv, double delta);   // sposta il prezzo da un istante in poi (storico coerente)
void Deposit(double amount, const std::string &comment);
ulong OpenManual(int type, double vol, long magic, const std::string &comment);
bool SessionOpen(datetime srv);
datetime UtcFromServer(datetime srv);
datetime ServerFromUtc(datetime utc);
datetime RomeFromUtc(datetime utc);
datetime UtcFromRome(datetime rome);
datetime SrvFromRome(datetime rome);
datetime RomeFromSrv(datetime srv);
datetime MkTime(int y, int mo, int d, int h, int mi, int s = 0);
int Ymd(datetime t);
int Dow(datetime t);
std::string Fmt(datetime t);
int CountLogs(int inst, const std::string &needle);
int OurPositions(long magic);
void RestartTerminal();                    // chiusura del terminale: variabili temporanee perse
ulong OpenOther(long magic, double profit);   // posizione su un altro simbolo con profitto fisso (regola l'equity al centesimo)
void SetOtherProfit(ulong ticket, double profit);
void CloseManual(ulong ticket);               // chiusura manuale (fuori dall'EA)
void AddInFlight(int type, double vol, long magic, datetime fillAt, const std::string &comment);   // ordine a mercato in volo (fill tardivo)
void RemoveOrder(ulong ticket);                                                                   // cancellazione esterna (altro EA)
ulong AddPending(int type, double vol, double price, long magic, const std::string &comment);       // ordine pendente (limit/stop)
extern std::function<void(const MqlTradeRequest &)> onSend;   // chiamata all'inizio di ogni OrderSend
extern std::vector<std::string> fileOpenLog;                    // nomi dei file aperti dall'EA
}
