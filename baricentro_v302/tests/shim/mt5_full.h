// mt5_full.h — dichiarazioni (senza implementazione) dell'API MQL5 usata dal sorgente, per la
// verifica sintattica e di tipo del .mq5 tradotto (tests/mq5_to_cpp.py) con g++ -fsyntax-only.
// Non e' un emulatore: nessuna funzione di trading viene eseguita. Serve solo a far emergere
// identificatori non dichiarati, firme sbagliate e conversioni implicite sospette.
//
// Scelte volutamente severe:
//  - 'string' e' una classe senza conversioni implicite da numeri: "x"+5 o s=5 NON compilano
//    (in MQL5 compilano con l'avviso "implicit conversion from 'number' to 'string'").
//    Il cast esplicito (string)x resta lecito, come in MQL5.
//  - le proprieta' (ACCOUNT_*, SYMBOL_*, POSITION_*...) sono enum separati per tipo, come in MQL5:
//    passare una proprieta' double a ...GetInteger non compila.
#pragma once
#include <string>
#include <vector>
#include <type_traits>

#undef SEEK_SET
#undef SEEK_CUR
#undef SEEK_END

#define BV3_HOST_TEST
#define BV3_ARR(T, n)  MArr<T> n
#define BV3_CARR(T, n) const MArr<T> &n
#define BV3_RARR(T, n) MArr<T> &n

typedef long long datetime;
typedef unsigned char uchar;
typedef unsigned short ushort;
typedef unsigned int uint;
typedef unsigned long ulong;
typedef unsigned int color;
static_assert(sizeof(long) == 8, "long MQL5 = 64 bit");

template<class T> using MArr = std::vector<T>;

//--- string severa ---------------------------------------------------------
class string
  {
   std::string v_;
   struct lit_tag {};
public:
   string() {}
   string(lit_tag, const char *s) : v_(s) {}
   template<class T, typename std::enable_if<std::is_arithmetic<T>::value || std::is_enum<T>::value, int>::type = 0>
   explicit string(T) {}
   string &operator+=(const string &o) { v_ += o.v_; return *this; }
   friend string operator+(const string &a, const string &b) { string r(a); r.v_ += b.v_; return r; }
   friend bool operator==(const string &a, const string &b) { return a.v_ == b.v_; }
   friend bool operator!=(const string &a, const string &b) { return a.v_ != b.v_; }
   friend bool operator<(const string &a, const string &b) { return a.v_ < b.v_; }
   friend bool operator>(const string &a, const string &b) { return a.v_ > b.v_; }
   friend bool operator<=(const string &a, const string &b) { return a.v_ <= b.v_; }
   friend bool operator>=(const string &a, const string &b) { return a.v_ >= b.v_; }
   friend string S(const char *s);
   // accesso per il runtime simulato (tests/sim): il codice dell'EA non lo usa
   const std::string &raw() const { return v_; }
   std::string &raw() { return v_; }
   static string from(const std::string &s) { string r; r.v_ = s; return r; }
  };
inline string S(const char *s) { return string(string::lit_tag(), s); }

//--- costanti generiche -----------------------------------------------------
const int  WHOLE_ARRAY = -1;
const uint CP_ACP = 0;
const uint CP_UTF8 = 65001;
const int  INVALID_HANDLE = -1;
const double EMPTY_VALUE = 1.7976931348623157e308;
const double DBL_MAX = 1.7976931348623157e308;
const int  INT_MAX = 2147483647;
const long LONG_MAX = 9223372036854775807L;

enum ENUM_INIT_RETCODE { INIT_SUCCEEDED = 0, INIT_FAILED = 1, INIT_PARAMETERS_INCORRECT = 32767, INIT_AGENT_NOT_SUITABLE };
enum ENUM_TIMEFRAMES { PERIOD_CURRENT = 0, PERIOD_M1 = 1, PERIOD_M5 = 5, PERIOD_M15 = 15, PERIOD_M30 = 30, PERIOD_H1 = 16385, PERIOD_H4 = 16388, PERIOD_D1 = 16408 };
enum ENUM_DAY_OF_WEEK { SUNDAY, MONDAY, TUESDAY, WEDNESDAY, THURSDAY, FRIDAY, SATURDAY };

