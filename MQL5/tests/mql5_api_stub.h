// Dichiarazioni MQL5 per il controllo di compilazione con g++ dell'intero
// MACD_XAUUSD_Herkules.mq5 (vedi compile_check.py). Serve solo a verificare
// nomi, tipi e numero di argomenti: le funzioni non vengono mai eseguite.
//
// Firme: documentazione MQL5 (mql5.com/en/docs) e, per CTrade, il file
// Include/Trade/Trade.mqh della libreria standard MetaQuotes. Le proprieta'
// sono divise negli enum *_INTEGER / *_DOUBLE / *_STRING come in MQL5, cosi'
// una proprieta' letta con la funzione sbagliata non compila.
#pragma once
#include <string>
#include <type_traits>

// --- string MQL5: concatenazione solo tra stringhe. Un numero sommato a una
//     stringa in MQL5 e' una conversione implicita (avviso): qui non compila.
struct MqlString {
    std::string s;
    MqlString() {}
    MqlString(const char *c) : s(c) {}
    explicit MqlString(const std::string &x) : s(x) {}
    template <class T, class = std::enable_if_t<std::is_arithmetic_v<T>>> MqlString(T) = delete;
    MqlString &operator+=(const MqlString &o) { s += o.s; return *this; }
};
inline MqlString operator+(const MqlString &a, const MqlString &b) { return MqlString(a.s + b.s); }
inline MqlString operator+(const MqlString &a, const char *b) { return MqlString(a.s + b); }
inline MqlString operator+(const char *a, const MqlString &b) { return MqlString(a + b.s); }
template <class T, class = std::enable_if_t<std::is_arithmetic_v<T> || std::is_enum_v<T>>>
MqlString operator+(const MqlString &, T) = delete;
template <class T, class = std::enable_if_t<std::is_arithmetic_v<T> || std::is_enum_v<T>>>
MqlString operator+(T, const MqlString &) = delete;
inline bool operator==(const MqlString &a, const MqlString &b) { return a.s == b.s; }
inline bool operator!=(const MqlString &a, const MqlString &b) { return a.s != b.s; }

using string = MqlString;
typedef long datetime;
typedef unsigned long ulong;
typedef unsigned int uint;
typedef unsigned short ushort;
typedef unsigned char uchar;
typedef unsigned int color;

template <class T> struct MqlArray {        // array dinamico MQL5: T nome[];
    T &operator[](int i);
    const T &operator[](int i) const;
};

// --- costanti generali
const double EMPTY_VALUE = 1.7976931348623157e308;
const int INVALID_HANDLE = -1;
const int INIT_SUCCEEDED = 0, INIT_FAILED = 1, INIT_PARAMETERS_INCORRECT = 2;
const color clrGray = 0x808080, clrLime = 0x00FF00, clrRed = 0x0000FF, clrOrange = 0x00A5FF;
extern const string _Symbol;

enum ENUM_TIMEFRAMES { PERIOD_CURRENT = 0, PERIOD_M30 = 30 };
extern const int _Period;
enum ENUM_APPLIED_PRICE { PRICE_CLOSE = 1 };
enum ENUM_DAY_OF_WEEK { SUNDAY, MONDAY, TUESDAY, WEDNESDAY, THURSDAY, FRIDAY, SATURDAY };
enum ENUM_SERIES_INFO_INTEGER { SERIES_SYNCHRONIZED };

enum ENUM_SYMBOL_INFO_INTEGER { SYMBOL_DIGITS, SYMBOL_TRADE_STOPS_LEVEL, SYMBOL_TRADE_FREEZE_LEVEL,
                                SYMBOL_FILLING_MODE, SYMBOL_TRADE_EXEMODE, SYMBOL_TRADE_MODE, SYMBOL_ORDER_MODE };
