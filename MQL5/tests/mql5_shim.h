// Shim minimo per compilare con g++ il blocco HRK_PURE di
// MQL5/Experts/MACD_XAUUSD_Herkules.mq5 (tipi e funzioni MQL5 usati li').
#pragma once
#include <cmath>
#include <cstdio>
#include <string>

using std::string;
typedef long datetime;          // MQL5: 64 bit, secondi dal 1970-01-01 UTC
typedef unsigned long ulong;
typedef unsigned int uint;
typedef unsigned short ushort;

inline double MathRound(double v) { return std::round(v); }
inline double MathAbs(double v) { return std::fabs(v); }

inline double NormalizeDouble(double v, int digits)
{
    double p = std::pow(10.0, digits);
    return std::round(v * p) / p;
}

inline string IntegerToString(long v, int len = 0, ushort fill = ' ')
{
    string s = std::to_string(v);
    while ((int)s.size() < len)
        s.insert(s.begin(), (char)fill);
    return s;
}

inline string DoubleToString(double v, int digits = 8)
{
    char buf[128];
    std::snprintf(buf, sizeof buf, "%.*f", digits, v);
    return buf;
}

void HrkLog(string testo);
