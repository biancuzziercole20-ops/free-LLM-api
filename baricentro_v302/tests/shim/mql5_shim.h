// mql5_shim.h — ambiente host (g++) per compilare le sezioni "core" pure del sorgente MQL5.
// Riproduce solo i tipi e le funzioni MQL5 usati dal core (stringhe, tempo, matematica, array dinamici).
// Non emula l'API di trading MT5: quelle parti si verificano nello Strategy Tester.
#pragma once
#include <string>
#include <vector>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <algorithm>
#include <type_traits>

#define BV3_HOST_TEST
#define BV3_ARR(T, n)  std::vector<T> n
#define BV3_CARR(T, n) const std::vector<T> &n
#define BV3_RARR(T, n) std::vector<T> &n

typedef std::string string;
typedef long long datetime;
typedef unsigned short ushort;
typedef unsigned char uchar;
typedef unsigned int uint;
// ulong: gia' definito da <sys/types.h> come unsigned long (64 bit)
static_assert(sizeof(long) == 8, "il core MQL5 richiede long a 64 bit");

#define WHOLE_ARRAY -1
#define CP_UTF8 65001

struct MqlDateTime { int year, mon, day, hour, min, sec, day_of_week, day_of_year; };

inline bool TimeToStruct(datetime t, MqlDateTime &s)
  {
   time_t tt = (time_t)t; struct tm g; gmtime_r(&tt, &g);
   s.year = g.tm_year + 1900; s.mon = g.tm_mon + 1; s.day = g.tm_mday; s.hour = g.tm_hour; s.min = g.tm_min; s.sec = g.tm_sec;
   s.day_of_week = g.tm_wday; s.day_of_year = g.tm_yday;
   return true;
  }
inline datetime StructToTime(MqlDateTime &s)
  {
   struct tm g; std::memset(&g, 0, sizeof(g));
   g.tm_year = s.year - 1900; g.tm_mon = s.mon - 1; g.tm_mday = s.day; g.tm_hour = s.hour; g.tm_min = s.min; g.tm_sec = s.sec;
   return (datetime)timegm(&g);
  }

//--- stringhe
inline int    StringLen(const string &s) { return (int)s.size(); }
inline int    StringFind(const string &s, const string &sub, int start = 0)
  {
   if(start < 0) start = 0;
   size_t p = s.find(sub, (size_t)start);
   return (p == string::npos) ? -1 : (int)p;
  }
inline string StringSubstr(const string &s, int start, int len = -1)
  {
   if(start < 0 || start >= (int)s.size()) return "";
   if(len < 0) return s.substr((size_t)start);
   return s.substr((size_t)start, (size_t)len);
  }
inline ushort StringGetCharacter(const string &s, int i) { return (i < 0 || i >= (int)s.size()) ? 0 : (ushort)(uchar)s[(size_t)i]; }
inline bool   StringToUpper(string &s) { for(auto &c : s) c = (char)toupper((uchar)c); return true; }
inline bool   StringToLower(string &s) { for(auto &c : s) c = (char)tolower((uchar)c); return true; }
inline string ShortToString(ushort c) { return string(1, (char)c); }
inline string IntegerToString(long long v, int len = 0, ushort fill = ' ')
  {
   string s = std::to_string(v);
   while((int)s.size() < len) s = string(1, (char)fill) + s;
   return s;
  }
inline string DoubleToString(double v, int digits = 8)
  {
   char b[128]; std::snprintf(b, sizeof(b), "%.*f", digits, v); return string(b);
  }
inline long   StringToInteger(const string &s) { return std::strtoll(s.c_str(), nullptr, 10); }
inline double StringToDouble(const string &s) { return std::strtod(s.c_str(), nullptr); }
inline int    StringReplace(string &s, const string &a, const string &b)
  {
   if(a.empty()) return 0;
   int n = 0; size_t p = 0;
   while((p = s.find(a, p)) != string::npos) { s.replace(p, a.size(), b); p += b.size(); n++; }
   return n;
  }
inline int StringSplit(const string &s, ushort sep, std::vector<string> &out)
  {
   out.clear(); string cur;
   for(char c : s) { if((ushort)(uchar)c == sep) { out.push_back(cur); cur.clear(); } else cur += c; }
   out.push_back(cur);
   return (int)out.size();
  }
template<typename T> inline auto ShimArg(const T &v) -> typename std::enable_if<!std::is_same<T, string>::value, T>::type { return v; }
inline const char *ShimArg(const string &s) { return s.c_str(); }
template<typename... A> inline string StringFormat(const char *fmt, const A &... a)
  {
   char b[2048]; std::snprintf(b, sizeof(b), fmt, ShimArg(a)...); return string(b);
  }
template<typename... A> inline void Print(const A &...) {}

//--- matematica (NormalizeDouble: arrotondamento "half away from zero" come MQL5)
inline double NormalizeDouble(double v, int d)
  {
   double p = std::pow(10.0, d);
   double x = v * p;
   double r = (x >= 0.0) ? std::floor(x + 0.5) : -std::floor(-x + 0.5);
   return r / p;
  }
inline double MathAbs(double v) { return std::fabs(v); }
inline double MathMax(double a, double b) { return a > b ? a : b; }
inline double MathMin(double a, double b) { return a < b ? a : b; }
inline double MathRound(double v) { return std::round(v); }
inline double MathFloor(double v) { return std::floor(v); }
inline double MathCeil(double v) { return std::ceil(v); }
inline double MathPow(double a, double b) { return std::pow(a, b); }
inline double MathSqrt(double v) { return std::sqrt(v); }
inline bool   MathIsValidNumber(double v) { return std::isfinite(v); }

//--- array dinamici (BV3_ARR)
template<typename T> inline int  ArraySize(const std::vector<T> &a) { return (int)a.size(); }
template<typename T> inline int  ArrayResize(std::vector<T> &a, int n, int = 0) { a.resize((size_t)(n < 0 ? 0 : n)); return (int)a.size(); }
template<typename T> inline bool ArrayRemove(std::vector<T> &a, int start, int count = -1)
  {
   if(start < 0 || start >= (int)a.size()) return false;
   int e = (count < 0) ? (int)a.size() : std::min((int)a.size(), start + count);
   a.erase(a.begin() + start, a.begin() + e); return true;
  }