enum ENUM_SYMBOL_INFO_DOUBLE { SYMBOL_POINT, SYMBOL_TRADE_TICK_SIZE, SYMBOL_VOLUME_MIN, SYMBOL_VOLUME_MAX,
                               SYMBOL_VOLUME_STEP, SYMBOL_VOLUME_LIMIT };
const int SYMBOL_FILLING_FOK = 1, SYMBOL_FILLING_IOC = 2;
const int SYMBOL_ORDER_MARKET = 1, SYMBOL_ORDER_LIMIT = 2, SYMBOL_ORDER_STOP = 4, SYMBOL_ORDER_STOP_LIMIT = 8,
          SYMBOL_ORDER_SL = 16, SYMBOL_ORDER_TP = 32;
enum ENUM_SYMBOL_TRADE_MODE { SYMBOL_TRADE_MODE_DISABLED, SYMBOL_TRADE_MODE_LONGONLY, SYMBOL_TRADE_MODE_SHORTONLY,
                              SYMBOL_TRADE_MODE_CLOSEONLY, SYMBOL_TRADE_MODE_FULL };
enum ENUM_SYMBOL_TRADE_EXECUTION { SYMBOL_TRADE_EXECUTION_REQUEST, SYMBOL_TRADE_EXECUTION_INSTANT,
                                   SYMBOL_TRADE_EXECUTION_MARKET, SYMBOL_TRADE_EXECUTION_EXCHANGE };

enum ENUM_ACCOUNT_INFO_INTEGER { ACCOUNT_MARGIN_MODE, ACCOUNT_TRADE_ALLOWED, ACCOUNT_TRADE_EXPERT };
enum ENUM_ACCOUNT_INFO_DOUBLE { ACCOUNT_MARGIN_FREE };
enum ENUM_ACCOUNT_MARGIN_MODE { ACCOUNT_MARGIN_MODE_RETAIL_NETTING, ACCOUNT_MARGIN_MODE_EXCHANGE,
                                ACCOUNT_MARGIN_MODE_RETAIL_HEDGING };
enum ENUM_TERMINAL_INFO_INTEGER { TERMINAL_TRADE_ALLOWED };
enum ENUM_MQL_INFO_INTEGER { MQL_TESTER, MQL_TRADE_ALLOWED, MQL_VISUAL_MODE, MQL_OPTIMIZATION };

enum ENUM_ORDER_TYPE { ORDER_TYPE_BUY, ORDER_TYPE_SELL };
enum ENUM_ORDER_TYPE_FILLING { ORDER_FILLING_FOK, ORDER_FILLING_IOC, ORDER_FILLING_RETURN };
enum ENUM_ORDER_PROPERTY_INTEGER { ORDER_MAGIC };
enum ENUM_ORDER_PROPERTY_STRING { ORDER_SYMBOL };
enum ENUM_POSITION_PROPERTY_INTEGER { POSITION_MAGIC, POSITION_IDENTIFIER, POSITION_TYPE };
enum ENUM_POSITION_PROPERTY_DOUBLE { POSITION_SL, POSITION_TP, POSITION_VOLUME };
enum ENUM_POSITION_PROPERTY_STRING { POSITION_SYMBOL, POSITION_COMMENT };
enum ENUM_POSITION_TYPE { POSITION_TYPE_BUY, POSITION_TYPE_SELL };
enum ENUM_DEAL_PROPERTY_INTEGER { DEAL_TIME_MSC, DEAL_POSITION_ID, DEAL_TYPE, DEAL_MAGIC, DEAL_ENTRY, DEAL_REASON };
enum ENUM_DEAL_PROPERTY_DOUBLE { DEAL_PRICE, DEAL_VOLUME, DEAL_PROFIT, DEAL_SWAP, DEAL_COMMISSION };
enum ENUM_DEAL_TYPE { DEAL_TYPE_BUY, DEAL_TYPE_SELL };
enum ENUM_DEAL_ENTRY { DEAL_ENTRY_IN, DEAL_ENTRY_OUT, DEAL_ENTRY_INOUT, DEAL_ENTRY_OUT_BY };
enum ENUM_DEAL_REASON { DEAL_REASON_CLIENT, DEAL_REASON_MOBILE, DEAL_REASON_WEB, DEAL_REASON_EXPERT, DEAL_REASON_SL,
                        DEAL_REASON_TP, DEAL_REASON_SO };