enum ENUM_ACCOUNT_INFO_DOUBLE { ACCOUNT_BALANCE, ACCOUNT_EQUITY, ACCOUNT_MARGIN_FREE, ACCOUNT_PROFIT, ACCOUNT_MARGIN, ACCOUNT_CREDIT };
enum ENUM_ACCOUNT_INFO_INTEGER { ACCOUNT_LOGIN, ACCOUNT_MARGIN_MODE, ACCOUNT_TRADE_ALLOWED, ACCOUNT_TRADE_EXPERT, ACCOUNT_LEVERAGE };
enum ENUM_ACCOUNT_INFO_STRING { ACCOUNT_CURRENCY, ACCOUNT_SERVER, ACCOUNT_NAME, ACCOUNT_COMPANY };
enum ENUM_ACCOUNT_MARGIN_MODE { ACCOUNT_MARGIN_MODE_RETAIL_NETTING, ACCOUNT_MARGIN_MODE_EXCHANGE, ACCOUNT_MARGIN_MODE_RETAIL_HEDGING };

enum ENUM_DEAL_PROPERTY_INTEGER { DEAL_TICKET, DEAL_ORDER, DEAL_TIME, DEAL_TIME_MSC, DEAL_TYPE, DEAL_ENTRY, DEAL_MAGIC, DEAL_REASON, DEAL_POSITION_ID };
enum ENUM_DEAL_PROPERTY_DOUBLE { DEAL_VOLUME, DEAL_PRICE, DEAL_COMMISSION, DEAL_SWAP, DEAL_PROFIT, DEAL_FEE, DEAL_SL, DEAL_TP };
enum ENUM_DEAL_PROPERTY_STRING { DEAL_SYMBOL, DEAL_COMMENT, DEAL_EXTERNAL_ID };
enum ENUM_DEAL_TYPE { DEAL_TYPE_BUY, DEAL_TYPE_SELL, DEAL_TYPE_BALANCE, DEAL_TYPE_CREDIT, DEAL_TYPE_CHARGE, DEAL_TYPE_CORRECTION, DEAL_TYPE_BONUS, DEAL_TYPE_COMMISSION };
enum ENUM_DEAL_ENTRY { DEAL_ENTRY_IN, DEAL_ENTRY_OUT, DEAL_ENTRY_INOUT, DEAL_ENTRY_OUT_BY };
enum ENUM_DEAL_REASON { DEAL_REASON_CLIENT, DEAL_REASON_MOBILE, DEAL_REASON_WEB, DEAL_REASON_EXPERT, DEAL_REASON_SL, DEAL_REASON_TP, DEAL_REASON_SO };

enum ENUM_ORDER_PROPERTY_INTEGER { ORDER_TICKET, ORDER_TIME_SETUP, ORDER_TYPE, ORDER_STATE, ORDER_TIME_EXPIRATION, ORDER_TIME_DONE, ORDER_TYPE_FILLING, ORDER_TYPE_TIME, ORDER_MAGIC, ORDER_REASON, ORDER_POSITION_ID, ORDER_POSITION_BY_ID };
enum ENUM_ORDER_PROPERTY_DOUBLE { ORDER_VOLUME_INITIAL, ORDER_VOLUME_CURRENT, ORDER_PRICE_OPEN, ORDER_SL, ORDER_TP, ORDER_PRICE_CURRENT, ORDER_PRICE_STOPLIMIT };
enum ENUM_ORDER_PROPERTY_STRING { ORDER_SYMBOL, ORDER_COMMENT, ORDER_EXTERNAL_ID };
enum ENUM_ORDER_TYPE { ORDER_TYPE_BUY, ORDER_TYPE_SELL, ORDER_TYPE_BUY_LIMIT, ORDER_TYPE_SELL_LIMIT, ORDER_TYPE_BUY_STOP, ORDER_TYPE_SELL_STOP, ORDER_TYPE_BUY_STOP_LIMIT, ORDER_TYPE_SELL_STOP_LIMIT, ORDER_TYPE_CLOSE_BY };
enum ENUM_ORDER_STATE { ORDER_STATE_STARTED, ORDER_STATE_PLACED, ORDER_STATE_CANCELED, ORDER_STATE_PARTIAL, ORDER_STATE_FILLED, ORDER_STATE_REJECTED, ORDER_STATE_EXPIRED };
enum ENUM_ORDER_TYPE_FILLING { ORDER_FILLING_FOK, ORDER_FILLING_IOC, ORDER_FILLING_RETURN, ORDER_FILLING_BOC };
enum ENUM_ORDER_TYPE_TIME { ORDER_TIME_GTC, ORDER_TIME_DAY, ORDER_TIME_SPECIFIED, ORDER_TIME_SPECIFIED_DAY };