const uint TRADE_RETCODE_PLACED = 10008, TRADE_RETCODE_DONE = 10009, TRADE_RETCODE_DONE_PARTIAL = 10010;
enum ENUM_TRADE_TRANSACTION_TYPE { TRADE_TRANSACTION_ORDER_ADD, TRADE_TRANSACTION_DEAL_ADD };

enum ENUM_OBJECT { OBJ_ARROW };
enum ENUM_OBJECT_PROPERTY_INTEGER { OBJPROP_COLOR, OBJPROP_WIDTH, OBJPROP_SELECTABLE, OBJPROP_ARROWCODE, OBJPROP_ANCHOR };
enum ENUM_OBJECT_PROPERTY_STRING { OBJPROP_TOOLTIP };
enum ENUM_ARROW_ANCHOR { ANCHOR_TOP, ANCHOR_BOTTOM };

// --- strutture
struct MqlTick { datetime time; double bid, ask, last; ulong volume; long time_msc; uint flags; double volume_real; };
struct MqlDateTime { int year, mon, day, hour, min, sec, day_of_week, day_of_year; };
struct MqlTradeRequest { ulong magic; string symbol; double volume, price, sl, tp; };
struct MqlTradeResult { uint retcode; ulong deal, order; double volume, price; string comment; };
struct MqlTradeTransaction { ulong deal, order; string symbol; ENUM_TRADE_TRANSACTION_TYPE type; double price; ulong position; };

// --- conversioni, stringhe, matematica
string IntegerToString(long number, int str_len = 0, ushort fill_symbol = ' ');
string DoubleToString(double value, int digits = 8);
template <class E> string EnumToString(E value);
double NormalizeDouble(double value, int digits);
double MathRound(double value);
double MathAbs(double value);
bool MathIsValidNumber(double number);
int StringFind(string string_value, string match_substring, int start_pos = 0);
string StringSubstr(string string_value, int start_pos, int length = -1);
bool StringToUpper(string &string_var);
int StringReplace(string &str, const string find, const string replacement);
template <class... A> void Print(A... args);
template <class... A> void Comment(A... args);
void ResetLastError();
int GetLastError();
ulong GetTickCount64();

// --- tempo
datetime TimeGMT();
datetime TimeCurrent();
bool TimeToStruct(datetime dt, MqlDateTime &dt_struct);

// --- ambiente, conto, simbolo
int MQLInfoInteger(ENUM_MQL_INFO_INTEGER property_id);
int TerminalInfoInteger(ENUM_TERMINAL_INFO_INTEGER property_id);
long AccountInfoInteger(ENUM_ACCOUNT_INFO_INTEGER property_id);
double AccountInfoDouble(ENUM_ACCOUNT_INFO_DOUBLE property_id);
bool SymbolSelect(string name, bool select);
long SymbolInfoInteger(string name, ENUM_SYMBOL_INFO_INTEGER prop_id);
double SymbolInfoDouble(string name, ENUM_SYMBOL_INFO_DOUBLE prop_id);
bool SymbolInfoTick(string symbol, MqlTick &tick);
bool SymbolInfoSessionTrade(string name, ENUM_DAY_OF_WEEK day_of_week, uint session_index, datetime &from, datetime &to);