enum ENUM_POSITION_PROPERTY_INTEGER { POSITION_TICKET, POSITION_TIME, POSITION_TIME_MSC, POSITION_TYPE, POSITION_MAGIC, POSITION_IDENTIFIER, POSITION_REASON };
enum ENUM_POSITION_PROPERTY_DOUBLE { POSITION_VOLUME, POSITION_PRICE_OPEN, POSITION_SL, POSITION_TP, POSITION_PRICE_CURRENT, POSITION_SWAP, POSITION_PROFIT };
enum ENUM_POSITION_PROPERTY_STRING { POSITION_SYMBOL, POSITION_COMMENT, POSITION_EXTERNAL_ID };
enum ENUM_POSITION_TYPE { POSITION_TYPE_BUY, POSITION_TYPE_SELL };

enum ENUM_SYMBOL_INFO_INTEGER { SYMBOL_DIGITS, SYMBOL_SPREAD, SYMBOL_TRADE_STOPS_LEVEL, SYMBOL_TRADE_FREEZE_LEVEL, SYMBOL_TRADE_MODE, SYMBOL_TRADE_EXEMODE, SYMBOL_SWAP_MODE, SYMBOL_SWAP_ROLLOVER3DAYS, SYMBOL_FILLING_MODE, SYMBOL_EXPIRATION_MODE, SYMBOL_ORDER_MODE, SYMBOL_SELECT, SYMBOL_TIME };
enum ENUM_SYMBOL_INFO_DOUBLE { SYMBOL_BID, SYMBOL_ASK, SYMBOL_POINT, SYMBOL_TRADE_TICK_VALUE, SYMBOL_TRADE_TICK_SIZE, SYMBOL_TRADE_CONTRACT_SIZE, SYMBOL_VOLUME_MIN, SYMBOL_VOLUME_MAX, SYMBOL_VOLUME_STEP, SYMBOL_VOLUME_LIMIT, SYMBOL_SWAP_LONG, SYMBOL_SWAP_SHORT };
enum ENUM_SYMBOL_INFO_STRING { SYMBOL_DESCRIPTION, SYMBOL_CURRENCY_BASE, SYMBOL_CURRENCY_PROFIT, SYMBOL_PATH };
enum ENUM_SYMBOL_TRADE_MODE { SYMBOL_TRADE_MODE_DISABLED, SYMBOL_TRADE_MODE_LONGONLY, SYMBOL_TRADE_MODE_SHORTONLY, SYMBOL_TRADE_MODE_CLOSEONLY, SYMBOL_TRADE_MODE_FULL };
enum ENUM_SYMBOL_TRADE_EXECUTION { SYMBOL_TRADE_EXECUTION_REQUEST, SYMBOL_TRADE_EXECUTION_INSTANT, SYMBOL_TRADE_EXECUTION_MARKET, SYMBOL_TRADE_EXECUTION_EXCHANGE };
enum ENUM_SYMBOL_SWAP_MODE { SYMBOL_SWAP_MODE_DISABLED, SYMBOL_SWAP_MODE_POINTS, SYMBOL_SWAP_MODE_CURRENCY_SYMBOL, SYMBOL_SWAP_MODE_CURRENCY_MARGIN, SYMBOL_SWAP_MODE_CURRENCY_DEPOSIT, SYMBOL_SWAP_MODE_INTEREST_CURRENT, SYMBOL_SWAP_MODE_INTEREST_OPEN, SYMBOL_SWAP_MODE_REOPEN_CURRENT, SYMBOL_SWAP_MODE_REOPEN_BID };
const int SYMBOL_FILLING_FOK = 1;
const int SYMBOL_FILLING_IOC = 2;

enum ENUM_TERMINAL_INFO_INTEGER { TERMINAL_CONNECTED, TERMINAL_TRADE_ALLOWED, TERMINAL_DLLS_ALLOWED };
enum ENUM_MQL_INFO_INTEGER { MQL_TESTER, MQL_VISUAL_MODE, MQL_TRADE_ALLOWED, MQL_OPTIMIZATION, MQL_DEBUG };
enum ENUM_SERIES_INFO_INTEGER { SERIES_BARS_COUNT, SERIES_FIRSTDATE, SERIES_LASTBAR_DATE, SERIES_SERVER_FIRSTDATE, SERIES_TERMINAL_FIRSTDATE, SERIES_SYNCHRONIZED };
enum ENUM_FILE_POSITION { SEEK_SET, SEEK_CUR, SEEK_END };