// --- serie e indicatori
datetime iTime(string symbol, ENUM_TIMEFRAMES timeframe, int shift);
double iLow(string symbol, ENUM_TIMEFRAMES timeframe, int shift);
double iHigh(string symbol, ENUM_TIMEFRAMES timeframe, int shift);
int iBarShift(string symbol, ENUM_TIMEFRAMES timeframe, datetime time, bool exact = false);
int Bars(string symbol_name, ENUM_TIMEFRAMES timeframe);
long SeriesInfoInteger(string symbol_name, ENUM_TIMEFRAMES timeframe, ENUM_SERIES_INFO_INTEGER prop_id);
int PeriodSeconds(ENUM_TIMEFRAMES period = PERIOD_CURRENT);
int iMACD(string symbol, ENUM_TIMEFRAMES period, int fast_ema_period, int slow_ema_period, int signal_period,
          ENUM_APPLIED_PRICE applied_price);
int BarsCalculated(int indicator_handle);
bool IndicatorRelease(int indicator_handle);
int CopyBuffer(int indicator_handle, int buffer_num, int start_pos, int count, MqlArray<double> &buffer);
int CopyTime(string symbol_name, ENUM_TIMEFRAMES timeframe, int start_pos, int count, MqlArray<datetime> &time_array);

// --- posizioni, ordini, storico
int PositionsTotal();
ulong PositionGetTicket(int index);
bool PositionSelectByTicket(ulong ticket);
long PositionGetInteger(ENUM_POSITION_PROPERTY_INTEGER property_id);
double PositionGetDouble(ENUM_POSITION_PROPERTY_DOUBLE property_id);
string PositionGetString(ENUM_POSITION_PROPERTY_STRING property_id);
int OrdersTotal();
ulong OrderGetTicket(int index);
long OrderGetInteger(ENUM_ORDER_PROPERTY_INTEGER property_id);
string OrderGetString(ENUM_ORDER_PROPERTY_STRING property_id);
bool OrderCalcMargin(ENUM_ORDER_TYPE action, string symbol, double volume, double price, double &margin);
bool HistorySelect(datetime from_date, datetime to_date);
bool HistoryDealSelect(ulong ticket);
long HistoryDealGetInteger(ulong ticket_number, ENUM_DEAL_PROPERTY_INTEGER property_id);
double HistoryDealGetDouble(ulong ticket_number, ENUM_DEAL_PROPERTY_DOUBLE property_id);

// --- oggetti grafici
bool ObjectCreate(long chart_id, string name, ENUM_OBJECT type, int sub_window, datetime time1, double price1);
bool ObjectDelete(long chart_id, string name);
bool ObjectSetInteger(long chart_id, string name, ENUM_OBJECT_PROPERTY_INTEGER prop_id, long prop_value);
bool ObjectSetString(long chart_id, string name, ENUM_OBJECT_PROPERTY_STRING prop_id, string prop_value);

// --- Include/Trade/Trade.mqh (firme copiate dalla libreria standard)
enum ENUM_LOG_LEVELS { LOG_LEVEL_NO = 0, LOG_LEVEL_ERRORS = 1, LOG_LEVEL_ALL = 2 };
class CTrade {
public:
    void LogLevel(const ENUM_LOG_LEVELS log_level);
    uint ResultRetcode(void) const;
    string ResultRetcodeDescription(void) const;
    ulong ResultDeal(void) const;
    ulong ResultOrder(void) const;
    double ResultVolume(void) const;
    double ResultPrice(void) const;
    string ResultComment(void) const;
    void SetAsyncMode(const bool mode);
    void SetExpertMagicNumber(const ulong magic);
    void SetDeviationInPoints(const ulong deviation);
    void SetTypeFilling(const ENUM_ORDER_TYPE_FILLING filling);
    void SetMarginMode(void);
    bool PositionModify(const string symbol, const double sl, const double tp);
    bool PositionModify(const ulong ticket, const double sl, const double tp);
    bool Buy(const double volume, const string symbol = string(), double price = 0.0, const double sl = 0.0,
             const double tp = 0.0, const string comment = "");
    bool Sell(const double volume, const string symbol = string(), double price = 0.0, const double sl = 0.0,
              const double tp = 0.0, const string comment = "");
};