enum ENUM_TRADE_REQUEST_ACTIONS { TRADE_ACTION_DEAL = 1, TRADE_ACTION_PENDING = 5, TRADE_ACTION_SLTP = 6, TRADE_ACTION_MODIFY = 7, TRADE_ACTION_REMOVE = 8, TRADE_ACTION_CLOSE_BY = 10 };
enum ENUM_TRADE_TRANSACTION_TYPE { TRADE_TRANSACTION_ORDER_ADD, TRADE_TRANSACTION_ORDER_UPDATE, TRADE_TRANSACTION_ORDER_DELETE, TRADE_TRANSACTION_DEAL_ADD, TRADE_TRANSACTION_DEAL_UPDATE, TRADE_TRANSACTION_DEAL_DELETE, TRADE_TRANSACTION_HISTORY_ADD, TRADE_TRANSACTION_HISTORY_UPDATE, TRADE_TRANSACTION_HISTORY_DELETE, TRADE_TRANSACTION_POSITION, TRADE_TRANSACTION_REQUEST };

const int FILE_READ = 1, FILE_WRITE = 2, FILE_BIN = 4, FILE_CSV = 8, FILE_TXT = 16, FILE_ANSI = 32, FILE_UNICODE = 64,
          FILE_SHARE_READ = 128, FILE_SHARE_WRITE = 256, FILE_REWRITE = 512, FILE_COMMON = 4096;
const int TIME_DATE = 1, TIME_MINUTES = 2, TIME_SECONDS = 4;

const uint TRADE_RETCODE_REQUOTE = 10004, TRADE_RETCODE_REJECT = 10006, TRADE_RETCODE_CANCEL = 10007, TRADE_RETCODE_PLACED = 10008,
           TRADE_RETCODE_DONE = 10009, TRADE_RETCODE_DONE_PARTIAL = 10010, TRADE_RETCODE_ERROR = 10011, TRADE_RETCODE_TIMEOUT = 10012,
           TRADE_RETCODE_INVALID = 10013, TRADE_RETCODE_INVALID_VOLUME = 10014, TRADE_RETCODE_INVALID_PRICE = 10015,
           TRADE_RETCODE_INVALID_STOPS = 10016, TRADE_RETCODE_TRADE_DISABLED = 10017, TRADE_RETCODE_MARKET_CLOSED = 10018,
           TRADE_RETCODE_NO_MONEY = 10019, TRADE_RETCODE_PRICE_CHANGED = 10020, TRADE_RETCODE_PRICE_OFF = 10021,
           TRADE_RETCODE_NO_CHANGES = 10025, TRADE_RETCODE_LOCKED = 10028, TRADE_RETCODE_FROZEN = 10029,
           TRADE_RETCODE_INVALID_FILL = 10030, TRADE_RETCODE_CONNECTION = 10031, TRADE_RETCODE_TOO_MANY_REQUESTS = 10024;

//--- strutture --------------------------------------------------------------
struct MqlDateTime { int year, mon, day, hour, min, sec, day_of_week, day_of_year; };
struct MqlRates { datetime time; double open, high, low, close; long tick_volume; int spread; long real_volume; };
struct MqlTick { datetime time; double bid, ask, last; ulong volume; long time_msc; uint flags; double volume_real; };
struct MqlTradeRequest
  {
   ENUM_TRADE_REQUEST_ACTIONS action; ulong magic; ulong order; string symbol; double volume, price, stoplimit, sl, tp;
   ulong deviation; ENUM_ORDER_TYPE type; ENUM_ORDER_TYPE_FILLING type_filling; ENUM_ORDER_TYPE_TIME type_time;
   datetime expiration; string comment; ulong position; ulong position_by;
  };
struct MqlTradeResult { uint retcode; ulong deal; ulong order; double volume, price, bid, ask; string comment; uint request_id; int retcode_external; };
struct MqlTradeCheckResult { uint retcode; double balance, equity, profit, margin, margin_free, margin_level; string comment; };
struct MqlTradeTransaction
  {
   ulong deal; ulong order; string symbol; ENUM_TRADE_TRANSACTION_TYPE type; ENUM_ORDER_TYPE order_type; ENUM_ORDER_STATE order_state;
   ENUM_DEAL_TYPE deal_type; ENUM_ORDER_TYPE_TIME time_type; datetime time_expiration; double price, price_trigger, price_sl, price_tp, volume;
   ulong position; ulong position_by;
  };

//--- variabili predefinite
extern string _Symbol;
extern ENUM_TIMEFRAMES _Period;
extern double _Point;
extern int _Digits;
extern int _LastError;

//--- funzioni (solo prototipi) ------------------------------------------------
double AccountInfoDouble(ENUM_ACCOUNT_INFO_DOUBLE);
long   AccountInfoInteger(ENUM_ACCOUNT_INFO_INTEGER);
string AccountInfoString(ENUM_ACCOUNT_INFO_STRING);

template<class T> int  ArraySize(const MArr<T> &);
template<class T, unsigned long N> int ArraySize(const T (&)[N]);
template<class T> int  ArrayResize(MArr<T> &, int, int reserve = 0);
template<class T> bool ArrayRemove(MArr<T> &, uint start, uint count = WHOLE_ARRAY);
template<class T> bool ArraySetAsSeries(MArr<T> &, bool);
template<class T> void ArrayFree(MArr<T> &);
template<class T> void ZeroMemory(T &);

int      Bars(const string &, ENUM_TIMEFRAMES);
int      Bars(const string &, ENUM_TIMEFRAMES, datetime, datetime);
int      CopyRates(const string &, ENUM_TIMEFRAMES, int, int, MArr<MqlRates> &);
int      CopyRates(const string &, ENUM_TIMEFRAMES, datetime, int, MArr<MqlRates> &);
int      CopyRates(const string &, ENUM_TIMEFRAMES, datetime, datetime, MArr<MqlRates> &);
datetime iTime(const string &, ENUM_TIMEFRAMES, int);
long     SeriesInfoInteger(const string &, ENUM_TIMEFRAMES, ENUM_SERIES_INFO_INTEGER);
bool     SeriesInfoInteger(const string &, ENUM_TIMEFRAMES, ENUM_SERIES_INFO_INTEGER, long &);
int      PeriodSeconds(ENUM_TIMEFRAMES period = PERIOD_CURRENT);

string   CharArrayToString(const MArr<uchar> &, int start = 0, int count = -1, uint codepage = CP_ACP);
template<class A> int StringToCharArray(const string &, A &, int start = 0, int count = -1, uint codepage = CP_ACP);
long     ChartID();
template<class... A> void Comment(const A &...);
template<class... A> void Print(const A &...);
template<class... A> void PrintFormat(const string &, const A &...);
template<class... A> void Alert(const A &...);

string   DoubleToString(double, int digits = 8);
string   IntegerToString(long, int str_len = 0, ushort fill = ' ');
string   ShortToString(ushort);
template<class E> string EnumToString(E);
string   TimeToString(datetime, int mode = TIME_DATE | TIME_MINUTES);
datetime StringToTime(const string &);
long     StringToInteger(const string &);
double   StringToDouble(const string &);
int      StringFind(const string &, const string &, int start = 0);
int      StringLen(const string &);
string   StringSubstr(const string &, int start, int length = -1);
int      StringReplace(string &, const string &, const string &);
template<class A> int StringSplit(const string &, ushort, A &);
bool     StringToUpper(string &);
bool     StringToLower(string &);
int      StringTrimLeft(string &);
int      StringTrimRight(string &);
ushort   StringGetCharacter(const string &, int);
bool     StringSetCharacter(string &, int, ushort);
int      StringCompare(const string &, const string &, bool case_sensitive = true);
bool     StringAdd(string &, const string &);
template<class... A> string StringFormat(const string &, const A &...);

bool     EventSetTimer(int);
void     EventKillTimer();

int      FileOpen(const string &, int, short delimiter = '\t', uint codepage = CP_ACP);
void     FileClose(int);
bool     FileCopy(const string &, int, const string &, int);
bool     FileMove(const string &, int, const string &, int);
bool     FileDelete(const string &, int common_flag = 0);
bool     FileIsExist(const string &, int common_flag = 0);
bool     FileIsEnding(int);
void     FileFlush(int);
template<class A> uint FileReadArray(int, A &, int start = 0, int count = WHOLE_ARRAY);
template<class A> uint FileWriteArray(int, const A &, int start = 0, int count = WHOLE_ARRAY);
string   FileReadString(int, int length = -1);
uint     FileWriteString(int, const string &, int length = -1);
template<class... A> uint FileWrite(int, const A &...);
bool     FileSeek(int, long, ENUM_FILE_POSITION);
ulong    FileSize(int);

int      GetLastError();
void     ResetLastError();
bool     GlobalVariableCheck(const string &);
double   GlobalVariableGet(const string &);
bool     GlobalVariableGet(const string &, double &);
datetime GlobalVariableSet(const string &, double);
bool     GlobalVariableSetOnCondition(const string &, double, double);
bool     GlobalVariableTemp(const string &);
bool     GlobalVariableDel(const string &);
datetime GlobalVariableTime(const string &);
void     GlobalVariablesFlush();

bool     HistorySelect(datetime, datetime);
bool     HistorySelectByPosition(long);
bool     HistoryDealSelect(ulong);
bool     HistoryOrderSelect(ulong);
int      HistoryDealsTotal();
int      HistoryOrdersTotal();
ulong    HistoryDealGetTicket(int);
ulong    HistoryOrderGetTicket(int);
long     HistoryDealGetInteger(ulong, ENUM_DEAL_PROPERTY_INTEGER);
double   HistoryDealGetDouble(ulong, ENUM_DEAL_PROPERTY_DOUBLE);
string   HistoryDealGetString(ulong, ENUM_DEAL_PROPERTY_STRING);
long     HistoryOrderGetInteger(ulong, ENUM_ORDER_PROPERTY_INTEGER);
double   HistoryOrderGetDouble(ulong, ENUM_ORDER_PROPERTY_DOUBLE);
string   HistoryOrderGetString(ulong, ENUM_ORDER_PROPERTY_STRING);

int      MQLInfoInteger(ENUM_MQL_INFO_INTEGER);
int      TerminalInfoInteger(ENUM_TERMINAL_INFO_INTEGER);

double   MathAbs(double);
double   MathMax(double, double);
double   MathMin(double, double);
double   MathFloor(double);
double   MathCeil(double);
double   MathRound(double);
double   MathSqrt(double);
double   MathPow(double, double);
double   MathMod(double, double);
double   MathLog(double);
double   MathExp(double);
bool     MathIsValidNumber(double);
double   NormalizeDouble(double, int);

bool     OrderCalcMargin(ENUM_ORDER_TYPE, const string &, double, double, double &);
bool     OrderCalcProfit(ENUM_ORDER_TYPE, const string &, double, double, double, double &);
bool     OrderCheck(const MqlTradeRequest &, MqlTradeCheckResult &);
bool     OrderSend(const MqlTradeRequest &, MqlTradeResult &);
int      OrdersTotal();
ulong    OrderGetTicket(int);
bool     OrderSelect(ulong);
long     OrderGetInteger(ENUM_ORDER_PROPERTY_INTEGER);
double   OrderGetDouble(ENUM_ORDER_PROPERTY_DOUBLE);
string   OrderGetString(ENUM_ORDER_PROPERTY_STRING);

int      PositionsTotal();
ulong    PositionGetTicket(int);
bool     PositionSelect(const string &);
bool     PositionSelectByTicket(ulong);
long     PositionGetInteger(ENUM_POSITION_PROPERTY_INTEGER);
double   PositionGetDouble(ENUM_POSITION_PROPERTY_DOUBLE);
string   PositionGetString(ENUM_POSITION_PROPERTY_STRING);

double   SymbolInfoDouble(const string &, ENUM_SYMBOL_INFO_DOUBLE);
bool     SymbolInfoDouble(const string &, ENUM_SYMBOL_INFO_DOUBLE, double &);
long     SymbolInfoInteger(const string &, ENUM_SYMBOL_INFO_INTEGER);
bool     SymbolInfoInteger(const string &, ENUM_SYMBOL_INFO_INTEGER, long &);
string   SymbolInfoString(const string &, ENUM_SYMBOL_INFO_STRING);
bool     SymbolInfoSessionTrade(const string &, ENUM_DAY_OF_WEEK, uint, datetime &, datetime &);
bool     SymbolInfoTick(const string &, MqlTick &);
bool     SymbolSelect(const string &, bool);

void     Sleep(int);
datetime TimeCurrent();
datetime TimeGMT();
datetime TimeLocal();
datetime TimeTradeServer();
bool     TimeToStruct(datetime, MqlDateTime &);
datetime StructToTime(MqlDateTime &);
uint     GetTickCount();
ulong    GetMicrosecondCount();

#ifdef MT5_SIM
#include "mt5_sim_tpl.h"
#endif
